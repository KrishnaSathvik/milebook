import MilebookCore
import SwiftUI

// First, plain versions of the other tabs, so that every tap leads somewhere real.
// Step 3 replaces them with the drawn designs.

/// The latest trip on a map you can move.
struct MapScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let detail = model.home.recentTrip {
            ReliefMap(route: detail.legs.flatMap(\.route), stops: mapStops(detail), isInteractive: true,
                      covered: UIEdgeInsets(top: 60, left: 0, bottom: 104, right: 0),
                      summary: "\(detail.trip.name) on a map, \(model.text.spoken(detail.distance)).")
                .ignoresSafeArea(edges: .top)
                .overlay(alignment: .bottom) {
                    NavigationLink(value: Page.trip(detail.trip.id, playing: false)) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(detail.trip.name).mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary)
                                Text("\(tripDates(detail))   \(model.text.withKind(detail.distance))")
                                    .mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
                            }
                            Spacer(minLength: 0)
                            Chevron()
                        }
                        .padding(MB.Spacing.margin)
                        .background(MB.Colors.surface, in: RoundedRectangle(cornerRadius: MB.Radius.panel, style: .continuous))
                        .mbShadow(MB.Shadow.floating)
                    }
                    .buttonStyle(.plain)
                    .padding(MB.Spacing.row)
                    .accessibilityIdentifier("map-trip")
                }
        } else {
            NothingYet(title: "Map", explanation: "Every route you travel will be drawn here.")
        }
    }
}

/// The days of the latest trip, newest first.
struct TimelineScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let detail = model.home.recentTrip {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PageTitle(title: "Timeline", detail: "\(detail.trip.name), \(tripDates(detail))")
                        .padding(.bottom, MB.Spacing.margin)
                    ForEach(detail.legs.reversed()) { leg in
                        Hairline()
                        NavigationLink(value: Page.journey(tripID: detail.trip.id, journeyID: leg.id)) {
                            HStack(spacing: MB.Spacing.row) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(DateText.day(leg.journey.startedAt, timeZone: leg.journey.timeZone))
                                        .mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
                                    FromTo(from: leg.from?.name ?? "Unknown place", to: leg.to?.name ?? "Unknown place")
                                }
                                Spacer(minLength: 0)
                                Text(model.text.text(leg.journey.distance.total)).mbType(.label).foregroundStyle(MB.Colors.textPrimary)
                                Chevron()
                            }
                            .padding(.vertical, MB.Spacing.row)
                        }
                        .buttonStyle(RowButtonStyle())
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, MB.Spacing.section)
            }
            .coversStatusBar()
        } else {
            NothingYet(title: "Timeline", explanation: "Pick any day and see where you were.")
        }
    }
}

/// Miles of the newest year, by travel mode.
struct InsightsScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let totals = model.home.totals
        if let year = totals.byYear.keys.max(), let sum = totals.byYear[year] {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PageTitle(title: String(year))
                    Text(model.text.text(sum.total)).mbType(.totalMiles).foregroundStyle(MB.Colors.textPrimary)
                        .padding(.top, MB.Spacing.margin)
                    RecordedEstimated(sum: sum, text: model.text).padding(.top, 4)
                    Text("How you got around").mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary)
                        .padding(.top, MB.Spacing.block).padding(.bottom, MB.Spacing.tight)
                        .accessibilityAddTraits(.isHeader)
                    ForEach((totals.byModeInYear[year] ?? [:]).sorted { $0.value.total > $1.value.total }, id: \.key) { mode, miles in
                        Hairline()
                        HStack(spacing: MB.Spacing.row) {
                            Image(systemName: mode.symbol).font(.system(size: 19)).frame(width: MB.Size.rowIcon)
                                .foregroundStyle(MB.Colors.textPrimary).accessibilityHidden(true)
                            Text(mode.name).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                            Spacer()
                            Text(model.text.text(miles.total)).mbType(.label).foregroundStyle(MB.Colors.textPrimary)
                        }
                        .frame(minHeight: 52)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, MB.Spacing.section)
            }
            .coversStatusBar()
        } else {
            NothingYet(title: "Insights", explanation: "Your miles by year, month and way of traveling will show here.")
        }
    }
}

/// The countries, states or cities behind a number on Home.
struct PlacesScreen: View {
    @Environment(AppModel.self) private var model
    let list: PlaceList

