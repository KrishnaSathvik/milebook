import Foundation

/// Names for places without asking anyone: cities, countries, US states, national parks, airports and mountains
/// come from files inside the app. Nothing here uses a connection.
public final class Geography: Sendable {
    public static let shared = Geography()

    public struct City: Hashable, Sendable {
        public var name: String
        /// "CO" in the United States, the name of the province or state elsewhere.
        public var region: String?
        public var country: String
        public var coordinate: Coordinate
        public var population: Int
        public var timeZone: String
    }

    public struct Area: Hashable, Sendable {
        /// "CO", "US" or the name of a park.
        public var code: String
        public var name: String
    }

    public struct Airport: Hashable, Sendable, Identifiable {
        public var code: String
        public var name: String
        public var city: String
        public var region: String?
        public var country: String
        public var coordinate: Coordinate
        public var timeZone: String
        /// 3 is a large airport.
        public var size: Int
        public var id: String { code }
    }

    public struct Peak: Hashable, Sendable {
        public var name: String
        public var coordinate: Coordinate
        /// Meters.
        public var height: Double
    }

    public let countries: Outlines
    public let states: Outlines
    public let parks: Outlines
    public let airports: [Airport]
    private let cities: CityFile
    private let peakFile: PeakFile
    private let airportsByCode: [String: Airport]
    private let remembered = Memory(), rememberedAddresses = Memory()

    init() {
        countries = Outlines(Self.resource("countries", "bin"))
        states = Outlines(Self.resource("states", "bin"))
        parks = Outlines(Self.resource("parks", "bin"))
        cities = CityFile(Self.resource("cities", "bin"))
        peakFile = PeakFile(Self.resource("peaks", "bin"))
        airports = String(decoding: Self.resource("airports", "tsv"), as: UTF8.self).split(separator: "\n").compactMap { line in
            let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard f.count == 9, let lat = Double(f[5]), let lon = Double(f[6]) else { return nil }
            return Airport(code: f[0], name: f[1], city: f[2], region: f[3].isEmpty ? nil : f[3], country: f[4],
                           coordinate: Coordinate(lat, lon), timeZone: f[7], size: Int(f[8]) ?? 1)
        }
        airportsByCode = Dictionary(airports.map { ($0.code, $0) }, uniquingKeysWith: { a, _ in a })
    }

