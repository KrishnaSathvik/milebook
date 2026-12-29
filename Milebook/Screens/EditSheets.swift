import MilebookCore
import PhotosUI
import SwiftUI

/// A date or a time in bold, with a small calendar or clock. The iPhone's own picker lies over it.
struct DateValue: View {
    @Binding var date: Date
    let part: DatePickerComponents
    let zone: String
    var range: ClosedRange<Date> = Date(timeIntervalSince1970: -2_000_000_000)...Date(timeIntervalSinceNow: 86_400)

    var body: some View {
        HStack(spacing: 14) {
            if part.contains(.date) { value(Date.FormatStyle(timeZone: place).weekday(.abbreviated).month(.abbreviated).day().year(), part == .date ? "calendar" : nil, .date) }
            if part.contains(.hourAndMinute) { value(Date.FormatStyle(timeZone: place).hour().minute(), "clock", .hourAndMinute) }
        }
    }

    private var place: TimeZone { TimeZone(identifier: zone) ?? .current }

    private func value(_ style: Date.FormatStyle, _ symbol: String?, _ part: DatePickerComponents) -> some View {
        HStack(spacing: 9) {
            Text(date.formatted(style).replacingOccurrences(of: "\u{202F}", with: "\u{00A0}")).mbType(.rowTitle, maxLines: 1).monospacedDigit()
            if let symbol { Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(MB.Colors.textSecondary) }
        }
        .foregroundStyle(MB.Colors.textPrimary)
        .frame(minHeight: 44)
        .accessibilityHidden(true)
        .overlay(alignment: .trailing) {
            // Almost clear, so the text under it is what you see. A tap opens the calendar or the wheel.
            DatePicker(part == .date ? "Date" : "Time", selection: $date, in: range, displayedComponents: part).labelsHidden()
                .environment(\.timeZone, place)
                .tint(MB.Colors.accent)
                .opacity(0.02)
        }
        .contentShape(Rectangle())
    }
}

