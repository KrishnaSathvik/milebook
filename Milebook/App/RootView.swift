import MilebookCore
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var lock = Lock()

    var body: some View {
        @Bindable var model = model
        Group {
            if !model.isReady {
                MB.Colors.background.ignoresSafeArea()
            } else if model.hasStarted {
                TabsView()
            } else {
                NavigationStack(path: $model.startPath) {
                    WelcomeScreen { model.go(.bringHistory) }
                        .milebookPage()
                        .navigationDestination(for: Page.self) { PageView(page: $0) }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: model.hasStarted)
        .background(MB.Colors.background)
        .fullScreenCover(isPresented: .init(get: { model.recapYear != nil }, set: { if !$0 { model.recapYear = nil } })) {
            RecapScreen(year: model.recapYear ?? 0)
        }
        #if DEBUG
        .sheet(isPresented: .init(get: { model.testSheet != nil }, set: { if !$0 { model.testSheet = nil } })) { TestSheet(name: model.testSheet ?? "") }
        #endif
        .overlay { if lock.isClosed { LockScreen(lock: lock) } }
        .tellsProblems(when: model.sheets.isEmpty)
        .onChange(of: phase, initial: true) { _, new in
            switch new {
            case .background: lock.close(); model.tracker.save()
            case .active: Task { await lock.open() }; model.tracker.comeBack(); Task { await model.comeBack(); await model.photos.check() }
            default: break
            }
        }
    }
}

extension View {
    /// Something the person should know, over whatever is on the screen.
    func tellsProblems(when isOnTop: Bool) -> some View { modifier(ProblemAlert(isOnTop: isOnTop)) }
}

private struct ProblemAlert: ViewModifier {
    @Environment(AppModel.self) private var model
    let isOnTop: Bool

    func body(content: Content) -> some View {
        content.alert("Something went wrong", isPresented: .init(get: { isOnTop && model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.problem ?? "")
        }
    }
}

private struct TabsView: View {
    @Environment(AppModel.self) private var model

    private var hidesTabs: Bool {
        // Flight details end with a button, so they get the whole height too.
        if case .journey(let id) = model.path.last { return model.atlas.journey(id)?.mode == .plane }
        return model.path.last?.hidesTabs == true
    }

    var body: some View {
        VStack(spacing: 0) {
            // Every tab keeps its place while you look at another one.
            TabContent(tab: model.tab).id(model.tab)
            if !hidesTabs {
                if model.atlas.isExample && model.showsExampleNote { ExampleNote() }
                if model.tracker.isRecording && model.path.last != .recording { RecordingBar() }
                TabBar(selected: model.tab) { model.select($0) }
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }
}

#if DEBUG
/// Opens a sheet by name, for pictures and tests.
private struct TestSheet: View {
    @Environment(AppModel.self) private var model
    let name: String

    var body: some View {
        let trip = model.atlas.recentTrip?.id ?? UUID(), legs = model.atlas.journeys(in: trip)
        switch name {
        case "journey": AddJourneySheet()
        case "flight": AddFlightSheet()
        case "edittrip": EditTripSheet(tripID: trip) {}
        case "split": if legs.count > 5 { SplitSheet(journey: legs[5]) }
        case "editjourney": if legs.count > 4 { EditJourneySheet(journey: legs[4]) }
        case "write": EntrySheet(entry: model.newEntry(on: model.today, trip: nil), isNew: true)
        case "miles": KindsSheet()
        case "place": PlacePicker(title: "Where to?") { _ in }
        case "airport": AirportPicker { _ in }
        default: EmptyView()
        }
    }
}
#endif

private struct TabContent: View {
    @Environment(AppModel.self) private var model
    let tab: Tab

    var body: some View {
        NavigationStack(path: .init(get: { model.paths[tab] ?? [] }, set: { model.paths[tab] = $0 })) {
            Group {
                switch tab {
                case .home: HomeScreen()
                case .map: MapScreen()
                case .timeline: TimelineScreen(start: nil, isRoot: true)
                case .insights: InsightsScreen()
                }
            }
            .milebookPage()
            .navigationDestination(for: Page.self) { PageView(page: $0) }
        }
    }
}

extension View {
    /// Milebook draws its own back button, so the system bar is hidden.
    func milebookPage() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(MB.Colors.background)
            .toolbar(.hidden, for: .navigationBar)
    }
}

// Swipe back still works with the system bar hidden.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}
