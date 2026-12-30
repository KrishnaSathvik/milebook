import MilebookCore
import SwiftUI

/// One drive, walk, ride or flight.
struct JourneyScreen: View {
    @Environment(AppModel.self) private var model
    let journeyID: UUID

    var body: some View {
        if let journey = model.atlas.journey(journeyID) {
            if journey.mode == .plane { FlightView(journey: journey) } else { GroundView(journey: journey) }
        } else {
            TitledPage(title: "This route is gone", detail: "It was removed from your travels.") { EmptyView() }
        }
    }
}

extension AppModel {
    /// "August 8, day 5 of 6" inside a trip, the whole date anywhere else.
    func when(_ j: Journey) -> String {
        if let trip = j.tripID.flatMap({ atlas.detail($0) }), let n = trip.dayNumber(j.day), n.1 > 1 {
            return "\(monthDay(j.day)), day \(n.0) of \(n.1)"
        }
        return DateText.longDay(j.startedAt, timeZone: j.timeZone)
    }

    /// The journey right after this one, when it starts where this one ends.
    func next(after j: Journey) -> Journey? {
        guard let i = atlas.journeys.firstIndex(where: { $0.id == j.id }), i + 1 < atlas.journeys.count else { return nil }
        let n = atlas.journeys[i + 1]
        guard n.mode == j.mode, !n.needsCheck, !j.needsCheck, n.leftOut == j.leftOut, n.startedAt.timeIntervalSince(j.endedAt) < 6 * 3600,
              let a = atlas.place(j.toPlaceID), let b = atlas.place(n.fromPlaceID), Geo.quickDistance(a.coordinate, b.coordinate) < 1000 else { return nil }
        return n
    }

    func join(_ a: Journey, _ b: Journey) {
        let whole = a.joined(with: b, at: atlas.place(a.toPlaceID)), route = route(a.id) + route(b.id)
        perform { try $0.save(journeys: [whole], routes: [whole.id: route]); try $0.delete(journeys: [b.id]) }
    }

    func delete(_ j: Journey) {
        let visits = visits(madeWith: j).map(\.id)
        perform { try $0.deleteForGood([j], visits: visits); try $0.regroup() }
    }

    /// The visits that were saved together with a journey that was added by hand.
    func visits(madeWith j: Journey) -> [Visit] {
        guard j.sourceID == Self.byHand.id else { return [] }
        return atlas.visits.filter { $0.sourceID == Self.byHand.id && (($0.placeID == j.toPlaceID && $0.arrivedAt == j.endedAt) || ($0.placeID == j.fromPlaceID && $0.arrivedAt == j.startedAt)) }
    }
}

@MainActor func monthDay(_ day: Day) -> String {
    day.noon.formatted(Date.FormatStyle(timeZone: .gmt).month(.wide).day())
}

/// What the more button and Edit hold, the same for a drive and a flight.
private struct JourneyMenu: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let journey: Journey
    @Binding var edits: Bool
    @Binding var splits: Bool
    @Binding var deletes: Bool

    private var noun: String { journey.mode == .plane ? "flight" : "route" }

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $edits) {
                if journey.mode == .plane { AddFlightSheet(editing: journey) } else { EditJourneySheet(journey: journey) }
            }
            .sheet(isPresented: $splits) { SplitSheet(journey: journey) }
            .confirmationDialog("Delete this \(noun)?", isPresented: $deletes, titleVisibility: .visible) {
                Button("Delete \(noun)", role: .destructive) { dismiss(); model.delete(journey) }
                Button("Keep it", role: .cancel) {}
            } message: { Text("Its miles go with it. This can't be undone.") }
    }
}

private struct GroundView: View {
    @Environment(AppModel.self) private var model
    let journey: Journey
    @State private var profile: ElevationProfile?
    /// True once it is clear that there are no heights to show.
    @State private var isFlat = false
    /// The spot the finger is on. Nil shows the highest point.
    @State private var share: Double?
    @State private var edits = false
    @State private var splits = false
    @State private var deletes = false

