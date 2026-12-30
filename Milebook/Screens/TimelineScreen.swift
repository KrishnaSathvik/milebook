import MilebookCore
import SwiftUI

/// Where was I on this day?
struct TimelineScreen: View {
    @Environment(AppModel.self) private var model
    let start: Day?
    /// The tab itself, or a day opened from somewhere else.
    let isRoot: Bool
    @State private var day: Day?
    @State private var searches = false
    @State private var picks = false
    @State private var adds = false
    @State private var profiles: [UUID: ElevationProfile] = [:]
    @State private var photos: [FoundPhoto] = []
    @State private var hasRead = false
    @State private var writes: JournalEntry?

    var body: some View {
        let atlas = model.atlas
        if atlas.isEmpty {
            NothingYet(title: "Timeline", explanation: "Pick any day and see where you were.")
        } else {
            let day = shownDay
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    top
                    header(day)
                    DayList(day: day, profiles: profiles)
                    if !photos.isEmpty { PhotoStrip(photos: photos).padding(.top, 18) }
                    if hasRead || !model.photos.isOn { PhotoOffer(place: .day(isEmpty: photos.isEmpty)).padding(.top, 18) }
                    entries(day)
                    summary(day)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, MB.Spacing.section)
            }
            .coversStatusBar()
            .gesture(DragGesture(minimumDistance: 40).onEnded { g in
                guard abs(g.translation.width) > abs(g.translation.height) * 2, g.startLocation.x > 40 else { return }
                move(g.translation.width < 0)
            })
            .sheet(isPresented: $searches) { SearchSheet { self.day = $0 } }
            .sheet(isPresented: $picks) { DaySheet(day: day) { self.day = $0 } }
            .sheet(isPresented: $adds) { AddJourneySheet(day: day) }
            .sheet(item: $writes) { EntrySheet(entry: $0, isNew: true) }
            .task(id: "\(day.number)\(model.connection.isOnline)\(atlas.journeys.count)") { await load(day) }
            .task(id: "\(day.number)\(model.photos.isOn)\(model.photos.isLooking)") { await loadPhotos(day) }
        }
    }

    /// The chosen day, the one this page was opened with, or the last one with something on it.
    private var shownDay: Day { day ?? start ?? model.atlas.days.last { $0 <= model.today } ?? model.atlas.days.last ?? model.today }

    private func move(_ forward: Bool) {
        if let next = model.atlas.neighbor(of: shownDay, forward: forward) { withAnimation(.easeOut(duration: 0.15)) { day = next } }
    }

    private var top: some View {
        HStack(spacing: 0) {
            if isRoot { Text("Timeline").mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary) } else { BackButton().padding(.leading, -5) }
            Spacer()
            Button { searches = true } label: { PlainIcon(symbol: "magnifyingglass") }.buttonStyle(.plain).accessibilityLabel("Search").accessibilityIdentifier("search")
            MoreMenu {
                Button("Go to a date", systemImage: "calendar") { picks = true }
                if let last = model.atlas.days.last(where: { $0 <= model.today }) { Button("Latest day", systemImage: "arrow.right.to.line") { day = last } }
                Button("Add a route", systemImage: "plus") { adds = true }
                Button("Write about this day", systemImage: "square.and.pencil") { writes = newEntry() }
            }
        }
        .padding(.trailing, -10)
        .padding(.top, 3)
        .frame(height: 47)
    }

    private func newEntry() -> JournalEntry {
        let day = shownDay, first = model.atlas.journeys(on: day).first, zone = first?.timeZone ?? TimeZone.current.identifier
        let place = model.atlas.journeys(on: day).last.flatMap { model.atlas.place($0.toPlaceID) } ?? model.atlas.visits(on: day).last.flatMap { model.atlas.place($0.placeID) }
        return JournalEntry(tripID: first?.tripID, date: day.start(in: zone).addingTimeInterval(12 * 3600), timeZone: zone, title: "", text: "", placeName: place.map(placeName) ?? "", coordinate: place?.coordinate)
    }

    private func header(_ day: Day) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                Button { picks = true } label: {
                    Text(monthDay(day)).mbType(.screenTitle, maxLines: 1).foregroundStyle(MB.Colors.textPrimary)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens a calendar")
                .accessibilityIdentifier("day-title")
                Text(subtitle(day)).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            }
            Spacer(minLength: 4)
            HStack(spacing: 0) {
                let before = model.atlas.neighbor(of: day, forward: false), after = model.atlas.neighbor(of: day, forward: true)
                Button { move(false) } label: { QuietIcon(symbol: "chevron.left", size: 38) }.disabled(before == nil).opacity(before == nil ? 0.35 : 1)
                    .accessibilityLabel("Day before").accessibilityIdentifier("day-before")
                Button { move(true) } label: { QuietIcon(symbol: "chevron.right", size: 38) }.disabled(after == nil).opacity(after == nil ? 0.35 : 1)
                    .accessibilityLabel("Next day").accessibilityIdentifier("day-after")
            }
            .buttonStyle(.plain)
            .padding(.top, 5).padding(.trailing, -3)
        }
        .padding(.bottom, 21)
    }

    private func subtitle(_ day: Day) -> String {
        if let trip = model.atlas.journeys(on: day).compactMap(\.tripID).first.flatMap({ model.atlas.detail($0) }), let n = trip.dayNumber(day) {
            return n.1 > 1 ? "\(trip.trip.name), day \(n.0) of \(n.1)" : trip.trip.name
        }
        return day.noon.formatted(Date.FormatStyle(timeZone: .gmt).weekday(.wide)) + ", " + String(day.year)
    }

    private func load(_ day: Day) async {
        for j in model.atlas.journeys(on: day) where j.mode != .plane && !model.route(j.id).isEmpty {
            if let p = await model.profile(j) { profiles[j.id] = p }
        }
    }

    private func loadPhotos(_ day: Day) async {
        guard !model.atlas.isExample, model.photos.isOn else { (photos, hasRead) = ([], false); return }
        let zone = model.atlas.journeys(on: day).first?.timeZone ?? model.atlas.visits(on: day).first?.timeZone ?? TimeZone.current.identifier
        let start = day.start(in: zone), end = (day + 1).start(in: zone)
        let read = await Task.detached { PhotoPlaces.photos(from: start, to: end, limit: 200) }.value
        if !Task.isCancelled { (photos, hasRead) = (read, true) }
        if !read.isEmpty { model.photos.justTurnedOn = false }
    }

    @ViewBuilder private func entries(_ day: Day) -> some View {
        ForEach(model.atlas.entries.filter { $0.day == day }) { e in
            Button { model.go(.entry(e.id)) } label: {
                HStack(spacing: MB.Spacing.row) {
                    if let photo = e.photo { TravelPhoto(name: photo).frame(width: 58, height: 58).clipShape(RoundedRectangle(cornerRadius: MB.Radius.tag, style: .continuous)) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.title).mbType(.memoryCaption).foregroundStyle(MB.Colors.textPrimary)
                        Text(e.text).mbType(.caption).foregroundStyle(MB.Colors.textSecondary).lineLimit(2)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Chevron()
                }
                .padding(.vertical, 10)
            }
            .buttonStyle(RowButtonStyle())
            .padding(.top, 10)
        }
    }

    /// The day in one line: where the routes went, how far, how long, up and down.
    @ViewBuilder private func summary(_ day: Day) -> some View {
        let journeys = model.atlas.journeys(on: day).filter { !$0.leftOut }
        let total = journeys.reduce(DistanceSum.zero) { $0 + $1.counted }
        if total.total > 0 {
            let routes = model.routes(journeys.map(\.id)), lines = journeys.flatMap { (routes[$0.id] ?? []).lines(check: $0.needsCheck) }
            let up = journeys.compactMap { profiles[$0.id]?.ascent }.reduce(0, +), down = journeys.compactMap { profiles[$0.id]?.descent }.reduce(0, +)
            HStack(spacing: 19) {
                if !lines.isEmpty {
                    let ends = [lines.first?.points.first, lines.last?.points.last].compactMap { $0 }
                    RoutePicture(lines: lines, stops: ends, endsOrange: true, base: total.total < 40_000 ? .streets : .relief)
                        .frame(width: 158, height: 103)
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.button, style: .continuous))
                        .onTapGesture { if journeys.count == 1 { model.go(.replay(.journey(journeys[0].id))) } }
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.text.short(total.total)).mbType(.sheetTitle, maxLines: 1).foregroundStyle(MB.Colors.textPrimary)
                    Text(moving(journeys)).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                    if up + down > 0 {
                        HStack(spacing: 14) {
                            HStack(spacing: 4) { Image(systemName: "arrow.up"); Text(model.text.height(up)) }
                            HStack(spacing: 4) { Image(systemName: "arrow.down"); Text(model.text.height(down)) }
                        }
                        .mbType(.label, maxLines: 1).foregroundStyle(MB.Colors.textPrimary).padding(.top, 8)
                        .accessibilityElement(children: .ignore).accessibilityLabel("\(model.text.height(up)) up, \(model.text.height(down)) down")
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 14)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("day-summary")
        }
    }

    /// Only what is in the miles beside it.
    private func moving(_ journeys: [Journey]) -> String { travelTime(journeys.filter { $0.counted.total > 0 }) }
}