    static func resource(_ name: String, _ kind: String) -> Data {
        guard let url = Bundle.module.url(forResource: name, withExtension: kind),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return Data() }
        return data
    }

    // MARK: Where is this?

    /// The town you would say you were in: the nearest one, with larger cities reaching further out.
    public func city(at c: Coordinate) -> City? {
        // Most of a life happens in a few places, so the answers are kept.
        let key = Memory.Key(Int32((c.latitude * 500).rounded()), Int32((c.longitude * 500).rounded()))
        if let known = remembered[key] { return known.city }
        let found = cities.nearest(c)
        remembered[key] = Memory.Answer(city: found)
        return found
    }

    public func timeZone(at c: Coordinate) -> String { city(at: c)?.timeZone ?? Self.zoneFromLongitude(c.longitude) }

    /// City, state and country. The outlines decide, but they are a kilometer or so off in places,
    /// so close to a border the nearest town knows better.
    public func address(of c: Coordinate) -> (city: String?, region: String?, country: String?) {
        let key = Memory.Key(Int32((c.latitude * 500).rounded()), Int32((c.longitude * 500).rounded()))
        if let known = rememberedAddresses[key] { return (known.city?.name, known.region, known.country) }
        let near = city(at: c)
        var country = countries.area(at: c)?.code ?? near?.country
        var state = country == "US" ? states.area(at: c)?.code ?? near?.region : nil
        if let town = cities.nearest(c, reaching: false), Geo.quickDistance(town.coordinate, c) < 5000,
           town.country != country || (country == "US" && town.region != state) {
            country = town.country
            state = town.country == "US" ? town.region : nil
        }
        func fits(_ t: City) -> Bool { t.country == country && (country != "US" || t.region == state) }
        let best = near.flatMap { fits($0) ? $0 : nil } ?? cities.nearest(c, where: fits) ?? near
        let region = country == "US" ? state : best?.country == country ? best?.region : nil
        rememberedAddresses[key] = Memory.Answer(city: best, region: region, country: country)
        return (best?.name, region, country)
    }

    public func airport(_ code: String) -> Airport? { airportsByCode[code.uppercased()] }

    /// The airport you were at, if you were at one. A large airport is several kilometers wide.
    public func airport(near c: Coordinate, within meters: Double = 6000) -> Airport? {
        var best: (Double, Airport)?
        for a in airports where abs(a.coordinate.latitude - c.latitude) < 0.2 {
            let d = Geo.quickDistance(a.coordinate, c)
            // A large airport next to a small one is the likelier one.
            let score = d / Double(a.size)
            if d <= meters, best == nil || score < best!.0 { best = (score, a) }
        }
        return best?.1
    }

    /// Airports that match what someone types: "sea", "seattle", "den".
    public func airports(matching text: String, limit: Int = 30) -> [Airport] {
        let words = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return Array(airports.filter { $0.size == 3 }.prefix(limit)) }
        var hits: [(Int, Airport)] = []
        for a in airports {
            let city = a.city.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            let rank: Int
            if a.code.lowercased() == words { rank = 0 }
            else if city == words { rank = 10 - a.size }
            else if city.hasPrefix(words) { rank = 20 - a.size }
            else if a.code.lowercased().hasPrefix(words) { rank = 30 - a.size }
            else if a.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).contains(words) { rank = 40 - a.size }
            else { continue }
            hits.append((rank, a))
        }
        return hits.sorted { ($0.0, $0.1.code) < ($1.0, $1.1.code) }.prefix(limit).map(\.1)
    }

    public func cities(matching text: String, limit: Int = 20) -> [City] { cities.matching(text, limit: limit) }

    /// The highest mountains in a part of the map, highest first.
    public func peaks(south: Double, west: Double, north: Double, east: Double, limit: Int) -> [Peak] {
        peakFile.inside(south: south, west: west, north: north, east: east, limit: limit)
    }

    /// States a line on the ground goes through, "US-CO". Only those with at least four kilometers of it,
    /// because a road beside a border river is not a trip to the other bank.
    public func states(along points: [Coordinate]) -> [String] {
        var found: [(state: String, looks: Int)] = []
        var last: Coordinate?
        for p in points {
            if let last, Geo.quickDistance(last, p) < 2000 { continue }
            last = p
            guard let state = states.area(at: p)?.code else { continue }
            if let i = found.firstIndex(where: { $0.state == state }) { found[i].looks += 1 } else { found.append((state, 1)) }
        }
        return found.filter { $0.looks >= 3 }.map { "US-" + $0.state }
    }

    static func zoneFromLongitude(_ longitude: Double) -> String {
        let hours = Int((longitude / 15).rounded())
        return hours == 0 ? "GMT" : "Etc/GMT\(hours > 0 ? "-" : "+")\(abs(hours))"
    }

    private final class Memory: @unchecked Sendable {
        struct Key: Hashable { let a: Int32, b: Int32; init(_ a: Int32, _ b: Int32) { self.a = a; self.b = b } }
        struct Answer { var city: City?, region: String?, country: String? }
        private var known: [Key: Answer] = [:]
        private let lock = NSLock()

        subscript(_ key: Key) -> Answer? {
            get { lock.withLock { known[key] } }
            set {
                lock.withLock {
                    if known.count > 40_000 { known.removeAll(keepingCapacity: true) }
                    known[key] = newValue
                }
            }
        }
    }
}

// MARK: - Files

extension Data {
    func number<T: FixedWidthInteger>(_ at: Int, _: T.Type) -> T {
        withUnsafeBytes { T(littleEndian: $0.loadUnaligned(fromByteOffset: at, as: T.self)) }
    }

    func text(_ at: Int, _ count: Int) -> String {
        String(decoding: self[(startIndex + at)..<(startIndex + at + count)], as: UTF8.self)
    }
}

/// Outlines of areas, for telling which one a point is in.
public final class Outlines: Sendable {
    private struct Shape: Sendable {
        var area: Geography.Area
        var south: Int32, west: Int32, north: Int32, east: Int32
        /// Where each ring starts in the file, and how many points it has.
        var rings: [(at: Int, count: Int)]
    }

    private let data: Data
    private let shapes: [Shape]
    public let areas: [Geography.Area]

    init(_ data: Data) {
        self.data = data
        guard data.count > 8 else { (shapes, areas) = ([], []); return }
        var result: [Shape] = [], at = 8
        for _ in 0..<Int(data.number(4, UInt32.self)) {
            let codeLength = Int(data.number(at, UInt8.self)), nameLength = Int(data.number(at + 1, UInt8.self))
            let ringCount = Int(data.number(at + 2, UInt16.self))
            let box = (0..<4).map { data.number(at + 4 + $0 * 4, Int32.self) }
            at += 20
            let area = Geography.Area(code: data.text(at, codeLength), name: data.text(at + codeLength, nameLength))
            at += codeLength + nameLength
            var rings: [(at: Int, count: Int)] = []
            for _ in 0..<ringCount {
                let count = Int(data.number(at, UInt16.self))
                rings.append((at + 2, count))
                at += 2 + count * 8
            }
            result.append(Shape(area: area, south: box[0], west: box[1], north: box[2], east: box[3], rings: rings))
        }
        shapes = result
        areas = result.map(\.area)
    }

