import MilebookCore
import SwiftUI

struct HomeScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var adds = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("MILEBOOK").mbType(.wordmark).foregroundStyle(MB.Colors.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    NavigationLink(value: Page.notifications) {
                        let isNew = model.notices.contains { !$0.isRead }
                        Image(systemName: "bell").font(.system(size: 20)).foregroundStyle(MB.Colors.textPrimary)
                            .overlay(alignment: .topTrailing) {
                                if isNew { Circle().fill(MB.Colors.accent).frame(width: 8, height: 8).offset(x: 1, y: -1) }
                            }
                            .frame(width: MB.Size.touchTarget, height: MB.Size.touchTarget)
                            .contentShape(Rectangle())
                            .accessibilityLabel(isNew ? "Notifications, something new" : "Notifications")
                    }
                    .accessibilityIdentifier("bell")
                    .padding(.trailing, -6)
                }
                .padding(.horizontal, 18)
                .padding(.top, -2)
                if model.atlas.isEmpty { empty } else { full }
            }
        }
        .coversStatusBar()
        .sheet(isPresented: $adds) { AddJourneySheet() }
    }

    private func miles(_ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.text.text(model.atlas.totals.lifetime.total)).mbType(.homeMiles)
                .foregroundStyle(MB.Colors.textPrimary)
                .padding(.top, -2)
                .padding(.bottom, -5)
            Text(caption).mbType(.body).foregroundStyle(MB.Colors.textSecondary)
        }
        .padding(.horizontal, 18)
        .accessibilityElement(children: .combine)
    }

    // MARK: With travels

    @ViewBuilder private var full: some View {
        let atlas = model.atlas, counts = atlas.counts
        miles("All time")
        ExplainsKinds { RecordedEstimated(sum: atlas.totals.lifetime, text: model.text, gap: 19) }
            .padding(.horizontal, 18)
            .padding(.top, 7)
        WorldMap(flights: atlas.flights, cities: counts.cities.map(\.coordinate), latest: atlas.latestPlace?.coordinate)
            .padding(.top, 17)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("World map with \(atlas.flights.count) flight routes and \(counts.cities.count) cities.")

        // At the largest text sizes the three counts go under each other.
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Spacing.row)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            count(counts.countries.count, counts.countries.count == 1 ? "Country" : "Countries", .countries)
            if !counts.states.isEmpty {
                if !textSize.isAccessibilitySize { divider }
                count(counts.states.count, counts.states.count == 1 ? "State" : "States", .states)
            }
            if !textSize.isAccessibilitySize { divider }
            count(counts.cities.count, counts.cities.count == 1 ? "City" : "Cities", .cities)
        }
        .padding(.leading, 18)
        .padding(.top, 17)

        if let trip = atlas.recentTrip.flatMap({ atlas.detail($0.id) }) { recent(trip) } else { Color.clear.frame(height: MB.Spacing.margin) }
        rows
    }

    private func count(_ value: Int, _ name: String, _ list: PlaceList) -> some View {
        NavigationLink(value: Page.places(list)) { StatValue(value: value, name: name) }
            .buttonStyle(.plain)
            .accessibilityIdentifier("count-\(name)")
    }

    private var divider: some View {
        MB.Colors.divider.frame(width: MB.Size.hairline, height: 45).padding(.trailing, 19)
    }

    @ViewBuilder private func recent(_ detail: TripDetail) -> some View {
        let dates = tripDates(detail)
        MapCard(detail: detail, overline: "Recent trip")
        .contentShape(Rectangle())
        .onTapGesture { model.go(.trip(detail.trip.id, playing: false)) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Recent trip, \(detail.trip.name), \(dates), \(model.text.spoken(detail.distance))")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("recent-trip")
        .overlay(alignment: .bottomTrailing) {
            if hasRoute(detail) {
                Button { model.go(.trip(detail.trip.id, playing: true)) } label: {
                    RoundIcon(symbol: "play.fill", size: 40)
                }
                .buttonStyle(.plain)
                .padding(EdgeInsets(top: 0, leading: 0, bottom: 12, trailing: 8))
                .accessibilityLabel("Play the route of \(detail.trip.name)")
                .accessibilityIdentifier("play")
            }
        }
        .padding(.horizontal, MB.Spacing.margin)
        .padding(.top, 17)
        .padding(.bottom, 17)
    }

    private func hasRoute(_ detail: TripDetail) -> Bool { detail.legs.contains { !$0.journey.leftOut && !model.route($0.id).isEmpty } }

    private var rows: some View {
        let atlas = model.atlas, waiting = atlas.totals.waitingForCheck
        return VStack(spacing: 0) {
            Hairline()
            if waiting > 0 {
                row("Review journeys", waiting == 1 ? "1 to check" : "\(waiting.formatted()) to check", .review, "home-review")
            } else if case let out = atlas.journeys.count(where: \.leftOut), out > 0 {
                // The way back for what was left out.
                row("Review journeys", "\(out.formatted()) left out", .review, "home-review")
            }
            if !atlas.trips.isEmpty { row("All trips", atlas.trips.count.formatted(), .trips, "home-trips") }
            row("Memories", atlas.memories(on: model.today).isEmpty ? "" : "On this day", .memories, "home-memories")
            Button { adds = true } label: { LinkRow(title: "Add a journey") }
                .buttonStyle(RowButtonStyle()).accessibilityIdentifier("home-add")
            Hairline()
            Button { model.go(.bringHistory) } label: { LinkRow(title: "Add past travels") }
                .buttonStyle(RowButtonStyle()).accessibilityIdentifier("home-bring")
            Hairline()
        }
        .padding(.horizontal, 18)
        .padding(.bottom, MB.Spacing.section)
    }

    private func row(_ title: String, _ value: String, _ page: Page, _ id: String) -> some View {
        VStack(spacing: 0) {
            NavigationLink(value: page) { LinkRow(title: title, value: value) }
                .buttonStyle(RowButtonStyle()).accessibilityIdentifier(id)
            Hairline()
        }
    }

    // MARK: Nothing yet

    private var empty: some View {
        VStack(alignment: .leading, spacing: 0) {
            miles("Your miles will add up here")
            WorldMap()
                .padding(.top, 34)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MB.Spacing.tight) {
                Text("No travels yet").mbType(.tripName).foregroundStyle(MB.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(model.tracker.works ? "Your next journey shows up here by itself. You can also add the travels you already have."
                     : model.settings.tracks ? "Tracking is on, but your iPhone doesn't let Milebook see where you are. You can still add the travels you already have."
                     : "Add the travels you already have, or record your next journey. The example is made up, and you can remove it at any time.")
                    .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                VStack(spacing: MB.Spacing.row) {
                    Button("Add past travels") { model.go(.bringHistory) }
                        .buttonStyle(.main).accessibilityIdentifier("bring-history")
                    // Next to each other when they fit, so that the example is in sight too.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: MB.Spacing.row) { recordOrTrack }
                        VStack(spacing: MB.Spacing.row) { recordOrTrack }
                    }
                    Button("See an example") { withAnimation { model.loadExample() } }
                        .buttonStyle(.outline).accessibilityIdentifier("see-example")
                }
                .padding(.top, MB.Spacing.row)
            }
            .padding(.horizontal, MB.Spacing.margin)
            .padding(.vertical, MB.Spacing.section)
        }
    }

    @ViewBuilder private var recordOrTrack: some View {
        // While one is being recorded, the bar over the tabs leads to it.
        if !model.tracker.isRecording {
            Button("Record a journey") { model.go(.recording) }.buttonStyle(.outline).accessibilityIdentifier("home-record")
        }
        if !model.tracker.works {
            Button(model.settings.tracks ? "Fix tracking" : "Turn on tracking") { model.go(.tracking) }.buttonStyle(.outline).accessibilityIdentifier("turn-on")
        }
    }
}