/// "3 h 5 min driving", or without the way of traveling when there were several.
func travelTime(_ journeys: [Journey]) -> String {
    let modes = Set(journeys.map(\.mode)), time = DateText.duration(journeys.reduce(0) { $0 + $1.travelTime })
    return modes.count == 1 ? "\(time) \(modes.first!.doing)" : "\(time) on the move"
}

/// Every drive and stop of a day, in order, on one blue line.
struct DayList: View {
    @Environment(AppModel.self) private var model
    let day: Day
    let profiles: [UUID: ElevationProfile]

    private struct Item: Identifiable {
        enum Kind { case move(TravelMode), stop, last }
        var id: String
        var kind: Kind
        var time: String
        var title: String
        var detail: String?
        var miles: String?
        var photo: String?
        var journey: UUID?
        var needsCheck = false
        var isEnd: Bool { if case .last = kind { true } else { false } }
        var isWide: Bool { if case .move(let m) = kind { m == .car || m == .bike } else { false } }
    }

    var body: some View {
        let items = items
        if items.isEmpty {
            Text(model.atlas.journeys(on: day).isEmpty ? "Nothing is known about this day." : "You chose not to count this day's routes. To count them again, tap Routes to check on Home, then Not counted.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
        }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
                let isLast = item.id == items.last?.id, meetsEnd = item.id == items.dropLast().last?.id && items.last?.isEnd == true
                Group {
                    if let j = item.journey {
                        Button { model.go(.journey(j)) } label: { row(item, isLast, meetsEnd) }.buttonStyle(.plain)
                    } else { row(item, isLast, meetsEnd) }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(item.id)
            }
        }
    }

