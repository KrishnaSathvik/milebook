import Foundation

/// The land as thin contour lines, seen from above and a little behind: the picture on the year recap.
/// The lines come from real heights and hide behind the mountains in front of them.
public struct TerrainView: Sendable {
    public let width: Int, height: Int
    /// How strong the line is at each pixel, from 0 to 255. The colors are up to the screen.
    public private(set) var lines: [UInt8]
    /// Row where the land ends and the sky begins, for each column.
    public private(set) var skyline: [Int]

    private let middle: Coordinate
    private let grid: Grid
    private let camera: Camera

    /// Heights on a square of land.
    public struct Grid: Sendable {
        public var side: Int
        /// Row by row, from the north-west.
        public var meters: [Float]
        public var south: Double, west: Double, north: Double, east: Double

        public init(side: Int, meters: [Float], south: Double, west: Double, north: Double, east: Double) {
            (self.side, self.meters, self.south, self.west, self.north, self.east) = (side, meters, south, west, north, east)
        }

        /// Middle of the sample in a row and column.
        public func coordinate(_ row: Int, _ column: Int) -> Coordinate {
            Coordinate(north - (north - south) * Double(row) / Double(side - 1), west + (east - west) * Double(column) / Double(side - 1))
        }

        func height(_ latitude: Double, _ longitude: Double) -> Float {
            let y = (north - latitude) / (north - south) * Double(side - 1), x = (longitude - west) / (east - west) * Double(side - 1)
            guard y >= 0, x >= 0, y < Double(side - 1), x < Double(side - 1) else { return .nan }
            let r = Int(y), c = Int(x), fy = Float(y - Double(r)), fx = Float(x - Double(c))
            let i = r * side + c
            let top = meters[i] * (1 - fx) + meters[i + 1] * fx, low = meters[i + side] * (1 - fx) + meters[i + side + 1] * fx
            return top * (1 - fy) + low * fy
        }
    }

    private struct Camera: Sendable {
        /// Kilometers east and north of the middle.
        var x: Double, y: Double
        /// Kilometers up, with the mountains already drawn higher than they are.
        var z: Double
        var forward: (x: Double, y: Double)
        var focal: Double
        var horizon: Double
    }

    /// Mountains are drawn this much steeper than they are.
    static let steep = 6.0

    /// The square of land that a view of this route needs.
    public static func area(of route: [Coordinate]) -> (south: Double, west: Double, north: Double, east: Double)? {
        guard let first = route.first else { return nil }
        var box = (south: first.latitude, west: first.longitude, north: first.latitude, east: first.longitude)
        for c in route { box = (min(box.south, c.latitude), min(box.west, c.longitude), max(box.north, c.latitude), max(box.east, c.longitude)) }
        let across = cos((box.south + box.north) / 2 * .pi / 180)
        let km = min(max((box.north - box.south) * 111.2, (box.east - box.west) * 111.2 * across, 8), 2500)
        let half = km * 1.5 / 111.2, mid = ((box.south + box.north) / 2, (box.west + box.east) / 2)
        return (max(mid.0 - half, -84), mid.1 - half / across, min(mid.0 + half, 84), mid.1 + half / across)
    }

    public init(grid: Grid, route: [Coordinate], width: Int, height: Int) {
        (self.width, self.height) = (width, height)
        // Small bumps would turn into hundreds of tiny rings.
        var grid = grid
        grid.meters = Relief.blurred(grid.meters.map { $0.isNaN ? 0 : $0 }, side: grid.side, sigma: Float(grid.side) / 560)
        self.grid = grid
        middle = Coordinate((grid.south + grid.north) / 2, (grid.west + grid.east) / 2)
        let across = cos(middle.latitude * .pi / 180)
        let mid = middle
        func flat(_ c: Coordinate) -> (x: Double, y: Double) { ((c.longitude - mid.longitude) * 111.2 * across, (c.latitude - mid.latitude) * 111.2) }
        let line = route.isEmpty ? [mid] : route
        let points = line.map(flat)
        let size = max(points.map { max(abs($0.x), abs($0.y)) }.max() ?? 10, 4)
        // Look toward the end of the trip, so that it is always in sight.
        let center = (x: points.map(\.x).reduce(0, +) / Double(points.count), y: points.map(\.y).reduce(0, +) / Double(points.count)), end = points[points.count - 1]
        var dx = end.x - center.x, dy = end.y - center.y
        let far = (dx * dx + dy * dy).squareRoot()
        if far < size * 0.08 { (dx, dy) = (0.5, 0.86) } else { (dx, dy) = (dx / far, dy / far) }
        // Turned a little, so the end sits right of the middle and not on the center line.
        let turn = 0.16
        let f = (x: dx * cos(turn) - dy * sin(turn), y: dx * sin(turn) + dy * cos(turn))
        let back = size * 1.24
        let w = Double(width)
        camera = Camera(x: center.x - f.x * back, y: center.y - f.y * back, z: size * 0.33 + Double(grid.meters.lazy.filter { !$0.isNaN }.max() ?? 0) / 1000 * Self.steep * 0.62,
                        forward: f, focal: w * 1.18, horizon: Double(height) * 0.02)
        (lines, skyline) = ([], [])
        draw(size: size, across: across)
    }