    var body: some View {
        let names = self.names
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                BackButton().padding(.leading, -5)
                PageTitle(title: title, detail: list == .states ? "\(names.count) visited. States you only passed through don't count." : "\(names.count) visited")
                    .padding(.bottom, MB.Spacing.margin)
                ForEach(names, id: \.self) { name in
                    Hairline()
                    Text(name).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 3)
        }
        .coversStatusBar()
    }

    private var title: String {
        switch list {
        case .countries: "Countries"
        case .states: "States"
        case .cities: "Cities"
        }
    }

    private var names: [String] {
        let places = model.home.places
        func country(_ code: String) -> String { Locale.current.localizedString(forRegionCode: code) ?? code }
        switch list {
        case .countries: return places.countries.map(country).sorted()
        case .states: return places.states.map { usStates[$0] ?? $0 }.sorted()
        case .cities: return places.cities.map { "\($0.name), \($0.country == "US" ? $0.region ?? "" : country($0.country ?? ""))" }
        }
    }
}

struct NotificationsScreen: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackButton().padding(.leading, -5)
                PageTitle(title: "Notifications", detail: "Nothing new. A finished journey, a first visit to a state or a trip that needs a look will show up here.")
            }
            .padding(.horizontal, 18)
            .padding(.top, 3)
        }
        .coversStatusBar()
    }
}

/// Names the people and projects whose work is in the app. Their licenses ask for it.
struct CreditsScreen: View {
    private let credits: [(String, String)] = [
        ("Example photo", "Maroon Bells by Rhododendrites, Wikimedia Commons, CC BY-SA 4.0. Cropped and retouched."),
        ("Relief", "Terrain Tiles on AWS by Mapzen and Tilezen, from public sources that include USGS and SRTM."),
        ("Example route", "© OpenStreetMap contributors, Overture Maps Foundation, Open Database License."),
        ("Roads, coasts and cities", "Natural Earth, public domain."),
        ("Map software", "MapLibre Native, BSD 2-Clause License."),
        ("Database software", "GRDB.swift by Gwendal Roué, MIT License."),
        ("Fonts", "Newsreader, Archivo and Sofia Sans Extra Condensed, SIL Open Font License 1.1."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackButton().padding(.leading, -5)
                PageTitle(title: "Credits").padding(.bottom, MB.Spacing.margin)
                ForEach(credits, id: \.0) { credit in
                    Hairline()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(credit.0).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                        Text(credit.1).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                    }
                    .padding(.vertical, MB.Spacing.row)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 3)
        }
        .coversStatusBar()
    }
}

extension TravelMode {
    var name: String {
        switch self {
        case .plane: "Plane"
        case .car: "Car"
        case .train: "Train"
        case .walk: "Walk"
        case .bike: "Bike"
        case .run: "Run"
        case .motorcycle: "Motorcycle"
        case .bus: "Bus"
        case .subway: "Subway"
        case .boat: "Boat"
        case .other: "Other"
        case .unknown: "Not sure"
        }
    }

    var symbol: String {
        switch self {
        case .run: "figure.run"
        case .motorcycle: "motorcycle"
        case .bus: "bus"
        case .subway: "tram.fill.tunnel"
        case .boat: "ferry"
        case .other, .unknown: "questionmark.circle"
        default: MB.TravelMode(rawValue: rawValue)?.symbol ?? "questionmark.circle"
        }
    }
}

private let usStates: [String: String] = [
    "AL": "Alabama", "AK": "Alaska", "AZ": "Arizona", "AR": "Arkansas", "CA": "California", "CO": "Colorado", "CT": "Connecticut",
    "DE": "Delaware", "DC": "District of Columbia", "FL": "Florida", "GA": "Georgia", "HI": "Hawaii", "ID": "Idaho", "IL": "Illinois",
    "IN": "Indiana", "IA": "Iowa", "KS": "Kansas", "KY": "Kentucky", "LA": "Louisiana", "ME": "Maine", "MD": "Maryland",
    "MA": "Massachusetts", "MI": "Michigan", "MN": "Minnesota", "MS": "Mississippi", "MO": "Missouri", "MT": "Montana", "NE": "Nebraska",
    "NV": "Nevada", "NH": "New Hampshire", "NJ": "New Jersey", "NM": "New Mexico", "NY": "New York", "NC": "North Carolina",
    "ND": "North Dakota", "OH": "Ohio", "OK": "Oklahoma", "OR": "Oregon", "PA": "Pennsylvania", "RI": "Rhode Island",
    "SC": "South Carolina", "SD": "South Dakota", "TN": "Tennessee", "TX": "Texas", "UT": "Utah", "VT": "Vermont", "VA": "Virginia",
    "WA": "Washington", "WV": "West Virginia", "WI": "Wisconsin", "WY": "Wyoming",
]
