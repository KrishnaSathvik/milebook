import Foundation

/// Totals over a set of journeys. Everything here is worked out from the journeys and nothing is stored twice.
public struct Totals: Hashable, Sendable {
    public var lifetime = DistanceSum.zero
    public var byYear: [Int: DistanceSum] = [:]
    /// Year times 100 plus month: 202608 is August 2026.
    public var byMonth: [Int: DistanceSum] = [:]
    /// Miles per travel mode within each year.
    public var byModeInYear: [Int: [TravelMode: DistanceSum]] = [:]
    /// Journeys that wait for a check and are not in any number above.
    public var waitingForCheck = 0

    public init() {}

    public init(_ journeys: some Sequence<Journey>) {
        for journey in journeys {
            if journey.needsCheck && !journey.leftOut { waitingForCheck += 1 }
            let counted = journey.counted
            guard counted.total > 0 else { continue }
            let (year, month, _) = journey.day.parts
            lifetime += counted
            byYear[year, default: .zero] += counted
            byMonth[year * 100 + month, default: .zero] += counted
            byModeInYear[year, default: [:]][journey.mode, default: .zero] += counted
        }
    }

    public static func calendar(_ timeZone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Day.zone(timeZone)
        return calendar
    }
}

