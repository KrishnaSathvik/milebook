import Foundation
import MilebookCore
import MilebookStore
import Observation
import SwiftUI

@MainActor @Observable
final class AppModel {
    /// Everything the person has traveled. Built away from the screen, and replaced as a whole after a change.
    private(set) var atlas = Atlas.empty
    private(set) var notices: [Notice] = []
    /// False for the blink of an eye it takes to read the history.
    private(set) var isReady = false

    var tab = Tab.home
    var paths: [Tab: [Page]] = [:]
    /// The way through the first screens, before there are tabs.
    var startPath: [Page] = []
    /// The year in the recap that is open, over everything else.
    var recapYear: Int?
    /// A sheet that is opened for a picture or a test.
    var testSheet: String?
    /// Something the person should know, in one sentence.
    var problem: String?
    /// True while a dark photo or a dark map is behind the clock and battery.
    var hasLightStatusBar = false {
        didSet { if hasLightStatusBar != oldValue { statusBarChanged?(hasLightStatusBar) } }
    }
    @ObservationIgnored var statusBarChanged: ((Bool) -> Void)?

    let settings = AppSettings.shared
    let importer = ImportJob()
    let tracker = Tracker()
    let photos = MyPhotos()
    let connection = Connection()
    var text: DistanceText { Units.text }
    var hasStarted: Bool { settings.hasStarted }
    /// Hidden only while taking pictures to compare with the design.
    let showsExampleNote: Bool
    /// Another day for "On this day" while taking pictures.
    let today: Day
    @ObservationIgnored private(set) var store: TravelStore?
    /// Which sheets are open, the newest last: something that went wrong is told on top of them.
    var sheets: [UUID] = []
    @ObservationIgnored private var keptRoutes: [UUID: [RoutePiece]] = [:]
    @ObservationIgnored private var keptProfiles: [UUID: ElevationProfile] = [:]

    init() {
        let arguments = UserDefaults.standard, testing = AppSettings.shared.isTesting
        showsExampleNote = !(testing && arguments.bool(forKey: "mbHideExampleNote"))
        var today = Day(.now, in: TimeZone.current.identifier)
        if testing, let p = arguments.string(forKey: "mbToday")?.split(separator: "-").compactMap({ Int($0) }), p.count == 3 { today = Day(year: p[0], month: p[1], day: p[2]) }
        self.today = today
        if testing {
            settings.hasStarted = arguments.bool(forKey: "mbStarted")
            settings.tracks = arguments.bool(forKey: "mbTracks")
            settings.firstChoice = arguments.string(forKey: "mbChose").flatMap { AppSettings.FirstChoice(rawValue: $0) }
            if let unit = arguments.string(forKey: "mbUnits") { settings.units = .init(rawValue: unit) ?? .automatic }
        }
        store = Self.openStore()
        if testing && arguments.bool(forKey: "mbExample") { try? store?.loadExample() }
        #if DEBUG
        if testing && arguments.bool(forKey: "mbMine") { SamplePhotos.loadTravels(into: store) }
        #endif
        importer.model = self
        tracker.model = self
        photos.model = self
        // A drive that was going on goes on before the first new position comes in.
        tracker.load()
        Task {
            await reload()
            // Closed halfway through the first pages, with travels in already: those are what they want to see.
            // A file that was just opened from another app goes first.
            if !testing, !atlas.isEmpty, !settings.hasStarted, startPath.isEmpty { settings.hasStarted = true }
            #if DEBUG
            if testing && arguments.string(forKey: "mbPhotos") == "on" { _ = await photos.turnOn(); photos.justTurnedOn = false }
            #endif
            if testing {
                open(arguments.string(forKey: "mbOpen") ?? "")
                testSheet = arguments.string(forKey: "mbSheet")
                if let file = arguments.string(forKey: "mbFile") { importer.open(file.split(separator: ",").map { URL(filePath: String($0)) }, onlyBackup: arguments.bool(forKey: "mbBackup")) }
            }
            await photos.check()
            if !testing, !atlas.isEmpty {
                PhotoFiles.tidy(keep: Set((atlas.trips.map(\.coverPhoto) + atlas.entries.map(\.photo) + atlas.journeys.flatMap { $0.stops.map(\.photo) }).compactMap { $0 }))
            }
            await StreetTiles.refresh()
            tracker.wakeUp()
        }
    }

    private static func openStore() -> TravelStore? {
        let testing = AppSettings.shared.isTesting
        return testing && !UserDefaults.standard.bool(forKey: "mbKeep") ? try? TravelStore.inMemory() : try? TravelStore.onDisk(folder: testing ? Folder.base.appending(path: "Testing") : Folder.travels)
    }

    /// Milebook comes to the front. When the system started it before the iPhone was unlocked for the first time, nothing could be read yet.
    func comeBack() async {
        guard store == nil else { return }
        settings.readAgain()
        store = Self.openStore()
        guard store != nil else { problem = "Your travels could not be opened. Close Milebook and open it again."; return }
        tracker.load()
        await reload()
        tracker.wakeUp()
    }

