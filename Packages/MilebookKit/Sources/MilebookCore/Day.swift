import Foundation

/// A day on the calendar, wherever it was spent. Counted in days since January 1, 1970,
/// which makes sorting, adding and grouping thousands of journeys cheap.
public struct Day: Hashable, Comparable, Codable, Sendable {
    public var number: Int

    public init(number: Int) { self.number = number }

    /// The day this moment fell on, on a clock in that time zone.
    public init(_ date: Date, in timeZone: String) {
        let seconds = date.timeIntervalSince1970 + Double(Self.zone(timeZone).secondsFromGMT(for: date))
        number = Int((seconds / 86_400).rounded(.down))
    }

    public init(year: Int, month: Int, day: Int) {
        // Days from civil, by Howard Hinnant.
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        number = era * 146_097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719_468
    }

    public var parts: (year: Int, month: Int, day: Int) {
        let z = number + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let month = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (month <= 2 ? 1 : 0), month, doy - (153 * mp + 2) / 5 + 1)
    }

    public var year: Int { parts.year }
    public var month: Int { parts.month }
    /// 0 is Sunday.
    public var weekday: Int { ((number + 4) % 7 + 7) % 7 }

    /// Noon on this day, on a clock in Greenwich. For writing the date with `timeZone: "GMT"`.
    public var noon: Date { Date(timeIntervalSince1970: Double(number) * 86_400 + 43_200) }

    /// Midnight at the start of this day in a time zone.
    public func start(in timeZone: String) -> Date {
        let p = parts
        return Totals.calendar(timeZone).date(from: DateComponents(year: p.year, month: p.month, day: p.day)) ?? noon
    }

    public static func < (a: Day, b: Day) -> Bool { a.number < b.number }
    public static func + (a: Day, n: Int) -> Day { Day(number: a.number + n) }

    public static func daysIn(year: Int, month: Int) -> Int {
        let next = month == 12 ? Day(year: year + 1, month: 1, day: 1) : Day(year: year, month: month + 1, day: 1)
        return next.number - Day(year: year, month: month, day: 1).number
    }

    private static let zones = Zones()
    static func zone(_ name: String) -> TimeZone { zones[name] }

    /// Making a time zone from its name is slow, so each one is made once.
    private final class Zones: @unchecked Sendable {
        private var known: [String: TimeZone] = [:]
        private let lock = NSLock()

        subscript(_ name: String) -> TimeZone {
            lock.lock()
            defer { lock.unlock() }
            if let zone = known[name] { return zone }
            let zone = TimeZone(identifier: name) ?? .gmt
            known[name] = zone
            return zone
        }
    }
}
