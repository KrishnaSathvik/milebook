import Foundation

/// Draws gray shaded relief from open elevation data. The look follows the pictures in the design:
/// light from the north-west, soft paper grays in light mode, near black with pale ridges in dark mode.
public enum Relief {
    public enum Look: String, Sendable, CaseIterable { case light, dark }

    /// Elevation tiles are this many pixels wide.
    public static let tileSize = 256
    /// Extra pixels taken from the neighbours, so that two tiles meet without a seam.
    public static let margin = 24
    /// Finished pictures are twice as fine as the elevation, for sharp phone screens.
    public static let pictureSize = tileSize * 2

    /// Meters from one pixel of a "terrarium" elevation tile.
    @inline(__always)
    public static func meters(red: UInt8, green: UInt8, blue: UInt8) -> Float {
        Float(red) * 256 + Float(green) + Float(blue) / 256 - 32_768
    }

    /// - Parameters:
    ///   - elevation: Square of meters, `tileSize + 2 * margin` on a side, top row first.
    ///   - lakes: Which of these squares are lake, drawn like the sea.
    ///   - latitude: Middle of the tile.
    /// - Returns: `pictureSize` squared pixels, four bytes each: red, green, blue, 255.
    public static func shade(elevation: [Float], lakes: [Bool]? = nil, zoom: Int, latitude: Double, look: Look) -> [UInt8] {
        let source = tileSize + 2 * margin
        precondition(elevation.count == source * source)
        let side = source * 2, pad = margin * 2

        // The sea is flat: only land gets shading.
        var sea = elevation.map { $0 <= 0 }
        if let lakes { for i in sea.indices where lakes[i] { sea[i] = true } }
        var height = doubled(elevation.map { max($0, 0) }, side: source)
        height = blurred(height, side: side, sigma: 1.0)
        let soft = blurred(height, side: side, sigma: 4)
        let broad = blurred(height, side: side, sigma: 14)

        // Far out, mountains are drawn steeper than they are. Close up, less so.
        let away = Float(8 - zoom)
        let steepness = min(max(2.0 * powf(2, away * 0.55), 0.8), 9)
        let ridge = 350 * powf(2, away * 0.6)
        let metersPerPixel = Float(40_075_016.7 * cos(latitude * .pi / 180) / (Double(pictureSize) * pow(2, Double(zoom))))
        let scale = steepness / metersPerPixel
        let palette = Palette(look)

        var pixels = [UInt8](repeating: 255, count: pictureSize * pictureSize * 4)
        height.withUnsafeBufferPointer { h in
        soft.withUnsafeBufferPointer { s in
        broad.withUnsafeBufferPointer { b in
        pixels.withUnsafeMutableBufferPointer { out in
            for y in 0..<pictureSize {
                for x in 0..<pictureSize {
                    let i = (y + pad) * side + x + pad
                    let o = (y * pictureSize + x) * 4
                    if sea[((y + pad) / 2) * source + (x + pad) / 2] {
                        out[o] = palette.sea.0; out[o + 1] = palette.sea.1; out[o + 2] = palette.sea.2
                        continue
                    }
                    let fine = light((h[i + 1] - h[i - 1]) / 2 * scale, (h[i + side] - h[i - side]) / 2 * scale)
                    let wide = light((s[i + 1] - s[i - 1]) / 2 * scale, (s[i + side] - s[i - side]) / 2 * scale)
                    let shade = 0.72 * fine + 0.28 * 1.6 * wide
                    let above = min(max((h[i] - b[i]) / ridge, -1.2), 1.2)
                    let color = palette.color(shade: shade, above: above)
                    out[o] = color.0; out[o + 1] = color.1; out[o + 2] = color.2
                }
            }
        }}}}
        return pixels
    }

    /// Light from the north-west, 45 degrees up. Zero on flat ground, positive where the slope faces the light.
    @inline(__always)
    private static func light(_ dx: Float, _ dy: Float) -> Float {
        // Unit vector to the light: x -0.5, y 0.5 (north), z 0.70711.
        (dx * 0.5 + dy * 0.5 + 0.707_107) / (dx * dx + dy * dy + 1).squareRoot() - 0.707_107
    }

    private struct Palette {
        let flat: SIMD3<Float>, low: SIMD3<Float>, high: SIMD3<Float>
        let shadeWeight: Float, ridgeWeight: Float, down: Float, up: Float, curve: Float
        let sea: (UInt8, UInt8, UInt8)

