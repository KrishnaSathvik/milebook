import Foundation

/// How sure Milebook is about a distance. The most important rule in the app: see DESIGN.md, section 4.
public enum DistanceKind: String, Codable, CaseIterable, Sendable {
    /// Supported by location samples.
    case recorded
    /// Worked out from the ends or from an incomplete route.
    case estimated
    /// You were there, but nobody knows how far you went.
    case placeOnly
    /// Something is wrong or missing. It stays out of every total until you check it.
    case needsCheck
}

/// Miles that count, with recorded and estimated always kept apart.
public struct DistanceSum: Hashable, Codable, Sendable {
    /// Meters.
    public var recorded: Double
    /// Meters.
    public var estimated: Double

    public init(recorded: Double = 0, estimated: Double = 0) {
        self.recorded = recorded
        self.estimated = estimated
    }

    public var total: Double { recorded + estimated }

    public static let zero = DistanceSum()

    public static func + (a: DistanceSum, b: DistanceSum) -> DistanceSum {
        DistanceSum(recorded: a.recorded + b.recorded, estimated: a.estimated + b.estimated)
    }

    public static func += (a: inout DistanceSum, b: DistanceSum) { a = a + b }
}

public enum DistanceUnit: String, Codable, Sendable {
    case miles, kilometers

    public var meters: Double { self == .miles ? 1_609.344 : 1_000 }
    public var symbol: String { self == .miles ? "mi" : "km" }

    /// Follows the phone's measurement setting.
    public static func preferred(for locale: Locale = .current) -> DistanceUnit {
        locale.measurementSystem == .metric ? .kilometers : .miles
    }
}

/// Distances as they are written on screen.
public struct DistanceText: Sendable {
    public var unit: DistanceUnit
    public var locale: Locale

    public init(unit: DistanceUnit = .preferred(), locale: Locale = .current) {
        self.unit = unit
        self.locale = locale
    }

    /// Whole units as a number, the way every total is rounded.
    public func whole(_ meters: Double) -> Int { Int((meters / unit.meters).rounded()) }

    /// "148,206"
    public func number(_ meters: Double) -> String {
        whole(meters).formatted(.number.locale(locale))
    }

    /// "148,206 mi"
    public func text(_ meters: Double) -> String { "\(number(meters)) \(unit.symbol)" }

    /// "3.8 mi" below ten, whole numbers above.
    public func short(_ meters: Double) -> String { meters / unit.meters < 9.95 ? tenths(meters) : text(meters) }

    /// "19.7 mi", for the parts of a day.
    public func tenths(_ meters: Double) -> String {
        "\((meters / unit.meters).formatted(.number.precision(.fractionLength(1)).locale(locale))) \(unit.symbol)"
    }

    /// Height above the sea: "12,095 ft". Feet go with miles, meters with kilometers.
    public func height(_ meters: Double) -> String { "\(heightNumber(meters)) \(unit == .miles ? "ft" : "m")" }

    public func heightNumber(_ meters: Double) -> String {
        Int((meters * heightScale).rounded()).formatted(.number.locale(locale))
    }

    /// Units of height in a meter.
    public var heightScale: Double { unit == .miles ? 3.280839895 : 1 }

    /// Recorded and estimated as whole numbers that always add up to the total shown beside them.
    public func parts(_ sum: DistanceSum) -> (total: Int, recorded: Int, estimated: Int) {
        let total = whole(sum.total)
        let recorded = min(whole(sum.recorded), total)
        return (total, recorded, total - recorded)
    }

    /// "552 mi recorded", "553 mi estimated", or both numbers when a trip mixes them.
    public func withKind(_ sum: DistanceSum) -> String {
        let p = parts(sum)
        if p.estimated == 0 { return "\(text(sum.total)) recorded" }
        if p.recorded == 0 { return "\(text(sum.total)) estimated" }
        let estimated = p.estimated.formatted(.number.locale(locale))
        return "\(text(sum.total)), \(estimated) estimated"
    }

    /// For VoiceOver: "552 miles, recorded".
    public func spoken(_ sum: DistanceSum) -> String {
        let name = unit == .miles ? "miles" : "kilometers"
        let p = parts(sum)
        if p.estimated == 0 { return "\(p.total) \(name), recorded" }
        if p.recorded == 0 { return "\(p.total) \(name), estimated" }
        return "\(p.total) \(name), \(p.recorded) recorded and \(p.estimated) estimated"
    }
}
