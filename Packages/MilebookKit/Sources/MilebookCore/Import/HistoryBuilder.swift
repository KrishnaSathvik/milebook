import Foundation

/// What an import found, for the screen that shows it.
public struct ImportReport: Hashable, Codable, Sendable {
    public var journeys = 0
    public var visits = 0
    /// Journeys that were already in the atlas.
    public var alreadyHere = 0
    /// Distances in the file that were wrong and were measured again along the route.
    public var corrected = 0
    /// Single locations that jumped somewhere impossible and were left out of a route.
    public var jumpsRemoved = 0
    public var needsCheck = 0
    public var unreadable = 0
    public var distance = DistanceSum.zero
    public var firstDay: Day?
    public var lastDay: Day?

    public init() {}
}

/// New records, ready to be saved.
public struct ImportResult: Sendable {
    public var places: [Place] = []
    public var visits: [Visit] = []
    public var journeys: [Journey] = []
    public var routes: [UUID: [RoutePiece]] = [:]
    /// Stays that were already in the atlas and turned out to be longer.
    public var longerVisits: [Visit] = []
    /// Gaps that waited for a check, and that a real journey now explains.
    public var filledGaps: [UUID] = []
    public var report = ImportReport()

    public init() {}
}

/// Turns what a file says into journeys, visits and distances that can be trusted, or marks them for a check.
/// The same file always gives the same answer.
public struct HistoryBuilder {
    private let geography: Geography
    private let source: Source
    private var book: PlaceBook
    private let known: [Journey]
    private let knownRoutes: (UUID) -> (Coordinate, Coordinate)?
    private let knownVisits: [Visit]
    /// What kind of source each known journey is from.
    private let kinds: [UUID: Source.Kind]
    /// Times of journeys the person deleted. A file that still has them doesn't bring them back.
    private let deleted: [DateInterval]

    /// - Parameters:
    ///   - journeys: What is already in the atlas, so nothing is counted twice.
    public init(source: Source, places: [Place] = [], journeys: [Journey] = [], visits: [Visit] = [], sources: [Source] = [], deleted: [DateInterval] = [], geography: Geography = .shared) {
        self.source = source
        self.geography = geography
        book = PlaceBook(places, geography)
        known = journeys.sorted { $0.startedAt < $1.startedAt }
        knownVisits = visits.sorted { $0.arrivedAt < $1.arrivedAt }
        kinds = Dictionary(sources.map { ($0.id, $0.kind) }, uniquingKeysWith: { a, _ in a })
        self.deleted = source.kind == .recordedHere ? [] : deleted.sorted { $0.start < $1.start }
        let byID = Dictionary(places.map { ($0.id, $0.coordinate) }, uniquingKeysWith: { a, _ in a })
        let ends = Dictionary(journeys.compactMap { j -> (UUID, (Coordinate, Coordinate))? in
            guard let a = j.fromPlaceID.flatMap({ byID[$0] }), let b = j.toPlaceID.flatMap({ byID[$0] }) else { return nil }
            return (j.id, (a, b))
        }, uniquingKeysWith: { a, _ in a })
        knownRoutes = { ends[$0] }
    }