        init(_ look: Look) {
            switch look {
            case .light:
                (flat, low, high) = (SIMD3(231, 230, 228), SIMD3(92, 95, 100), SIMD3(252, 252, 251))
                (shadeWeight, ridgeWeight, down, up, curve) = (0.95, 0.14, 1.75, 5, 1)
                sea = (0xF3, 0xF2, 0xEE)
            case .dark:
                (flat, low, high) = (SIMD3(43, 45, 49), SIMD3(6, 7, 9), SIMD3(240, 242, 245))
                (shadeWeight, ridgeWeight, down, up, curve) = (1.05, 0.30, 4.0, 2.3, 1.2)
                sea = (0x10, 0x12, 0x15)
            }
        }

        @inline(__always)
        func color(shade: Float, above: Float) -> (UInt8, UInt8, UInt8) {
            let s = shade * shadeWeight + above * ridgeWeight
            var t = 1 - expf(s < 0 ? s * down : -s * up)
            if curve != 1 { t = powf(t, curve) }
            let c = flat + ((s < 0 ? low : high) - flat) * t
            return (UInt8(min(max(c.x, 0), 255)), UInt8(min(max(c.y, 0), 255)), UInt8(min(max(c.z, 0), 255)))
        }
    }

    /// Twice the width and height, with straight lines between the samples.
    static func doubled(_ a: [Float], side n: Int) -> [Float] {
        let m = n * 2
        var wide = [Float](repeating: 0, count: m * n)
        for y in 0..<n {
            for x in 0..<n {
                let here = a[y * n + x]
                wide[y * m + 2 * x] = 0.75 * here + 0.25 * a[y * n + max(x - 1, 0)]
                wide[y * m + 2 * x + 1] = 0.75 * here + 0.25 * a[y * n + min(x + 1, n - 1)]
            }
        }
        var out = [Float](repeating: 0, count: m * m)
        for y in 0..<n {
            let above = max(y - 1, 0) * m, below = min(y + 1, n - 1) * m, here = y * m
            for x in 0..<m {
                out[2 * y * m + x] = 0.75 * wide[here + x] + 0.25 * wide[above + x]
                out[(2 * y + 1) * m + x] = 0.75 * wide[here + x] + 0.25 * wide[below + x]
            }
        }
        return out
    }

    static func blurred(_ a: [Float], side n: Int, sigma: Float) -> [Float] {
        let radius = Int((sigma * 3).rounded(.up))
        var kernel = (-radius...radius).map { expf(-Float($0 * $0) / (2 * sigma * sigma)) }
        let sum = kernel.reduce(0, +)
        for i in kernel.indices { kernel[i] /= sum }

        var across = [Float](repeating: 0, count: n * n)
        var out = across
        a.withUnsafeBufferPointer { a in
        kernel.withUnsafeBufferPointer { k in
        across.withUnsafeMutableBufferPointer { across in
        out.withUnsafeMutableBufferPointer { out in
            for y in 0..<n {
                let row = y * n
                for x in 0..<n {
                    var v: Float = 0
                    if x >= radius && x < n - radius {
                        for i in 0..<k.count { v += k[i] * a[row + x - radius + i] }
                    } else {
                        for i in 0..<k.count { v += k[i] * a[row + min(max(x - radius + i, 0), n - 1)] }
                    }
                    across[row + x] = v
                }
            }
            // Down the columns, one whole row at a time, which is much kinder to memory.
            for y in 0..<n {
                for i in 0..<k.count {
                    let from = min(max(y - radius + i, 0), n - 1) * n, weight = k[i], to = y * n
                    for x in 0..<n { out[to + x] += weight * across[from + x] }
                }
            }
        }}}}
        return out
    }
}

/// A map tile address, as used by every web map.
public struct Tile: Hashable, Sendable {
    public var z: Int, x: Int, y: Int

    public init(z: Int, x: Int, y: Int) {
        (self.z, self.x, self.y) = (z, x, y)
    }

    public var middleLatitude: Double {
        atan(sinh(.pi * (1 - 2 * (Double(y) + 0.5) / pow(2, Double(z))))) * 180 / .pi
    }

    /// The tile `dx` to the east and `dy` to the south. Wraps around the world, and stops at the poles.
    public func neighbor(_ dx: Int, _ dy: Int) -> Tile? {
        let n = 1 << z, ny = y + dy
        guard ny >= 0, ny < n else { return nil }
        return Tile(z: z, x: ((x + dx) % n + n) % n, y: ny)
    }
}