    private func row(_ item: Item, _ isLast: Bool, _ meetsEnd: Bool) -> some View {
        HStack(alignment: .top, spacing: 15) {
            mark(item)
                .frame(width: 36)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(alignment: .top) {
                    if !isLast { MB.Colors.accent.frame(width: 3.6).frame(maxHeight: .infinity).padding(.top, 30).padding(.bottom, meetsEnd ? -7 : -30) }
                }
            VStack(alignment: .leading, spacing: -1.8) {
                if case .last = item.kind {
                    HStack(alignment: .firstTextBaseline, spacing: 11) {
                        Text(item.title).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                        Text(item.time).mbType(.label).foregroundStyle(MB.Colors.textSecondary)
                    }
                    .padding(.top, -3)
                } else {
                    Text(item.time).mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.title).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                        Spacer(minLength: 4)
                        if let miles = item.miles { Text(miles).mbType(.label).foregroundStyle(item.needsCheck ? MB.Colors.textSecondary : MB.Colors.textPrimary) }
                    }
                    if let detail = item.detail { Text(detail).mbType(.label).foregroundStyle(MB.Colors.textSecondary) }
                    if let photo = item.photo {
                        TravelPhoto(name: photo).frame(height: 94).clipShape(RoundedRectangle(cornerRadius: MB.Radius.button, style: .continuous)).padding(.top, 6)
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.bottom, isLast ? 0 : 9)
        }
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(Rectangle())
    }