    public mutating func build(_ raw: RawHistory, now: Date = .now, progress: (Double) -> Void = { _ in }) -> ImportResult {
        var result = ImportResult()
        result.report.unreadable = raw.unreadable
        let earliest = Date(timeIntervalSince1970: 0), latest = now.addingTimeInterval(86_400)
        func isReal(_ a: Date, _ b: Date) -> Bool { a > earliest && b < latest && b >= a }

        let samples = raw.samples.filter { isReal($0.time, $0.time) }.sorted { $0.time < $1.time }
        var movements = raw.movements.filter { isReal($0.start, $0.end) }
        var visits = raw.visits.filter { isReal($0.start, $0.end) && $0.coordinate.isUsable }
        attach(samples, to: &movements)
        let extra = Segments(leftOver(samples, movements, visits))
        movements += extra.movements
        visits += extra.visits
        movements.sort { ($0.start, $0.end) < ($1.start, $1.end) }
        visits.sort { ($0.start, $0.end) < ($1.start, $1.end) }
        progress(0.15)

        // Visits first: they give the journeys their ends.
        var saved: [(raw: RawVisit, visit: Visit)] = [], longer: [UUID: Visit] = [:]
        for v in visits {
            // Canceled: nobody uses the result.
            if Task.isCancelled { return result }
            let place = book.place(at: v.coordinate, reference: v.reference, name: v.name, isHome: v.isHome, isWork: v.isWork)
            if let last = saved.last, last.visit.placeID == place.id, v.start <= last.raw.end.addingTimeInterval(120) {
                // The same stay in two pieces, or in two files.
                if v.end > last.raw.end {
                    saved[saved.count - 1].raw.end = v.end
                    saved[saved.count - 1].visit.leftAt = v.end
                }
                continue
            }
            if let i = known(v, place) {
                // A newer file can know that a stay went on after the older one ended.
                var k = longer[knownVisits[i].id] ?? knownVisits[i]
                let isByHand = k.sourceID.flatMap { kinds[$0] } == .byHand, isPhoto = k.sourceID.flatMap { kinds[$0] } == .photos
                let from = isByHand ? k.arrivedAt : min(k.arrivedAt, v.start), to = max(k.leftAt ?? k.arrivedAt, v.end)
                if k.arrivedAt.timeIntervalSince(from) > 600 || to.timeIntervalSince(k.leftAt ?? k.arrivedAt) > 600 {
                    (k.arrivedAt, k.leftAt) = (from, to)
                    // The photo only showed one moment of a stay that this file knows whole.
                    if isPhoto, source.kind != .photos { k.sourceID = source.id }
                    longer[k.id] = k
                }
                continue
            }
            let zone = geography.timeZone(at: v.coordinate)
            saved.append((v, Visit(placeID: place.id, sourceID: source.id, arrivedAt: v.start, leftAt: v.end, timeZone: zone)))
        }
        progress(0.35)

        var journeys: [Journey] = []
        for (index, m) in movements.enumerated() {
            if Task.isCancelled { return result }
            if index % 200 == 0 { progress(0.35 + 0.5 * Double(index) / Double(max(movements.count, 1))) }
            guard var (journey, pieces) = journey(m, saved, &result.report) else { continue }
            if wasDeleted(m.start, m.end) { result.report.alreadyHere += 1; continue }
            switch twin(of: journey, among: journeys) {
            case .same: result.report.alreadyHere += 1; continue
            case .other(let id):
                (journey.needsCheck, journey.checkReason, journey.duplicateOf) = (true, .duplicate, id)
            case .none: break
            }
            pieces = pieces.map { RoutePiece(isEstimated: $0.isEstimated, points: $0.points.simplified(8)) }
            journeys.append(journey)
            result.routes[journey.id] = pieces
        }
        if !raw.isRouteFile {
            journeys = joinStops(journeys, &result.routes)
            // Photos show where someone was, and between two of them anything can have happened.
            if source.kind != .photos { journeys += missing(between: saved.map(\.visit), and: journeys, &result.routes) }
            journeys.sort { $0.startedAt < $1.startedAt }
        }
        progress(0.92)

        result.filledGaps = filledGaps(by: journeys)
        result.visits = settle(saved.map(\.visit), journeys)
        result.longerVisits = settle(longer.values.sorted { $0.arrivedAt < $1.arrivedAt }, journeys)
        result.journeys = journeys
        result.places = book.changed
        result.report.visits = result.visits.count
        result.report.journeys = journeys.count
        result.report.needsCheck = journeys.count { $0.needsCheck }
        result.report.distance = journeys.reduce(.zero) { $0 + $1.counted }
        let days = journeys.map(\.day) + result.visits.map { Day($0.arrivedAt, in: $0.timeZone) }
        (result.report.firstDay, result.report.lastDay) = (days.min(), days.max())
        progress(1)
        return result
    }

    // MARK: Samples

    /// Newer files keep samples apart from the movements they belong to.
    private func attach(_ samples: [Sample], to movements: inout [RawMovement]) {
        guard !samples.isEmpty else { return }
        for i in movements.indices where movements[i].path.count < 2 {
            let from = movements[i].start.addingTimeInterval(-30), to = movements[i].end.addingTimeInterval(30)
            var at = samples.lowerBound { $0.time >= from }
            var path: [Sample] = []
            while at < samples.count, samples[at].time <= to { path.append(samples[at]); at += 1 }
            movements[i].path = path
        }
    }

