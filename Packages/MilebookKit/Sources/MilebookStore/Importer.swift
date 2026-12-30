import Foundation
import MilebookCore

/// What an import did, for the screen that says "Your atlas is ready".
public struct ImportOutcome: Hashable, Sendable {
    public var report: ImportReport
    /// What the person had before, so the screen can say what is new.
    public var sourceID: UUID
    public var trips: Int
    public var newCountries: Int
    public var newStates: Int

    public init(report: ImportReport, sourceID: UUID, trips: Int, newCountries: Int, newStates: Int) {
        (self.report, self.sourceID, self.trips, self.newCountries, self.newStates) = (report, sourceID, trips, newCountries, newStates)
    }
}

extension TravelStore {
    /// Reads a file someone picked and adds what is new in it. Nothing is saved when it can't be read, or when the task is canceled.
    /// - Parameters:
    ///   - onlyBackup: The person wants a backup back, so any other file is a mistake.
    ///   - date: The day of a route that has no times of its own.
    ///   - originals: Where the untouched file is kept, so better code can read it again later.
    public func importFile(_ data: Data, name: String, date: Date? = nil, onlyBackup: Bool = false, now: Date = .now, originals: URL? = nil,
                           progress: @escaping (Double) -> Void = { _ in }) throws -> ImportOutcome {
        let content = try ImportFile.open(data, name: name, date: date, onlyBackup: onlyBackup, progress: { progress($0 * 0.5) })
        try Task.checkCancellation()
        switch content {
        case .history(let raw, let kind):
            return try add(raw, from: Source(kind: kind, name: name, importedAt: now), original: data, originals: originals, now: now) { progress(0.5 + $0 * 0.5) }
        case .backup(let backup):
            progress(0.5)
            let outcome = try restore(backup, name: name, now: now)
            progress(1)
            return outcome
        }
    }

    /// Adds journeys and visits from anywhere: a file, the photo library or the phone's own recording.
    public func add(_ raw: RawHistory, from source: Source, original: Data? = nil, originals: URL? = nil, now: Date = .now,
                    tellsNews: Bool = true, progress: (Double) -> Void = { _ in }) throws -> ImportOutcome {
        try alone { try addNow(raw, from: source, original: original, originals: originals, now: now, tellsNews: tellsNews, progress: progress) }
    }

    private func addNow(_ raw: RawHistory, from source: Source, original: Data?, originals: URL?, now: Date, tellsNews: Bool, progress: (Double) -> Void) throws -> ImportOutcome {
        // Made-up miles and real ones don't belong in one total.
        let dropsExample = try source.kind != .example && !raw.isEmpty && hasExample()
        let (before, deleted) = try dropsExample ? withoutExample() : (atlas(), deletedTimes())
        var builder = HistoryBuilder(source: source, places: Array(before.places.values), journeys: before.journeys, visits: before.visits, sources: before.sources, deleted: deleted)
        var result = builder.build(raw, now: now) { progress($0 * 0.75) }
        // A canceled task stops in the middle, so what came out is not whole.
        try Task.checkCancellation()
        guard !result.journeys.isEmpty || !result.visits.isEmpty else {
            // Nothing new, but a stay may have become longer. It keeps the source it has.
            let known = Dictionary(before.visits.map { ($0.id, $0.sourceID) }, uniquingKeysWith: { a, _ in a })
            let longer = result.longerVisits.map { v in var v = v; v.sourceID = known[v.id] ?? nil; return v }
            if dropsExample || !longer.isEmpty { try together { if dropsExample { try removeExample() }; try save(visits: longer); try regroup() } }
            return ImportOutcome(report: result.report, sourceID: source.id, trips: 0, newCountries: 0, newStates: 0)
        }
        // The same source can grow: every recorded journey belongs to "Recorded here".
        var source = source
        if let original, let originals {
            source.original = "\(source.id.uuidString).lzfse"
            try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
            try (original as NSData).compressed(using: .lzfse).write(to: originals.appendingPathComponent(source.original!), options: .atomic)
        }
        let known = Set(before.places.keys)
        // Places that were already here may have been renamed or made private by hand.
        result.places = result.places.map { p in
            guard known.contains(p.id), let old = before.places[p.id], !old.isNameGuessed else { return p }
            var kept = p
            (kept.name, kept.isPrivate) = (old.kind == p.kind ? old.name : p.name, old.isPrivate || p.isPrivate)
            return kept
        }
        progress(0.8)
        do {
            let outcome = try together {
                if dropsExample { try removeExample() }
                try save(source: source, places: result.places, visits: result.visits + result.longerVisits, journeys: result.journeys, routes: result.routes)
                if !result.filledGaps.isEmpty { try delete(journeys: result.filledGaps) }
                progress(0.9)
                let trips = try regroup()
                let after = try atlas()
                if tellsNews { try tellNews(before, after, report: result.report, source: source, now: now) }
                try Task.checkCancellation()
                return ImportOutcome(report: result.report, sourceID: source.id, trips: trips,
                                     newCountries: after.counts.countries.count - before.counts.countries.count, newStates: after.counts.states.count - before.counts.states.count)
            }
            progress(1)
            return outcome
        } catch {
            if let name = source.original, let originals, original != nil { try? FileManager.default.removeItem(at: originals.appendingPathComponent(name)) }
            throw error
        }
    }