    @ViewBuilder private func mark(_ item: Item) -> some View {
        switch item.kind {
        case .move(let mode):
            Image(systemName: mode.filledSymbol).font(.system(size: item.isWide ? 13.5 : 15, weight: .semibold)).foregroundStyle(MB.Colors.onAccent)
                .frame(width: 35, height: 35).background(item.needsCheck ? MB.Colors.routeUnchecked : MB.Colors.accent, in: Circle())
                .padding(.top, 9)
        case .stop, .last:
            Circle().fill(MB.Colors.background).stroke(MB.Colors.accent, lineWidth: 3.4).frame(width: 14.5, height: 14.5)
                .background { Circle().fill(MB.Colors.background).frame(width: 23, height: 23) }
                .padding(.top, { if case .last = item.kind { 0 } else { 19 } }())
        }
    }

    private func clock(_ a: Date, _ b: Date?, _ zone: String, _ endZone: String? = nil) -> String {
        let from = DateText.time(a, timeZone: zone)
        guard let b, b.timeIntervalSince(a) >= 60 else { return from }
        let to = DateText.time(b, timeZone: endZone ?? zone)
        // "8:40 to 9:32 AM" when both are in the same half of the day.
        for half in ["\u{00A0}AM", "\u{00A0}PM"] where from.hasSuffix(half) && to.hasSuffix(half) { return "\(from.dropLast(3)) to \(to)" }
        return "\(from) to \(to)"
    }

    private var items: [Item] {
        let atlas = model.atlas, journeys = atlas.journeys(on: day).filter { !$0.leftOut }
        var result: [Item] = []
        var visits = atlas.visits(on: day).filter { v in
            // The example keeps one line per city it knows, not a real stay.
            guard let p = atlas.place(v.placeID) else { return false }
            return !(atlas.isExample && (p.kind == .city || p.kind == .park) && !journeys.isEmpty)
        }
        func stay(_ v: Visit) {
            guard let p = atlas.place(v.placeID) else { return }
            let left = v.leftAt.flatMap { Day($0, in: v.timeZone) == day ? $0 : nil }
            result.append(Item(id: "stay-\(v.id)", kind: .stop, time: v.leftAt != nil && left == nil ? "From \(DateText.time(v.arrivedAt, timeZone: v.timeZone))" : clock(v.arrivedAt, left, v.timeZone),
                               title: placeName(p), detail: p.park.map { "\($0) National Park" } ?? (p.city == p.name ? p.region.flatMap { p.country == "US" ? Geography.shared.states.name($0) : $0 } : p.city)))
        }
        for (n, j) in journeys.enumerated() {
            while let v = visits.first, v.arrivedAt < j.startedAt { stay(v); visits.removeFirst() }
            legs(j, &result)
            guard let to = atlas.place(j.toPlaceID) else { continue }
            // The stay after a journey takes the place of its end.
            if let v = visits.first, v.placeID == j.toPlaceID || atlas.place(v.placeID).map({ Geo.quickDistance($0.coordinate, to.coordinate) < 300 }) == true, abs(v.arrivedAt.timeIntervalSince(j.endedAt)) < 3600 {
                stay(v)
                visits.removeFirst()
            } else if n + 1 < journeys.count, atlas.place(journeys[n + 1].fromPlaceID)?.id == to.id {
                result.append(Item(id: "end-\(j.id)", kind: .stop, time: clock(j.endedAt, journeys[n + 1].startedAt, j.endTimeZone ?? j.timeZone), title: placeName(to)))
            } else {
                result.append(Item(id: "end-\(j.id)", kind: n + 1 == journeys.count && visits.isEmpty ? .last : .stop, time: j.isTimeKnown ? DateText.time(j.endedAt, timeZone: j.endTimeZone ?? j.timeZone) : "", title: placeName(to)))
            }
        }
        visits.forEach(stay)
        return result
    }