    public func name(_ code: String) -> String? { areas.first { $0.code == code }?.name }

    public func area(at c: Coordinate) -> Geography.Area? {
        let y = Int32((c.latitude * 1e5).rounded()), x = Int32((c.longitude * 1e5).rounded())
        return data.withUnsafeBytes { bytes in
            for s in shapes where y >= s.south && y <= s.north && x >= s.west && x <= s.east {
                var inside = false
                for ring in s.rings {
                    var py = Int32(littleEndian: bytes.loadUnaligned(fromByteOffset: ring.at + (ring.count - 1) * 8, as: Int32.self))
                    var px = Int32(littleEndian: bytes.loadUnaligned(fromByteOffset: ring.at + (ring.count - 1) * 8 + 4, as: Int32.self))
                    for i in 0..<ring.count {
                        let qy = Int32(littleEndian: bytes.loadUnaligned(fromByteOffset: ring.at + i * 8, as: Int32.self))
                        let qx = Int32(littleEndian: bytes.loadUnaligned(fromByteOffset: ring.at + i * 8 + 4, as: Int32.self))
                        if (qy > y) != (py > y), Double(x) < Double(px - qx) * Double(y - qy) / Double(py - qy) + Double(qx) { inside.toggle() }
                        (px, py) = (qx, qy)
                    }
                }
                if inside { return s.area }
            }
            return nil
        }
    }

    /// Biggest ring of an area, for drawing it small.
    public func middle(of code: String) -> Coordinate? {
        guard let s = shapes.first(where: { $0.area.code == code }), let ring = s.rings.max(by: { $0.count < $1.count }) else { return nil }
        var y = 0.0, x = 0.0
        for i in 0..<ring.count {
            y += Double(data.number(ring.at + i * 8, Int32.self))
            x += Double(data.number(ring.at + i * 8 + 4, Int32.self))
        }
        return Coordinate(y / Double(ring.count) / 1e5, x / Double(ring.count) / 1e5)
    }
}

/// 137,000 towns, sorted by square of one degree.
private final class CityFile: Sendable {
    private static let rowSize = 24
    private let data: Data
    private let count: Int, rowsAt: Int, namesAt: Int
    private let regions: [(country: String, region: String?)]
    private let zones: [String]
    /// Rows of each square of one degree: (latitude + 90) * 360 + longitude + 180.
    private let squares: [Int32: Range<Int>]

    private struct Head: Decodable { var regions: [[String?]], zones: [String] }

    init(_ data: Data) {
        self.data = data
        guard data.count > 16, let head = try? JSONDecoder().decode(Head.self, from: data[16..<(16 + Int(data.number(4, UInt32.self)))]) else {
            (count, rowsAt, namesAt, regions, zones, squares) = (0, 0, 0, [], [], [:])
            return
        }
        let count = Int(data.number(8, UInt32.self)), rowsAt = 16 + Int(data.number(4, UInt32.self))
        (self.count, self.rowsAt, namesAt) = (count, rowsAt, rowsAt + count * Self.rowSize)
        regions = head.regions.map { ($0[0] ?? "", $0[1]?.isEmpty == false ? $0[1] : nil) }
        zones = head.zones
        var squares: [Int32: Range<Int>] = [:], start = 0, current = Int32.min
        data.withUnsafeBytes { bytes in
            for i in 0..<count {
                let y = Int32(littleEndian: bytes.loadUnaligned(fromByteOffset: rowsAt + i * Self.rowSize, as: Int32.self))
                let x = Int32(littleEndian: bytes.loadUnaligned(fromByteOffset: rowsAt + i * Self.rowSize + 4, as: Int32.self))
                let key = Self.square(Int((Double(y) / 1e5).rounded(.down)), Int((Double(x) / 1e5).rounded(.down)))
                if key != current {
                    if i > start { squares[current] = start..<i }
                    (current, start) = (key, i)
                }
            }
        }
        if count > start { squares[current] = start..<count }
        self.squares = squares
    }

    private static func square(_ latitude: Int, _ longitude: Int) -> Int32 {
        Int32((latitude + 90) * 360 + ((longitude + 180) % 360 + 360) % 360)
    }

    private func city(_ row: Int) -> Geography.City {
        let at = rowsAt + row * Self.rowSize
        let region = regions[Int(data.number(at + 16, UInt16.self))]
        return Geography.City(
            name: data.text(namesAt + Int(data.number(at + 12, UInt32.self)), Int(data.number(at + 20, UInt8.self))),
            region: region.region, country: region.country,
            coordinate: Coordinate(Double(data.number(at, Int32.self)) / 1e5, Double(data.number(at + 4, Int32.self)) / 1e5),
            population: Int(data.number(at + 8, UInt32.self)), timeZone: zones[Int(data.number(at + 18, UInt16.self))])
    }

