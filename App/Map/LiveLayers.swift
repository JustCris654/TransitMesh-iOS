import Backend
import Domain
import MapKit

/// What lies over the stops and changes by itself: the vehicles of the open page, and all the others in a layer that is
/// off until the traveller wants it. The stops never wait for them.
final class LiveLayers {
    private let map: ContainedMap
    private let vehicles: VehicleMarkers
    private let vehicleLoader: LayerLoader<[MapVehicle]>

    private var layers: MapLayers
    /// The panel hides all of the map.
    private var isCovered = false
    /// Switched on by the traveller while the map was too far away: without a word the switch would seem broken.
    private var isMissed: LayerNotice.Layer?

    /// There is something new on the map, or a layer has failed.
    var onChange: (() -> Void)?

    init(map: ContainedMap, layers: MapLayers, backend: BackendClient) {
        self.map = map
        self.layers = layers
        vehicles = VehicleMarkers(map: map)
        // The feeds have a new position of a vehicle every 30 to 60 seconds.
        vehicleLoader = LayerLoader(lifetime: .seconds(30), load: Self.vehicles(from: backend))
        vehicleLoader.onChange = { [weak self] in
            self?.showVehicles()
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
        vehicles.stop()
    }

    // MARK: What the model asks

    /// `false`: nothing is new.
    func show(_ new: MapLayers, isCovered: Bool) -> Bool {
        guard new != layers || isCovered != self.isCovered else { return false }
        isMissed = new.showsVehicles && !layers.showsVehicles ? .vehicles : nil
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
    }

    /// The lines of a trip or of a journey say something else.
    var isFaded = false {
        didSet { vehicles.isFaded = isFaded }
    }

    // MARK: What happens on the map

    private var showsVehicles: Bool { layers.showsVehicles && map.zoom >= MapZoom.vehicles }

    /// To be called at each step of a move.
    func mapMoves(isFollowing: Bool) {
        if showsVehicles { isMissed = nil }
        let visible = isCovered ? nil : map.mapRect(of: map.bounds).intersection(.world)
        vehicleLoader.mapShows(showsVehicles ? visible : nil, isFollowing: isFollowing)
        if vehicles.others.isEmpty == showsVehicles { showVehicles() }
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
    }

    /// What the traveller sees of the map, once it rests.
    var reach = MKMapRect.null {
        didSet { vehicles.reach = reach }
    }

    /// Why a layer shows nothing there.
    var notice: LayerNotice? {
        if showsVehicles, let failure = vehicleLoader.failure { return .failed(.vehicles, failure) }
        if let isMissed { return .tooFar(isMissed) }
        if isCovered { return nil }
        if showsVehicles, !vehicleLoader.isHeld { return .loading(.vehicles) }
        if showsVehicles, vehicleCount == 0 { return .empty(.vehicles) }
        return nil
    }

    private var vehicleCount: Int {
        let now = Date.now
        return vehicles.others.count { !$0.motion.isLost(at: now) && reach.contains($0.point) }
    }

    /// What is there, for VoiceOver.
    var summary: [String] {
        showsVehicles ? [String(localized: "\(vehicleCount) mezzi in tempo reale")] : []
    }

    // MARK: Touch

    /// The one that a finger means. `isBeside`: it is near it, and not on it.
    func vehicle(at finger: CGPoint) -> (vehicle: MapVehicle, isBeside: Bool)? {
        vehicles.hit(by: finger).map { ($0.vehicle, $0.hit.isBeside) }
    }

    func highlight(_ vehicle: MapVehicle?) {
        vehicles.touched = vehicle?.id
    }

    func view(for annotation: MKAnnotation, onOpen: @escaping (MapVehicle) -> Void) -> MKAnnotationView? {
        (annotation as? VehicleAnnotation).flatMap { vehicles.view(for: $0, onOpen: onOpen) }
    }
}