    /// A drive with stops becomes several drives with the stops between them.
    private func legs(_ j: Journey, _ result: inout [Item]) {
        let atlas = model.atlas, text = model.text
        let start = atlas.place(j.fromPlaceID).map(placeName), end = atlas.place(j.toPlaceID).map(placeName)
        let stops = j.stops.sorted { $0.along < $1.along }
        var from = (time: j.startedAt, along: 0.0, name: start)
        func drive(to: (time: Date, along: Double, name: String?), _ n: Int) {
            let meters = max(to.along - from.along, 0), kind = j.distance.estimated > 0 ? " estimated" : ""
            var where_: String?
            if let a = from.name, let b = to.name { where_ = a == b ? "In \(a)" : "\(a) to \(b)" }
            result.append(Item(id: "drive-\(j.id)-\(n)", kind: .move(j.mode), time: j.isTimeKnown ? clock(from.time, to.time, j.timeZone, to.name == end ? j.endTimeZone : nil) : "Time not known", title: j.mode.verb,
                               detail: j.needsCheck ? (where_.map { $0 + ". " } ?? "") + "Needs a check" : where_, miles: text.unit.meters * 100 > meters ? text.tenths(meters) + kind : text.text(meters) + kind, journey: j.id, needsCheck: j.needsCheck))
        }
        for (n, s) in stops.enumerated() {
            drive(to: (s.arrivedAt, s.along, s.name), n)
            let height = profiles[j.id].map { p in p.height(at: j.distance.total > 0 ? s.along / j.distance.total : 0) }
            result.append(Item(id: "stop-\(j.id)-\(n)", kind: .stop, time: clock(s.arrivedAt, s.leftAt, j.timeZone), title: s.name,
                               detail: s.note ?? height.flatMap { $0 > 1500 ? text.height($0) : nil }, photo: s.photo))
            from = (s.leftAt, s.along, s.name)
        }
        drive(to: (j.endedAt, j.distance.total, end), stops.count)
    }
}

/// Finds a trip, a place or a date.
struct SearchSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let open: (Day) -> Void
    @State private var text = ""
    @State private var hits = Atlas.Hits()
    @State private var isLooking = false
    @FocusState private var isTyping: Bool

    var body: some View {
        let date = day(in: text)
        VStack(spacing: 0) {
            SheetTop(title: "Search")
            SearchField(prompt: "A trip, a place or a date", text: $text).focused($isTyping).padding(.horizontal, MB.Spacing.margin).padding(.bottom, MB.Spacing.tight)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if let date { result("calendar", date.noon.formatted(Date.FormatStyle(timeZone: .gmt).weekday(.wide).month(.wide).day().year()), "Open this day") { open(date); dismiss() } }
                    ForEach(hits.trips.prefix(20)) { trip in
                        if let detail = model.atlas.detail(trip.id) {
                            result("suitcase", trip.name, "\(tripDates(detail)), \(model.text.text(detail.distance.total))") { dismiss(); model.go(.trip(trip.id, playing: false)) }
                        }
                    }
                    ForEach(hits.places.prefix(40), id: \.place.id) { hit in
                        let p = hit.place, last = hit.days.first
                        result("pin", placeName(p), "\(hit.days.count == 1 ? "1 day" : "\(hit.days.count) days")\(last.map { ", last on \($0.noon.formatted(Date.FormatStyle(timeZone: .gmt).month(.abbreviated).day().year()))" } ?? "")") {
                            if let last { open(last); dismiss() }
                        }
                    }
                    if hits.trips.isEmpty && hits.places.isEmpty && date == nil && !isLooking {
                        Text(text.trimmingCharacters(in: .whitespaces).isEmpty ? "Try a city, a state, the name of a trip, or a date like March 4, 2025." : "Nothing found. Try a shorter word.")
                            .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.vertical, MB.Spacing.margin)
                    }
                }
                .padding(.horizontal, 18)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .milebookSheet()
        .onAppear { isTyping = true }
        .onChange(of: text) { isLooking = !text.trimmingCharacters(in: .whitespaces).isEmpty }
        // Looks through many years away from the screen, once the typing stops for a moment.
        .task(id: text) {
            let atlas = model.atlas, words = text
            if !words.isEmpty { try? await Task.sleep(for: .milliseconds(150)) }
            let found = await Task.detached { atlas.search(words) }.value
            if !Task.isCancelled { (hits, isLooking) = (found, false) }
        }
    }

    private func result(_ symbol: String, _ title: String, _ detail: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button(action: action) { IconRow(symbol: symbol, title: title, detail: detail) }.buttonStyle(RowButtonStyle()).accessibilityIdentifier("hit-\(title)")
            Hairline()
        }
    }

    private func day(in text: String) -> Day? {
        guard text.contains(where: \.isNumber), let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
              let match = detector.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let date = match.date else { return nil }
        let day = Day(date, in: TimeZone.current.identifier)
        return day <= model.today ? day : nil
    }
}

