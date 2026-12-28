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
    /// Reads a file someone picked and adds what is new in it. Nothing is saved when it can't be read.
    /// - Parameters:
    ///   - date: The day of a route that has no times of its own.
    ///   - originals: Where the untouched file is kept, so better code can read it again later.
    public func importFile(_ data: Data, name: String, date: Date? = nil, now: Date = .now, originals: URL? = nil,
                           progress: @escaping (Double) -> Void = { _ in }) throws -> ImportOutcome {
        switch try ImportFile.open(data, name: name, date: date, progress: { progress($0 * 0.5) }) {
        case .history(let raw, let kind):
            return try add(raw, from: Source(kind: kind, name: name, importedAt: now), original: data, originals: originals, now: now) { progress(0.5 + $0 * 0.5) }
        case .backup(let backup):
            return try restore(backup, name: name, now: now)
        }
    }

    /// Adds journeys and visits from anywhere: a file, the photo library or the phone's own recording.
    public func add(_ raw: RawHistory, from source: Source, original: Data? = nil, originals: URL? = nil, now: Date = .now,
                    tellsNews: Bool = true, progress: (Double) -> Void = { _ in }) throws -> ImportOutcome {
        let before = try atlas()
        var builder = HistoryBuilder(source: source, places: Array(before.places.values), journeys: before.journeys, visits: before.visits)
        var result = builder.build(raw, now: now) { progress($0 * 0.75) }
        guard !result.journeys.isEmpty || !result.visits.isEmpty else {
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
        try save(source: source, places: result.places, visits: result.visits, journeys: result.journeys, routes: result.routes)
        progress(0.9)
        let trips = try regroup()
        let after = try atlas()
        if tellsNews { try tellNews(before, after, report: result.report, source: source, now: now) }
        progress(1)
        return ImportOutcome(report: result.report, sourceID: source.id, trips: trips,
                             newCountries: after.counts.countries.count - before.counts.countries.count, newStates: after.counts.states.count - before.counts.states.count)
    }

    /// Puts the journeys that are in no trip of the person's own together into trips again. Returns how many trips are new.
    @discardableResult public func regroup() throws -> Int {
        let atlas = try atlas()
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
        try save(trips: trips, journeys: changed)
        try delete(trips: old.keys.filter { !used.contains($0) })
        return trips.count { old[$0.id] == nil }
    }

    /// Lines for the bell: what the import found, new states and countries, and milestones.
    private func tellNews(_ before: Atlas, _ after: Atlas, report: ImportReport, source: Source, now: Date) throws {
        var notices: [Notice] = []
        let isFile = source.kind != .recordedHere
        if isFile {
            notices.append(Notice(kind: .importDone, date: now, title: "\(source.name) was added", detail: "\(report.journeys.formatted()) \(report.journeys == 1 ? "journey" : "journeys")"))
            if report.needsCheck > 0 {
                notices.append(Notice(kind: .review, date: now, title: report.needsCheck == 1 ? "One journey needs a look" : "\(report.needsCheck.formatted()) journeys need a look",
                                      detail: "They are not in your miles until you check them."))
            }
        } else {
            let states = Set(before.counts.states.map(\.code)), countries = Set(before.counts.countries.map(\.code)), parks = Set(before.counts.parks.map(\.code))
            for s in after.counts.states where !states.contains(s.code) {
                notices.append(Notice(kind: .newState, date: now, title: "First visit to \(Geography.shared.states.name(s.code) ?? s.code)", detail: "Your \(ordinal(after.counts.states.count)) state", about: s.code))
            }
            for c in after.counts.countries where !countries.contains(c.code) && !before.isEmpty {
                notices.append(Notice(kind: .newCountry, date: now, title: "First visit to \(Geography.shared.countries.name(c.code) ?? c.code)", detail: "Your \(ordinal(after.counts.countries.count)) country", about: c.code))
            }
            for p in after.counts.parks where !parks.contains(p.code) {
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

    /// Puts a Milebook backup back. What is already here with the same id is replaced, and the rest stays.
    public func restore(_ backup: Backup, name: String, now: Date = .now) throws -> ImportOutcome {
        let before = try atlas()
        let known = Set(before.journeys.map(\.id))
        let routes = backup.routePieces
        for s in backup.sources { try save(source: s) }
        // A photo or a trip may point to something that is not in the file, so everything goes in its own order.
        let sources = Set(backup.sources.map(\.id)), trips = Set(backup.trips.map(\.id)), places = Set(backup.places.map(\.id)).union(before.places.keys)
        let journeys = backup.journeys.filter { sources.contains($0.sourceID) }.map { j in
            var j = j
            if let t = j.tripID, !trips.contains(t) { j.tripID = nil }
            if let p = j.fromPlaceID, !places.contains(p) { j.fromPlaceID = nil }
            if let p = j.toPlaceID, !places.contains(p) { j.toPlaceID = nil }
            return j
        }
        let visits = backup.visits.filter { places.contains($0.placeID) }.map { v in
            var v = v
            if let s = v.sourceID, !sources.contains(s) { v.sourceID = nil }
            return v
        }
        let entries = backup.entries.map { e in var e = e; if let t = e.tripID, !trips.contains(t) { e.tripID = nil }; return e }
        try save(places: backup.places, visits: visits, trips: backup.trips, journeys: journeys, routes: routes, entries: entries)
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
