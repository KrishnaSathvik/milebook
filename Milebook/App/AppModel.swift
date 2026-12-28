import Foundation
import MilebookCore
import MilebookStore
import Observation

/// Where you can go from any tab.
enum Page: Hashable {
    case trip(UUID, playing: Bool)
    case journey(tripID: UUID, journeyID: UUID)
    case places(PlaceList)
    case notifications
    case credits
}

enum PlaceList: Hashable { case countries, states, cities }

enum Tab: String, CaseIterable, Hashable {
    case home, map, timeline, insights
}

@MainActor @Observable
final class AppModel {
    private(set) var home = HomeSummary()
    var tab = Tab.home
    var paths: [Tab: [Page]] = [:]
    private(set) var hasStarted: Bool
    /// Something the person should know, in one sentence.
    var problem: String?

    /// True while a dark photo is behind the clock and battery.
    var hasLightStatusBar = false {
        didSet { if hasLightStatusBar != oldValue { statusBarChanged?(hasLightStatusBar) } }
    }
    @ObservationIgnored var statusBarChanged: ((Bool) -> Void)?

    let text = DistanceText()
    /// Hidden only while taking pictures to compare with the design.
    let showsExampleNote: Bool
    @ObservationIgnored private let store: TravelStore?

    init() {
        let settings = UserDefaults.standard
        #if DEBUG
        // Used by the screenshot script: -mbReset YES -mbExample YES -mbHideExampleNote YES -mbOpen trip
        let testing = settings.bool(forKey: "mbReset")
        #else
        let testing = false
        #endif
        showsExampleNote = !(testing && settings.bool(forKey: "mbHideExampleNote"))
        hasStarted = testing ? settings.bool(forKey: "mbStarted") : settings.bool(forKey: "hasStarted")
        do {
            store = testing
                ? try .inMemory()
                : try .onDisk(folder: URL.applicationSupportDirectory.appending(path: "Travels", directoryHint: .isDirectory))
        } catch {
            store = nil
            problem = "Your travels could not be opened. Close Milebook and open it again."
        }
        if testing && settings.bool(forKey: "mbExample") { try? store?.loadExample() }
        refresh()
        if testing { open(settings.string(forKey: "mbOpen") ?? "") }
    }

    private func open(_ screen: String) {
        let trip = home.recentTrip
        switch screen {
        case "trip": if let trip { paths[.home] = [.trip(trip.trip.id, playing: false)] }
        case "play": if let trip { paths[.home] = [.trip(trip.trip.id, playing: true)] }
        case "journey": if let trip, trip.legs.count > 4 {
            paths[.home] = [.trip(trip.trip.id, playing: false), .journey(tripID: trip.trip.id, journeyID: trip.legs[4].id)]
        }
        case "countries": paths[.home] = [.places(.countries)]
        case "notifications": paths[.home] = [.notifications]
        case "map", "timeline", "insights": tab = Tab(rawValue: screen) ?? .home
        default: break
        }
    }

    func refresh() {
        guard let store else { return }
        do { home = try store.home() } catch { problem = "Your travels could not be read." }
    }

    func trip(_ id: UUID) -> TripDetail? {
        home.recentTrip?.trip.id == id ? home.recentTrip : (try? store?.trip(id)) ?? nil
    }

    func start() {
        hasStarted = true
        UserDefaults.standard.set(true, forKey: "hasStarted")
    }

    func loadExample() {
        guard home.isEmpty else { return }
        perform { try $0.loadExample() }
        tab = .home
    }

    func removeExample() {
        paths = [:]
        tab = .home
        perform { try $0.removeExample() }
    }

    func rename(_ trip: UUID, to name: String) {
        perform { try $0.rename(trip: trip, to: name) }
    }

    /// Tapping the tab you are on takes you back to its first screen, as in other iPhone apps.
    func select(_ tab: Tab) {
        if self.tab == tab { paths[tab] = [] }
        self.tab = tab
    }

    private func perform(_ change: (TravelStore) throws -> Void) {
        guard let store else { return }
        do {
            try change(store)
            refresh()
        } catch {
            problem = "That could not be saved. Nothing was changed."
        }
    }
}