/// A calendar in which the days with travel are marked.
struct DaySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let day: Day
    let open: (Day) -> Void
    @State private var month: (year: Int, month: Int)?

    var body: some View {
        let shown = month ?? (day.year, day.month), first = Day(year: shown.year, month: shown.month, day: 1)
        let known = Set(model.atlas.days.map(\.number)), years = Array((model.atlas.days.first?.year ?? shown.year)...max(model.today.year, shown.year))
        VStack(spacing: 0) {
            SheetTop(title: "Go to a date")
            HStack {
                Menu {
                    Picker("Month", selection: .init(get: { shown.month }, set: { month = (shown.year, $0) })) { ForEach(1...12, id: \.self) { Text(Calendar.current.monthSymbols[$0 - 1]).tag($0) } }
                } label: { chooser(Calendar.current.monthSymbols[shown.month - 1]) }
                Menu {
                    Picker("Year", selection: .init(get: { shown.year }, set: { month = ($0, shown.month) })) { ForEach(years.reversed(), id: \.self) { Text(String($0)).tag($0) } }
                } label: { chooser(String(shown.year)) }.accessibilityIdentifier("pick-year")
                Spacer()
                Button { step(shown, -1) } label: { QuietIcon(symbol: "chevron.left", size: 36) }.accessibilityLabel("Month before")
                Button { step(shown, 1) } label: { QuietIcon(symbol: "chevron.right", size: 36) }.accessibilityLabel("Next month")
            }
            .buttonStyle(.plain)
            .padding(.leading, 18).padding(.trailing, 13).padding(.vertical, MB.Spacing.tight)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(0..<7, id: \.self) { Text(Calendar.current.veryShortWeekdaySymbols[$0]).mbType(.chartLabel).foregroundStyle(MB.Colors.textSecondary) }
                ForEach(0..<first.weekday, id: \.self) { _ in Color.clear.frame(height: 44) }
                ForEach(1...Day.daysIn(year: shown.year, month: shown.month), id: \.self) { n in
                    let d = first + (n - 1), isKnown = known.contains(d.number), isOn = d == day
                    let look = MB.Colors.activity(miles: (model.atlas.byDay[d.number]?.total ?? 0) / 1609.344)
                    Button { open(d); dismiss() } label: {
                        Text("\(n)").mbType(.label).foregroundStyle(isOn ? MB.Colors.onSelected : isKnown ? look.text : MB.Colors.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(isOn ? MB.Colors.selected : isKnown ? look.fill : .clear, in: RoundedRectangle(cornerRadius: MB.Radius.tag, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(d > model.today && !isKnown)
                    .accessibilityLabel(d.noon.formatted(Date.FormatStyle(timeZone: .gmt).month(.wide).day()) + (isKnown ? ", with travel" : ""))
                }
            }
            .padding(.horizontal, 14)
            Text("You traveled on the blue days.").mbType(.caption).foregroundStyle(MB.Colors.textSecondary).padding(.top, MB.Spacing.margin)
            Spacer(minLength: 0)
        }
        .milebookSheet()
        .presentationDetents([.height(560), .large])
    }

    private func chooser(_ text: String) -> some View {
        HStack(spacing: 4) { Text(text).mbType(.sectionTitle); Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)) }
            .foregroundStyle(MB.Colors.textPrimary).frame(minHeight: 44)
    }

    private func step(_ m: (year: Int, month: Int), _ by: Int) {
        let n = m.year * 12 + m.month - 1 + by
        month = (n / 12, n % 12 + 1)
    }
}