    /// Samples from times that no visit and no movement explains.
    private func leftOver(_ samples: [Sample], _ movements: [RawMovement], _ visits: [RawVisit]) -> [Sample] {
        let busy = (movements.map { ($0.start, $0.end) } + visits.map { ($0.start, $0.end) }).sorted { $0.0 < $1.0 }
        guard !busy.isEmpty else { return samples }
        var result: [Sample] = [], at = 0, until = Date.distantPast
        for s in samples {
            while at < busy.count, busy[at].0 <= s.time.addingTimeInterval(300) { until = max(until, busy[at].1); at += 1 }
            if s.time > until.addingTimeInterval(300) { result.append(s) }
        }
        return result
    }

    // MARK: One journey

    private mutating func journey(_ m: RawMovement, _ visits: [(raw: RawVisit, visit: Visit)], _ report: inout ImportReport) -> (Journey, [RoutePiece])? {
        var path = m.path
        if let from = m.from, path.first.map({ Geo.quickDistance($0.coordinate, from) > 15 }) ?? true { path.insert(Sample(m.start, from), at: 0) }
        if let to = m.to, path.last.map({ Geo.quickDistance($0.coordinate, to) > 15 }) ?? true { path.append(Sample(m.end, to)) }
        var mode = m.mode, isSure = m.isModeSure
        // Any speed is allowed at first, or a flight marked as a drive would lose all of its samples.
        var clean = CleanPath(path, mode: .unknown)
        guard clean.samples.count > 1, let first = clean.samples.first, let last = clean.samples.last else { return nil }
        let straight = Geo.distance(first.coordinate, last.coordinate)
        let seconds = m.end.timeIntervalSince(m.start)

        if mode == .unknown {
            let guess = ModeGuess(clean.samples)
            (mode, isSure) = (guess.mode, guess.isSure)
        }
        if mode != .plane, straight > 300_000, seconds > 0, straight / seconds > 75 {
            // Nothing on the ground covers that much land that fast.
            (mode, isSure) = (.plane, straight / seconds > 125)
        }
        if mode != .plane { clean = CleanPath(path, mode: mode) }
        report.jumpsRemoved += clean.jumps.count

        var pieces = clean.pieces(mode: mode)
        var recorded = pieces.filter { !$0.isEstimated }.reduce(0) { $0 + $1.meters }
        var estimated = pieces.filter(\.isEstimated).reduce(0) { $0 + $1.meters * mode.detour }
        // Two ends and nothing in between is not a recording, however short.
        if clean.samples.count == 2, m.path.count < 2 || straight > 500 {
            let isFar = mode == .plane
            pieces = [RoutePiece(isEstimated: true, points: isFar ? Geo.shortestPath(first.coordinate, last.coordinate) : [first.coordinate, last.coordinate])]
            recorded = 0
            estimated = straight * mode.detour
            // The file's own number is better than a straight line, as long as it could be true.
            if let said = m.meters, mode != .plane, said >= straight * 0.98, said <= max(straight * 2.5, straight + 3000) { estimated = said }
        }
        let total = recorded + estimated
        guard total > 60 else { return nil } // standing still

        let start = place(first.coordinate, near: m.start, visits, mode, isEnd: false)
        let end = place(last.coordinate, near: m.end, visits, mode, isEnd: true)
        let zone = geography.timeZone(at: first.coordinate), endZone = straight > 50_000 ? geography.timeZone(at: last.coordinate) : zone
        var j = Journey(sourceID: source.id, fromPlaceID: start.id, toPlaceID: end.id, mode: mode, startedAt: m.start, endedAt: m.end,
                        timeZone: zone, endTimeZone: endZone == zone ? nil : endZone, distance: DistanceSum(recorded: recorded, estimated: estimated),
                        movingTime: clean.samples.count > 4 ? min(clean.movingTime, max(seconds, 60)) : nil, isModeSure: isSure, name: m.name)

        // Miles that can't be right. Small mistakes are fixed along the route without asking; large ones are shown.
        if let said = m.meters, said > total * 1.6, said - total > 3000 {
            report.corrected += 1
            j.originalMeters = said
            if said - total > 80_000 {
                (j.needsCheck, j.checkReason) = (true, .distance)
                j.checkDetail = clean.jumps.first.map { jump in
                    let away = geography.city(at: jump.coordinate)?.name
                    return away.map { "For a moment your phone thought it was in \($0), so the recorded miles are too high." }
                } ?? "Your file has far more miles than the way between these places."
            }
        }
        if !j.needsCheck, seconds > 0, total / seconds > mode.topSpeed * 1.15, total > 5000 {
            (j.needsCheck, j.checkReason, j.checkDetail) = (true, .distance, "Nobody travels this far in so little time, so the distance or the times are wrong.")
            j.originalMeters = m.meters ?? total
        }
        if ![.plane, .boat].contains(mode) { j.regions = regions(clean.samples.map(\.coordinate), start, end) }
        return (j, pieces)
    }

