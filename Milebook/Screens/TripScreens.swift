import MilebookCore
import SwiftUI

/// Every trip, newest first.
struct TripsScreen: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var adds = false
    /// What the search found. Nil while nothing is searched for.
    @State private var found: [Trip]?
    /// How many trips "Look for trips again" made.
    @State private var made: Int?

    var body: some View {
        let atlas = model.atlas, shown = found?.compactMap { atlas.trip($0.id) } ?? atlas.trips
        TitledPage(title: "Trips", detail: atlas.trips.isEmpty ? nil : "Your nights away from home. Every drive, walk or flight in a trip is a route.") {
            MoreMenu {
                Button("Add a route", systemImage: "plus") { adds = true }
                Button("Look for trips again", systemImage: "arrow.clockwise") { Task { made = await model.change { try $0.lookForTripsAgain() } } }
            }
        } content: {
            if atlas.trips.isEmpty {
                Text("When you spend a night away from home, Milebook makes a trip of it. Every drive, walk or flight in a trip is a route. You can also add old ones by hand.")
                    .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.bottom, MB.Spacing.margin)
                Button("Add a route") { adds = true }.buttonStyle(.main)
            } else {
                SearchField(prompt: "Search trips", text: $search).padding(.horizontal, -2).padding(.top, -4).padding(.bottom, 16)
                if shown.isEmpty {
                    Text("No trip goes by that name. Try a city or a state.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                }
                ForEach(shown) { trip in
                    if let detail = atlas.detail(trip.id) {
                        NavigationLink(value: Page.trip(trip.id, playing: false)) { card(detail) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("trip-\(trip.name)")
                        if trip.id != shown.last?.id { Hairline().padding(.vertical, 12) }
                    }
                }
            }
        }
        .sheet(isPresented: $adds) { AddJourneySheet() }
        .task(id: search) {
            let words = search.trimmingCharacters(in: .whitespaces)
            guard !words.isEmpty else { found = nil; return }
            try? await Task.sleep(for: .milliseconds(150))
            let hits = await Task.detached { atlas.search(words).trips }.value
            if !Task.isCancelled { found = hits }
        }
        .alert(made == 0 ? "No new trips" : made == 1 ? "1 new trip" : "\(made ?? 0) new trips", isPresented: .init(get: { made != nil }, set: { if !$0 { made = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(made == 0 ? "Milebook looked for nights away from home and found nothing that isn't here yet." : "Milebook made them from nights you spent away from home.") }
    }

    /// The trip's route on a map, with its name under it.
    @ViewBuilder private func card(_ detail: TripDetail) -> some View {
        let dates = tripDates(detail), miles = model.text.text(detail.distance.total)
        let route = model.trip(detail.trip.id)?.route ?? []
        if !route.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                RoutePicture(lines: route.lines(), stops: [route.last?.points.last].compactMap { $0 }, endsOrange: true, sides: 26)
                    .frame(height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.photo, style: .continuous))
                    .padding(.horizontal, -2)
                HStack(alignment: .firstTextBaseline) {
                    Text(detail.trip.name).mbType(.tripName)
                    Spacer()
                    Text(miles).mbType(.body)
                }
                .foregroundStyle(MB.Colors.textPrimary)
                .padding(.top, 7)
                Text(dates).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            }
            .accessibilityElement(children: .combine)
        } else {
            // Nobody knows the way this trip went, so there is no map either.
            HStack(spacing: 15) {
                Image(systemName: mainMode(detail).symbol).font(.system(size: 25)).foregroundStyle(MB.Colors.textPrimary)
                    .frame(width: MB.Size.rowIcon, height: 52)
                VStack(alignment: .leading, spacing: 1) {
                    Text(detail.trip.name).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                    HStack {
                        Text(dates).foregroundStyle(MB.Colors.textSecondary)
                        Spacer(minLength: 4)
                        Text(miles).foregroundStyle(MB.Colors.textPrimary)
                    }
                    .mbType(.label)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func mainMode(_ detail: TripDetail) -> TravelMode {
        var miles: [TravelMode: Double] = [:]
        for leg in detail.legs { miles[leg.journey.mode, default: 0] += leg.journey.distance.total }
        return miles.max { $0.value < $1.value }?.key ?? .car
    }
}

struct TripScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let tripID: UUID
    let startsPlaying: Bool
    @State private var playCount = 0
    @State private var opensMap = false
    @State private var edits = false
    /// True once the map has scrolled away from behind the clock.
    @State private var isPastMap = false
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if let detail = model.trip(tripID) {
            content(detail)
        } else {
            TitledPage(title: "This trip is gone", detail: "It was removed from your travels.") { EmptyView() }
        }
    }

    private func content(_ detail: TripDetail) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                top(detail)
                    .background {
                        GeometryReader { space in
                            let past = space.frame(in: .named("trip")).maxY < 100
                            Color.clear.onChange(of: past, initial: true) { isPastMap = past }
                        }
                    }
                ForEach(detail.legs) { leg in
                    NavigationLink(value: Page.journey(leg.id)) { row(leg) }
                        .buttonStyle(RowButtonStyle())
                        .accessibilityIdentifier("day-\(detail.legs.firstIndex(of: leg)! + 1)")
                    if leg.id != detail.legs.last?.id { Hairline().padding(.horizontal, 18) }
                }
                let entries = model.atlas.entries.filter { $0.tripID == tripID }
                Hairline().padding(.horizontal, 18)
                Button { model.go(entries.count == 1 ? .entry(entries[0].id) : .journal(tripID)) } label: { LinkRow(title: "Trip journal", value: entries.isEmpty ? "Write something down" : entries.count == 1 ? "1 entry" : "\(entries.count) entries") }
                    .buttonStyle(RowButtonStyle()).padding(.horizontal, 18)
                    .accessibilityIdentifier("trip-journal")
            }
        }
        .coordinateSpace(.named("trip"))
        .ignoresSafeArea(edges: .top)
        .overlay(alignment: .top) {
            topButtons(detail)
                .background(isPastMap ? MB.Colors.background : .clear, ignoresSafeAreaEdges: .top)
        }
        .fullScreenCover(isPresented: $opensMap) { FullMap(title: detail.trip.name, detail: detail).environment(model) }
        .sheet(isPresented: $edits) { EditTripSheet(tripID: tripID) { dismiss() } }
        .task {
            guard startsPlaying, playCount == 0 else { return }
            // Let the screen settle and the map load before the route starts moving.
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { playCount += 1 }
        }
    }

    private func topButtons(_ detail: TripDetail) -> some View {
        HStack {
            BackButton()
            Spacer()
            Button { model.go(.share(tripID)) } label: { RoundIcon(symbol: "square.and.arrow.up") }
                .buttonStyle(.plain).accessibilityLabel("Share trip").accessibilityIdentifier("share-trip")
            MoreMenu(isRound: true) {
                Button("Edit trip", systemImage: "pencil") { edits = true }
                if !detail.route.isEmpty { Button("Play the route", systemImage: "play") { model.go(.replay(.trip(tripID))) } }
            }
        }
        .padding(.horizontal, 13)
        .padding(.top, 3)
    }

    private func hasMap(_ detail: TripDetail) -> Bool { !detail.route.isEmpty }

    /// The map, and the name under it.
    private func top(_ detail: TripDetail) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            map(detail, height: 392, covered: UIEdgeInsets(top: 104, left: 0, bottom: 0, right: 0))
            VStack(alignment: .leading, spacing: 3) {
                Text(detail.trip.name).mbType(.coverTitle).accessibilityAddTraits(.isHeader).foregroundStyle(MB.Colors.textPrimary)
                ViewThatFits(in: .horizontal) {
                    HStack { Text(tripDates(detail)); Spacer(minLength: MB.Spacing.row); Text(model.text.withKind(detail.distance)) }
                    VStack(alignment: .leading, spacing: 1) { Text(tripDates(detail)); Text(model.text.withKind(detail.distance)) }
                }
                .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            }
            .padding(.horizontal, 18)
            .padding(.top, hasMap(detail) ? 12 : 118)
            .padding(.bottom, 12)
            Hairline().padding(.horizontal, 18)
        }
    }

    @ViewBuilder private func map(_ detail: TripDetail, height: CGFloat, covered: UIEdgeInsets = .zero) -> some View {
        if hasMap(detail) {
            RouteMap(lines: detail.legs.filter { !$0.journey.leftOut }.flatMap { $0.route.lines(check: $0.journey.needsCheck) }, stops: mapStops(detail), covered: covered, playCount: playCount,
                     summary: "\(detail.trip.name) on a map: \(model.text.spoken(detail.distance)), \(detail.stops.count) stops.")
                .frame(height: height)
                .overlay(alignment: .bottom) { MapNote() }
                .contentShape(Rectangle())
                .onTapGesture { opensMap = true }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens a map you can move")
                .accessibilityIdentifier("trip-map")
        }
    }

    private func row(_ leg: TripDetail.Leg) -> some View {
        // At the largest text sizes the date goes above the places.
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 0))
        return HStack(spacing: 0) {
            layout {
                Text(DateText.day(leg.journey.startedAt, timeZone: leg.journey.timeZone)).mbType(.label, maxLines: 1)
                    .foregroundStyle(MB.Colors.textSecondary)
                    .frame(minWidth: 52, alignment: .leading)
                Group {
                    if let from = leg.from, let to = leg.to { FromTo(from: placeName(from), to: placeName(to)) } else {
                        Text(model.atlas.title(leg.journey)).mbType(.legTitle).foregroundStyle(MB.Colors.textPrimary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .layoutPriority(1)
            Text(leg.journey.leftOut ? "Not counted" : model.text.short(leg.journey.distance.total)).mbType(.label, maxLines: 1)
                .foregroundStyle(leg.journey.needsCheck || leg.journey.leftOut ? MB.Colors.textSecondary : MB.Colors.textPrimary)
                .fixedSize()
                .padding(.leading, MB.Spacing.tight)
            Chevron().padding(.leading, 9)
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 44.4)
        .accessibilityElement(children: .combine)
    }
}

/// An airport goes by its city everywhere except on the flight's own page.
func placeName(_ p: Place) -> String { p.kind == .airport ? p.city ?? p.name : p.name }

/// Stops with their names, without the crowd: a long trip with many short walks shows only where it slept or went far.
@MainActor func mapStops(_ detail: TripDetail) -> [MapStop] {
    let end = detail.end
    var stops = detail.stops
    if stops.count > 9 {
        let far = detail.legs.filter { $0.journey.distance.total > 25_000 }.flatMap { [$0.from?.id, $0.to?.id] }
        stops = stops.filter { far.contains($0.id) || $0.id == end?.id }
    }
    if stops.count > 12 { stops = stops.enumerated().filter { $0.offset % (stops.count / 10 + 1) == 0 || $0.element.id == end?.id }.map(\.element) }
    var seen = Set<String>()
    return stops.filter { seen.insert(placeName($0)).inserted || $0.id == end?.id }
        .map { MapStop(name: placeName($0), coordinate: $0.coordinate, isCurrent: $0.id == end?.id) }
}

/// The same map, full screen, that you can move and zoom.
struct FullMap: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let detail: TripDetail
    @State private var centers = 0

    var body: some View {
        RouteMap(lines: detail.legs.filter { !$0.journey.leftOut }.flatMap { $0.route.lines(check: $0.journey.needsCheck) }, stops: mapStops(detail), isInteractive: true,
                 covered: UIEdgeInsets(top: 100, left: 0, bottom: 40, right: 0), centerCount: centers, summary: "\(title) on a map")
            .ignoresSafeArea()
            .overlay(alignment: .top) {
                HStack {
                    Button { dismiss() } label: { RoundIcon(symbol: "xmark") }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close the map")
                        .accessibilityIdentifier("close-map")
                    Spacer()
                    Button { centers += 1 } label: { RoundIcon(symbol: "arrow.up.left.and.arrow.down.right") }.buttonStyle(.plain).accessibilityLabel("Show the whole route")
                }
                .padding(.horizontal, 13)
            }
            .overlay(alignment: .bottom) { MapNote() }
            .background(MB.Colors.background)
    }
}