/// From, to, how and when. The way in between is worked out.
struct AddJourneySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var tripID: UUID?
    @State private var from: Place?
    @State private var to: Place?
    @State private var mode = TravelMode.car
    @State private var date: Date
    @State private var likely: LikelyRoute?
    @State private var isLooking = false
    @State private var picks: Side?
    @State private var addsFlight = false
    @State private var typed: Double?
    @State private var types = false
    @State private var number = ""

    private enum Side: String, Identifiable { case from, to; var id: String { rawValue } }

    init(tripID: UUID? = nil, day: Day? = nil) {
        self.tripID = tripID
        var c = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        if let p = day?.parts { (c.year, c.month, c.day) = (p.year, p.month, p.day) }
        c.hour = 8
        _date = State(initialValue: Calendar.current.date(from: c) ?? .now)
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetTop(title: "Add journey")
            ScrollView {
                VStack(spacing: 0) {
                    map
                    VStack(spacing: 0) {
                        ends.padding(.top, 19).padding(.bottom, 13)
                        ModeTiles(mode: .init(get: { mode }, set: { if $0 == .plane { addsFlight = true } else { mode = $0 } })).padding(.horizontal, -2).padding(.bottom, 10)
                        ValueRow(name: "Date") { DateValue(date: $date, part: .date, zone: zone) }
                        Hairline()
                        ValueRow(name: "Left at") { DateValue(date: $date, part: .hourAndMinute, zone: zone) }
                        Hairline()
                        result.padding(.top, 14)
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, MB.Spacing.margin)
                }
            }
            Button("Add journey") { save() }.buttonStyle(.main).disabled(from == nil || to == nil || likely == nil)
                .padding(.horizontal, MB.Spacing.margin).padding(.top, MB.Spacing.row).padding(.bottom, 22)
                .accessibilityIdentifier("save-journey")
        }
        .milebookSheet()
        .sheet(item: $picks) { side in PlacePicker(title: side == .from ? "Where from?" : "Where to?") { p in if side == .from { from = p } else { to = p } } }
        .sheet(isPresented: $addsFlight, onDismiss: { if didAddFlight { dismiss() } }) { AddFlightSheet(tripID: tripID, date: date) { didAddFlight = true } }
        .task(id: "\(from?.coordinate.hashValue ?? 0)\(to?.coordinate.hashValue ?? 0)\(mode)") { await look() }
        .alert("Distance", isPresented: $types) {
            TextField(model.text.unit == .miles ? "Miles" : "Kilometers", text: $number).keyboardType(.decimalPad)
            Button("Cancel", role: .cancel) {}
            Button("Use it") { typed = typedNumber(number).flatMap { $0 > 0 && $0 < 30_000 ? $0 * model.text.unit.meters : nil } }
        }
        .onAppear {
            #if DEBUG
            if AppSettings.shared.isTesting, UserDefaults.standard.bool(forKey: "mbFill"), from == nil {
                from = model.atlas.places.values.first { $0.name == "Denver" }
                to = model.atlas.places.values.first { $0.name == "Vail" }
                date = Day(year: 2026, month: 2, day: 14).start(in: "America/Denver").addingTimeInterval(8 * 3600)
            }
            #endif
        }
    }

    @State private var didAddFlight = false

    private var zone: String { from.map { Geography.shared.timeZone(at: $0.coordinate) } ?? TimeZone.current.identifier }

    @ViewBuilder private var map: some View {
        let stops = [from.map { MapStop(name: placeName($0), coordinate: $0.coordinate) }, to.map { MapStop(name: placeName($0), coordinate: $0.coordinate, isCurrent: true) }].compactMap { $0 }
        if stops.isEmpty {
            MB.Colors.fill.frame(height: 196).overlay {
                Text("Choose where you started and where you went.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            }
        } else {
            RouteMap(lines: likely.map { [MapLine(kind: .estimated, points: $0.points)] } ?? [], stops: stops, extras: .signs, summary: "The likely route.")
                .frame(height: 196).overlay(alignment: .bottom) { MapNote() }
        }
    }

    private var ends: some View {
        HStack(spacing: MB.Spacing.row) {
            VStack(spacing: 5) {
                Circle().stroke(MB.Colors.textPrimary, lineWidth: 2.4).frame(width: 12, height: 12)
                Path { $0.move(to: CGPoint(x: 1.5, y: 1.5)); $0.addLine(to: CGPoint(x: 1.5, y: 24)) }.stroke(MB.Colors.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [3.6, 6])).frame(width: 3, height: 25)
                Circle().fill(MB.Colors.selected).frame(width: 13, height: 13)
            }
            .accessibilityHidden(true)
            VStack(spacing: 0) {
                end("From", from, .from)
                Hairline()
                end("To", to, .to)
            }
            Button { (from, to) = (to, from) } label: { QuietIcon(symbol: "arrow.up.arrow.down", size: 37) }.buttonStyle(.plain).accessibilityLabel("Swap from and to")
        }
    }

    private func end(_ name: String, _ p: Place?, _ side: Side) -> some View {
        Button { picks = side } label: {
            HStack(spacing: MB.Spacing.row) {
                Text(name).mbType(.body).foregroundStyle(MB.Colors.textSecondary).frame(minWidth: 42, alignment: .leading)
                Text(p.map(full) ?? "Choose a place").mbType(.rowTitle).foregroundStyle(p == nil ? MB.Colors.accentText : MB.Colors.textPrimary).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("choose-\(side.rawValue)")
    }

    private func full(_ p: Place) -> String {
        guard p.kind == .city || p.kind == .airport else { return p.name }
        let region = p.country == "US" ? p.region.flatMap { Geography.shared.states.name($0) } : p.country.map(countryName)
        return region.map { "\(placeName(p)), \($0)" } ?? placeName(p)
    }

    @ViewBuilder private var result: some View {
        if let likely {
            HStack(alignment: .center, spacing: 24) {
                Text(model.text.short(typed ?? likely.meters)).mbType(.totalMiles).foregroundStyle(MB.Colors.textPrimary).fixedSize()
                VStack(alignment: .leading, spacing: 1) {
                    EstimatedTag(isBold: true)
                    Text(DateText.duration(likely.seconds) + (likely.by.map { " by \($0)" } ?? "")).mbType(.secondary, maxLines: 1).foregroundStyle(MB.Colors.textSecondary)
                }
                Spacer(minLength: 0)
                Button { number = ""; types = true } label: { Image(systemName: "pencil").font(.system(size: 17)).foregroundStyle(MB.Colors.textSecondary).frame(width: 44, height: 44) }.buttonStyle(.plain).accessibilityLabel("Enter another distance")
            }
        } else if isLooking { ProgressView().frame(height: 48) }
    }

    private func look() async {
        guard let from, let to else { likely = nil; return }
        (isLooking, typed) = (true, nil)
        let found = await LikelyRoute.find(from: from.coordinate, to: to.coordinate, mode: mode, online: model.connection.isOnline)
        if !Task.isCancelled { (likely, isLooking) = (found, false) }
    }

    private func save() {
        guard let from, let to, let likely else { return }
        let meters = typed ?? likely.meters, end = date.addingTimeInterval(likely.seconds), endZone = Geography.shared.timeZone(at: to.coordinate)
        let j = Journey(tripID: tripID, sourceID: AppModel.byHand.id, fromPlaceID: from.id, toPlaceID: to.id, mode: mode, startedAt: date, endedAt: end, timeZone: zone, endTimeZone: endZone == zone ? nil : endZone,
                        distance: DistanceSum(estimated: meters), movingTime: likely.seconds, regions: Geography.shared.states(along: likely.points))
        model.add([j], places: [from, to], routes: [j.id: [RoutePiece(isEstimated: true, points: likely.points)]])
        dismiss()
    }
}

extension AppModel {
    /// Saves journeys the person entered, with a visit at each end so the places count.
    func add(_ journeys: [Journey], places: [Place], routes: [UUID: [RoutePiece]], replacing old: Journey? = nil) {
        var visits: [Visit] = []
        for (n, j) in journeys.enumerated() {
            if n == 0, let from = j.fromPlaceID { visits.append(Visit(placeID: from, sourceID: Self.byHand.id, arrivedAt: j.startedAt, leftAt: j.startedAt, timeZone: j.timeZone)) }
            // Changing planes is not a visit.
            if let to = j.toPlaceID { visits.append(Visit(placeID: to, sourceID: Self.byHand.id, arrivedAt: j.endedAt, timeZone: j.endTimeZone ?? j.timeZone, onlyPassedThrough: n + 1 < journeys.count, arrivedBy: j.mode)) }
        }
        // A place the atlas already knows keeps what is known about it.
        let new = places.uniqued().filter { atlas.places[$0.id] == nil }, gone = old.map { visits_(madeWith: $0) } ?? []
        let isMine = old == nil || old!.sourceID == Self.byHand.id
        let saved = isMine ? visits : []
        // Somebody who adds to a trip decides what is in it, so Milebook doesn't put it together again.
        let trip = old == nil ? journeys.first?.tripID.flatMap { atlas.trip($0) }.map { t in var t = t; t.isAutomatic = false; return t } : nil
        perform { store in
            if let trip { try store.save(trips: [trip]) }
            try store.delete(visits: gone)
            try store.save(source: AppModel.byHand, places: new, visits: saved, journeys: journeys, routes: routes)
            try store.regroup()
        }
    }

    private func visits_(madeWith j: Journey) -> [UUID] { visits(madeWith: j).map(\.id) }
}

/// Two airports or more, a day, and that is a flight.
struct AddFlightSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var editing: Journey?
    var tripID: UUID?
    var added: (() -> Void)?
    @State private var stops: [Place?]
    @State private var date: Date
    @State private var arrival: Date?
    @State private var knowsTime: Bool
    @State private var number: String
    @State private var picks: Pick?
    @State private var isReady = false

    private struct Pick: Identifiable { var id: Int }

    init(editing: Journey? = nil, tripID: UUID? = nil, date: Date? = nil, added: (() -> Void)? = nil) {
        (self.editing, self.tripID, self.added) = (editing, tripID ?? editing?.tripID, added)
        _stops = State(initialValue: [nil, nil])
        _date = State(initialValue: editing?.startedAt ?? date ?? .now)
        _arrival = State(initialValue: editing?.endedAt)
        _knowsTime = State(initialValue: editing?.isTimeKnown ?? false)
        _number = State(initialValue: editing?.flightNumber ?? "")
    }

    var body: some View {
        let known = stops.compactMap { $0 }, path = known.count == stops.count ? known : []
        let meters = zip(path, path.dropFirst()).reduce(0) { $0 + Geo.distance($1.0.coordinate, $1.1.coordinate) }
        VStack(spacing: 0) {
            SheetTop(title: editing == nil ? "Add flight" : "Edit flight")
            ScrollView {
                VStack(spacing: 0) {
                    if known.isEmpty {
                        MB.Colors.fill.frame(height: 219).overlay { Text("Choose the airports.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary) }
                    } else {
                        RouteMap(lines: zip(path, path.dropFirst()).map { MapLine(kind: .estimated, points: Geo.shortestPath($0.coordinate, $1.coordinate)) },
                                 stops: known.enumerated().map { MapStop(name: stops.count > 2 ? $1.name : "", coordinate: $1.coordinate, isCurrent: $0 == known.count - 1 && known.count > 1) },
                                 sides: 36, extras: path.count == 2 ? .plane : [], summary: "The shortest route between the airports.")
                            .frame(height: 219).overlay(alignment: .bottom) { MapNote() }
                    }
                    VStack(spacing: 0) {
                        AirportPair(from: stops[0], to: stops[stops.count - 1], chooseFrom: { picks = Pick(id: 0) }, chooseTo: { picks = Pick(id: stops.count - 1) }).padding(.top, 10).padding(.bottom, 10)
                        ForEach(1..<max(stops.count - 1, 1), id: \.self) { i in
                            Hairline()
                            HStack {
                                Button { picks = Pick(id: i) } label: {
                                    HStack { Text("Connection").mbType(.body).foregroundStyle(MB.Colors.textSecondary); Spacer(); Text(stops[i].map { "\($0.name), \($0.city ?? "")" } ?? "Choose an airport").mbType(.rowTitle).foregroundStyle(stops[i] == nil ? MB.Colors.accentText : MB.Colors.textPrimary) }
                                }
                                .buttonStyle(.plain)
                                Button { stops.remove(at: i) } label: { Image(systemName: "minus.circle").font(.system(size: 18)).foregroundStyle(MB.Colors.textSecondary).frame(width: 40, height: 44) }.buttonStyle(.plain).accessibilityLabel("Remove this connection").padding(.trailing, -10)
                            }
                            .frame(minHeight: 48)
                        }
                        Hairline()
                        ValueRow(name: "Date") { DateValue(date: $date, part: .date, zone: zone(0)) }
                        Hairline()
                        ValueRow(name: "Left at") {
                            if knowsTime {
                                DateValue(date: $date, part: .hourAndMinute, zone: zone(0))
                            } else { Button("Optional") { knowsTime = true }.buttonStyle(.plain).mbType(.body).foregroundStyle(MB.Colors.textSecondary).frame(minHeight: 44) }
                        }
                        if knowsTime && stops.count == 2 {
                            Hairline()
                            ValueRow(name: "Arrived at") { DateValue(date: .init(get: { arrival ?? date.addingTimeInterval(seconds(meters)) }, set: { arrival = $0 }), part: [.date, .hourAndMinute], zone: zone(stops.count - 1)) }
                        }
                        Hairline()
                        ValueRow(name: "Flight number") {
                            TextField("Optional", text: $number, prompt: Text("Optional").foregroundStyle(MB.Colors.textSecondary)).multilineTextAlignment(.trailing).textInputAutocapitalization(.characters).autocorrectionDisabled().mbType(.body).foregroundStyle(MB.Colors.textPrimary)
                        }
                        Hairline()
                        if editing == nil {
                            Button { stops.insert(nil, at: stops.count - 1); picks = Pick(id: stops.count - 2) } label: {
                                HStack(spacing: 11) { Image(systemName: "plus").font(.system(size: 17, weight: .medium)); Text("Add a connection").mbType(.button); Spacer() }.foregroundStyle(MB.Colors.accentText).frame(minHeight: 48).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Hairline()
                        }
                        if meters > 0 {
                            HStack(alignment: .center, spacing: 34) {
                                Text(model.text.text(keepsRecording ? editing!.distance.total : meters)).mbType(.totalMiles).foregroundStyle(MB.Colors.textPrimary)
                                if !keepsRecording { VStack(alignment: .leading, spacing: 1) { EstimatedTag(isBold: true); Text("Shortest route").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary) } }
                                Spacer(minLength: 0)
                            }
                            .padding(.top, 14)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, MB.Spacing.margin)
                }
            }
            Button(editing == nil ? "Add flight" : "Save changes") { save() }.buttonStyle(.main).disabled(path.count < 2 || meters < 1000)
                .padding(.horizontal, MB.Spacing.margin).padding(.top, MB.Spacing.row).padding(.bottom, 22)
                .accessibilityIdentifier("save-flight")
        }
        .milebookSheet()
        .sheet(item: $picks) { p in AirportPicker { stops[p.id] = $0 } }
        // Another day or another hour moves the whole flight, not only its start.
        .onChange(of: date) { old, new in if isReady, let a = arrival { arrival = a.addingTimeInterval(new.timeIntervalSince(old)) } }
        .onAppear {
            guard !isReady else { return }
            isReady = true
            if let editing { stops = [model.atlas.place(editing.fromPlaceID), model.atlas.place(editing.toPlaceID)] }
            #if DEBUG
            if AppSettings.shared.isTesting, UserDefaults.standard.bool(forKey: "mbFill") {
                stops = ["SFO", "JFK"].map { Geography.shared.airport($0).map(AirportPicker.place) }
                date = Day(year: 2025, month: 3, day: 4).start(in: "America/Los_Angeles").addingTimeInterval(43_200)
            }
            #endif
        }
    }

    /// The path was recorded and the airports are still the same.
    private var keepsRecording: Bool {
        guard let editing, editing.distance.recorded > 0 else { return false }
        return stops.first??.id == editing.fromPlaceID && stops.last??.id == editing.toPlaceID
    }

    private func zone(_ i: Int) -> String { stops[i].map { Geography.shared.airport($0.name)?.timeZone ?? Geography.shared.timeZone(at: $0.coordinate) } ?? TimeZone.current.identifier }
    private func seconds(_ meters: Double) -> Double { meters / 230 + 1500 }

    private func save() {
        let places = stops.compactMap { $0 }
        guard places.count == stops.count else { return }
        var start = date
        if !knowsTime { start = Day(date, in: zone(0)).start(in: zone(0)).addingTimeInterval(43_200) }
        var journeys: [Journey] = [], routes: [UUID: [RoutePiece]] = [:]
        for (i, (a, b)) in zip(places, places.dropFirst()).enumerated() {
            let meters = Geo.distance(a.coordinate, b.coordinate), end = places.count == 2 && knowsTime ? max(arrival ?? start.addingTimeInterval(seconds(meters)), start.addingTimeInterval(600)) : start.addingTimeInterval(seconds(meters))
            var j = editing ?? Journey(sourceID: AppModel.byHand.id, mode: .plane, startedAt: start, endedAt: end, timeZone: zone(i), distance: .zero)
            (j.tripID, j.fromPlaceID, j.toPlaceID, j.mode, j.startedAt, j.endedAt) = (tripID, a.id, b.id, .plane, start, end)
            j.timeZone = zone(i)
            j.endTimeZone = zone(i + 1) == zone(i) ? nil : zone(i + 1)
            if !keepsRecording {
                j.distance = DistanceSum(estimated: meters)
                routes[j.id] = [RoutePiece(isEstimated: true, points: Geo.shortestPath(a.coordinate, b.coordinate))]
            }
            (j.movingTime, j.isTimeKnown, j.needsCheck) = (nil, knowsTime, false)
            j.flightNumber = i == 0 && !number.trimmingCharacters(in: .whitespaces).isEmpty ? number.trimmingCharacters(in: .whitespaces) : nil
            journeys.append(j)
            start = end.addingTimeInterval(5400)
        }
        model.add(journeys, places: places, routes: routes, replacing: editing)
        added?()
        dismiss()
    }
}

/// Airports by code, city or name.
struct AirportPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let choose: (Place) -> Void
    @State private var text = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(spacing: 0) {
            SheetTop(title: "Airport")
            SearchField(prompt: "City or code, like SEA", text: $text).focused($isTyping).padding(.horizontal, MB.Spacing.margin).padding(.bottom, 6)
            ScrollView {
                LazyVStack(spacing: 0) {
                    let hits = shown
                    if hits.isEmpty { Text("No airport found. Try the nearest large city.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.vertical, MB.Spacing.margin) }
                    ForEach(hits) { a in
                        Button { choose(known(a) ?? Self.place(a)); dismiss() } label: {
                            HStack(spacing: 14) {
                                Text(a.code).mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary).frame(width: 58, alignment: .leading)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(a.city).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                                    Text(a.name).mbType(.caption).foregroundStyle(MB.Colors.textSecondary).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: 60)
                        }
                        .buttonStyle(RowButtonStyle())
                        .accessibilityIdentifier("airport-\(a.code)")
                        Hairline()
                    }
                }
                .padding(.horizontal, 18)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .milebookSheet()
        .onAppear { isTyping = true }
    }

    /// Before anything is typed: the airports you use, then large ones.
    private var shown: [Geography.Airport] {
        guard text.trimmingCharacters(in: .whitespaces).isEmpty else { return Geography.shared.airports(matching: text) }
        return (model.atlas.counts.airports.prefix(8).compactMap { Geography.shared.airport($0.code) } + ["ATL", "LAX", "ORD", "DFW", "DEN", "JFK", "SFO", "SEA", "LHR", "CDG", "FRA", "HND", "DXB", "DEL", "HYD"].compactMap { Geography.shared.airport($0) }).uniquedByCode()
    }

    private func known(_ a: Geography.Airport) -> Place? { model.atlas.places.values.first { $0.kind == .airport && $0.name == a.code } }

    static func place(_ a: Geography.Airport) -> Place {
        Place(name: a.code, kind: .airport, coordinate: a.coordinate, city: a.city, region: a.region, country: a.country, reference: "airport:" + a.code)
    }
}

private extension Array where Element == Geography.Airport {
    func uniquedByCode() -> [Element] { var seen = Set<String>(); return filter { seen.insert($0.code).inserted } }
}

/// Changes what a journey is called, where it went, how and when.
struct EditJourneySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let journey: Journey
    @State private var mode: TravelMode
    @State private var start: Date
    @State private var end: Date
    @State private var from: Place?
    @State private var to: Place?
    @State private var meters: Double?
    /// The way between two other places than before.
    @State private var likely: LikelyRoute?
    @State private var isLooking = false
    @State private var number = ""
    @State private var types = false
    @State private var picks: Side?
    @State private var renames: Place?
    @State private var newName = ""
    @State private var splits = false
    @State private var isReady = false

    private enum Side: String, Identifiable { case from, to; var id: String { rawValue } }

    init(journey: Journey) {
        self.journey = journey
        _mode = State(initialValue: journey.mode)
        _start = State(initialValue: journey.startedAt)
        _end = State(initialValue: journey.endedAt)
    }

    var body: some View {
        let endZone = journey.endTimeZone ?? journey.timeZone
        VStack(spacing: 0) {
            SheetTop(title: "Edit journey")
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ModeTiles(mode: $mode).padding(.horizontal, -2).padding(.vertical, MB.Spacing.tight)
                    if !journey.isModeSure { Text("Milebook guessed this from your speed. Change it if it's wrong.").mbType(.caption).foregroundStyle(MB.Colors.textSecondary).padding(.bottom, 6) }
                    place("From", from, .from)
                    Hairline()
                    place("To", to, .to)
                    Hairline()
                    ValueRow(name: "Started") { DateValue(date: $start, part: [.date, .hourAndMinute], zone: journey.timeZone) }
                    Hairline()
                    ValueRow(name: "Ended") { DateValue(date: $end, part: [.date, .hourAndMinute], zone: endZone) }
                    if end < start { Text("It ends before it starts. Change one of the times.").mbType(.caption).foregroundStyle(MB.Colors.textPrimary).padding(.bottom, 6) }
                    Hairline()
                    Button { number = ""; types = true } label: {
                        ValueRow(name: "Distance") {
                            if isLooking { ProgressView() } else { Text(model.text.short(meters ?? journey.distance.total) + (meters != nil ? " estimated" : "")).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary) }
                            Image(systemName: "pencil").font(.system(size: 16)).foregroundStyle(MB.Colors.textSecondary)
                        }
                    }
                    .buttonStyle(.plain)
                    Hairline()
                    if !model.route(journey.id).isEmpty && journey.distance.total > 1500 && !journey.needsCheck {
                        Button { splits = true } label: { LinkRow(title: "Split journey", value: "Cut it in two") }.buttonStyle(RowButtonStyle()).accessibilityIdentifier("split-journey")
                        Hairline()
                    }
                }
                .padding(.horizontal, 18)
            }
            Button("Save changes") { save() }.buttonStyle(.main).disabled(end < start || isLooking)
                .padding(.horizontal, MB.Spacing.margin).padding(.top, MB.Spacing.row).padding(.bottom, 22).accessibilityIdentifier("save-changes")
        }
        .milebookSheet()
        .onAppear { if !isReady { (isReady, from, to) = (true, model.atlas.place(journey.fromPlaceID), model.atlas.place(journey.toPlaceID)) } }
        .task(id: "\(from?.id.uuidString ?? "")\(to?.id.uuidString ?? "")") { await look() }
        .sheet(item: $picks) { side in PlacePicker(title: side == .from ? "Where from?" : "Where to?") { if side == .from { from = $0 } else { to = $0 } } }
        .sheet(isPresented: $splits, onDismiss: { if model.atlas.journey(journey.id)?.distance != journey.distance { dismiss() } }) { SplitSheet(journey: journey) }
        .alert("Distance", isPresented: $types) {
            TextField(model.text.unit == .miles ? "Miles" : "Kilometers", text: $number).keyboardType(.decimalPad)
            Button("Cancel", role: .cancel) {}
            Button("Use it") { meters = typedNumber(number).flatMap { $0 > 0 && $0 < 30_000 ? $0 * model.text.unit.meters : nil } }
        } message: { Text("A distance you enter is shown as estimated.") }
        .alert("Name this place", isPresented: .init(get: { renames != nil }, set: { if !$0 { renames = nil } })) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                guard var p = renames, !newName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                (p.name, p.isNameGuessed) = (newName.trimmingCharacters(in: .whitespaces), false)
                if from?.id == p.id { from = p }
                if to?.id == p.id { to = p }
                let named = p
                model.perform { try $0.save(places: [named]) }
            }
        } message: { Text("It gets this name in every journey.") }
    }

    private func place(_ name: String, _ p: Place?, _ side: Side) -> some View {
        Menu {
            if let p, p.kind != .airport {
                Button("Rename \(p.name)", systemImage: "pencil") { newName = p.isNameGuessed ? "" : p.name; renames = p }
                Button(p.isPrivate ? "Not a private place" : "Make it a private place", systemImage: p.isPrivate ? "lock.open" : "lock") {
                    var q = p
                    q.isPrivate.toggle()
                    if side == .from { from = q } else { to = q }
                    let changed = q
                    model.perform { try $0.save(places: [changed]) }
                }
            }
            Button("Choose another place", systemImage: "magnifyingglass") { picks = side }
        } label: {
            ValueRow(name: name) {
                if p?.isPrivate == true { Image(systemName: "lock").font(.system(size: 13)).foregroundStyle(MB.Colors.textSecondary) }
                Text(p.map(placeName) ?? "Not known").mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(MB.Colors.textSecondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("edit-\(side.rawValue)")
    }

    /// Another place that is far from the one before needs another way, and other miles.
    private func look() async {
        guard isReady, let from, let to else { return }
        func isFar(_ p: Place, _ old: UUID?) -> Bool { p.id != old && model.atlas.place(old).map { Geo.quickDistance($0.coordinate, p.coordinate) > 1000 } ?? true }
        guard isFar(from, journey.fromPlaceID) || isFar(to, journey.toPlaceID) else {
            if likely != nil { (likely, meters) = (nil, nil) }
            return
        }
        isLooking = true
        let found = await LikelyRoute.find(from: from.coordinate, to: to.coordinate, mode: mode, online: model.connection.isOnline)
        if !Task.isCancelled { (likely, meters, isLooking) = (found, found.meters, false) }
    }

    private func save() {
        var j = journey
        if mode != j.mode { (j.mode, j.isModeSure) = (mode, true) }
        if start != j.startedAt || end != j.endedAt { (j.startedAt, j.endedAt, j.movingTime, j.isTimeKnown) = (start, end, nil, true) }
        (j.fromPlaceID, j.toPlaceID) = (from?.id, to?.id)
        if let meters { j.originalMeters = j.originalMeters ?? j.distance.total; j.distance = DistanceSum(estimated: meters) }
        var routes: [UUID: [RoutePiece]] = [:]
        if let likely {
            routes[j.id] = [RoutePiece(isEstimated: true, points: likely.points)]
            (j.stops, j.regions) = ([], Geography.shared.states(along: likely.points))
        }
        let way = routes
        let changed = j, new = [from, to].compactMap { $0 }.filter { model.atlas.places[$0.id] == nil }
        if journey.sourceID == AppModel.byHand.id {
            // Its visits move along with it.
            model.add([changed], places: [from, to].compactMap { $0 }, routes: way, replacing: journey)
        } else { model.perform { try $0.save(places: new, journeys: [changed], routes: way); try $0.regroup() } }
        dismiss()
    }
}

/// Cuts one drive in two at a stop.
struct SplitSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let journey: Journey
    @State private var share = 0.5
    @State private var profile: ElevationProfile?
    @State private var isReady = false

    var body: some View {
        let route = model.route(journey.id), walk = RouteWalk(route), spot = walk.point(at: share), here = place(spot)
        let halves = journey.split(at: share, place: here, route: route)
        let from = model.atlas.place(journey.fromPlaceID), to = model.atlas.place(journey.toPlaceID)
        VStack(spacing: 0) {
            SheetTop(title: "Split journey")
            ScrollView {
                VStack(spacing: 0) {
                    RouteMap(lines: route.lines(), stops: [from.map { MapStop(name: placeName($0), coordinate: $0.coordinate) }, to.map { MapStop(name: placeName($0), coordinate: $0.coordinate) },
                                                           spot.map { MapStop(name: here.name, coordinate: $0) }].compactMap { $0 },
                             base: mapBase(route), lineWidth: MB.RouteWidth.journey, extras: .signs, progress: share, current: spot, summary: "The journey, cut at \(here.name).")
                        .frame(height: 226)
                        .overlay(alignment: .bottom) { MapNote() }
                    VStack(spacing: 0) {
                        if let profile {
                            ElevationChart(profile: profile, share: share, isSplit: true, hasOrangeLine: true, hasHandle: true, paleColor: MB.Colors.activity2) { share = limited($0) } ended: { snap() }.frame(height: 92)
                        } else {
                            Slider(value: .init(get: { share }, set: { share = limited($0) }), onEditingChanged: { if !$0 { snap() } }).tint(MB.Colors.accent).frame(height: 92)
                        }
                        times
                        Hairline().padding(.top, 12)
                        half(from.map(placeName) ?? "Start", here.name, halves.first, MB.Colors.accent)
                        Hairline()
                        half(here.name, to.map(placeName) ?? "End", halves.second, MB.Colors.activity2)
                    }
                    .padding(.horizontal, 18).padding(.top, 18)
                }
            }
            Button("Split here") {
                model.perform { try $0.save(places: [here], journeys: [halves.first, halves.second], routes: [halves.first.id: halves.firstRoute, halves.second.id: halves.secondRoute]); try $0.regroup() }
                dismiss()
            }
            .buttonStyle(.main)
            .padding(.horizontal, MB.Spacing.margin).padding(.top, MB.Spacing.row).padding(.bottom, 22)
            .accessibilityIdentifier("split-here")
        }
        .milebookSheet()
        .task { profile = await model.profile(journey) }
        .onAppear {
            guard !isReady else { return }
            isReady = true
            // The longest stop is the likely place to cut.
            if let s = journey.stops.max(by: { $0.leftAt.timeIntervalSince($0.arrivedAt) < $1.leftAt.timeIntervalSince($1.arrivedAt) }), journey.distance.total > 0 { share = limited(s.along / journey.distance.total) }
        }
    }

    private func limited(_ x: Double) -> Double { min(max(x, 0.02), 0.98) }

    /// Close to a stop, the cut goes to the stop.
    private func snap() {
        guard journey.distance.total > 0, let s = journey.stops.map({ $0.along / journey.distance.total }).min(by: { abs($0 - share) < abs($1 - share) }), abs(s - share) < 0.02 else { return }
        withAnimation(.easeOut(duration: 0.15)) { share = limited(s) }
    }

    private func place(_ c: Coordinate?) -> Place {
        let c = c ?? Coordinate(0, 0)
        if let s = journey.stops.min(by: { Geo.quickDistance($0.coordinate, c) < Geo.quickDistance($1.coordinate, c) }), Geo.quickDistance(s.coordinate, c) < 1500 { return named(s.name, s.coordinate) }
        return named(Geography.shared.city(at: c)?.name ?? "This spot", c)
    }

    private func named(_ name: String, _ c: Coordinate) -> Place {
        let at = Geography.shared.address(of: c)
        return Place(id: id, name: name, kind: .stop, coordinate: c, city: at.city, region: at.region, country: at.country, park: Geography.shared.parks.area(at: c)?.code)
    }

    @State private var id = UUID()

    private var times: some View {
        let j = journey, zone = j.timeZone, middle = DateText.time(j.time(at: share), timeZone: zone)
        return GeometryReader { space in
            HStack { Text(DateText.time(j.startedAt, timeZone: zone)); Spacer(); Text(DateText.time(j.endedAt, timeZone: j.endTimeZone ?? zone)) }.foregroundStyle(MB.Colors.textSecondary)
            Text(middle).fontWeight(.bold).monospacedDigit().foregroundStyle(MB.Colors.textPrimary)
                .padding(.horizontal, 6).background(MB.Colors.background)
                .fixedSize()
                .position(x: min(max(space.size.width * share, 34), space.size.width - 34), y: space.size.height / 2)
        }
        .mbType(.caption, maxLines: 1)
        .frame(height: 20).padding(.top, 7)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func half(_ a: String, _ b: String, _ j: Journey, _ color: Color) -> some View {
        HStack(spacing: 16) {
            Capsule().fill(color).frame(width: 6, height: 70)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 9) { Text(a); Image(systemName: "arrow.right").font(.system(size: 14)).foregroundStyle(MB.Colors.textSecondary); Text(b) }.mbType(.rowTitle, maxLines: 1).foregroundStyle(MB.Colors.textPrimary)
                HStack(alignment: .lastTextBaseline) {
                    Text(model.text.short(j.distance.total)).mbType(.sheetTitle, maxLines: 1).monospacedDigit().foregroundStyle(MB.Colors.textPrimary)
                    Spacer()
                    Text(DateText.duration(j.travelTime)).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                }
            }
        }
        .padding(.vertical, 17)
        .accessibilityElement(children: .combine)
    }
}