    private func regions(_ line: [Coordinate], _ a: Place, _ b: Place) -> [String] {
        let ends = [a, b].compactMap { $0.country == "US" ? $0.region.map { "US-" + $0 } : nil }
        // Inside one state and short: no need to look at the way.
        if Set(ends).count <= 1, Geo.quickDistance(a.coordinate, b.coordinate) < 15_000 { return Array(Set(ends)) }
        var all = geography.states(along: line)
        for e in ends where !all.contains(e) { all.append(e) }
        return all
    }

    private mutating func place(_ c: Coordinate, near time: Date, _ visits: [(raw: RawVisit, visit: Visit)], _ mode: TravelMode, isEnd: Bool) -> Place {
        if mode == .plane, let airport = geography.airport(near: c, within: 9000) { return book.airport(airport) }
        // The visit that ended just before, or the one that began just after.
        let at = visits.lowerBound { $0.raw.start >= time.addingTimeInterval(-900) }
        for i in (isEnd ? [at, at + 1, at - 1] : [at - 1, at, at - 2]) where visits.indices.contains(i) {
            let v = visits[i].raw
            let gap = isEnd ? v.start.timeIntervalSince(time) : time.timeIntervalSince(v.end)
            if abs(gap) < 1800, Geo.quickDistance(v.coordinate, c) < 800, let place = book[visits[i].visit.placeID] { return place }
        }
        return book.place(at: c, reference: nil, name: nil, isHome: false, isWork: false)
    }

    // MARK: The same journey twice

    private enum Twin { case none, same, other(UUID) }

    private func twin(of j: Journey, among new: [Journey]) -> Twin {
        let from = j.fromPlaceID.flatMap { book[$0]?.coordinate }, to = j.toPlaceID.flatMap { book[$0]?.coordinate }
        func compare(_ other: Journey, _ ends: (Coordinate, Coordinate)?) -> Twin {
            let overlap = min(j.endedAt, other.endedAt).timeIntervalSince(max(j.startedAt, other.startedAt))
            let shorter = min(j.endedAt.timeIntervalSince(j.startedAt), other.endedAt.timeIntervalSince(other.startedAt))
            guard overlap > 0, overlap >= shorter * 0.6 else { return .none }
            guard let ends, let from, let to, Geo.quickDistance(ends.0, from) < 1000, Geo.quickDistance(ends.1, to) < 1000 else { return .none }
            let sameTimes = abs(j.startedAt.timeIntervalSince(other.startedAt)) < 90 && abs(j.endedAt.timeIntervalSince(other.endedAt)) < 90
            return sameTimes ? .same : .other(other.id)
        }
        // New ones come in order, so only the latest few can overlap.
        for other in new.suffix(6).reversed() {
            let result = compare(other, other.fromPlaceID.flatMap { book[$0]?.coordinate }.flatMap { a in other.toPlaceID.flatMap { book[$0]?.coordinate }.map { (a, $0) } })
            if case .none = result { continue }
            return result
        }
        let first = known.lowerBound { $0.startedAt >= j.startedAt.addingTimeInterval(-86_400) }
        var i = first
        while i < known.count, known[i].startedAt < j.endedAt {
            defer { i += 1 }
            // A gap that waits for a check is filled by this journey, and not the same as it.
            if known[i].checkReason == .missingRoute && known[i].needsCheck { continue }
            switch compare(known[i], knownRoutes(known[i].id)) {
            case .none: continue
            case .same: return .same
            // The times were changed by hand, or another phone has it too.
            case .other(let id): if kinds[known[i].sourceID] != source.kind { return .other(id) }
            }
        }
        // A drive that was split, joined at lunch or changed by hand has other ends than in the file, but it covers the same time.
        let seconds = j.endedAt.timeIntervalSince(j.startedAt)
        guard seconds > 0 else { return .none }
        var covered = 0.0, isFromTheSameKind = true, most: (Double, UUID)?
        i = first
        while i < known.count, known[i].startedAt < j.endedAt {
            defer { i += 1 }
            let k = known[i], overlap = min(j.endedAt, k.endedAt).timeIntervalSince(max(j.startedAt, k.startedAt))
            guard overlap > 0, k.isTimeKnown, !(k.checkReason == .missingRoute && k.needsCheck) else { continue }
            covered += overlap
            if kinds[k.sourceID] != source.kind { isFromTheSameKind = false }
            if overlap > most?.0 ?? 0 { most = (overlap, k.id) }
        }
        guard covered >= seconds * 0.6, let most else { return .none }
        return covered >= seconds * 0.9 && isFromTheSameKind ? .same : .other(most.1)
    }

