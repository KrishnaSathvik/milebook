import Foundation
import Testing
@testable import MilebookCore

@Suite struct ReliefTests {
    let side = Relief.tileSize + 2 * Relief.margin

    private func pixel(_ p: [UInt8], _ x: Int, _ y: Int) -> [UInt8] {
        let i = (y * Relief.pictureSize + x) * 4
        return Array(p[i..<i + 4])
    }

    @Test func flatLandAndSeaAreEven() {
        let land = Relief.shade(elevation: .init(repeating: 1600, count: side * side), zoom: 8, latitude: 40, look: .light)
        #expect(land.count == Relief.pictureSize * Relief.pictureSize * 4)
        #expect(pixel(land, 0, 0) == [231, 230, 228, 255] && pixel(land, 511, 300) == [231, 230, 228, 255])
        let sea = Relief.shade(elevation: .init(repeating: -3000, count: side * side), zoom: 8, latitude: 40, look: .dark)
        #expect(pixel(sea, 200, 200) == [0x10, 0x12, 0x15, 255])
    }

    @Test(arguments: Relief.Look.allCases)
    func lightComesFromTheNorthWest(_ look: Relief.Look) {
        // A ridge running from south-west to north-east.
        var e = [Float](repeating: 0, count: side * side)
        for y in 0..<side { for x in 0..<side { e[y * side + x] = 3000 - Float(abs(x + y - side)) * 20 } }
        let p = Relief.shade(elevation: e, zoom: 8, latitude: 40, look: look)
        #expect(pixel(p, 180, 180)[0] > pixel(p, 330, 330)[0])
    }

    @Test func neighboursMeetWithoutASeam() {
        // The same hills cut into two tiles side by side.
        func height(_ x: Int, _ y: Int) -> Float { 2000 + 400 * sinf(Float(x) / 9) * cosf(Float(y) / 13) }
        func tile(_ offset: Int) -> [UInt8] {
            var e = [Float]()
            for y in 0..<side { for x in 0..<side { e.append(height(x - Relief.margin + offset, y - Relief.margin)) } }
            return Relief.shade(elevation: e, zoom: 8, latitude: 40, look: .light)
        }
        let west = tile(0), east = tile(Relief.tileSize)
        for y in stride(from: 0, to: 512, by: 7) {
            #expect(abs(Int(pixel(west, 511, y)[0]) - Int(pixel(east, 0, y)[0])) < 12)
        }
    }

    @Test func terrariumDecoding() {
        #expect(Relief.meters(red: 128, green: 0, blue: 0) == 0)
        #expect(Relief.meters(red: 134, green: 87, blue: 128) == 1623.5)
    }

    @Test func tilesWrapAroundTheWorld() {
        #expect(Tile(z: 3, x: 0, y: 2).neighbor(-1, 0) == Tile(z: 3, x: 7, y: 2))
        #expect(Tile(z: 3, x: 0, y: 0).neighbor(0, -1) == nil)
        #expect(abs(Tile(z: 1, x: 0, y: 0).middleLatitude - 66.51) < 0.01)
    }

    /// Lake Superior has holes in the elevation data and no sea level, so it comes from its shore line.
    @Test func bigLakesAreWater() throws {
        func isWater(_ latitude: Double, _ longitude: Double, zoom: Int) -> Bool {
            let world = Double(256 << zoom), r = latitude * .pi / 180
            let x = (longitude + 180) / 360 * world, y = (1 - log(tan(r) + 1 / cos(r)) / .pi) / 2 * world
            let tile = Tile(z: zoom, x: Int(x) / 256, y: Int(y) / 256), side = Relief.tileSize + 2 * Relief.margin
            return Lakes.mask(tile)?[(Int(y) % 256 + Relief.margin) * side + Int(x) % 256 + Relief.margin] ?? false
        }
        #expect(Lakes.all.count == 406)
        for zoom in [3, 5, 8, 12] {
            #expect(isWater(47.5, -86.5, zoom: zoom))
            #expect(isWater(43.5, -87.0, zoom: zoom))
            #expect(!isWater(41.6, -88.3, zoom: zoom))
            #expect(!isWater(39.7, -105.0, zoom: zoom))
        }
        #expect(!isWater(48.0, -88.9, zoom: 8)) // Isle Royale, an island in the lake
        #expect(isWater(39.1, -120.04, zoom: 9)) // Lake Tahoe
    }
}