    // MARK: Reading

    func reload() async {
        guard let store else { isReady = true; return }
        let read = await Task.detached(priority: .userInitiated) { (try? store.atlas(), (try? store.notices()) ?? []) }.value
        if let new = read.0 { atlas = new } else { problem = "Your travels could not be read." }
        notices = read.1
        keptRoutes = [:]
        keptProfiles = [:]
        isReady = true
        // New trips may have photos too.
        Task { await photos.fill() }
    }

    /// The lines of a few journeys. Quick enough to ask for while a screen is drawn.
    func routes(_ ids: [UUID]) -> [UUID: [RoutePiece]] {
        if keptRoutes.count > 400, ids.contains(where: { keptRoutes[$0] == nil }) { keptRoutes = [:] }
        let missing = ids.filter { keptRoutes[$0] == nil }
        if !missing.isEmpty, let read = try? store?.routes(of: missing) {
            for id in missing { keptRoutes[id] = read[id] ?? [] }
        }
        return Dictionary(uniqueKeysWithValues: ids.uniqued().map { ($0, keptRoutes[$0] ?? []) })
    }

    func route(_ id: UUID) -> [RoutePiece] { routes([id])[id] ?? [] }

    func trip(_ id: UUID) -> TripDetail? { atlas.detail(id, routes: routes(atlas.journeys(in: id).map(\.id))) }

    /// The heights along a journey: kept ones, or new ones when the phone is online.
    func profile(_ journey: Journey) async -> ElevationProfile? {
        if let known = keptProfiles[journey.id] { return known }
        if let known = try? store?.profile(of: journey.id) { keptProfiles[journey.id] = known; return known }
        guard journey.mode != .plane, journey.distance.total > 800 else { return nil }
        let route = route(journey.id)
        guard !route.isEmpty, let profile = await Heights.profile(route) else { return nil }
        keptProfiles[journey.id] = profile
        try? store?.save(profile, of: journey.id)
        return profile
    }

    // MARK: Changing

    /// Does the work away from the screen and shows the result.
    @discardableResult
    func change<T: Sendable>(_ work: @escaping @Sendable (TravelStore) throws -> T) async -> T? {
        guard let store else { return nil }
        do {
            let result = try await Task.detached(priority: .userInitiated) { try store.alone { try work(store) } }.value
            await reload()
            return result
        } catch {
            await reload()
            problem = "That could not be saved. Free some space on your iPhone and try again."
            return nil
        }
    }

    func perform(_ work: @escaping @Sendable (TravelStore) throws -> Void) { Task { await change(work) } }

    nonisolated static let byHand = Source(id: UUID(uuid: (0x4D, 0x42, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, 1)), kind: .byHand, name: "Added by hand", importedAt: .now)
    nonisolated static let recordedHere = Source(id: UUID(uuid: (0x4D, 0x42, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, 2)), kind: .recordedHere, name: "Recorded on this iPhone", importedAt: .now)

    // MARK: Getting around

    var path: [Page] { hasStarted ? paths[tab] ?? [] : startPath }

    func go(_ page: Page) {
        if hasStarted { paths[tab, default: []].append(page) } else { startPath.append(page) }
    }

    /// Takes the place of the screen you are on, so going back skips it.
    func replace(with page: Page) {
        if hasStarted {
            if paths[tab]?.isEmpty == false { paths[tab]!.removeLast() }
            paths[tab, default: []].append(page)
        } else {
            if !startPath.isEmpty { startPath.removeLast() }
            startPath.append(page)
        }
    }

    /// Tapping the tab you are on takes you back to its first screen, as in other iPhone apps.
    func select(_ tab: Tab) {
        if self.tab == tab { paths[tab] = [] }
        self.tab = tab
    }

    /// The end of the first screens, or of an import later on.
    func openAtlas() {
        settings.hasStarted = true
        startPath = []
        paths = [:]
        tab = .home
    }

    /// After "Your travels are ready", once: offer tracking.
    func offerTrackingOrOpen() {
        if settings.tracks || settings.wasOfferedTracking || atlas.isExample { openAtlas() } else { go(.tracking) }
    }

    // MARK: The example

    func loadExample() {
        guard atlas.isEmpty else { return }
        perform { try $0.loadExample() }
        openAtlas()
    }

    /// Somebody who has looked around wants their own travels next, so this leads to the first question again.
    func removeExample() {
        Task {
            guard await change({ try $0.removeExample(); return true }) != nil else { return }
            openAtlas()
            // The first pages have no bar for a route that is being recorded.
            guard !settings.tracks, !tracker.isRecording, !tracker.startsAtNext else { return }
            settings.hasStarted = false
            startPath = [.firstChoice]
        }
    }

    func readNotices() {
        guard notices.contains(where: { !$0.isRead }) else { return }
        for i in notices.indices { notices[i].isRead = true }
        try? store?.markNoticesRead()
    }