    private func wasDeleted(_ start: Date, _ end: Date) -> Bool {
        guard end > start else { return false }
        return deleted.reduce(0) { $0 + max(min(end, $1.end).timeIntervalSince(max(start, $1.start)), 0) } >= end.timeIntervalSince(start) * 0.9
    }

    /// Known gaps between two places that new journeys now explain.
    private func filledGaps(by journeys: [Journey]) -> [UUID] {
        known.filter { $0.checkReason == .missingRoute && $0.needsCheck && !$0.leftOut }.filter { gap in
            let from = journeys.lowerBound { $0.startedAt >= gap.startedAt.addingTimeInterval(-600) }
            var meters = 0.0, i = from
            while i < journeys.count, journeys[i].startedAt < gap.endedAt { if journeys[i].checkReason != .missingRoute { meters += journeys[i].distance.total }; i += 1 }
            return meters > gap.distance.total * 0.6
        }.map(\.id)
    }

    /// Position of the stay in the atlas that this one belongs to.
    private func known(_ v: RawVisit, _ place: Place) -> Int? {
        var i = knownVisits.lowerBound { $0.arrivedAt >= v.start.addingTimeInterval(-86_400 * 2) }
        while i < knownVisits.count, knownVisits[i].arrivedAt < v.end.addingTimeInterval(1) {
            let k = knownVisits[i]
            if (k.leftAt ?? k.arrivedAt.addingTimeInterval(60)) >= v.start, let other = book[k.placeID],
               other.id == place.id || Geo.quickDistance(other.coordinate, v.coordinate) < 250 { return i }
            i += 1
        }
        return nil
    }

    // MARK: Lunch is not the end of a drive

    private func joinStops(_ journeys: [Journey], _ routes: inout [UUID: [RoutePiece]]) -> [Journey] {
        var result: [Journey] = []
        for j in journeys {
            guard var last = result.last, last.mode == j.mode, j.mode.hasStopsOnTheWay, !last.needsCheck, !j.needsCheck,
                  j.name == nil, last.name == nil,
                  last.distance.total > 16_000, j.distance.total > 16_000,
                  let stop = last.toPlaceID.flatMap({ book[$0] }), let next = j.fromPlaceID.flatMap({ book[$0] }),
                  Geo.quickDistance(stop.coordinate, next.coordinate) < 500, stop.kind != .home, stop.kind != .work,
                  (0...5400).contains(j.startedAt.timeIntervalSince(last.endedAt)),
                  // There and back is two journeys.
                  last.fromPlaceID.flatMap({ book[$0] }).map({ a in
                      j.toPlaceID.flatMap { book[$0] }.map { Geo.quickDistance(a.coordinate, $0.coordinate) > 0.35 * (last.distance.total + j.distance.total) / 1.4 } ?? false
                  }) ?? false
            else { result.append(j); continue }
            last.stops.append(JourneyStop(name: stop.name, coordinate: stop.coordinate, arrivedAt: last.endedAt, leftAt: j.startedAt, along: last.distance.total))
            last.movingTime = last.travelTime + j.travelTime
            last.endedAt = j.endedAt
            last.toPlaceID = j.toPlaceID
            last.endTimeZone = j.endTimeZone ?? (j.timeZone == last.timeZone ? nil : j.timeZone)
            last.distance += j.distance
            last.isModeSure = last.isModeSure && j.isModeSure
            for r in j.regions where !last.regions.contains(r) { last.regions.append(r) }
            routes[last.id, default: []] += routes[j.id] ?? []
            routes[j.id] = nil
            result[result.count - 1] = last
        }
        return result
    }

