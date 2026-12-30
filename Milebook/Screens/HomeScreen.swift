import MilebookCore
import SwiftUI

struct HomeScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("MILEBOOK").mbType(.wordmark).foregroundStyle(MB.Colors.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    HStack(spacing: -4) {
                        if !model.atlas.isEmpty { AddMenu() }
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
                        NavigationLink(value: Page.settings) { PlainIcon(symbol: "gearshape") }
                            .buttonStyle(.plain).accessibilityLabel("Settings").accessibilityIdentifier("home-settings")
                    }
                    .padding(.trailing, -10)
                }
                .padding(.horizontal, 18)
                .padding(.top, -2)
                if model.atlas.isEmpty { empty } else { full }
            }
        }
        .coversStatusBar()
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
            .padding(.top, 10)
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
        .padding(.top, 12)
        shortcuts

        if let trip = atlas.recentTrip.flatMap({ atlas.detail($0.id) }) { recent(trip) } else if let route = atlas.journeys.last(where: { !$0.leftOut }) { latest(route) } else { Color.clear.frame(height: MB.Spacing.margin) }
        rows
    }

    /// Trips and Memories, in sight without scrolling.
    private var shortcuts: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Spacing.row) { shortcutLinks }
            VStack(spacing: MB.Spacing.row) { shortcutLinks }
        }
        .padding(.horizontal, MB.Spacing.margin)
        .padding(.top, 14)
    }

    @ViewBuilder private var shortcutLinks: some View {
        shortcut("Trips", "suitcase", .trips, "home-trips")
        shortcut("Memories", "photo.on.rectangle", .memories, "home-memories")
    }

    private func shortcut(_ title: String, _ symbol: String, _ page: Page, _ id: String) -> some View {
        NavigationLink(value: page) {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).accessibilityHidden(true)
                Text(title).mbType(.button, maxLines: 1)
            }
            .foregroundStyle(MB.Colors.textPrimary)
            .fixedSize()
            .frame(maxWidth: .infinity, minHeight: MB.Size.touchTarget)
            .background(MB.Colors.fill, in: RoundedRectangle(cornerRadius: MB.Radius.button, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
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
        let dates = tripDates(detail), route = model.trip(detail.trip.id)?.route ?? []
        MapCard(lines: route.lines(), overline: "Recent trip", title: detail.trip.name, detail: "\(dates)   \(model.text.text(detail.distance.total))")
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
        .padding(.top, 12)
        .padding(.bottom, 14)
    }

    /// Before there is a first trip, the newest route is what people look for here.
    private func latest(_ j: Journey) -> some View {
        let route = model.route(j.id)
        return Button { model.go(.journey(j.id)) } label: {
            MapCard(lines: route.lines(check: j.needsCheck), base: mapBase(route), overline: "Latest route", title: model.atlas.title(j),
                    detail: "\(DateText.longDay(j.startedAt, timeZone: j.timeZone))   \(model.text.short(j.distance.total))", isWide: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("latest-route")
        .padding(.horizontal, MB.Spacing.margin)
        .padding(.top, 12)
        .padding(.bottom, 14)
    }

    private func hasRoute(_ detail: TripDetail) -> Bool { detail.legs.contains { !$0.journey.leftOut && !model.route($0.id).isEmpty } }

    /// Only what waits for the person, or what they chose not to count: the way back for it.
    @ViewBuilder private var rows: some View {
        let waiting = model.atlas.totals.waitingForCheck, out = model.atlas.journeys.count(where: \.leftOut)
        let isBroken = model.settings.tracks && !model.tracker.works
        if waiting > 0 || out > 0 || isBroken {
            VStack(spacing: 0) {
                Hairline()
                if isBroken {
                    NavigationLink(value: Page.tracking) { LinkRow(title: "Fix tracking", value: "Nothing is recorded") }
                        .buttonStyle(RowButtonStyle()).accessibilityIdentifier("home-fix")
                    Hairline()
                }
                if waiting > 0 || out > 0 {
                    NavigationLink(value: Page.review) { LinkRow(title: "Routes to check", value: waiting > 0 ? waiting.formatted() : "\(out.formatted()) not counted") }
                        .buttonStyle(RowButtonStyle()).accessibilityIdentifier("home-review")
                    Hairline()
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, MB.Spacing.section)
        }
    }

    // MARK: Nothing yet

    /// The one thing to do next, after what they chose at the start.
    private enum Next { case track, fix, add }

    private var next: Next {
        if model.tracker.works { return .add }
        // Never answered, or only for that one time: the iPhone can simply be asked again.
        if model.settings.tracks { return model.tracker.permission == .notAsked ? .track : .fix }
        return model.settings.firstChoice == .track ? .track : .add
    }

    private var advice: String {
        if model.tracker.works {
            return model.tracker.permission == .always ? "Your next drive, walk or flight shows up here by itself."
                : "Your next drive, walk or flight shows up here while Milebook is open. Choose Always in Settings, and it also works when Milebook is closed."
        }
        return switch next {
        case .fix: model.tracker.isRough ? "Tracking is on, but your iPhone only shares your rough area." : "Tracking is on, but your iPhone doesn't let Milebook see where you are."
        case .track: "Turn on tracking, and your drives, walks and flights show up here by themselves."
        case .add: "Add the travels you already have, or track new ones from now on."
        }
    }

    private var empty: some View {
        let next = self.next
        return VStack(alignment: .leading, spacing: 0) {
            miles("Your miles will add up here")
            WorldMap()
                .padding(.top, 34)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MB.Spacing.tight) {
                Text(model.tracker.works ? "Tracking is on" : "No travels yet").mbType(.tripName).foregroundStyle(MB.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(advice)
                    .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                Group {
                    switch next {
                    case .track: Button("Turn on tracking") { model.go(.tracking) }.accessibilityIdentifier("turn-on")
                    case .fix: Button("Fix tracking") { model.go(.tracking) }.accessibilityIdentifier("turn-on")
                    case .add: Button("Add past travels") { model.go(.bringHistory) }.accessibilityIdentifier("bring-history")
                    }
                }
                .buttonStyle(.main)
                .padding(.top, MB.Spacing.row)
                VStack(spacing: 0) {
                    if next != .add { link("Add past travels", "bring-history") { model.go(.bringHistory) } }
                    if next == .add && !model.tracker.works { link("Track from now on", "turn-on") { model.go(.tracking) } }
                    // While one is being recorded, the bar over the tabs leads to it.
                    if !model.tracker.isRecording { link("Record one route", "home-record") { model.go(.recording) } }
                    link("See an example", "see-example", isLast: true) { withAnimation { model.loadExample() } }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, MB.Spacing.section)
        }
    }

    private func link(_ title: String, _ id: String, isLast: Bool = false, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button(action: action) { LinkRow(title: title) }.buttonStyle(RowButtonStyle()).accessibilityIdentifier(id)
            if !isLast { Hairline() }
        }
    }
}

/// A trip or a route on Home: the way it went is its picture.
struct MapCard: View {
    let lines: [MapLine]
    var base = MapBase.relief
    let overline: String
    let title: String
    let detail: String
    /// Nothing sits in the corner, so the words get the whole width.
    var isWide = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.photo, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            if !lines.isEmpty {
                RoutePicture(lines: lines, stops: [lines.last?.points.last].compactMap { $0 }, endsOrange: true, base: base, sides: 26).frame(height: 136)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(overline).mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
                Text(title).mbType(.cardTitle).foregroundStyle(MB.Colors.textPrimary)
                Text(detail).mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
            }
            .padding(EdgeInsets(top: 9, leading: MB.Spacing.margin, bottom: 12, trailing: isWide ? MB.Spacing.margin : 60))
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

/// Everything that can be added, in one place, each with a word on what it is.
/// A view of its own, so that a new position while recording doesn't draw all of Home again.
private struct AddMenu: View {
    @Environment(AppModel.self) private var model
    @State private var adds = false
    @State private var writes: JournalEntry?

    var body: some View {
        Menu {
            if !model.tracker.isRecording {
                Button { model.go(.recording) } label: { Text("Record a route"); Text("Start now, stop when you arrive"); Image(systemName: "record.circle") }
            }
            Button { adds = true } label: { Text("Add a route"); Text("One drive, walk or flight from before"); Image(systemName: "point.topleft.down.to.point.bottomright.curvepath") }
            Button { model.go(.bringHistory) } label: { Text("Add past travels"); Text("From Google Maps, photos or other apps"); Image(systemName: "square.and.arrow.down") }
            Button { writes = model.newEntry(on: model.today, trip: nil) } label: { Text("Write something down"); Text("For today or any other day"); Image(systemName: "square.and.pencil") }
        } label: { PlainIcon(symbol: "plus") }
            .buttonStyle(.plain)
            .accessibilityLabel("Add")
            .accessibilityIdentifier("home-plus")
            .sheet(isPresented: $adds) { AddJourneySheet() }
            .sheet(item: $writes) { EntrySheet(entry: $0, isNew: true) }
    }
}