    func deleteEverything() async {
        // Nothing else goes until the travels are really gone.
        guard await change({ try $0.deleteEverything(); return true }) != nil else { return }
        tracker.turnOff(discards: true)
        for folder in [Folder.originals, Folder.photos, Folder.elevation] { try? FileManager.default.removeItem(at: folder) }
        // Pictures and files that were shared, and the lines of the big map.
        SharedFiles.empty()
        Reminders.cancelAll()
        settings.forgetEverything()
        (startPath, paths, tab) = ([], [:], .home)
    }

    // MARK: Pictures and tests

    private func open(_ screen: String) {
        let trip = atlas.recentTrip?.id, legs = trip.map { atlas.journeys(in: $0) } ?? []
        func show(_ tab: Tab, _ pages: [Page]) { self.tab = tab; paths[tab] = pages }
        switch screen {
        case "choice": startPath = [.firstChoice]
        case "bring": startPath = [.firstChoice, .bringHistory]
        case "steps": startPath = [.firstChoice, .bringHistory, .importSteps]
        case "ready":
            var report = ImportReport()
            (report.journeys, report.needsCheck) = (atlas.journeys.count, 12)
            startPath = [.firstChoice, .bringHistory, .atlasReady(ImportOutcome(report: report, sourceID: UUID(), trips: 3, newCountries: 8, newStates: 25))]
        case "tracking": startPath = [.firstChoice, .tracking]
        case "trackingon": settings.tracks = true; show(.insights, [.settings, .tracking])
        case "importing": startPath = [.firstChoice, .bringHistory, .importing]
        case "trip": if let trip { show(.home, [.trip(trip, playing: false)]) }
        case "play": if let trip { show(.home, [.trip(trip, playing: true)]) }
        case "journey": if legs.count > 4 { show(.home, [.trip(trip!, playing: false), .journey(legs[4].id)]) }
        case "replay": if legs.count > 4 { show(.map, [.replay(.journey(legs[4].id))]) }
        case "replaytrip": if let trip { show(.map, [.replay(.trip(trip))]) }
        case "day": if legs.count > 4 { show(.timeline, [.day(legs[4].day)]) }
        case "flight": if let j = atlas.journeys.first(where: { $0.mode == .plane && atlas.place($0.toPlaceID)?.name == "ANC" }) { show(.home, [.journey(j.id)]) }
        case "trips": show(.home, [.trips])
        case "review": show(.home, [.review])
        case "check": if let j = atlas.review(.uncertain).first(where: { $0.checkReason == .distance }) { show(.home, [.review, .check(j.id)]) }
        case "missing": if let j = atlas.review(.uncertain).first(where: { $0.checkReason == .missingRoute }) { show(.home, [.review, .check(j.id)]) }
        case "duplicate": if let j = atlas.review(.uncertain).first(where: { $0.checkReason == .duplicate }) { show(.home, [.review, .check(j.id)]) }
        case "alltime": show(.insights, [.allTime])
        case "activity": show(.insights, [.activity(2026)])
        case "passport": show(.insights, [.passport])
        case "states": show(.insights, [.passport, .places(.states)])
        case "state": show(.insights, [.places(.states), .spot(.state("CO"))])
        case "countries": show(.home, [.places(.countries)])
        case "cities": show(.home, [.places(.cities)])
        case "parks": show(.insights, [.places(.parks)])
        case "airports": show(.insights, [.places(.airports)])
        case "park": show(.insights, [.passport, .spot(.park("Zion"))])
        case "milestones": show(.insights, [.milestones])
        case "memories": show(.home, [.memories])
        case "journal": if let t = atlas.trips.first(where: { $0.name == "Highway 1" }), let e = atlas.entries.first(where: { $0.tripID == t.id }) { show(.home, [.trip(t.id, playing: false), .entry(e.id)]) }
        case "journals": show(.home, [.journal(nil)])
        case "share": if let trip { show(.home, [.trip(trip, playing: false), .share(trip)]) }
        case "recording": tracker.showSample(); show(.home, [.recording])
        case "paused": tracker.showSample(paused: true); show(.home, [.recording])
        case "settings": show(.insights, [.settings])
        case "privacy": show(.insights, [.settings, .privacy])
        case "private": show(.insights, [.settings, .privatePlaces])
        case "imports": show(.insights, [.settings, .imports])
        case "export": show(.insights, [.settings, .export])
        case "credits": show(.insights, [.settings, .credits])
        case "seattle": if let j = atlas.journeys.last(where: { $0.mode == .train }) { show(.home, [.journey(j.id)]) }
        case "country": show(.home, [.places(.countries), .spot(.country("IS"))])
        case "airport": show(.insights, [.places(.airports), .spot(.airport("SFO"))])
        case "ready to record": show(.map, [.recording])
        case "notifications": show(.home, [.notifications])
        case _ where screen.hasPrefix("recap"): recapYear = 2026
        case "map", "timeline", "insights": tab = Tab(rawValue: screen) ?? .home
        default: break
        }
    }
}
