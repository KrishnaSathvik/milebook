import Foundation

/// Reads a long JSON file one record at a time, so a 30 MB history (or a much larger one) never has to fit in memory as a whole.
struct JSONPieces {
    enum Root: Equatable { case array, object }

    let data: Data

    /// The kind of the outermost value, and the names of an object's own fields.
    func outline() -> (root: Root, keys: [String])? {
        data.withUnsafeBytes { bytes in
            var scan = Scan(bytes)
            scan.skipSpace()
            switch scan.peek {
            case UInt8(ascii: "["): return (.array, [])
            case UInt8(ascii: "{"):
                var keys: [String] = []
                scan.eachField { key, scan in keys.append(key); scan.skipValue() }
                return (.object, keys)
            default: return nil
            }
        }
    }

    /// Calls `body` with each element of the outermost array, or of the array under `key`.
    /// `progress` runs from 0 to 1 over the file.
    func forEach(under key: String?, _ body: (Data, _ progress: Double) throws -> Void) rethrows {
        try data.withUnsafeBytes { bytes in
            var scan = Scan(bytes)
            scan.skipSpace()
            if let key {
                var at: Int?
                scan.eachField { name, scan in
                    if name == key, at == nil { at = scan.at }
                    scan.skipValue()
                }
                guard let at else { return }
                scan.at = at
            }
            guard scan.peek == UInt8(ascii: "[") else { return }
            scan.at += 1
            while true {
                scan.skipSpace()
                guard let c = scan.peek, c != UInt8(ascii: "]") else { return }
                let start = scan.at
                scan.skipValue()
                guard scan.at > start else { return }
                let piece = Data(bytes: bytes.baseAddress! + start, count: scan.at - start)
                try body(piece, Double(scan.at) / Double(max(bytes.count, 1)))
                scan.skipSpace()
                if scan.peek == UInt8(ascii: ",") { scan.at += 1 }
            }
        }
    }

    private struct Scan {
        let bytes: UnsafeRawBufferPointer
        var at = 0

        init(_ bytes: UnsafeRawBufferPointer) {
            self.bytes = bytes
            // Some programs put a mark in front of the text.
            if bytes.count > 3, bytes[0] == 0xEF, bytes[1] == 0xBB, bytes[2] == 0xBF { at = 3 }
        }

        var peek: UInt8? { at < bytes.count ? bytes[at] : nil }

        mutating func skipSpace() {
            while at < bytes.count, bytes[at] == 32 || (bytes[at] >= 9 && bytes[at] <= 13) { at += 1 }
        }

        mutating func skipText() {
            at += 1
            while at < bytes.count {
                let c = bytes[at]
                if c == UInt8(ascii: "\\") { at += 2; continue }
                at += 1
                if c == UInt8(ascii: "\"") { return }
            }
        }

        mutating func skipValue() {
            skipSpace()
            guard let first = peek else { return }
            if first == UInt8(ascii: "\"") { skipText(); return }
            if first != UInt8(ascii: "{") && first != UInt8(ascii: "[") {
                while at < bytes.count {
                    let c = bytes[at]
                    if c == UInt8(ascii: ",") || c == UInt8(ascii: "]") || c == UInt8(ascii: "}") || c <= 32 { return }
                    at += 1
                }
                return
            }
            var depth = 0
            while at < bytes.count {
                switch bytes[at] {
                case UInt8(ascii: "\""): skipText(); continue
                case UInt8(ascii: "{"), UInt8(ascii: "["): depth += 1
                case UInt8(ascii: "}"), UInt8(ascii: "]"):
                    depth -= 1
                    if depth == 0 { at += 1; return }
                default: break
                }
                at += 1
            }
        }

