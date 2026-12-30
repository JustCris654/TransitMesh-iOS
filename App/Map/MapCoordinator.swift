import Domain
import MapKit
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Holds the `MKMapView` and passes what happens on it to the parts that draw, load and move.
final class MapCoordinator: NSObject {
    private enum Touched {
        case place(Place)
        case live(LiveLayers.Item)
    }

    let map = ContainedMap()

    private let model: MapModel
    private let camera: MapCamera
    private let markers: PlaceMarkers
    private let paths: MapPaths
    private let pin: MapPin
    private let loader: PlaceLoader
    private let live: LiveLayers
    private var dots: PlaceDots?
    /// Only in light mode.
    private var warmth: MapWarmth?

    private var panel = EdgeInsets()
    private var handledRequest: Int
    private var reporting: Task<Void, Never>?
    private var resizing: Task<Void, Never>?
    private var selected: Place?
    private var sight: MapFocus.Sight?
    private var letsGo: Task<Void, Never>?
    /// Touched, while a second tap could still make it a zoom.
    private var touched: Touched?
    /// Between the start and the end of a move, as MapKit tells them.
    private var isMoving = false
    /// The last step of a move, and the last time that a finger came down.
    private var movedAt = ContinuousClock.now
    private var fingerDownAt = ContinuousClock.now

