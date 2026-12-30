import Foundation

/// Opens a file someone picked and says what is in it.
public enum ImportFile {
    public enum Content: Sendable {
        case history(RawHistory, kind: Source.Kind)
        /// A file that Milebook itself saved.
        case backup(Backup)
    }

    public static func open(_ data: Data, name: String, date: Date? = nil, onlyBackup: Bool = false, progress: (Double) -> Void = { _ in }) throws -> Content {
        if onlyBackup, !isBackup(data) { throw ImportProblem.notBackup }
        guard data.count > 1 else { throw ImportProblem.empty }
        if data.prefix(4).elementsEqual([0x50, 0x4B, 0x03, 0x04]) { throw ImportProblem.zip }
        if Backup.isLocked(data) { throw ImportProblem.wrongPassword }
        let start = String(decoding: data.prefix(2000), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines.union(.init(charactersIn: "\u{FEFF}")))
        if start.hasPrefix("<") {
            let lower = start.lowercased()
            if lower.contains("<gpx") { return .history(try RouteFiles.gpx(data, name: name, date: date), kind: .routeFile) }
            if lower.contains("<kml") { return .history(try RouteFiles.kml(data, name: name, date: date), kind: .routeFile) }
            throw ImportProblem.unknownFormat
        }
        guard start.hasPrefix("{") || start.hasPrefix("[") else { throw ImportProblem.unknownFormat }
        let pieces = JSONPieces(data: data)
        if start.hasPrefix("{"), pieces.outline()?.keys.contains("milebook") == true {
            return .backup(try Backup(json: data))
        }
        if let format = try GoogleTimeline.format(of: pieces) {
            let history = GoogleTimeline.read(pieces, format, progress: progress)
            // A canceled task stops in the middle.
            try Task.checkCancellation()
            if history.isEmpty { throw ImportProblem.empty }
            return .history(history, kind: .googleTimeline)
        }
        if start.hasPrefix("{") { return .history(try RouteFiles.geoJSON(data, name: name, date: date), kind: .routeFile) }
        // An empty array is an empty export, anything else is not a history.
        throw pieces.outline()?.root == .array && start.filter({ !$0.isWhitespace }).hasPrefix("[]") ? ImportProblem.empty : ImportProblem.unknownFormat
    }

    /// A file that Milebook saved to get everything back, locked or not. Quick, also for a large file.
    public static func isBackup(_ data: Data) -> Bool {
        if Backup.isLocked(data) { return true }
        guard data.count > 1, data.prefix(200).contains(UInt8(ascii: "{")) else { return false }
        return JSONPieces(data: data).outline()?.keys.contains("milebook") == true
    }
}
