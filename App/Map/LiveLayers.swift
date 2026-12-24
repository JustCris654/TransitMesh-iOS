import Backend
import Domain
import MapKit

/// What lies over the stops and changes by itself: the vehicles of the open page, and the two layers that are off until the
/// traveller wants them. The stops never wait for them.
final class LiveLayers {
    enum Item: Hashable {
        case vehicle(MapVehicle)
        case shared(SharedSpot)

        var coordinate: Coordinate {
            switch self {
            case .vehicle(let vehicle): vehicle.motion.place.coordinate
            case .shared(let spot): Coordinate(spot.point.coordinate)
            }
        }
    }

    private let map: ContainedMap
    private let vehicles: VehicleMarkers
    private let shared: SharedMarkers
    private let vehicleLoader: LayerLoader<[MapVehicle]>
    private let sharedLoader: LayerLoader<SharedSpot>

    private var layers: MapLayers
    /// The panel hides all of the map.
    private var isCovered = false
    /// Switched on by the traveller while the map was too far away: without a word the switch would seem broken.
    private var isMissed: LayerNotice.Layer?

    /// Other shared vehicles are on the map: no name of a stop goes under them.
    var onSharedMarkers: (([(point: MKMapPoint, size: CGSize)]) -> Void)?
    /// There is something new on the map, or a layer has failed.
    var onChange: (() -> Void)?

    init(map: ContainedMap, layers: MapLayers, backend: BackendClient) {
        self.map = map
        self.layers = layers
        vehicles = VehicleMarkers(map: map)
        shared = SharedMarkers(map: map)
        // The feeds have a new position of a vehicle every 30 to 60 seconds, the operators update theirs every minute or two.
        vehicleLoader = LayerLoader(lifetime: .seconds(30), load: Self.vehicles(from: backend))
        sharedLoader = LayerLoader(lifetime: .seconds(60)) { area in
            async let vehicles = backend.sharedVehicles(in: area, modes: Set(Mode.shared))
            let stations = try await backend.sharingStations(in: area, modes: Set(Mode.shared))
            return SharedSpot(stations: stations, vehicles: try await vehicles, receivedAt: .now)
        }
        shared.onChange = { [weak self] in
            guard let self else { return }
            onSharedMarkers?(shared.boxes)
            onChange?()
        }
        vehicleLoader.onChange = { [weak self] in
            self?.showVehicles()
            self?.onChange?()
        }
        sharedLoader.onChange = { [weak self] in
            self?.showShared()
            self?.onChange?()
        }
    }

    /// A vehicle has only the id of its line, so the lines of each feed that it meets are asked once.
    private static func vehicles(from backend: BackendClient) -> (Area) async throws -> [MapVehicle] {
        var lines: [LineID: Line] = [:]
        var feeds: Set<String> = []
        return { area in
            // Those without a run are in the depot or on their way to it.
            let vehicles = try await backend.vehicles(in: area).filter { $0.run != nil }
            for feed in Set(vehicles.map(\.id.feed)).subtracting(feeds) {
                for line in try await backend.lines(of: feed) { lines[line.id] = line }
                feeds.insert(feed)
            }
            return vehicles.compactMap { vehicle in
                vehicle.line.flatMap { lines[$0] }.map { MapVehicle(line: $0, motion: VehicleMotion(vehicle)) }
            }
        }
    }

    func stop() {
        vehicleLoader.stop()
        sharedLoader.stop()
        vehicles.stop()
    }

    // MARK: What the model asks

    /// `false`: nothing is new.
    func show(_ new: MapLayers, isCovered: Bool) -> Bool {
        guard new != layers || isCovered != self.isCovered else { return false }
        isMissed =
            new.showsSharing && !layers.showsSharing ? .sharing : new.showsVehicles && !layers.showsVehicles ? .vehicles : nil
        (layers, self.isCovered) = (new, isCovered)
        vehicles.isHidden = isCovered
        mapMoves(isFollowing: false)
        showVehicles()
        return true
    }

    func show(_ open: [MapVehicle]) {
        vehicles.open = open
    }

    func retry() {
        vehicleLoader.retry()
        sharedLoader.retry()
    }

    /// The lines of a trip or of a journey say something else.
    var isFaded = false {
        didSet { (vehicles.isFaded, shared.isFaded) = (isFaded, isFaded) }
    }