    var body: some View {
        let j = journey, route = model.route(j.id), title = model.atlas.title(j)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    BackButton()
                    Spacer()
                    MoreMenu {
                        if !route.isEmpty { Button("Play the route", systemImage: "play") { model.go(.replay(.journey(j.id))) } }
                        if !route.isEmpty && j.distance.total > 1500 && !j.needsCheck { Button("Split route", systemImage: "scissors") { splits = true } }
                        if let next = model.next(after: j) { Button("Join with the next route", systemImage: "arrow.triangle.merge") { model.join(j, next) } }
                        if j.leftOut { Button("Count this \(j.mode == .plane ? "flight" : "route")", systemImage: "plus.circle") { model.count(j) } } else { Button("Don't count this \(j.mode == .plane ? "flight" : "route")", systemImage: "minus.circle") { model.leaveOut([j]) } }
                        Button("Delete route", systemImage: "trash", role: .destructive) { deletes = true }
                    }
                }
                .padding(.horizontal, 13).padding(.top, 3)
                PageTitle(title: title, detail: model.when(j), gap: -1).padding(.horizontal, 18).padding(.top, 1).padding(.bottom, 13)
                if !route.isEmpty { map(route, title) }
                VStack(alignment: .leading, spacing: 0) {
                    numbers
                    if j.needsCheck { checkRow }
                    Hairline()
                    if let profile { elevation(profile) } else if !isFlat && !route.isEmpty { waiting }
                    ends
                    if let profile { Hairline(); climb(profile) }
                    details
                }
                .padding(.horizontal, 18)
                .padding(.bottom, MB.Spacing.section)
            }
        }
        .coversStatusBar()
        .modifier(JourneyMenu(journey: j, edits: $edits, splits: $splits, deletes: $deletes))
        .task(id: "\(j.distance.total)\(model.connection.isOnline)") {
            profile = await model.profile(j)
            isFlat = profile == nil
        }
    }

    private func map(_ route: [RoutePiece], _ title: String) -> some View {
        let j = journey, spot = share.flatMap { RouteWalk(route).point(at: $0) }
        var stops = j.stops.map { MapStop(name: $0.name, coordinate: $0.coordinate) }
        if let from = model.atlas.place(j.fromPlaceID) { stops.insert(MapStop(name: from.name, coordinate: from.coordinate), at: 0) }
        if let to = model.atlas.place(j.toPlaceID) { stops.append(MapStop(name: to.name, coordinate: to.coordinate, isCurrent: true)) }
        return RouteMap(lines: route.lines(check: j.needsCheck), stops: stops, base: mapBase(route), lineWidth: MB.RouteWidth.journey, extras: [.peaks, .signs], current: spot,
                        summary: "Route of \(title), \(model.text.spoken(j.distance)).")
            .frame(height: 264)
            .overlay(alignment: .bottom) { MapNote() }
            .contentShape(Rectangle())
            .onTapGesture { model.go(.replay(.journey(j.id))) }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Plays this route on the map")
            .accessibilityIdentifier("journey-map")
    }

    private var numbers: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(model.text.short(journey.distance.total)).mbType(.sheetTitle)
            MB.Colors.divider.frame(width: MB.Size.hairline, height: 30).padding(.leading, 28).padding(.trailing, 16).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 4 }
            Text(DateText.duration(journey.travelTime)).mbType(.tripName)
            Spacer(minLength: MB.Spacing.tight)
            Button("Edit") { edits = true }.buttonStyle(.link).accessibilityIdentifier("edit-journey")
        }
        .foregroundStyle(MB.Colors.textPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.top, 13)
        .padding(.bottom, 1)
    }

    private var checkRow: some View {
        Button { model.go(.check(journey.id)) } label: {
            LinkRow(title: journey.checkReason?.title ?? "Check this route", value: "Not counted yet")
        }
        .buttonStyle(RowButtonStyle())
    }

    private var waiting: some View {
        VStack(alignment: .leading, spacing: MB.Spacing.tight) {
            Text("Elevation").mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary)
            RoundedRectangle(cornerRadius: MB.Radius.tag).fill(MB.Colors.fill).frame(height: 130)
                .overlay { Text(model.connection.isOnline ? "Loading" : "Shows when you are online").mbType(.caption).foregroundStyle(MB.Colors.textSecondary) }
        }
        .padding(.vertical, 14)
    }

    private func elevation(_ p: ElevationProfile) -> some View {
        let text = model.text, at = share ?? p.highestAt, scale = text.heightScale
        let low = p.lowest * scale, high = p.highest * scale, floor = low - max(high - low, 60 * scale) * 0.18, range = max(high - low, 60 * scale) * 1.18 / 0.94
        let ticks = DistanceText.ticks(from: floor, to: high * 1.004, about: 3), total = text.whole(journey.distance.total)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Elevation").mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary)
                Spacer()
                Text(text.unit == .miles ? "Feet" : "Meters").mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
            }
            .padding(.top, 11).padding(.bottom, 16)
            HStack(spacing: 8) {
                GeometryReader { space in
                    ForEach(ticks, id: \.self) { t in
                        Text(Int(t).formatted()).mbType(.chartLabel, maxLines: 1).foregroundStyle(MB.Colors.textSecondary).fixedSize()
                            .position(x: 17, y: space.size.height * (1 - (t - floor) / range))
                    }
                }
                .frame(width: 36)
                ElevationChart(profile: p, share: at) { share = $0 } ended: {}
                    .background {
                        GeometryReader { space in ForEach(ticks, id: \.self) { t in Hairline().offset(y: space.size.height * (1 - (t - floor) / range)) } }
                    }
                    .overlay {
                        GeometryReader { space in
                            let x = space.size.width * at, y = space.size.height * (1 - (p.height(at: at) * scale - floor) / range), left = at > 0.55
                            Text(label(p, at)).mbType(.caption, maxLines: 1).fontWeight(.bold).foregroundStyle(MB.Colors.textPrimary).fixedSize()
                                .shadow(color: MB.Colors.background, radius: 2).shadow(color: MB.Colors.background, radius: 2)
                                .frame(width: 0, alignment: left ? .trailing : .leading)
                                .position(x: x + (left ? -12 : 12), y: max(y - 9, -8))
                        }
                        .allowsHitTesting(false)
                    }
            }
            .frame(height: 104)
            HStack {
                Text("0 \(text.unit.symbol)")
                Spacer()
                Text(total < 10 ? text.short(journey.distance.total) : "\(total)")
            }
            .overlay {
                GeometryReader { space in
                    ForEach(along(total), id: \.self) { t in Text("\(t)").fixedSize().position(x: space.size.width * Double(t) / Double(total), y: space.size.height / 2) }
                }
            }
            .mbType(.chartLabel, maxLines: 1).foregroundStyle(MB.Colors.textSecondary)
            .padding(.leading, 44).padding(.top, 6).padding(.bottom, 10)
            Hairline()
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityIdentifier("elevation")
    }

    /// Round numbers between the two ends.
    private func along(_ total: Int) -> [Int] {
        total < 40 ? [] : DistanceText.ticks(from: 0, to: Double(total), about: 4).map { Int($0) }.filter { $0 > 0 && Double($0) > Double(total) * 0.12 && Double($0) < Double(total) * 0.9 }
    }

    /// The name of the stop nearby, or the height.
    private func label(_ p: ElevationProfile, _ at: Double) -> String {
        let meters = at * journey.distance.total
        if let stop = journey.stops.min(by: { abs($0.along - meters) < abs($1.along - meters) }), abs(stop.along - meters) < max(journey.distance.total * 0.02, 800) { return stop.name }
        return model.text.height(p.height(at: at))
    }

    private var ends: some View {
        let j = journey
        return HStack(alignment: .center) {
            end(DateText.time(j.startedAt, timeZone: j.timeZone), model.atlas.place(j.fromPlaceID).map(placeName), .leading)
            Spacer()
            Image(systemName: "arrow.right").font(.system(size: 17)).foregroundStyle(MB.Colors.textSecondary).accessibilityHidden(true)
            Spacer()
            end(DateText.time(j.endedAt, timeZone: j.endTimeZone ?? j.timeZone), model.atlas.place(j.toPlaceID).map(placeName), .trailing)
        }
        .padding(.vertical, 10)
    }

    private func end(_ time: String, _ place: String?, _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 0) {
            Text(time).mbType(.tripName).foregroundStyle(MB.Colors.textPrimary)
            Text(place ?? "Place not known").mbType(.label).foregroundStyle(MB.Colors.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func climb(_ p: ElevationProfile) -> some View {
        ValueRow(name: "Climb") {
            HStack(spacing: 16) {
                Label(model.text.height(p.ascent), systemImage: "arrow.up").accessibilityLabel("\(model.text.height(p.ascent)) up")
                Label(model.text.height(p.descent), systemImage: "arrow.down").accessibilityLabel("\(model.text.height(p.descent)) down")
            }
            .mbType(.rowTitle).labelStyle(TightLabel()).foregroundStyle(MB.Colors.textPrimary)
        }
    }

    @ViewBuilder private var details: some View {
        let j = journey
        Hairline()
        ValueRow(name: "How you got there") {
            Label(j.mode.name + (j.isModeSure || j.mode == .unknown ? "" : ", a guess"), systemImage: j.mode.symbol).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
        }
        Hairline()
        ValueRow(name: "Distance") {
            if j.leftOut { Text("Not counted").mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary) } else { RecordedEstimated(sum: j.distance, text: model.text) }
        }
        if let source = model.atlas.sources.first(where: { $0.id == j.sourceID }) {
            Hairline()
            ValueRow(name: "Source") { Text(source.name).mbType(.secondary).foregroundStyle(MB.Colors.textPrimary).lineLimit(1) }
        }
    }
}