    /// Where a place on the land is in the picture, in pixels. Nil when it is behind you.
    public func point(_ c: Coordinate) -> (x: Double, y: Double)? {
        let across = cos(middle.latitude * .pi / 180)
        let x = (c.longitude - middle.longitude) * 111.2 * across - camera.x, y = (c.latitude - middle.latitude) * 111.2 - camera.y
        let ahead = x * camera.forward.x + y * camera.forward.y, side = x * camera.forward.y - y * camera.forward.x
        guard ahead > 0.5 else { return nil }
        let h = grid.height(c.latitude, c.longitude)
        let z = Double(h.isNaN ? 0 : max(h, 0)) / 1000 * Self.steep
        return (Double(width) / 2 + side / ahead * camera.focal, camera.horizon + (camera.z - z) / ahead * camera.focal)
    }

    private mutating func draw(size: Double, across: Double) {
        let nothing = Float.nan
        var heights = [Float](repeating: nothing, count: width * height), depth = [Float](repeating: .infinity, count: width * height)
        var skyline = [Int](repeating: height, count: width)
        let far = size * 4.6
        // One column at a time, from near to far. What is drawn first hides what comes after.
        for column in 0..<width {
            let side = (Double(column) + 0.5 - Double(width) / 2) / camera.focal
            let dx = camera.forward.x + side * camera.forward.y, dy = camera.forward.y - side * camera.forward.x
            var lowest = height, d = size * 0.12
            var before: (row: Double, meters: Float)?
            while d < far, lowest > 0 {
                let x = camera.x + dx * d, y = camera.y + dy * d
                let m = grid.height(middle.latitude + y / 111.2, middle.longitude + x / 111.2 / across)
                if m.isNaN { if before != nil { break }; d += size * 0.01; continue }
                let land = max(m, 0)
                let row = camera.horizon + (camera.z - Double(land) / 1000 * Self.steep) / d * camera.focal
                if let b = before, row < b.row, row < Double(lowest) {
                    let top = max(Int(row.rounded(.up)), 0)
                    if top < lowest {
                        for r in top..<lowest {
                            let t = Float((b.row - Double(r)) / max(b.row - row, 1e-6))
                            heights[r * width + column] = b.meters + (land - b.meters) * min(max(t, 0), 1)
                            depth[r * width + column] = Float(d)
                        }
                        lowest = top
                    }
                }
                before = (row, land)
                d *= 1.0035
            }
            skyline[column] = lowest
        }
        self.skyline = skyline

        // Enough lines to show the shape, few enough to stay lines.
        let known = heights.filter { !$0.isNaN }
        let range = (known.max() ?? 0) - (known.min() ?? 0)
        let step = [5, 10, 20, 40, 60, 100, 150, 200].first { range / Float($0) <= 36 } ?? 250
        var out = [UInt8](repeating: 0, count: width * height)
        let gap = Float(step), thin = Float(width) / 393 * 0.55
        for r in 1..<(height - 1) {
            for c in 1..<(width - 1) {
                let i = r * width + c, h = heights[i]
                if h.isNaN { continue }
                let up = heights[i - width]
                // The edge of a mountain against the sky or against the land behind it.
                if up.isNaN || depth[i - width] > depth[i] * 1.16 { out[i] = 200; continue }
                let gx = (heights[i + 1] - heights[i - 1]) / 2, gy = (heights[i + width] - up) / 2
                if gx.isNaN || gy.isNaN { continue }
                if h <= 0.5 { continue }
                let slope = (gx * gx + gy * gy).squareRoot() / gap // lines per pixel
                if slope < 1e-6 { continue }
                let v = h / gap, off = abs(v - v.rounded()) / slope
                // Far away the lines would run together into white, so they get fainter there.
                let crowd = min(max((0.30 - slope) / 0.22, 0), 1)
                let strength = min(max(thin + 0.5 - off, 0), 1) * (0.18 + 0.82 * crowd)
                // Close by there is room for a line in between, so the land in front isn't empty.
                let room = min(max((0.075 - slope) / 0.03, 0), 1), w = v * 2, between = abs(w - w.rounded()) / (slope * 2)
                let more = min(max(thin + 0.5 - between, 0), 1) * room * 0.85
                out[i] = UInt8(min(max(strength, more) * 215, 255))
            }
        }
        lines = out
    }
}
