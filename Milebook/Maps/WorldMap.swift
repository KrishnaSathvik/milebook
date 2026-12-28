import MilebookCore
import MilebookStore
import SwiftUI

/// The world in relief with your flights and cities. The picture is in the app, so this map never needs a connection.
struct WorldMap: View {
    var flights: [WorldFlight] = []
    var cities: [Coordinate] = []
    /// The most recent place, the one orange dot.
    var latest: Coordinate?

    var body: some View {
        let size = WorldProjection.size
        Image(.worldRelief)
            .resizable()
            .aspectRatio(size.width / size.height, contentMode: .fit)
            .overlay {
                Canvas { context, space in
                    let scale = space.width / size.width
                    func point(_ c: Coordinate) -> CGPoint {
                        let p = WorldProjection.point(c)
                        return CGPoint(x: p.x * scale, y: p.y * scale)
                    }
                    for flight in flights { draw(flight, &context, point) }

                    let ends = unique(flights.flatMap { [$0.from, $0.to] }.map(point), apart: 7)
                    for p in spread(cities.map(point), awayFrom: ends) {
                        context.fill(circle(p, 0.95), with: .color(MB.Colors.routeKnown))
                    }
                    for p in ends {
                        context.fill(circle(p, 3), with: .color(MB.Colors.routeKnown))
                        context.fill(circle(p, 1.75), with: .color(MB.Colors.background))
                    }
                    if let latest {
                        context.fill(circle(point(latest), 4.4), with: .color(MB.Colors.stopFill))
                        context.fill(circle(point(latest), 2.9), with: .color(MB.Colors.selected))
                    }
                }
            }
    }

    private func draw(_ flight: WorldFlight, _ context: inout GraphicsContext, _ point: (Coordinate) -> CGPoint) {
        var path = Path(), last: CGPoint?
        for c in Geo.shortestPath(flight.from, flight.to) {
            let p = point(c)
            // A flight that leaves one edge of the map comes back in at the other.
            if let last, abs(last.x - p.x) < 150 { path.addLine(to: p) } else { path.move(to: p) }
            last = p
        }
        let width = MB.RouteWidth.world
        context.stroke(path, with: .color(MB.Colors.routeKnown),
                       style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: flight.isEstimated ? [2.7, 3.2] : []))
    }

    private func circle(_ p: CGPoint, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
    }

    private func unique(_ points: [CGPoint], apart: CGFloat) -> [CGPoint] {
        points.reduce(into: []) { kept, p in
            if !kept.contains(where: { hypot($0.x - p.x, $0.y - p.y) < apart }) { kept.append(p) }
        }
    }

    /// Dots that would run into each other are drawn once, so a well-traveled region stays readable.
    private func spread(_ points: [CGPoint], awayFrom ends: [CGPoint]) -> [CGPoint] {
        unique(points, apart: 4.6).filter { p in !ends.contains { hypot($0.x - p.x, $0.y - p.y) < 4.5 } }
    }
}
