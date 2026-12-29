import Foundation

/// A photo in the person's library: when, where and how big. The picture itself is not in here.
public struct FoundPhoto: Hashable, Sendable, Identifiable {
    public var id: String
    public var date: Date
    public var coordinate: Coordinate?
    public var width: Int
    public var height: Int
    public var isFavorite: Bool

    public init(id: String, date: Date, coordinate: Coordinate?, width: Int, height: Int, isFavorite: Bool = false) {
        self.id = id
        self.date = date
        self.coordinate = coordinate
        self.width = width
        self.height = height
        self.isFavorite = isFavorite
    }
}

extension TripDetail {
    /// From the start of the trip to its end. A journey without a time counts for its whole day.
    public var span: (start: Date, end: Date)? {
        guard let first = legs.first?.journey, let last = legs.map(\.journey).max(by: { $0.endedAt < $1.endedAt }) else { return nil }
        let end = last.endTimeZone ?? last.timeZone
        return (first.isTimeKnown ? first.startedAt : first.day.start(in: first.timeZone),
                last.isTimeKnown ? last.endedAt : (Day(last.endedAt, in: end) + 1).start(in: end))
    }
}

/// Finds the photo that tells best where a trip went.
public enum PhotoFinder {
    /// The best ones first, at most two from the same moment. Empty when no photo is sure to be from this trip:
    /// a wrong photo is worse than none, and then Memories shows the trip's map.
    public static func best(_ photos: [FoundPhoto], for trip: TripDetail, home: [Coordinate] = [], limit: Int = 8) -> [FoundPhoto] {
        guard let span = trip.span else { return [] }
        // One point about every two miles is enough to tell whether a photo was taken along the way.
        var way = trip.stops.map(\.coordinate)
        for piece in trip.legs.flatMap(\.route) {
            var last: Coordinate?
            for p in piece.points where last.map({ Geo.quickDistance($0, p) > 3000 }) ?? true { way.append(p); last = p }
        }
        guard !way.isEmpty else { return [] }
        let start = trip.legs.first?.from?.coordinate ?? trip.legs.first?.route.first?.points.first ?? way[0]
        let farthest = max(way.reduce(0) { max($0, Geo.quickDistance(start, $1)) }, 1)

        let usable = photos.filter { p in
            // Photos without a place are often pictures that somebody sent.
            guard let c = p.coordinate, c.isUsable, p.date >= span.start, p.date <= span.end, min(p.width, p.height) >= 900 else { return false }
            let shape = Double(p.width) / Double(p.height)
            guard shape > 0.45, shape < 2.4 else { return false }
            return !home.contains { Geo.quickDistance($0, c) < 2000 } && way.contains { Geo.quickDistance($0, c) < 40_000 }
        }
        let scored = usable.map { p in
            let c = p.coordinate!, shape = Double(p.width) / Double(p.height)
            // Many photos at one time and place: something was worth looking at.
            let around = usable.count { abs($0.date.timeIntervalSince(p.date)) < 1200 && Geo.quickDistance($0.coordinate!, c) < 800 }
            var score = p.isFavorite ? 3.0 : 0
            if shape > 1.15 { score += 1.5 }
            score += min(Double(around), 10) / 10 * 1.5
            score += min(Geo.quickDistance(start, c) / farthest, 1) * 1.5
            if Geography.shared.parks.area(at: c) != nil { score += 1 }
            return (photo: p, score: score)
        }
        var result: [FoundPhoto] = []
        for s in scored.sorted(by: { ($0.score, $1.photo.date, $1.photo.id) > ($1.score, $0.photo.date, $0.photo.id) }) {
            let same = result.count { abs($0.date.timeIntervalSince(s.photo.date)) < 1200 }
            if same < 2 { result.append(s.photo) }
            if result.count == limit { break }
        }
        return result
    }
}
