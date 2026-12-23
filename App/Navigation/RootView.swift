import Backend
import SwiftUI

/// The map that never goes away, and the panel: a sheet on a phone held upright, a column elsewhere.
struct RootView: View {
    @Binding var services: AppServices

    @State private var router = Router()
    @State private var map = MapModel()
    /// Without the status bar.
    @State private var screenHeight: CGFloat = 0
    /// Not `SceneStorage`, which is lost with the process: the app has one scene.
    @AppStorage("open pages") private var saved: Data?
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let usesSheet = width == .compact && height == .regular
        HStack(spacing: 0) {
            if !usesSheet {
                panel
                    .frame(width: height == .compact ? 340 : 380)
                    .background(.panel)
                Divider().ignoresSafeArea()
            }
            MapView(model: map)
                .id(services.backend.server)
        }
        .sheet(isPresented: .constant(usesSheet)) {
            panel
                .presentationDetents(
                    [PanelHeight.low.detent, PanelHeight.half.detent, PanelHeight.full.detent], selection: detent
                )
                .presentationBackgroundInteraction(.enabled(upThrough: PanelHeight.half.detent))
                .presentationContentInteraction(.scrolls)
                .presentationBackground(.panel)
                .interactiveDismissDisabled()
        }
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height + $0.safeAreaInsets.bottom
        } action: {
            screenHeight = $0
        }
        .onChange(of: usesSheet ? router.height.covered(of: screenHeight) : 0, initial: true) { _, covered in
            map.margins.bottom = covered
        }
        .onAppear {
            router.saved = saved
            map.onPickPlace = { router.pick($0) }
            #if DEBUG
                if let page = TestHooks.openedStop { router.path = [page] }
            #endif
        }
        .onChange(of: services.backend.server) {
            // The ids of the open pages belong to the old server.
            router.path.removeAll { $0 != .settings }
        }
        .onChange(of: router.path) { saved = router.saved }
        .onChange(of: phase) {
            if phase == .background { saved = router.saved }
        }
    }

    private var panel: some View {
        PanelView(services: $services)
            .environment(router)
            .environment(map)
    }

    private var detent: Binding<PresentationDetent> {
        Binding {
            router.height.detent
        } set: { detent in
            router.height = [.low, .half, .full].first { $0.detent == detent } ?? .half
        }
    }
}

extension PanelHeight {
    private static let lowHeight: CGFloat = 72
    private static let halfShare: CGFloat = 0.48

    fileprivate var detent: PresentationDetent {
        switch self {
        case .low: .height(Self.lowHeight)
        case .half: .fraction(Self.halfShare)
        case .full: .large
        }
    }

    /// How much of the map is under the sheet. A full one hides it all: the map stays as it was at half height.
    fileprivate func covered(of screenHeight: CGFloat) -> CGFloat {
        // The sheet floats: under it there are up to 16 points of map.
        (self == .low ? Self.lowHeight : screenHeight * Self.halfShare) + 16
    }
}