/// Name, days and journeys of a trip.
struct EditTripSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let tripID: UUID
    /// Called after the trip is gone.
    let removed: () -> Void
    @State private var name = ""
    @State private var start = Date.now
    @State private var end = Date.now
    @State private var order: [Journey] = []
    @State private var adds = false
    @State private var asks = false
    @State private var isReady = false
    @State private var dragged: (id: UUID, offset: CGFloat)?
    @FocusState private var isTyping: Bool
    private static let rowHeight: CGFloat = 43.5

    var body: some View {
        VStack(spacing: 0) {
            SheetTop(title: "Edit trip")
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    map.padding(.horizontal, -2)
                    ValueRow(name: "Name") {
                        TextField("Trip name", text: $name).multilineTextAlignment(.trailing).focused($isTyping).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary).submitLabel(.done).accessibilityIdentifier("trip-name")
                        Button { isTyping = true } label: { Image(systemName: "pencil").font(.system(size: 17)).foregroundStyle(MB.Colors.textSecondary) }.buttonStyle(.plain).accessibilityHidden(true)
                    }
                    .padding(.top, 6)
                    Hairline()
                    ValueRow(name: "Starts") { DateValue(date: $start, part: .date, zone: "GMT") }
                    Hairline()
                    ValueRow(name: "Ends") { DateValue(date: $end, part: .date, zone: "GMT") }
                    Hairline()
                    if end < start { Text("The last day is before the first day.").mbType(.caption).foregroundStyle(MB.Colors.textPrimary).padding(.top, 6) }
                    else if hasOtherDays { Text("Journeys on these days belong to the trip. The others stay in your travels, outside of it.").mbType(.caption).foregroundStyle(MB.Colors.textSecondary).padding(.vertical, 6) }
                    HStack(alignment: .firstTextBaseline) {
                        Text(order.count == 1 ? "1 journey" : "\(order.count) journeys").mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary)
                        Spacer()
                        Button("Add journey") { adds = true }.buttonStyle(.link)
                    }
                    .padding(.top, 5)
                    Hairline()
                    ForEach(order) { j in row(j) }
                    Button("Remove this trip, keep its journeys") { asks = true }.buttonStyle(.link).padding(.top, MB.Spacing.row)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, MB.Spacing.margin)
            }
            .scrollDisabled(dragged != nil)
            Button("Save changes") { save() }.buttonStyle(.main).disabled(end < start || name.trimmingCharacters(in: .whitespaces).isEmpty)
                .padding(.horizontal, MB.Spacing.margin).padding(.top, MB.Spacing.row).padding(.bottom, 22).accessibilityIdentifier("save-trip")
        }
        .milebookSheet()
        .onAppear(perform: read)
        .onChange(of: model.atlas.journeys.count) { order = model.atlas.journeys(in: tripID) }
        .sheet(isPresented: $adds) { AddJourneySheet(tripID: tripID, day: model.atlas.detail(tripID)?.lastDay) }
        .confirmationDialog("Remove this trip?", isPresented: $asks, titleVisibility: .visible) {
            Button("Remove the trip", role: .destructive) { remove() }
            Button("Keep it", role: .cancel) {}
        } message: { Text("The journeys and their miles stay. They are just no longer grouped as a trip.") }
    }

    @ViewBuilder private var map: some View {
        let lines = model.trip(tripID)?.route.lines() ?? []
        if !lines.isEmpty {
            RoutePicture(lines: lines, stops: [lines.last?.points.last].compactMap { $0 }, endsOrange: true, sides: 26)
                .frame(height: 132)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.photo, style: .continuous))
        }
    }

    private func row(_ j: Journey) -> some View {
        let isDragged = dragged?.id == j.id, from = model.atlas.place(j.fromPlaceID), to = model.atlas.place(j.toPlaceID)
        return HStack(spacing: 7) {
            Grip().frame(width: 10, height: 17).padding(.trailing, 2).padding(.vertical, 12).contentShape(Rectangle().inset(by: -8))
                .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global).onChanged { drag(j, $0.translation.height) }.onEnded { _ in drop() })
                .accessibilityHidden(true)
            ModeIcon(mode: j.mode, width: 21).foregroundStyle(MB.Colors.textPrimary)
            if let from, let to {
                HStack(spacing: 3) { Text(placeName(from)); Image(systemName: "arrow.right").font(.system(size: 9)).foregroundStyle(MB.Colors.textSecondary); Text(placeName(to)) }.mbType(.legTitle, maxLines: 1).foregroundStyle(MB.Colors.textPrimary)
            } else { Text(model.atlas.title(j)).mbType(.legTitle, maxLines: 1).foregroundStyle(MB.Colors.textPrimary) }
            Spacer(minLength: 4)
            Text(model.text.short(j.distance.total)).mbType(.label, maxLines: 1).foregroundStyle(MB.Colors.textSecondary).fixedSize()
        }
        .padding(.leading, -3)
        .frame(height: Self.rowHeight - 1)
        .overlay(alignment: .bottom) { Hairline() }
        .background(MB.Colors.background)
        .offset(y: isDragged ? dragged!.offset : 0)
        .zIndex(isDragged ? 1 : 0)
        .shadow(color: .black.opacity(isDragged ? 0.14 : 0), radius: 8)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Move up") { shift(j, -1) }
        .accessibilityAction(named: "Move down") { shift(j, 1) }
    }

    private func drag(_ j: Journey, _ moved: CGFloat) {
        guard let i = order.firstIndex(where: { $0.id == j.id }) else { return }
        if dragged == nil { dragStart = i }
        let target = min(max(dragStart + Int((moved / Self.rowHeight).rounded()), 0), order.count - 1)
        if target != i { withAnimation(.easeOut(duration: 0.15)) { order.move(fromOffsets: [i], toOffset: target > i ? target + 1 : target) } }
        dragged = (j.id, moved - CGFloat(target - dragStart) * Self.rowHeight)
    }

    @State private var dragStart = 0

    private func drop() { withAnimation(.easeOut(duration: 0.15)) { dragged = nil } }

    private func shift(_ j: Journey, _ by: Int) {
        guard let i = order.firstIndex(where: { $0.id == j.id }), order.indices.contains(i + by) else { return }
        order.swapAt(i, i + by)
    }

    private var hasOtherDays: Bool {
        guard isReady, let d = model.atlas.detail(tripID) else { return false }
        return Day(start, in: "GMT") != d.firstDay || Day(end, in: "GMT") != d.lastDay
    }

    private func read() {
        guard !isReady, let d = model.atlas.detail(tripID) else { return }
        isReady = true
        (name, order) = (d.trip.name, d.legs.map(\.journey))
        // Days are picked on a clock in Greenwich, so they stay the days they are.
        (start, end) = (d.firstDay?.noon ?? .now, d.lastDay?.noon ?? .now)
    }

    private func save() {
        guard var trip = model.atlas.trip(tripID) else { return }
        let atlas = model.atlas, old = atlas.journeys(in: tripID), first = Day(start, in: "GMT"), last = Day(end, in: "GMT")
        let oldFirst = atlas.detail(tripID)?.firstDay, oldLast = atlas.detail(tripID)?.lastDay
        trip.name = name.trimmingCharacters(in: .whitespaces)
        var changed: [Journey] = []
        if order.map(\.id) != old.map(\.id), order.count == old.count {
            // The first journey in the list takes the first time, the second the second, and so on.
            for (j, slot) in zip(order, old) where j.id != slot.id {
                var moved = j
                let length = j.endedAt.timeIntervalSince(j.startedAt)
                (moved.startedAt, moved.endedAt) = (slot.startedAt, slot.startedAt.addingTimeInterval(length))
                moved.stops = j.stops.map { var s = $0; let by = slot.startedAt.timeIntervalSince(j.startedAt); s.arrivedAt += by; s.leftAt += by; return s }
                changed.append(moved)
            }
        }
        if first != oldFirst || last != oldLast {
            // Journeys between the two days belong to the trip, the others don't.
            for j in atlas.journeys where !changed.contains(where: { $0.id == j.id }) {
                let isIn = j.day >= first && j.day <= last
                if j.tripID == tripID && !isIn { var j = j; j.tripID = nil; changed.append(j) }
                if j.tripID == nil && isIn && !j.leftOut { var j = j; j.tripID = tripID; changed.append(j) }
            }
        }
        // From now on the trip is the person's own, and Milebook doesn't put it together again.
        trip.isAutomatic = false
        let kept = trip, moved = changed
        model.perform { try $0.save(trips: [kept], journeys: moved) }
        dismiss()
    }

    private func remove() {
        let id = tripID
        model.perform { try $0.removeTrip(id) }
        dismiss()
        removed()
    }
}

/// Six dots to hold on to.
private struct Grip: View {
    var body: some View {
        Canvas { context, size in
            for x in [1.7, size.width - 1.7] { for y in [1.7, size.height / 2, size.height - 1.7] { context.fill(Path(ellipseIn: CGRect(x: x - 1.6, y: y - 1.6, width: 3.2, height: 3.2)), with: .color(MB.Colors.textSecondary)) } }
        }
    }
}
