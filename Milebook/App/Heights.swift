import Foundation
import MilebookCore

/// Heights along a route and of a whole piece of land, out of the same open tiles that make the relief.
enum Heights {
    static func profile(_ route: [RoutePiece]) async -> ElevationProfile? {
        let places = ElevationProfile.places(on: route)
        guard places.count > 1 else { return nil }
        // Fine enough for the length of the route, and never more than a few dozen tiles.
        let meters = route.reduce(0) { $0 + $1.meters }
        let zoom = meters < 40_000 ? 12 : meters < 250_000 ? 11 : meters < 900_000 ? 9 : 7
        guard let samples = await heights(at: places, zoom: zoom) else { return nil }
        return ElevationProfile(samples: samples)
    }

    static func heights(at places: [Coordinate], zoom: Int) async -> [Double]? {
        var tiles: [Tile: [Float]] = [:]
        let wanted = Set(places.map { spot($0, zoom).tile })
        guard wanted.count < 120 else { return nil }
        await withTaskGroup(of: (Tile, [Float]?).self) { group in
            for t in wanted { group.addTask { (t, try? await ElevationTiles.shared.meters(t)) } }
            for await (t, m) in group { tiles[t] = m }
        }
        guard tiles.count == wanted.count else { return nil }
        return places.map { c in let s = spot(c, zoom); return between(tiles[s.tile]!, s.x, s.y) }
    }

    /// A square of land for the recap picture.
    static func grid(_ area: (south: Double, west: Double, north: Double, east: Double), side: Int = 420) async -> TerrainView.Grid? {
        let grid = TerrainView.Grid(side: side, meters: [], south: area.south, west: area.west, north: area.north, east: area.east)
        let width = (area.east - area.west) / 360
        let zoom = min(max(Int(log2(Double(side) / (width * 256)).rounded(.up)), 2), 11)
        var places: [Coordinate] = []
        places.reserveCapacity(side * side)
        for r in 0..<side { for c in 0..<side { places.append(grid.coordinate(r, c)) } }
        guard let meters = await heights(at: places, zoom: zoom) else { return nil }
        return TerrainView.Grid(side: side, meters: meters.map(Float.init), south: area.south, west: area.west, north: area.north, east: area.east)
    }

    private static func spot(_ c: Coordinate, _ zoom: Int) -> (tile: Tile, x: Double, y: Double) {
        let n = pow(2.0, Double(zoom)), size = Double(Relief.tileSize)
        let x = ((c.longitude + 180) / 360 * n).truncatingRemainder(dividingBy: n)
        let y = (1 - asinh(tan(min(max(c.latitude, -85), 85) * .pi / 180)) / .pi) / 2 * n
        let tx = min(max(Int(x < 0 ? x + n : x), 0), Int(n) - 1), ty = min(max(Int(y), 0), Int(n) - 1)
        return (Tile(z: zoom, x: tx, y: ty), ((x < 0 ? x + n : x) - Double(tx)) * size - 0.5, (y - Double(ty)) * size - 0.5)
    }

    private static func between(_ m: [Float], _ x: Double, _ y: Double) -> Double {
        let n = Relief.tileSize, x0 = min(max(Int(x), 0), n - 2), y0 = min(max(Int(y), 0), n - 2)
        let fx = min(max(x - Double(x0), 0), 1), fy = min(max(y - Double(y0), 0), 1)
        let a = Double(m[y0 * n + x0]), b = Double(m[y0 * n + x0 + 1]), c = Double(m[(y0 + 1) * n + x0]), d = Double(m[(y0 + 1) * n + x0 + 1])
        return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy
    }
}