    /// What will be here once the example is gone. The example itself stays until the new travels are saved.
    private func withoutExample() throws -> (Atlas, [DateInterval]) {
        struct PutBack: Error {}
        var result: (Atlas, [DateInterval])?
        do { try together { try removeExample(); result = (try atlas(), try deletedTimes()); throw PutBack() } } catch is PutBack {}
        return try result ?? (atlas(), deletedTimes())
    }

    /// Puts the journeys that are in no trip of the person's own together into trips again. Returns how many trips are new.
    @discardableResult public func regroup() throws -> Int { try alone { try regroupNow() } }

    private func regroupNow() throws -> Int {
        let atlas = try atlas(), loose = try looseJourneys()
        let old = Dictionary(uniqueKeysWithValues: atlas.trips.filter(\.isAutomatic).map { ($0.id, $0) })
        var before: [UUID: UUID] = [:]
        let free = atlas.journeys.map { j in
            guard let id = j.tripID, old[id] != nil else { return j }
            before[j.id] = id
            var j = j
            j.tripID = nil
            return j
        }
        let found = TripFinder(places: atlas.places).trips(journeys: free, visits: atlas.visits)
            // A trip that was taken apart stays apart.
            .filter { f in f.journeyIDs.count { loose.contains($0) } * 2 < f.journeyIDs.count }
        var trips: [Trip] = [], tripOf: [UUID: UUID] = [:], used = Set<UUID>()
        for f in found {
            // A trip that only grew stays the same trip, with its photo and its journal.
            let known = f.journeyIDs.compactMap { before[$0] }.first { !used.contains($0) }
            var trip = known.flatMap { old[$0] } ?? Trip(name: f.name, isAutomatic: true)
            trip.name = f.name
            used.insert(trip.id)
            trips.append(trip)
            for id in f.journeyIDs { tripOf[id] = trip.id }
        }
        let changed = free.compactMap { j -> Journey? in
            guard j.tripID == nil, tripOf[j.id] != before[j.id] else { return nil }
            var j = j
            j.tripID = tripOf[j.id]
            return j
        }
        let gone = old.keys.filter { !used.contains($0) }
        // What was written down on a trip that became part of another one goes along.
        let entries = atlas.entries.compactMap { e -> JournalEntry? in
            guard let was = e.tripID, gone.contains(was) else { return nil }
            var e = e
            e.tripID = before.first { $0.value == was && tripOf[$0.key] != nil }.flatMap { tripOf[$0.key] }
            return e
        }
        try save(trips: trips, journeys: changed, entries: entries)
        try delete(trips: Array(gone))
        return trips.count { old[$0.id] == nil }
    }

