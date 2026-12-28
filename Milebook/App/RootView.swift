import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            if model.hasStarted {
                VStack(spacing: 0) {
                    ZStack {
                        // Every tab keeps its place while you look at another one.
                        ForEach(Tab.allCases, id: \.self) { tab in
                            if tab == model.tab {
                                TabContent(tab: tab)
                            }
                        }
                    }
                    if model.home.isExample && model.showsExampleNote {
                        ExampleNote()
                    }
                    TabBar(selected: model.tab) { model.select($0) }
                }
            } else {
                WelcomeScreen { withAnimation(.easeOut(duration: 0.25)) { model.start() } }
                    .transition(.opacity)
            }
        }
        .background(MB.Colors.background)
        .alert("Something went wrong", isPresented: .init(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.problem ?? "")
        }
    }
}

private struct TabContent: View {
    @Environment(AppModel.self) private var model
    let tab: Tab

    var body: some View {
        NavigationStack(path: .init(get: { model.paths[tab] ?? [] }, set: { model.paths[tab] = $0 })) {
            Group {
                switch tab {
                case .home: HomeScreen()
                case .map: MapScreen()
                case .timeline: TimelineScreen()
                case .insights: InsightsScreen()
                }
            }
            .milebookPage()
            .navigationDestination(for: Page.self) { page in
                Group {
                    switch page {
                    case .trip(let id, let playing): TripScreen(tripID: id, startsPlaying: playing)
                    case .journey(let trip, let journey): JourneyScreen(tripID: trip, journeyID: journey)
                    case .places(let list): PlacesScreen(list: list)
                    case .notifications: NotificationsScreen()
                    case .credits: CreditsScreen()
                    }
                }
                .milebookPage()
            }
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