    // MARK: Here, and then suddenly there

    private mutating func missing(between visits: [Visit], and journeys: [Journey], _ routes: inout [UUID: [RoutePiece]]) -> [Journey] {
        struct Spot { var start: Date, end: Date, from: Place, to: Place }
        var spots: [Spot] = visits.compactMap { v in book[v.placeID].map { Spot(start: v.arrivedAt, end: v.leftAt ?? v.arrivedAt, from: $0, to: $0) } }
        spots += journeys.compactMap { j in
            guard let a = j.fromPlaceID.flatMap({ book[$0] }), let b = j.toPlaceID.flatMap({ book[$0] }) else { return nil }
            return Spot(start: j.startedAt, end: j.endedAt, from: a, to: b)
        }
        spots.sort { ($0.start, $0.end) < ($1.start, $1.end) }
        var result: [Journey] = []
        guard var here = spots.first else { return [] }
        for next in spots.dropFirst() {
            defer { if next.end >= here.end { here = next } }
            let meters = Geo.quickDistance(here.to.coordinate, next.from.coordinate)
            let gap = next.start.timeIntervalSince(here.end)
            // A few kilometers is a walk to the car park. After days without a record, nobody can say what happened.
            guard meters > 3000, gap > 60, gap < (meters > 300_000 ? 14 : 2) * 86_400, meters / gap < 330 else { continue }
            let mode: TravelMode = meters > 800_000 ? .plane : .unknown
            var j = Journey(sourceID: source.id, fromPlaceID: here.to.id, toPlaceID: next.from.id, mode: mode, startedAt: here.end, endedAt: next.start,
                            timeZone: geography.timeZone(at: here.to.coordinate), distance: DistanceSum(estimated: meters * mode.detour),
                            needsCheck: true, checkReason: .missingRoute, isModeSure: false)
            let endZone = geography.timeZone(at: next.from.coordinate)
            if endZone != j.timeZone { j.endTimeZone = endZone }
            if known.contains(where: { $0.startedAt < next.start && $0.endedAt > here.end }) || wasDeleted(here.end, next.start) { continue }
            routes[j.id] = [RoutePiece(isEstimated: true, points: mode == .plane ? Geo.shortestPath(here.to.coordinate, next.from.coordinate) : [here.to.coordinate, next.from.coordinate])]
            result.append(j)
        }
        return result
    }

    // MARK: Visited, or only passed through

    private func settle(_ visits: [Visit], _ journeys: [Journey]) -> [Visit] {
        let arriving = journeys.sorted { $0.endedAt < $1.endedAt }
        return visits.map { visit in
            var v = visit
            guard let place = book[v.placeID] else { return v }
            let i = arriving.lowerBound { $0.endedAt >= v.arrivedAt.addingTimeInterval(1800) }
            if i > 0, v.arrivedAt.timeIntervalSince(arriving[i - 1].endedAt) < 7200 { v.arrivedBy = arriving[i - 1].mode }
            let stay = (v.leftAt ?? v.arrivedAt).timeIntervalSince(v.arrivedAt)
            // Changing planes is not a visit, and neither is a stop for gas.
            let isAtAirport = stay < 86_400 && geography.airport(near: place.coordinate, within: 2500).map { $0.size == 3 } ?? false
            v.onlyPassedThrough = isAtAirport || (stay < 1800 && stay > 0)
            return v
        }
    }
}

