import MilebookCore
import SwiftUI

/// Which map lies under a route.
enum MapBase: String { case relief, streets }

/// One line on a map with its kind, so an estimated part can never look recorded.
struct MapLine: Hashable {
    enum Kind: String { case recorded, estimated, unchecked, pale }
    var kind: Kind
    var points: [Coordinate]
}

extension Array where Element == RoutePiece {
    /// - Parameter check: The journey waits in Review journeys, so its line is gray.
    func lines(check: Bool = false) -> [MapLine] {
        map { MapLine(kind: check ? .unchecked : $0.isEstimated ? .estimated : .recorded, points: $0.points) }
    }
}

/// A stop with its name on the map.
struct MapStop: Hashable {
    var name: String
    var coordinate: Coordinate
    /// The one orange dot: where the route ends, or where you are now.
    var isCurrent = false
    var detail: String?
}

/// Center and zoom that show a route in the free part of a map, and where each place then is on the screen.
struct MapFit: Hashable {
    var center = Coordinate(39, -98)
    var zoom = 3.0
    var size: CGSize

    init(_ all: [Coordinate], size: CGSize, covered: UIEdgeInsets = .zero, sides: CGFloat? = nil, maxZoom: Double = 12) {
        self.size = size
        guard let first = all.first else { return }
        var box = (south: first.latitude, west: first.longitude, north: first.latitude, east: first.longitude)
        // Longitudes are kept in one piece, so a flight over the date line is not drawn around the world.
        for c in all {
            let lon = Self.near(c.longitude, first.longitude)
            box = (min(box.south, c.latitude), min(box.west, lon), max(box.north, c.latitude), max(box.east, lon))
        }
        // Room at the sides for names, which are longer than they are high.
        let free = CGRect(origin: .zero, size: size).inset(by: covered)
        let side = sides ?? min(free.width * 0.215, 120), edge = sides ?? min(free.height * 0.13, 90)
        let wide = max((box.east - box.west) / 360, 1e-7), high = max(Self.down(box.south) - Self.down(box.north), 1e-7)
        let world = min((free.width - 2 * side) / wide, (free.height - 2 * edge) / high) // width of the whole world, in points
        zoom = min(max(log2(world / 512), 0.5), maxZoom)
        let used = 512 * pow(2, zoom)
        // The middle of the route goes to the middle of the part that nothing covers.
        let x = (box.west + box.east) / 2 - (free.midX - size.width / 2) / used * 360
        let y = (Self.down(box.south) + Self.down(box.north)) / 2 - (free.midY - size.height / 2) / used
        center = Coordinate(atan(sinh(.pi * (1 - 2 * y))) * 180 / .pi, x)
    }

    func point(_ c: Coordinate) -> CGPoint {
        let used = 512 * pow(2, zoom)
        return CGPoint(x: size.width / 2 + (Self.near(c.longitude, center.longitude) - center.longitude) / 360 * used,
                       y: size.height / 2 + (Self.down(c.latitude) - Self.down(center.latitude)) * used)
    }

    static func near(_ longitude: Double, _ other: Double) -> Double {
        longitude - other > 180 ? longitude - 360 : longitude - other < -180 ? longitude + 360 : longitude
    }

    private static func down(_ latitude: Double) -> Double { (1 - asinh(tan(min(max(latitude, -85), 85) * .pi / 180)) / .pi) / 2 }
}