    // MARK: What happens on the map

    private var showsVehicles: Bool { layers.showsVehicles && map.zoom >= MapZoom.vehicles }
    private var showsShared: Bool { layers.showsSharing && map.zoom >= MapZoom.near }

    /// To be called at each step of a move.
    func mapMoves(isFollowing: Bool) {
        if isMissed == .vehicles && showsVehicles || isMissed == .sharing && showsShared { isMissed = nil }
        let visible = isCovered ? nil : map.mapRect(of: map.bounds).intersection(.world)
        vehicleLoader.mapShows(showsVehicles ? visible : nil, isFollowing: isFollowing)
        sharedLoader.mapShows(showsShared ? visible : nil, isFollowing: isFollowing)
        if vehicles.others.isEmpty == showsVehicles { showVehicles() }
        showShared()
    }

    private func showShared() {
        shared.show(showsShared ? sharedLoader.content : nil, zoom: map.zoom)
    }

    /// Those that are known go on from where they are.
    private func showVehicles() {
        let known = Dictionary(vehicles.others.map { ($0.id, $0.motion) }) { first, _ in first }
        let now = Date.now
        vehicles.others = (showsVehicles ? vehicleLoader.content ?? [] : []).filter { !layers.hides([$0.line.mode]) }.map { new in
            guard var motion = known[new.id] else { return new }
            motion.take(new.motion.vehicle, at: now)
            return MapVehicle(line: new.line, motion: motion)
        }
    }

    func looksChanged() {
        vehicles.redraw()
        shared.redraw()
    }

    /// What the traveller sees of the map, once it rests.
    var reach = MKMapRect.null {
        didSet { (vehicles.reach, shared.reach) = (reach, reach) }
    }

    /// Why a layer shows nothing there.
    var notice: LayerNotice? {
        if showsVehicles, let failure = vehicleLoader.failure { return .failed(.vehicles, failure) }
        if showsShared, let failure = sharedLoader.failure { return .failed(.sharing, failure) }
        if let isMissed { return .tooFar(isMissed) }
        if isCovered { return nil }
        if showsVehicles, !vehicleLoader.isHeld { return .loading(.vehicles) }
        if showsShared, !sharedLoader.isHeld { return .loading(.sharing) }
        if showsVehicles, vehicleCount == 0 { return .empty(.vehicles) }
        if showsShared, sharedLoader.content?.parts.contains(where: { reach.contains($0.point) }) != true {
            return .empty(.sharing)
        }
        return nil
    }

    private var vehicleCount: Int {
        let now = Date.now
        return vehicles.others.count { !$0.motion.isLost(at: now) && reach.contains($0.point) }
    }

    /// What is there, for VoiceOver.
    var summary: [String] {
        (showsVehicles ? [String(localized: "\(vehicleCount) mezzi in tempo reale")] : [])
            + (showsShared ? [String(localized: "\(shared.count(in: reach)) mezzi condivisi")] : [])
    }

    // MARK: Touch

    /// The one that a finger means. `isBeside`: it is near it, and not on it.
    func item(at finger: CGPoint) -> (item: Item, isBeside: Bool)? {
        let vehicle = vehicles.hit(by: finger).map { (item: Item.vehicle($0.vehicle), hit: $0.hit) }
        let spot = shared.hit(by: finger).map { (item: Item.shared($0.spot), hit: $0.hit) }
        return [vehicle, spot].compactMap(\.self).min { $0.hit < $1.hit }.map { ($0.item, $0.hit.isBeside) }
    }

    func highlight(_ item: Item?) {
        if case .vehicle(let vehicle) = item { vehicles.touched = vehicle.id } else { vehicles.touched = nil }
        if case .shared(let spot) = item { shared.touched = spot } else { shared.touched = nil }
    }

    func view(for annotation: MKAnnotation, onOpen: @escaping (Item) -> Void) -> MKAnnotationView? {
        if let vehicle = annotation as? VehicleAnnotation { return vehicles.view(for: vehicle) { onOpen(.vehicle($0)) } }
        if let spot = annotation as? SharedAnnotation { return shared.view(for: spot) { onOpen(.shared($0)) } }
        return nil
    }
}