extension Array {
    /// Where the elements that fit begin, in an array where they are all at the end.
    func lowerBound(where fits: (Element) -> Bool) -> Int {
        var low = 0, high = count
        while low < high {
            let middle = (low + high) / 2
            if fits(self[middle]) { high = middle } else { low = middle + 1 }
        }
        return low
    }
}

/// All places by where they are, so the same café is one place and not fifty.
struct PlaceBook {
    private struct Square: Hashable { var y: Int32, x: Int32 }

    private let geography: Geography
    private var places: [UUID: Place] = [:]
    private var byReference: [String: UUID] = [:]
    private var bySquare: [Square: [UUID]] = [:]
    private var changedIDs = Set<UUID>()

    init(_ known: [Place], _ geography: Geography) {
        self.geography = geography
        for p in known { add(p) }
    }

    subscript(_ id: UUID) -> Place? { places[id] }
    /// New places, and known ones that learned something.
    var changed: [Place] { changedIDs.compactMap { places[$0] }.sorted { $0.id.uuidString < $1.id.uuidString } }

    private func square(_ c: Coordinate, _ dy: Int32 = 0, _ dx: Int32 = 0) -> Square {
        let y = Int32((c.latitude / 0.002).rounded(.down)) + dy
        let across = max(cos((Double(y) * 0.002) * .pi / 180), 0.05)
        return Square(y: y, x: Int32((c.longitude / 0.002 * across).rounded(.down)) + dx)
    }

    private mutating func add(_ p: Place) {
        places[p.id] = p
        if let r = p.reference { byReference[r] = p.id }
        if p.kind != .airport && p.kind != .park { bySquare[square(p.coordinate), default: []].append(p.id) }
    }

    mutating func airport(_ a: Geography.Airport) -> Place {
        let reference = "airport:" + a.code
        if let id = byReference[reference], let p = places[id] { return p }
        if let known = places.values.first(where: { $0.kind == .airport && $0.name == a.code }) { byReference[reference] = known.id; return known }
        let p = Place(name: a.code, kind: .airport, coordinate: a.coordinate, city: a.city, region: a.region, country: a.country, reference: reference)
        add(p)
        changedIDs.insert(p.id)
        return p
    }

    mutating func place(at c: Coordinate, reference: String?, name: String?, isHome: Bool, isWork: Bool) -> Place {
        if let id = reference.flatMap({ byReference[$0] }) ?? nearest(c, reference: reference) {
            var p = places[id]!
            let before = p
            if p.reference == nil, let reference { p.reference = reference; byReference[reference] = id }
            if p.isNameGuessed, let name, !name.isEmpty { (p.name, p.isNameGuessed) = (name, false) }
            if isHome, p.kind != .home { (p.kind, p.name, p.isNameGuessed, p.isPrivate) = (.home, "Home", false, true) }
            if isWork, p.kind == .stop { (p.kind, p.name, p.isNameGuessed, p.isPrivate) = (.work, "Work", false, true) }
            if p != before { places[id] = p; changedIDs.insert(id) }
            return p
        }
        let where_ = geography.address(of: c)
        var p = Place(name: name ?? where_.city ?? "Unnamed place", kind: .stop, coordinate: c, city: where_.city, region: where_.region,
                      country: where_.country, park: geography.parks.area(at: c)?.code, isNameGuessed: name == nil, reference: reference)
        // Home and work are private from the start. The person can change that.
        if isHome { (p.kind, p.name, p.isNameGuessed, p.isPrivate) = (.home, "Home", false, true) }
        else if isWork { (p.kind, p.name, p.isNameGuessed, p.isPrivate) = (.work, "Work", false, true) }
        add(p)
        changedIDs.insert(p.id)
        return p
    }

    /// Within 120 meters is the same place, unless the file says these are two.
    private func nearest(_ c: Coordinate, reference: String?) -> UUID? {
        var best: (Double, UUID)?
        for dy in Int32(-1)...1 { for dx in Int32(-1)...1 {
            for id in bySquare[square(c, dy, dx)] ?? [] {
                guard let p = places[id] else { continue }
                if let reference, let other = p.reference, other != reference { continue }
                let d = Geo.quickDistance(p.coordinate, c)
                if d < 120, best == nil || d < best!.0 { best = (d, id) }
            }
        } }
        return best?.1
    }
}
