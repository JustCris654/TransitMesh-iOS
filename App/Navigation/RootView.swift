import Backend
import Domain
import Guidance
import SwiftUI

/// The map that never goes away, and the panel: a sheet on a phone held upright, a floating column
/// elsewhere. Each page brings the ground of both.
struct RootView: View {
    @Binding var services: AppServices
    let router: Router

    /// Not in the router: it lives as long as the server is the same, and the map has a button for it.
    @State private var home: HomeModel
    @State private var map = MapModel()
    @State private var isExplainingPosition = false
    /// Without the status bar.
    @State private var screenHeight: CGFloat = 0
    /// Also for the keyboard, when the detent stays the one that the traveller chose.
    @State private var isSheetFull = false
    /// The right edge of the column.
    @State private var columnEdge: CGFloat = 0
    /// Not `SceneStorage`, which is lost with the process: the app has one scene.
    @AppStorage("open pages", store: AppServices.settings) private var saved: Data?
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.legibilityWeight) private var weight
    @Environment(\.scenePhase) private var phase
    /// When the app went to the background.
    @State private var leftAt: Date?
    /// Whether the map follows the traveller while no page is open. A page moves it for itself, and may not end this, nor
    /// may a launch.
    @AppStorage("map follows", store: AppServices.settings) private var homeFollows = false

    init(services: Binding<AppServices>, router: Router) {
        _services = services
        self.router = router
        _home = State(initialValue: HomeModel(services: services.wrappedValue))
    }

    var body: some View {
        ZStack {
            MapView(model: map, services: services)
                .id(services.backend.server)
            HStack(alignment: .top, spacing: 0) {
                if !usesSheet {
                    panel
                        .frame(width: height == .compact ? 340 : 380)
                        .clipShape(Self.columnShape)
                        // White has no edge over a light map.
                        .overlay { Self.columnShape.strokeBorder(Color(.separator), lineWidth: 0.5) }
                        .padding(8)
                        // In a window of an iPad the controls of the system lie over the corner: the column starts under them.
                        .containerCornerOffset(.top, sizeToFit: true)
                        .onGeometryChange(for: CGFloat.self) {
                            $0.frame(in: .global).maxX
                        } action: {
                            columnEdge = $0
                        }
                        // Before the map, which says little to VoiceOver.
                        .accessibilitySortPriority(1)
                }
                HStack(alignment: .top) {
                    VStack {
                        MapNotice(model: map)
                        GuidanceButton(guidance: services.guidance, router: router)
                        ListAreaButton(model: home, map: map, router: router)
                    }
                    .frame(maxWidth: .infinity)
                    VStack(spacing: 12) {
                        MyPositionButton(model: map, location: services.location, isExplaining: $isExplainingPosition)
                        MapLayersMenu(model: map)
                    }
                }
                .padding()
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        // Nothing else may be presented from here: the sheet would leave, and never come back.
        .sheet(isPresented: .constant(usesSheet)) {
            panel
                // A low one goes on under the edge of the screen: a list without room for its rows does not measure the ones
                // that change, and they are cut when it rises. Less than half height, where the end of a page is in sight, as it
                // is at a third.
                .frame(minHeight: router.height == .third ? 0 : screenHeight * 0.4, alignment: .top)
                .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
                .onGeometryChange(for: Bool.self) { [screenHeight] in
                    // With what the keyboard covers.
                    $0.size.height + $0.safeAreaInsets.bottom > screenHeight * 0.9
                } action: {
                    isSheetFull = $0
                }
                .presentationDetents(
                    [PanelHeight.low.detent, router.middleHeight.detent, PanelHeight.full.detent], selection: detent
                )
                .presentationBackgroundInteraction(.enabled(upThrough: router.middleHeight.detent))
                .presentationContentInteraction(.scrolls)
                // Opaque: the glass of the system would shine through while a page takes the place of another.
                .presentationBackground(.panel)
                .interactiveDismissDisabled()
        }
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height + $0.safeAreaInsets.bottom
        } action: {
            screenHeight = $0
        }
        // Not earlier, in the start of the app: UIKit would not have its accent colour yet, and never get it.
        .onChange(of: weight, initial: true) { Typeface.setTitles() }
        .onChange(of: margins, initial: true) { map.margins = $1 }
        .onChange(of: usesSheet && shownHeight == .full, initial: true) { map.isCovered = $1 }
        .onAppear {
            router.saved = saved
            map.onPickPlace = pick
            map.onPickPoint = pick
            map.onPickLive = pick
            if services.guidance.session == nil { router.path.removeAll { $0 == .guidance } }
            showGuidanceIfWanted()
            #if DEBUG
                if let page = TestHooks.page { router.path = [page] }
            #endif
            // An area that somebody has chosen is of no use to them an hour later. At the first launch there is none.
            if router.isBackLate || MapCamera.saved == nil { homeFollows = services.location.permission.isGranted }
            followAtHome()
        }
        .onChange(of: services.backend.server) {
            // The ids of the open pages belong to the old server, and so do those of a journey under way.
            router.path.removeAll { $0 != .settings }
            services.guidance.changeServer()
            home = HomeModel(services: services)
        }
        .onChange(of: services.guidance.isPageWanted, showGuidanceIfWanted)
        // The arrival and a new return can come with the phone locked, after the last save of the open pages.
        .onChange(of: services.guidance.session?.shown.phase) { old, new in
            if old == .done || new == .done, services.guidance.session?.returning != nil { saved = router.saved }
        }
        .onChange(of: services.guidance.session?.isRunning) {
            if services.guidance.session?.returnPage != nil { saved = router.saved }
        }
        // The app has no address of its own: only the card opens it with one.
        .onOpenURL { _ in services.guidance.isPageWanted = true }
        .onChange(of: router.path.last == .guidance && phase == .active, initial: true) {
            services.guidance.alerts.isPageInSight = $1
        }
        .tells(services.guidance.session?.told)
        .onChange(of: keepsScreenOn, initial: true) { UIApplication.shared.isIdleTimerDisabled = $1 }
        // It can have been changed in the settings of iOS.
        .task(id: phase) { if phase == .active { await services.guidance.alerts.readPermission() } }
        // After the first frame.
        .task { services.saved.load() }
        .onChange(of: map.isFollowing) { if router.path.isEmpty { homeFollows = map.isFollowing } }
        .onChange(of: router.path) {
            saved = router.saved
            followAtHome()
        }
        .onChange(of: phase) {
            if phase == .background { (saved, leftAt) = (router.saved, .now) }
            // Such as before the first unlock of the phone.
            if phase == .active, services.saved.failure != nil { services.saved.load() }
            // The safety net has said to open the app.
            if phase == .active, services.guidance.session == nil { services.guidance.resume(services.backend) }
            if phase == .active, let leftAt {
                // As at a launch: the list of what is near has gone with the traveller, and the map with it.
                if -leftAt.timeIntervalSinceNow > Router.savedLimit { homeFollows = true }
                followAtHome()
                self.leftAt = nil
            }
        }
    }

    /// Who walks looks at each corner. Else the guidance goes on with the screen off, when it can still be heard.
    private var keepsScreenOn: Bool {
        guard router.path.last == .guidance, let session = services.guidance.running else { return false }
        return session.shown.phase == .walk || services.guidance.alerts.needPage
    }

    private func showGuidanceIfWanted() {
        guard services.guidance.isPageWanted else { return }
        router.showGuidance()
        services.guidance.isPageWanted = false
    }

    /// The list of the home says what is near: a journey that was open leaves the map over half of Italy.
    private func followAtHome() {
        if homeFollows, router.path.isEmpty, services.location.permission.isGranted { map.isFollowing = true }
    }

    private func pick(_ place: Place) {
        if case .pointPicker = router.path.last { map.show(place.coordinate) } else { router.pick(place) }
    }

    private func pick(_ point: Coordinate) {
        if case .pointPicker = router.path.last { map.show(point) } else { router.pick(point) }
    }

    private func pick(_ item: LiveLayers.Item) {
        if case .pointPicker = router.path.last { map.show(item.coordinate) } else { router.pick(item) }
    }

    private var usesSheet: Bool { width == .compact && height == .regular }

    /// Both sides together: for a moment with two panels the map would move to the little that they leave.
    private var margins: EdgeInsets {
        usesSheet
            ? EdgeInsets(top: 0, leading: 0, bottom: coveredHeight, trailing: 0)
            : EdgeInsets(top: 0, leading: columnEdge, bottom: 0, trailing: 0)
    }

    /// How much of the map is under the sheet. A full one hides it all: the map stays as it was at the height in the middle.
    private var coveredHeight: CGFloat {
        (router.height == .full ? router.middleHeight : router.height).covered(of: screenHeight)
    }

    private static let columnShape = RoundedRectangle(cornerRadius: 32)

    private var panel: some View {
        PanelView(services: $services, home: home)
            .explainsPosition(isPresented: $isExplainingPosition)
            .environment(\.isMapInSight, !usesSheet || shownHeight != .full)
            .environment(\.isPanelLow, usesSheet && shownHeight == .low)
            .environment(\.isPanelNarrow, !usesSheet && height == .compact)
            .environment(router)
            .environment(map)
            .environment(services.location)
            .environment(services.saved)
            .environment(services.guidance)
    }

    /// What can be seen of the pages.
    private var shownHeight: PanelHeight { isSheetFull ? .full : router.height }

    private var detent: Binding<PresentationDetent> {
        Binding {
            router.height.detent
        } set: { detent in
            router.height = [.low, router.middleHeight, .full].first { $0.detent == detent } ?? router.middleHeight
        }
    }
}

extension PanelHeight {
    private static let lowHeight: CGFloat = 72
    private static let thirdShare: CGFloat = 0.34
    private static let halfShare: CGFloat = 0.48

    fileprivate var detent: PresentationDetent {
        switch self {
        case .low: .height(Self.lowHeight)
        case .third: .fraction(Self.thirdShare)
        case .half: .fraction(Self.halfShare)
        case .full: .large
        }
    }

    fileprivate func covered(of screenHeight: CGFloat) -> CGFloat {
        let height =
            switch self {
            case .low: Self.lowHeight
            case .third: screenHeight * Self.thirdShare
            case .half: screenHeight * Self.halfShare
            case .full: screenHeight
            }
        // The sheet floats: under it there are up to 16 points of map.
        return height + 16
    }
}
