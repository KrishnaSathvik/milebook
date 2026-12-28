import Foundation

/// The Natural Earth projection, used by the world map on Home.
/// The relief picture in the app was drawn with the same numbers, so a place lands on the right spot.
public struct WorldProjection: Sendable {
    /// Size of the world picture, in points.
    public static let size = (width: 393.0, height: 182.0)
    static let centerLongitude = -95.98
    static let scale = 75.04
    static let centerX = 195.21
    static let equatorY = 106.18

    /// Position on the world picture, in points from the top left.
    public static func point(_ c: Coordinate) -> (x: Double, y: Double) {
        var degrees = c.longitude - centerLongitude
        while degrees > 180 { degrees -= 360 }
        while degrees < -180 { degrees += 360 }
        let lambda = degrees * .pi / 180
        let phi = c.latitude * .pi / 180
        let p2 = phi * phi, p4 = p2 * p2
        let x = lambda * (0.8707 + p2 * (-0.131979 + p2 * (-0.013791 + p4 * p2 * (0.003971 - 0.001529 * p2))))
        let y = phi * (1.007226 + p2 * (0.015085 + p4 * (-0.044475 + 0.028874 * p2 - 0.005916 * p4)))
        return (centerX + scale * x, equatorY - scale * y)
    }
}