/// The icon close to its text.
private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { HStack(spacing: 5) { configuration.icon.font(.system(size: 14, weight: .semibold)); configuration.title } }
}

/// SEA to ANC, with the arc between them.
private struct FlightView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    let journey: Journey
    @State private var edits = false
    @State private var splits = false
    @State private var deletes = false

    var body: some View {
        let j = journey, from = model.atlas.place(j.fromPlaceID), to = model.atlas.place(j.toPlaceID), route = model.route(j.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    BackButton()
                    Spacer()
                    MoreMenu {
                        if !route.isEmpty { Button("Play the route", systemImage: "play") { model.go(.replay(.journey(j.id))) } }
                        if j.leftOut { Button("Count this \(j.mode == .plane ? "flight" : "route")", systemImage: "plus.circle") { model.count(j) } } else { Button("Don't count this \(j.mode == .plane ? "flight" : "route")", systemImage: "minus.circle") { model.leaveOut([j]) } }
                        Button("Delete flight", systemImage: "trash", role: .destructive) { deletes = true }
                    }
                }
                .padding(.horizontal, 13).padding(.top, 3)
                PageTitle(title: "Flight details").padding(.horizontal, 18).padding(.top, 1).padding(.bottom, 11)
                if !route.isEmpty {
                    RouteMap(lines: route.lines(check: j.needsCheck),
                             stops: [from.map { MapStop(name: placeName($0), coordinate: $0.coordinate) }, to.map { MapStop(name: placeName($0), coordinate: $0.coordinate, isCurrent: true) }].compactMap { $0 },
                             lineWidth: MB.RouteWidth.tripOverview, extras: .plane, summary: "Flight \(model.atlas.title(j)), \(model.text.spoken(j.distance)).")
                        .frame(height: 280)
                        .overlay(alignment: .bottom) { MapNote() }
                }
                VStack(spacing: 0) {
                    AirportPair(from: from, to: to).padding(.top, 12).padding(.bottom, 12)
                    Hairline()
                    pair {
                        cell(model.text.text(j.distance.total)) { if j.distance.estimated > 0 { EstimatedTag() } else { Text("Recorded").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary) } }
                    } _: {
                        cell(j.startedAt.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: j.timeZone) ?? .gmt).month(.abbreviated).day().year())) {
                            Text(DateText.duration(j.endedAt.timeIntervalSince(j.startedAt))).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                        }
                    }
                    Hairline()
                    pair {
                        time("Departed", j.isTimeKnown ? j.startedAt : nil, j.startedAt, j.timeZone)
                    } _: {
                        time("Arrived", j.isTimeKnown ? j.endedAt : nil, j.endedAt, j.endTimeZone ?? j.timeZone)
                    }
                    if let number = j.flightNumber, !number.isEmpty {
                        Hairline()
                        ValueRow(name: "Flight number") { Text(number).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary) }
                    }
                    if j.needsCheck {
                        Hairline()
                        Button { model.go(.check(j.id)) } label: { LinkRow(title: j.checkReason?.title ?? "Check this flight", value: "Not counted yet") }.buttonStyle(RowButtonStyle())
                    }
                    Button("Edit flight") { edits = true }.buttonStyle(.strong).padding(.top, 18).padding(.horizontal, -2).accessibilityIdentifier("edit-flight")
                }
                .padding(.horizontal, 18)
                .padding(.bottom, MB.Spacing.section)
            }
        }
        .coversStatusBar()
        .modifier(JourneyMenu(journey: j, edits: $edits, splits: $splits, deletes: $deletes))
    }

    private func pair(@ViewBuilder _ a: () -> some View, @ViewBuilder _ b: () -> some View) -> some View {
        // Very large letters need the whole width.
        let isLarge = textSize.isAccessibilitySize, layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Spacing.row)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            a().frame(maxWidth: .infinity, alignment: .leading)
            if !isLarge { MB.Colors.divider.frame(width: MB.Size.hairline, height: 48) }
            b().padding(.leading, isLarge ? 0 : 17).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
    }

    private func cell(_ value: String, @ViewBuilder _ under: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).mbType(.listTitle).foregroundStyle(MB.Colors.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
            under()
        }
        .accessibilityElement(children: .combine)
    }

    private func time(_ name: String, _ known: Date?, _ date: Date, _ zone: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).mbType(.label).foregroundStyle(MB.Colors.textSecondary)
            Text(known.map { DateText.time($0, timeZone: zone) } ?? "Not known").mbType(.listTitle).foregroundStyle(known == nil ? MB.Colors.textSecondary : MB.Colors.textPrimary)
            Text(zoneName(zone, date)).mbType(.label).foregroundStyle(MB.Colors.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Pacific time"
func zoneName(_ zone: String, _ date: Date) -> String {
    let z = TimeZone(identifier: zone) ?? .gmt
    let name = z.localizedName(for: .generic, locale: .current) ?? z.localizedName(for: .shortStandard, locale: .current) ?? zone
    return name.replacingOccurrences(of: " Time", with: " time")
}

/// SEA → ANC in the largest letters of the app, with the cities under them.
struct AirportPair: View {
    let from: Place?
    let to: Place?
    var chooseFrom: (() -> Void)?
    var chooseTo: (() -> Void)?

    var body: some View {
        HStack(alignment: .top) {
            end(from, .leading, chooseFrom, "from")
            Spacer(minLength: 0)
            Image(systemName: "arrow.right").font(.system(size: 27, weight: .medium)).foregroundStyle(MB.Colors.textPrimary).padding(.top, 27).accessibilityLabel("to")
            Spacer(minLength: 0)
            end(to, .trailing, chooseTo, "to")
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    @ViewBuilder private func end(_ p: Place?, _ side: HorizontalAlignment, _ choose: (() -> Void)?, _ id: String) -> some View {
        let code = p.map { $0.kind == .airport && $0.name.count <= 4 ? $0.name : String(placeName($0).prefix(3)).uppercased() }
        let label = VStack(alignment: side, spacing: -7) {
            Text(code ?? "···").mbType(.airportCode).foregroundStyle(p == nil ? MB.Colors.textSecondary : MB.Colors.textPrimary)
            Text(p?.city ?? p.map(placeName) ?? (id == "from" ? "Choose where from" : "Choose where to")).mbType(.secondary)
                .foregroundStyle(p == nil ? MB.Colors.accentText : MB.Colors.textSecondary)
        }
        if let choose { Button(action: choose) { label }.buttonStyle(.plain).accessibilityIdentifier("airport-\(id)") } else { label.accessibilityElement(children: .combine) }
    }
}