    /// Lines for the bell: what the import found, new states and countries, and milestones.
    private func tellNews(_ before: Atlas, _ after: Atlas, report: ImportReport, source: Source, now: Date) throws {
        var notices: [Notice] = []
        let isFile = source.kind != .recordedHere
        if isFile {
            let isPhotos = source.kind == .photos, n = isPhotos ? report.visits : report.journeys
            notices.append(Notice(kind: .importDone, date: now, title: isPhotos ? "Your photos were added" : "\(source.name) was added",
                                  detail: "\(n.formatted()) \(isPhotos ? n == 1 ? "place" : "places" : n == 1 ? "journey" : "journeys")"))
            if report.needsCheck > 0 {
                notices.append(Notice(kind: .review, date: now, title: report.needsCheck == 1 ? "One journey needs a look" : "\(report.needsCheck.formatted()) journeys need a look",
                                      detail: "They are not in your miles until you check them."))
            }
        } else {
            let states = Set(before.counts.states.map(\.code)), countries = Set(before.counts.countries.map(\.code)), parks = Set(before.counts.parks.map(\.code))
            // On the very first recording everything is new, and that is no news.
            for s in after.counts.states where !states.contains(s.code) && !before.isEmpty {
                notices.append(Notice(kind: .newState, date: now, title: "First visit to \(Geography.shared.states.name(s.code) ?? s.code)", detail: "Your \(ordinal(after.counts.states.count)) state", about: s.code))
            }
            for c in after.counts.countries where !countries.contains(c.code) && !before.isEmpty {
                notices.append(Notice(kind: .newCountry, date: now, title: "First visit to \(Geography.shared.countries.name(c.code) ?? c.code)", detail: "Your \(ordinal(after.counts.countries.count)) country", about: c.code))
            }
            for p in after.counts.parks where !parks.contains(p.code) && !before.isEmpty {
                notices.append(Notice(kind: .park, date: now, title: "\(p.code) National Park", detail: "You have a new stamp in your passport.", about: p.code))
            }
            let text = DistanceText()
            let reached = Set(before.milestones(text).filter { $0.reached != nil }.map(\.id))
            for m in after.milestones(text) where m.reached != nil && !reached.contains(m.id) && m.id.hasPrefix("miles") {
                notices.append(Notice(kind: .milestone, date: now, title: m.title, detail: "You have reached a milestone."))
            }
        }
        try save(notices: notices)
    }

    private func ordinal(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .ordinal
        return f.string(from: n as NSNumber) ?? "\(n)"
    }

    /// Puts a Milebook backup back. What is already here is replaced, and the rest stays.
    public func restore(_ backup: Backup, name: String, now: Date = .now) throws -> ImportOutcome {
        try together {
            let outcome = try restoreNow(backup, name, now)
            try Task.checkCancellation()
            return outcome
        }
    }