/// A trip on Home: its own route is its picture.
struct MapCard: View {
    @Environment(AppModel.self) private var model
    let detail: TripDetail
    let overline: String

    var body: some View {
        let route = model.trip(detail.trip.id)?.route ?? [], shape = RoundedRectangle(cornerRadius: MB.Radius.photo, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            if !route.isEmpty {
                RoutePicture(lines: route.lines(), stops: [route.last?.points.last].compactMap { $0 }, endsOrange: true, sides: 26).frame(height: 172)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(overline).mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
                Text(detail.trip.name).mbType(.cardTitle).foregroundStyle(MB.Colors.textPrimary)
                Text("\(tripDates(detail))   \(model.text.text(detail.distance.total))").mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
            }
            .padding(EdgeInsets(top: 9, leading: MB.Spacing.margin, bottom: 12, trailing: 60))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MB.Colors.surface)
        .clipShape(shape)
        .overlay { shape.strokeBorder(MB.Colors.divider, lineWidth: MB.Size.hairline) }
    }
}

@MainActor func tripDates(_ detail: TripDetail) -> String {
    guard let first = detail.legs.first?.journey, let last = detail.legs.last?.journey else { return "" }
    // A train that arrives the next morning makes the trip a day longer.
    let end = last.mode == .plane ? last.startedAt : last.endedAt
    return DateText.range(first.startedAt, max(end, last.startedAt), timeZone: first.timeZone)
}