    /// - Parameter reaching: Large cities count from their edge and not from their middle.
    func nearest(_ c: Coordinate, reaching: Bool = true, where fits: ((Geography.City) -> Bool)? = nil) -> Geography.City? {
        guard count > 0, c.isValid else { return nil }
        let row = Int(c.latitude.rounded(.down)), column = Int(c.longitude.rounded(.down))
        let across = cos(c.latitude * .pi / 180)
        var best: (score: Double, row: Int)?
        // The next squares are only opened when the near ones are empty, as at sea or in the desert.
        for reach in [1, 4] {
            let wide = min(Int((Double(reach) / max(across, 0.1)).rounded(.up)), 40)
            data.withUnsafeBytes { bytes in
                for y in (row - reach)...(row + reach) where y >= -90 && y < 90 {
                    for x in (column - wide)...(column + wide) {
                        for i in squares[Self.square(y, x)] ?? 0..<0 {
                            let at = rowsAt + i * Self.rowSize
                            let lat = Double(Int32(littleEndian: bytes.loadUnaligned(fromByteOffset: at, as: Int32.self))) / 1e5
                            let lon = Double(Int32(littleEndian: bytes.loadUnaligned(fromByteOffset: at + 4, as: Int32.self))) / 1e5
                            let people = Double(UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: at + 8, as: UInt32.self)))
                            var dx = abs(lon - c.longitude)
                            if dx > 180 { dx = 360 - dx }
                            let km = ((lat - c.latitude) * (lat - c.latitude) + dx * dx * across * across).squareRoot() * 111.2
                            // A town of 10,000 reaches about 2 km out, a city of a million about 17.
                            let score = reaching ? km - 0.017 * people.squareRoot() : km
                            if best == nil || score < best!.score {
                                if let fits, !fits(city(i)) { continue }
                                best = (score, i)
                            }
                        }
                    }
                }
            }
            if best != nil { break }
        }
        return best.map { city($0.row) }
    }

    func matching(_ text: String, limit: Int) -> [Geography.City] {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        // "Vail, Colorado" and "Vail, CO" look for Vail in Colorado.
        let parts = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let name = parts.first, name.count > 1 else { return [] }
        let first = name.folding(options: options, locale: nil).utf8.first
        var hits: [Geography.City] = []
        for row in 0..<count {
            let at = rowsAt + row * Self.rowSize
            let start = namesAt + Int(data.number(at + 12, UInt32.self))
            // Reading only the first letter first makes this quick enough to run while someone types.
            let letter = data[data.startIndex + start]
            if letter < 128, letter | 0x20 != first { continue }
            let city = city(row)
            guard city.name.range(of: name, options: [options, .anchored]) != nil else { continue }
            if parts.count > 1, !parts[1].isEmpty {
                let state = city.country == "US" ? Geography.shared.states.name(city.region ?? "") : nil
                let homes = [city.region, state, city.country].compactMap { $0 }
                guard homes.contains(where: { $0.range(of: parts[1], options: [options, .anchored]) != nil }) else { continue }
            }
            hits.append(city)
        }
        return Array(hits.sorted { a, b in
            let x = a.name.count == name.count, y = b.name.count == name.count
            return x != y ? x : a.population > b.population
        }.prefix(limit))
    }
}

private final class PeakFile: Sendable {
    private let data: Data
    private let count: Int

    init(_ data: Data) {
        self.data = data
        count = data.count > 12 ? Int(data.number(4, UInt32.self)) : 0
    }

    func inside(south: Double, west: Double, north: Double, east: Double, limit: Int) -> [Geography.Peak] {
        let names = 12 + count * 16
        // Rows are sorted by whole degree of latitude, so the first one is found by halving.
        var low = 0, high = count
        while low < high {
            let middle = (low + high) / 2
            if (Double(data.number(12 + middle * 16, Int32.self)) / 1e5).rounded(.down) < south.rounded(.down) { low = middle + 1 } else { high = middle }
        }
        var result: [Geography.Peak] = []
        for i in low..<max(count, low) {
            let at = 12 + i * 16
            let lat = Double(data.number(at, Int32.self)) / 1e5
            if lat.rounded(.down) > north { break }
            let lon = Double(data.number(at + 4, Int32.self)) / 1e5
            guard lat >= south, lat <= north, lon >= west, lon <= east else { continue }
            result.append(.init(name: data.text(names + Int(data.number(at + 8, UInt32.self)), Int(data.number(at + 14, UInt8.self))),
                                coordinate: Coordinate(lat, lon), height: Double(data.number(at + 12, UInt16.self))))
        }
        return Array(result.sorted { $0.height > $1.height }.prefix(limit))
    }
}