    private func restoreNow(_ backup: Backup, _ name: String, _ now: Date) throws -> ImportOutcome {
        if !backup.sources.contains(where: { $0.kind == .example }) { try removeExampleIfNeeded() }
        let before = try atlas()
        let known = Set(before.journeys.map(\.id)), inFile = Set(backup.journeys.map(\.id))
        let routes = backup.routePieces
        // The same drive can be here under another number, when its file was added on this phone too. The one in the backup
        // has everything the person changed, so it takes the other's place.
        let others = before.journeys.filter { !inFile.contains($0.id) }
        var replaced: [UUID] = []
        // A photo or a trip may point to something that is not in the file, so everything goes in its own order.
        let sources = Set(backup.sources.map(\.id)), trips = Set(backup.trips.map(\.id)), places = Set(backup.places.map(\.id)).union(before.places.keys)
        let journeys = backup.journeys.filter { sources.contains($0.sourceID) }.map { j in
            var j = j
            if let t = j.tripID, !trips.contains(t) { j.tripID = nil }
            if let p = j.fromPlaceID, !places.contains(p) { j.fromPlaceID = nil }
            if let p = j.toPlaceID, !places.contains(p) { j.toPlaceID = nil }
            for other in others.near(j) {
                if abs(other.startedAt.timeIntervalSince(j.startedAt)) < 90, abs(other.endedAt.timeIntervalSince(j.endedAt)) < 90 { replaced.append(other.id); continue }
                guard !j.needsCheck, !j.leftOut, j.isTimeKnown, other.isTimeKnown, other.counted.total > 0 else { continue }
                let shared = min(j.endedAt, other.endedAt).timeIntervalSince(max(j.startedAt, other.startedAt))
                if shared > 0, shared >= 0.6 * min(j.endedAt.timeIntervalSince(j.startedAt), other.endedAt.timeIntervalSince(other.startedAt)) {
                    (j.needsCheck, j.checkReason, j.duplicateOf) = (true, .duplicate, other.id)
                }
            }
            return j
        }
        let visits = backup.visits.filter { places.contains($0.placeID) }.map { v in
            var v = v
            if let s = v.sourceID, !sources.contains(s) { v.sourceID = nil }
            return v
        }
        let spots = Dictionary(backup.places.map { ($0.id, $0.coordinate) }, uniquingKeysWith: { a, _ in a }), stays = Set(backup.visits.map(\.id))
        let arrivals = Dictionary(grouping: backup.visits) { Int($0.arrivedAt.timeIntervalSince1970 / 90) }
        let doubles = before.visits.filter { v in
            guard !stays.contains(v.id), let here = before.places[v.placeID]?.coordinate else { return false }
            let slot = Int(v.arrivedAt.timeIntervalSince1970 / 90)
            return (slot - 1...slot + 1).contains { (arrivals[$0] ?? []).contains { b in spots[b.placeID].map { Geo.quickDistance($0, here) < 250 } ?? false } }
        }.map(\.id)
        let entries = backup.entries.map { e in var e = e; if let t = e.tripID, !trips.contains(t) { e.tripID = nil }; return e }
        for s in backup.sources { try save(source: s) }
        try save(places: backup.places, visits: visits, trips: backup.trips, journeys: journeys, routes: routes, entries: entries)
        try addTakenAway(backup.deletedTimes ?? [], backup.looseJourneys ?? [])
        if !replaced.isEmpty || !doubles.isEmpty { try delete(journeys: replaced, visits: doubles) }
        if !others.isEmpty { try regroup() }
        let after = try atlas()
        var report = ImportReport()
        report.journeys = journeys.count { !known.contains($0.id) }
        report.alreadyHere = journeys.count - report.journeys
        report.visits = visits.count
        report.needsCheck = journeys.count { $0.needsCheck }
        report.distance = journeys.filter { !known.contains($0.id) }.reduce(.zero) { $0 + $1.counted }
        (report.firstDay, report.lastDay) = (journeys.map(\.day).min(), journeys.map(\.day).max())
        try save(notices: [Notice(kind: .importDone, date: now, title: "\(name) was opened", detail: "Your backup is back in Milebook.")])
        return ImportOutcome(report: report, sourceID: backup.sources.first?.id ?? UUID(), trips: after.trips.count - before.trips.count,
                             newCountries: after.counts.countries.count - before.counts.countries.count, newStates: after.counts.states.count - before.counts.states.count)
    }
}

private extension Array where Element == Journey {
    /// Journeys that began within a day before this one ends, out of a list in the order of time.
    func near(_ j: Journey) -> ArraySlice<Journey> {
        func first(_ date: Date) -> Int {
            var low = 0, high = count
            while low < high { let middle = (low + high) / 2; if self[middle].startedAt >= date { high = middle } else { low = middle + 1 } }
            return low
        }
        let a = first(j.startedAt.addingTimeInterval(-86_400)), b = first(j.endedAt.addingTimeInterval(90))
        return a < b ? self[a..<b] : []
    }
}