        mutating func eachField(_ body: (String, inout Scan) -> Void) {
            guard peek == UInt8(ascii: "{") else { return }
            at += 1
            while true {
                skipSpace()
                guard peek == UInt8(ascii: "\"") else { return }
                let start = at + 1
                skipText()
                let key = String(decoding: bytes[start..<max(start, at - 1)], as: UTF8.self)
                skipSpace()
                guard peek == UInt8(ascii: ":") else { return }
                at += 1
                skipSpace()
                body(key, &self)
                skipSpace()
                guard peek == UInt8(ascii: ",") else { return }
                at += 1
            }
        }
    }
}

/// Numbers that some files write as text: 12.5 and "12.5" are the same.
struct Loose: Decodable {
    var value: Double

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let number = try? c.decode(Double.self) { value = number; return }
        guard let number = Double(try c.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "not a number")
        }
        value = number
    }
}

/// Moments, in all the ways Google has written them.
enum Moment {
    /// "2024-03-05T10:20:30.123-05:00", "2024-03-05T15:20:30Z", or a count of seconds or milliseconds since 1970.
    static func date(_ text: String) -> Date? {
        let b = Array(text.utf8)
        func n(_ from: Int, _ count: Int) -> Int? {
            guard from + count <= b.count else { return nil }
            var v = 0
            for i in from..<(from + count) {
                guard b[i] >= 48, b[i] <= 57 else { return nil }
                v = v * 10 + Int(b[i]) - 48
            }
            return v
        }
        guard b.count >= 19, b[4] == UInt8(ascii: "-") else { return Double(text).flatMap(date) }
        guard let y = n(0, 4), let mo = n(5, 2), let d = n(8, 2), let h = n(11, 2), let mi = n(14, 2), let s = n(17, 2),
              (1...12).contains(mo), (1...31).contains(d), h < 25, mi < 60, s < 62 else { return nil }
        var seconds = Double(Day(year: y, month: mo, day: d).number) * 86_400 + Double(h * 3600 + mi * 60 + s)
        var i = 19
        if i < b.count, b[i] == UInt8(ascii: ".") {
            var scale = 0.1
            i += 1
            while i < b.count, b[i] >= 48, b[i] <= 57 { seconds += Double(b[i] - 48) * scale; scale /= 10; i += 1 }
        }
        if i < b.count, b[i] == UInt8(ascii: "+") || b[i] == UInt8(ascii: "-") {
            let sign = b[i] == UInt8(ascii: "+") ? 1 : -1
            guard let zh = n(i + 1, 2) else { return nil }
            let zm = n(i + 4, 2) ?? n(i + 3, 2) ?? 0
            seconds -= Double(sign * (zh * 3600 + zm * 60))
        }
        return Date(timeIntervalSince1970: seconds)
    }

    static func date(_ number: Double) -> Date? {
        guard number > 0 else { return nil }
        return Date(timeIntervalSince1970: number > 100_000_000_000 ? number / 1000 : number)
    }
}

extension Coordinate {
    /// "geo:39.739200,-104.990300" from an iPhone, "39.7392°, -104.9903°" from Android.
    init?(google text: String) {
        var text = Substring(text)
        if text.hasPrefix("geo:") { text = text.dropFirst(4) }
        let parts = text.split(separator: ",")
        guard parts.count >= 2 else { return nil }
        func number(_ s: Substring) -> Double? { Double(s.filter { $0.isNumber || $0 == "." || $0 == "-" }) }
        guard let a = number(parts[0]), let b = number(parts[1]) else { return nil }
        self.init(a, b)
        guard isUsable else { return nil }
    }

    init?(e7 latitude: Loose?, _ longitude: Loose?) {
        guard var a = latitude?.value, var b = longitude?.value else { return nil }
        // Old exports can hold numbers that ran over the edge of 32 bits.
        if a > 1_800_000_000 { a -= 4_294_967_296 }
        if b > 1_800_000_000 { b -= 4_294_967_296 }
        self.init(a / 1e7, b / 1e7)
        guard isUsable else { return nil }
    }

    /// On Earth, and not the empty point off the coast of Africa that means "unknown".
    public var isUsable: Bool { isValid && !(abs(latitude) < 0.01 && abs(longitude) < 0.01) }
}