    init(model: MapModel, services: AppServices) {
        self.model = model
        camera = MapCamera(map: map)
        markers = PlaceMarkers(map: map)
        paths = MapPaths(map: map)
        pin = MapPin(map: map)
        loader = PlaceLoader(store: services.places, backend: services.backend)
        live = LiveLayers(map: map, layers: model.layers, backend: services.backend)
        // A map made again, for another server, is where the traveller left it: the old request is done.
        handledRequest = model.visibleArea == nil ? 0 : model.request?.number ?? 0
        super.init()
        loader.onNewPlaces = { [weak self] in self?.placesChanged() }
        loader.onNewState = { [weak self] in self?.report() }
        live.onSharedMarkers = { [weak self] in
            self?.markers.occupied = $0
            self?.refreshMarkers()
        }
        live.onChange = { [weak self] in self?.report() }
        model.onRetry = { [weak self] in
            self?.loader.askAgain(onlyTemporary: false)
            self?.live.retry()
        }

        let look = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        look.pointOfInterestFilter = MKPointOfInterestFilter(including: [.hospital, .museum, .park, .university, .airport])
        map.preferredConfiguration = look
        map.isPitchEnabled = false
        map.isRotateEnabled = false
        // It would lie under the buttons.
        map.showsCompass = false
        map.insetsLayoutMarginsFromSafeArea = false
        map.accessibilityContainerType = .semanticGroup
        map.delegate = self
        map.onLayout = { [weak self] in self?.containerChanged() }
        warmOrNot()
        addGestures()
        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(leavesFront), name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(
            self, selector: #selector(comesToFront), name: UIApplication.willEnterForegroundNotification, object: nil)
        map.registerForTraitChanges([
            UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self, UITraitLegibilityWeight.self,
            UITraitPreferredContentSizeCategory.self,
        ]) { [weak self] (_: ContainedMap, _) in self?.looksChanged() }
    }

    /// The map is gone, and another one can have its place: nothing of this one may still ask or tell something.
    func stop() {
        map.delegate = nil
        NotificationCenter.default.removeObserver(self)
        letsGo?.cancel()
        reporting?.cancel()
        resizing?.cancel()
        loader.stop()
        live.stop()
    }

    // A guidance keeps the app awake with the screen off, and nobody sees the map then.
    @objc private func leavesFront() { fallAsleep(true) }
    @objc private func comesToFront() { fallAsleep(false) }

    private func fallAsleep(_ isAsleep: Bool) {
        (loader.isAsleep, live.isAsleep, camera.isAsleep) = (isAsleep, isAsleep, isAsleep)
        // Where the traveller is by now, at once.
        if !isAsleep, case .ahead = sight { follow(animated: false) }
    }

    // MARK: What the model asks

    func setMargins(_ margins: EdgeInsets) {
        guard margins != panel else { return }
        let point = (selected?.coordinate ?? pin.shown).map { MKMapPoint($0.location) }
        let wasFree = point.map(camera.isFree) ?? false
        // A panel goes to another side when the map takes another shape: the camera then shows the same area again.
        let isSameSide = (margins.leading > 0) == (panel.leading > 0)
        panel = margins
        applyMargins()
        if let point, wasFree, isSameSide { camera.uncover(point) }
    }

    func select(_ place: Place?) {
        guard place != selected else { return }
        selected = place
        markers.highlight(place)
        refreshMarkers()
        if let place { camera.uncover(MKMapPoint(place.coordinate.location)) }
    }

    func show(pin new: Coordinate?) {
        guard new != pin.shown else { return }
        pin.show(new)
        if let new { camera.uncover(MKMapPoint(new.location)) }
    }

    func setPicking(_ isPicking: Bool) {
        guard isPicking != pin.isInTheMiddle else { return }
        pin.isInTheMiddle = isPicking
        fade()
        refreshMarkers()
    }

    /// The other stops stand back while a pin or the lines of a trip say something else.
    private var isFaded: Bool { !paths.shown.isEmpty || pin.isInTheMiddle }

    private func fade() {
        (markers.isFaded, live.isFaded) = (isFaded, isFaded)
        report()
    }

    func show(_ new: [MapPath]) {
        guard new != paths.shown else { return }
        paths.show(new)
        fade()
        replaceDots()
    }

    func show(_ vehicles: [MapVehicle]) {
        live.show(vehicles)
    }

    func show(_ layers: MapLayers, isCovered: Bool) {
        loader.show(layers)
        if live.show(layers, isCovered: isCovered) { report() }
    }

    func move(_ request: (number: Int, target: MapModel.Target)) {
        guard request.number != handledRequest else { return }
        handledRequest = request.number
        camera.show(request.target)
    }

    func setPosition(isShown: Bool, isFollowed: Bool, sight: MapFocus.Sight?) {
        self.sight = sight
        if map.showsUserLocation != isShown { map.showsUserLocation = isShown }
        if isShown, isFollowed {
            follow()
        } else if isFollowing {
            map.userTrackingMode = .none
        }
        // Unless the map is already on its way to something else.
        if case .ahead = sight {} else { camera.level() }
    }

    /// Not `model.isFollowing`, which also waits for a position.
    private var isFollowing: Bool { map.userTrackingMode != .none || (camera.isTilted && model.isFollowing) }

    /// To be called when the map can start, with the first position and at the end of a move, and with each new position.
    private func follow(animated: Bool = true) {
        guard model.isFollowing, !camera.isResizing, let position = map.userLocation.location else { return }
        if case .ahead(let course) = sight { return camera.look(from: position, course: course, animated: animated) }
        guard map.userTrackingMode == .none || camera.isLimited else { return }
        camera.follow(position, isOnFoot: sight == .traveller(isOnFoot: true))
    }

    // MARK: What happens on the map

    private func containerChanged() {
        applyMargins()
        guard camera.containerChanged() else { return }
        resizing?.cancel()
        resizing = Task { [lastFinger = fingerDownAt] in
            try? await Task.sleep(for: MapCamera.resizing)
            guard !Task.isCancelled else { return }
            if fingerDownAt == lastFinger { camera.fitAgain() }
            // A move that is under way would end the following: then it starts at the end of the move.
            if !isMoving { follow() }
        }
    }

    private func applyMargins() {
        let safe = map.safeAreaInsets
        camera.setMargins(
            UIEdgeInsets(
                top: max(safe.top, panel.top), left: max(safe.left, panel.leading), bottom: max(safe.bottom, panel.bottom),
                right: max(safe.right, panel.trailing)))
        report()
    }

    private func looksChanged() {
        warmOrNot()
        paths.redraw()
        markers.redraw()
        live.looksChanged()
        replaceDots()
    }

    private func warmOrNot() {
        let isLight = map.traitCollection.userInterfaceStyle != .dark
        guard isLight != (warmth != nil) else { return }
        if let warmth {
            // Without it a map that stands still goes on showing it.
            map.renderer(for: warmth)?.alpha = 0
            map.removeOverlay(warmth)
        }
        warmth = isLight ? .overWorld() : nil
        // Under all of ours.
        if let warmth { map.insertOverlay(warmth, at: 0, level: .aboveRoads) }
    }

    private func placesChanged() {
        replaceDots()
        report()
    }

    /// The dots lie over the names of the map, or these would cut them, but under the lines of a journey.
    private func replaceDots() {
        let new = PlaceDots(loader.index)
        if paths.shown.isEmpty {
            map.insertOverlay(new, at: 0, level: .aboveLabels)
        } else {
            map.insertOverlay(new, at: warmth == nil ? 0 : 1, level: .aboveRoads)
        }
        if let dots { map.removeOverlay(dots) }
        // Without it a map that stands still keeps the tiles of the old one until it moves.
        map.renderer(for: new)?.setNeedsDisplay()
        dots = new
        refreshMarkers()
    }

    private func refreshMarkers() {
        markers.refresh(loader.index, zoom: map.zoom)
        guard let dots, let renderer = map.renderer(for: dots) else { return }
        let alpha = dotsAlpha
        if renderer.alpha != alpha { renderer.alpha = alpha }
    }

    /// From street level the views take the place of the dots.
    private var dotsAlpha: CGFloat {
        map.zoom >= MapZoom.near ? 0 : isFaded ? 0.35 : 1
    }

    /// Tells the rest of the app what is in sight, once the map and the panel rest: both can change at each frame.
    private func report() {
        reporting?.cancel()
        reporting = Task {
            if model.visibleArea != nil { try? await Task.sleep(for: .milliseconds(100)) }
            guard !Task.isCancelled else { return }
            camera.rested()
            let free = camera.freeRect
            if let free { live.reach = free }
            // The part beyond the edge of the world is empty for us, and nobody comes back to an ocean.
            model.mapShows(
                free.map { Area($0.intersection(.world)) }, isMoving: isMoving, failure: loader.failure,
                isLoading: loader.isLoading, layerNotices: live.notices)
            guard let free else { return }
            if !free.spans180thMeridian, !camera.isTilted { camera.save(free) }
            map.accessibilityLabel = ([summary(of: free)] + live.summary).joined(separator: ", ")
            markers.reach = free
        }
    }

    /// For VoiceOver, which has no elements for the dots.
    private func summary(of area: MKMapRect) -> String {
        var count = 0
        loader.index.forEach(in: area, zoom: map.zoom) { _ in count += 1 }
        return switch count {
        case 0 where loader.isLoading: String(localized: "Mappa, caricamento delle fermate")
        case 0 where loader.failure != nil: String(localized: "Mappa, fermate non disponibili")
        default: String(localized: "Mappa, \(count) fermate visibili")
        }
    }

    // MARK: Touch

    private func addGestures() {
        let twice = UITapGestureRecognizer(target: self, action: #selector(tappedTwice))
        twice.numberOfTapsRequired = 2
        let touch = UITapGestureRecognizer(target: self, action: #selector(touched(_:)))
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.require(toFail: twice)
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched))
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        pan.maximumNumberOfTouches = 1
        let hold = HoldRecognizer(target: self, action: #selector(held(_:)))
        let press = UILongPressGestureRecognizer(target: self, action: #selector(pressed(_:)))
        let rightClick = UITapGestureRecognizer(target: self, action: #selector(rightClicked(_:)))
        rightClick.buttonMaskRequired = .secondary
        // A finger has no buttons, and would count too.
        rightClick.allowedTouchTypes = [UITouch.TouchType.indirectPointer.rawValue as NSNumber]
        for gesture in [twice, touch, tap, pinch, pan, hold, press, rightClick] {
            gesture.delegate = self
            map.addGestureRecognizer(gesture)
        }
    }

    /// The marker answers at once; the page opens when it is sure that this is not a zoom with two taps.
    @objc private func touched(_ gesture: UITapGestureRecognizer) {
        // A short push of the map counts as a tap too.
        guard movedAt < fingerDownAt || isFollowing else { return }
        let finger = gesture.location(in: map)
        // What moves lies over the stops: under the finger it comes first, next to it only when there is no stop.
        let item = live.item(at: finger)
        if let item, !item.isBeside {
            touched = .live(item.item)
        } else {
            touched = place(at: finger).map { .place($0) } ?? item.map { .live($0.item) }
        }
        // While the traveller chooses a point they are only where the map goes: nothing is chosen.
        guard !pin.isInTheMiddle else { return }
        switch touched {
        case .place(let place):
            markers.highlight(place)
            refreshMarkers()
        case .live(let item): live.highlight(item)
        case nil: break
        }
    }

    /// A zoom, also when the map cannot come closer and does not move.
    @objc private func tappedTwice() {
        // Later, because the second tap counts as a touch too.
        Task { forgetTouched() }
    }

    private func forgetTouched() {
        guard touched != nil else { return }
        touched = nil
        live.highlight(nil)
        markers.highlight(selected)
        refreshMarkers()
    }

    @objc private func tapped() {
        guard let touched else { return }
        self.touched = nil
        live.highlight(nil)
        switch touched {
        case .place(let place): model.onPickPlace?(place)
        case .live(let item): model.onPickLive?(item)
        }
    }

    private var isStill: Bool { movedAt.duration(to: .now) > .milliseconds(100) }

    private func place(at point: CGPoint) -> Place? {
        if let place = markers.place(at: point) { return place }
        let finger = map.mapRect(of: CGRect(x: point.x - 22, y: point.y - 22, width: 44, height: 44))
        return loader.index.nearest(to: finger.center, within: finger.width / 2, zoom: map.zoom)?.place
    }

    @objc private func pinched() {
        camera.freeZoom()
    }

    @objc private func held(_ gesture: UIGestureRecognizer) {
        // Told of each step of the fingers too.
        guard gesture.state != .changed else { return }
        letsGo?.cancel()
        if gesture.state == .began { return camera.hold() }
        // How they look around, away from the traveller, says nothing about the walk.
        guard model.isFollowing else { return camera.release(keepsDistance: false) }
        letsGo = Task {
            // MapKit goes on after some gestures: it comes closer only after the second tap.
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            camera.release(keepsDistance: model.isFollowing)
            // Who stands gets no new position to go back to.
            if case .ahead = sight { follow() }
        }
    }

    /// MapKit tells no start of a move while the map goes with the traveller: that is one long move.
    @objc private func panned(_ gesture: UIPanGestureRecognizer) {
        guard gesture.state == .began, camera.isTilted, model.isFollowing else { return }
        camera.letGo()
        model.isFollowing = false
    }

    @objc private func pressed(_ gesture: UILongPressGestureRecognizer) {
        if gesture.state == .began { pickPoint(of: gesture) }
    }

    @objc private func rightClicked(_ gesture: UITapGestureRecognizer) {
        pickPoint(of: gesture)
    }

    private func pickPoint(of gesture: UIGestureRecognizer) {
        model.onPickPoint?(Coordinate(map.convert(gesture.location(in: map), toCoordinateFrom: map)))
    }
}

extension MapCoordinator: UIGestureRecognizerDelegate {
    /// A finger on a map that still moves only stops it, unless the map follows the traveller and moves all the time.
    /// The logo and the link that MapKit puts on the map open a page of Apple, not a stop under them.
    func gestureRecognizer(_: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        fingerDownAt = .now
        let isOnLink = map.subviews.contains { $0.frame.size != map.frame.size && $0.frame.contains(touch.location(in: map)) }
        return (isStill || isFollowing) && !isOnLink
    }

    func gestureRecognizer(_: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith _: UIGestureRecognizer) -> Bool { true }
}

extension MapCoordinator: MKMapViewDelegate {
    func mapView(_ map: MKMapView, regionWillChangeAnimated animated: Bool) {
        guard !camera.isWalking else { return }
        isMoving = true
        let isByHand = camera.moveStarts()
        model.mapStarts(byHand: isByHand)
        if isByHand, !isFollowing, model.isFollowing { model.isFollowing = false }
        forgetTouched()
    }

    func mapViewDidChangeVisibleRegion(_ map: MKMapView) {
        movedAt = .now
        refreshMarkers()
        loader.mapMoves(to: self.map.mapRect(of: map.bounds), zoom: self.map.zoom, isFollowing: isFollowing)
        live.mapMoves(isFollowing: isFollowing)
    }

    func mapView(_ map: MKMapView, regionDidChangeAnimated animated: Bool) {
        // Told for each of the small steps. The last one is the end.
        guard !camera.isWalking else { return }
        isMoving = false
        camera.moveEnded()
        follow()
        report()
    }

    func mapView(_ map: MKMapView, didUpdate userLocation: MKUserLocation) {
        // Else the end of the move comes to the same.
        if isFollowing || isStill { follow() }
    }

    func mapView(_ map: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool) {
        guard mode == .none else { return }
        camera.freeZoom()
        Task {
            if map.userTrackingMode == .none, !camera.isComing, !camera.isTilted, model.isFollowing { model.isFollowing = false }
        }
    }

    func mapView(_ map: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
        if let dots = overlay as? PlaceDots {
            let renderer = PlaceDotsRenderer(dots, traits: map.traitCollection)
            renderer.alpha = dotsAlpha
            return renderer
        }
        if let warmth = overlay as? MapWarmth { return warmth.renderer }
        return MapPaths.renderer(for: overlay) ?? MKOverlayRenderer(overlay: overlay)
    }

    func mapView(_ map: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
        if let parking = MapPaths.view(for: annotation) { return parking }
        if annotation is MKPointAnnotation { return pin.view(for: annotation) }
        if annotation is MKUserLocation {
            let view = MKUserLocationView(annotation: annotation, reuseIdentifier: nil)
            // A tap would open a card without content over the map.
            view.isEnabled = false
            view.tintColor = UIColor(resource: .accent)
            return view
        }
        guard let place = annotation as? PlaceAnnotation else {
            return live.view(for: annotation) { [weak self] in self?.model.onPickLive?($0) }
        }
        return markers.view(for: place) { [weak self] in self?.model.onPickPlace?($0) }
    }
}

/// From the first finger on the map to the last one, at once and however many come together.
private final class HoldRecognizer: UIGestureRecognizer {
    override func touchesBegan(_: Set<UITouch>, with _: UIEvent) {
        if state == .possible { state = .began }
    }

    override func touchesEnded(_: Set<UITouch>, with event: UIEvent) { letGo(event) }
    override func touchesCancelled(_: Set<UITouch>, with event: UIEvent) { letGo(event) }

    private func letGo(_ event: UIEvent) {
        let isDown = event.touches(for: self)?.contains { $0.phase != .ended && $0.phase != .cancelled } == true
        if !isDown { state = .ended }
    }
}
