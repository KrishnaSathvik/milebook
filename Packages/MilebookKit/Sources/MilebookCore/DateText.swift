import Foundation

/// Dates as they are written on screen: "Aug 4", "Aug 4 to 9, 2026".
public enum DateText {
    public static func day(_ date: Date, timeZone: String, locale: Locale = .current) -> String {
        date.formatted(style(timeZone, locale).month(.abbreviated).day())
    }

    public static func longDay(_ date: Date, timeZone: String, locale: Locale = .current) -> String {
        date.formatted(style(timeZone, locale).month(.wide).day().year())
    }

    public static func time(_ date: Date, timeZone: String, locale: Locale = .current) -> String {
        date.formatted(style(timeZone, locale).hour().minute())
            .replacingOccurrences(of: "\u{202F}", with: "\u{00A0}") // the thin space all but closes up in bold type
    }

    /// In US English this reads "Aug 4 to 9, 2026". Elsewhere it follows the phone's own order.
    public static func range(_ start: Date, _ end: Date, timeZone: String, locale: Locale = .current) -> String {
        let calendar = Totals.calendar(timeZone)
        let full = style(timeZone, locale).month(.abbreviated).day().year()
        if calendar.isDate(start, inSameDayAs: end) { return start.formatted(full) }
        guard locale.identifier.hasPrefix("en_US") else {
            var interval = Date.IntervalFormatStyle(date: .abbreviated, time: .omitted, locale: locale, calendar: calendar)
            interval.timeZone = calendar.timeZone
            return (start..<end).formatted(interval)
        }
        let a = calendar.dateComponents([.year, .month], from: start), b = calendar.dateComponents([.year, .month], from: end)
        if a == b {
            return "\(day(start, timeZone: timeZone, locale: locale)) to \(end.formatted(style(timeZone, locale).day())), \(b.year!)"
        }
        if a.year == b.year {
            return "\(day(start, timeZone: timeZone, locale: locale)) to \(end.formatted(full))"
        }
        return "\(start.formatted(full)) to \(end.formatted(full))"
    }

    /// "3 h 5 min"
    public static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded())
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }

    private static func style(_ timeZone: String, _ locale: Locale) -> Date.FormatStyle {
        var style = Date.FormatStyle(locale: locale, calendar: Totals.calendar(timeZone))
        style.timeZone = TimeZone(identifier: timeZone) ?? .gmt
        return style
    }
}
