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
    /// The last one that the traveller has switched on.
    private var wanted: LayerNotice.Layer?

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
        vehicleLoader = LayerLoader(lifetime: .seconds(30), load: VehicleSource(backend: backend).vehicles)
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

    func stop() {
        vehicleLoader.stop()
        sharedLoader.stop()
        vehicles.stop()
    }

    // MARK: What the model asks

    /// `false`: nothing is new.
    func show(_ new: MapLayers, isCovered: Bool) -> Bool {
        guard new != layers || isCovered != self.isCovered else { return false }
        wanted =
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

    /// Nothing is asked then. What is known stays, and is renewed at once on the way back when it is old.
    var isAsleep = false {
        didSet { mapMoves(isFollowing: false) }
    }

    func retry() {
        vehicleLoader.retry()
        sharedLoader.retry()
    }

    /// The lines of a trip or of a journey say something else.
    var isFaded = false {
        didSet {
            (vehicles.isFaded, shared.isFaded) = (isFaded, isFaded)
            if isFaded != oldValue { wanted = nil }
        }
    }

    // MARK: What happens on the map

    private var showsVehicles: Bool { layers.showsVehicles && map.zoom >= MapZoom.vehicles }
    private var showsShared: Bool { layers.showsSharing && map.zoom >= MapZoom.near }

    /// To be called at each step of a move.
    func mapMoves(isFollowing: Bool) {
        let visible = isCovered || isAsleep ? nil : map.mapRect(of: map.bounds).intersection(.world)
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

    /// Why a layer shows nothing there, or nothing new, first of one that has failed.
    var notices: [LayerNotice] {
        let shared = sharedLoader.content?.parts.contains { reach.contains($0.point) } == true
        let vehicles =
            areVehiclesHidden ? .hidden : notice(.vehicles, isNear: showsVehicles, vehicleLoader, isEmpty: vehicleCount == 0)
        let all = [
            layers.showsVehicles ? vehicles : nil,
            layers.showsSharing ? notice(.sharing, isNear: showsShared, sharedLoader, isEmpty: !shared) : nil,
        ].compactMap(\.self)
        let failed = all.filter { if case .failed = $0 { true } else { false } }
        return failed + all.filter { !failed.contains($0) }
    }

    private func notice<Content>(
        _ layer: LayerNotice.Layer, isNear: Bool, _ loader: LayerLoader<Content>, isEmpty: Bool
    ) -> LayerNotice? {
        // A trip moves the map by itself, and nobody looks for the layer there, unless they have just switched it on.
        let isLookedFor = !isFaded || wanted == layer
        guard isNear else { return isLookedFor ? .tooFar(layer) : nil }
        let showsAll = loader.isHeld && !isEmpty
        if let failure = loader.failure { return .failed(layer, failure, showsOld: showsAll) }
        if showsAll || (loader.isFresh && !isLookedFor) { return nil }
        return loader.isFresh ? .empty(layer) : .loading(layer)
    }

    private var vehicleCount: Int { count(vehicles.others) }

    /// There are some, and all of them are of means that the traveller has hidden.
    private var areVehiclesHidden: Bool { vehicleLoader.isHeld && vehicleCount == 0 && count(vehicleLoader.content ?? []) > 0 }

    private func count(_ vehicles: [MapVehicle]) -> Int {
        let now = Date.now
        return vehicles.count { !$0.motion.isLost(at: now) && reach.contains($0.point) }
    }

    /// What is there, for VoiceOver. That there is nothing only when it is sure.
    var summary: [String] {
        let (vehicles, shared) = (vehicleCount, shared.count(in: reach))
        let areVehiclesKnown = showsVehicles && (vehicles > 0 || vehicleLoader.isFresh && !areVehiclesHidden)
        let areSharedKnown = showsShared && (shared > 0 || sharedLoader.isFresh)
        return (areVehiclesKnown ? [String(localized: "\(vehicles) mezzi in tempo reale")] : [])
            + (areSharedKnown ? [String(localized: "\(shared) mezzi condivisi")] : [])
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

/// Off the main thread. A vehicle has only the id of its line, so the lines of each feed that it meets are asked once.
private actor VehicleSource {
    private let backend: BackendClient
    private var lines: [LineID: Line] = [:]
    private var feeds: Set<String> = []

    init(backend: BackendClient) {
        self.backend = backend
    }

    func vehicles(in area: Area) async throws -> [MapVehicle] {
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
