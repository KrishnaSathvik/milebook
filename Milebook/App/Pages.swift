import MilebookCore
import MilebookStore
import SwiftUI

enum Tab: String, CaseIterable, Hashable {
    case home, map, timeline, insights
}

enum PlaceList: Hashable { case countries, states, cities, parks, airports }

/// One country, state, city, park or airport.
enum Spot: Hashable { case country(String), state(String), city(PlaceCounts.City), park(String), airport(String) }

/// What a replay plays.
enum Playable: Hashable { case journey(UUID), trip(UUID) }

/// Where you can go from any tab.
enum Page: Hashable {
    // Getting started, and bringing in more later
    case firstChoice, bringHistory, importSteps, importing, atlasReady(ImportOutcome), tracking
    // Trips and journeys
    case trips, trip(UUID, playing: Bool), journey(UUID), replay(Playable), recording, day(Day)
    // Checking
    case review, check(UUID)
    // Insights
    case allTime, activity(Int), passport, places(PlaceList), spot(Spot), milestones
    // Memories
    case memories, journal(UUID?), entry(UUID), share(UUID)
    // Everything else
    case notifications, settings, privacy, privatePlaces, imports, export, credits

    /// Screens that need the whole height, or that are a step of their own, have no tab bar.
    var hidesTabs: Bool {
        switch self {
        case .firstChoice, .bringHistory, .importSteps, .importing, .atlasReady, .tracking, .recording, .review, .check, .memories, .journal, .entry, .share: true
        default: false
        }
    }
}

struct PageView: View {
    let page: Page

    var body: some View {
        Group {
            switch page {
            case .firstChoice: FirstChoiceScreen()
            case .bringHistory: BringHistoryScreen()
            case .importSteps: ImportStepsScreen()
            case .importing: ImportingScreen()
            case .atlasReady(let outcome): AtlasReadyScreen(outcome: outcome)
            case .tracking: TrackingScreen()
            case .trips: TripsScreen()
            case .trip(let id, let playing): TripScreen(tripID: id, startsPlaying: playing)
            case .journey(let id): JourneyScreen(journeyID: id)
            case .replay(let what): ReplayScreen(what: what)
            case .recording: RecordingScreen()
            case .day(let day): TimelineScreen(start: day, isRoot: false)
            case .review: ReviewScreen()
            case .check(let id): CheckScreen(journeyID: id)
            case .allTime: AllTimeScreen()
            case .activity(let year): ActivityScreen(year: year)
            case .passport: PassportScreen()
            case .places(.states): StatesScreen()
            case .places(let list): PlacesScreen(list: list)
            case .spot(let spot): SpotScreen(spot: spot)
            case .milestones: MilestonesScreen()
            case .memories: MemoriesScreen()
            case .journal(let trip): JournalScreen(tripID: trip)
            case .entry(let id): EntryScreen(entryID: id)
            case .share(let trip): ShareScreen(tripID: trip)
            case .notifications: NotificationsScreen()
            case .settings: SettingsScreen()
            case .privacy: PrivacyScreen()
            case .privatePlaces: PrivatePlacesScreen()
            case .imports: ImportsScreen()
            case .export: ExportScreen()
            case .credits: CreditsScreen()
            }
        }
        .milebookPage()
    }
}
