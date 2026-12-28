import MapLibre
import MilebookCore
import SwiftUI

/// Writes the map's look as a MapLibre style. Colors come from the design tokens.
enum MapStyle {
    static let playedID = "played"

    /// A blank page to start from, so nothing is loaded before the real style is ready.
    static let empty: URL = write(["version": 8, "sources": [:], "layers": []], name: "empty")

    @MainActor static func file(route: [RoutePiece], lineWidth: CGFloat, traits: UITraitCollection) -> URL {
        let isDark = traits.userInterfaceStyle == .dark
        let look: Relief.Look = isDark ? .dark : .light
        func color(_ c: Color) -> String { hex(UIColor(c).resolvedColor(with: traits)) }

        let lines: [[String: Any]] = route.map { piece in
            ["type": "Feature", "properties": ["estimated": piece.isEstimated],
             "geometry": ["type": "LineString", "coordinates": piece.points.map { [$0.longitude, $0.latitude] }]]
        }
        let nothing: [String: Any] = ["type": "FeatureCollection", "features": [Any]()]
        var sources: [String: Any] = [
            "relief": ["type": "raster", "tiles": [ReliefTileProtocol.template(look)], "tileSize": 128, "minzoom": 0, "maxzoom": 13],
            "route": ["type": "geojson", "data": ["type": "FeatureCollection", "features": lines], "tolerance": 0.2],
            playedID: ["type": "geojson", "data": nothing],
        ]
        var layers: [[String: Any]] = [
            ["id": "paper", "type": "background", "paint": ["background-color": isDark ? "#2B2D31" : "#E7E6E4"]],
            ["id": "relief", "type": "raster", "source": "relief", "paint": ["raster-fade-duration": 0]],
        ]
        for (index, file) in roadFiles(near: route).enumerated() {
            sources["roads\(index)"] = ["type": "geojson", "data": file.absoluteString]
            layers.append(["id": "roads\(index)", "type": "line", "source": "roads\(index)",
                           "layout": ["line-cap": "round", "line-join": "round"],
                           "paint": ["line-color": color(MB.Colors.mapRoad), "line-opacity": 0.6,
                                     // Main roads only fit the land roughly, so they fade out close up.
                                     "line-width": ["interpolate", ["linear"], ["zoom"], 4, 0.4, 6, 1.1, 9, 1.4],
                                     "line-opacity-transition": ["duration": 0]]])
        }
        let known = color(MB.Colors.routeKnown), casing = color(MB.Colors.routeCasing)
        layers += lineLayers(prefix: "route", source: "route", color: known, casing: casing, width: lineWidth)
        layers += lineLayers(prefix: "played", source: playedID, color: known, casing: nil, width: lineWidth)
        remainingColor = UIColor(MB.Colors.routeRemaining).resolvedColor(with: traits)
        knownColor = UIColor(MB.Colors.routeKnown).resolvedColor(with: traits)
        return write(["version": 8, "sources": sources, "layers": layers], name: "map-\(UUID().uuidString.prefix(8))")
    }

    @MainActor private static var remainingColor = UIColor.gray
    @MainActor private static var knownColor = UIColor.blue

    /// While a route plays, the part still to come is pale.
    @MainActor static func setPlaying(_ playing: Bool, in style: MLNStyle) {
        for id in ["route-solid", "route-dashed"] {
            (style.layer(withIdentifier: id) as? MLNLineStyleLayer)?.lineColor =
                NSExpression(forConstantValue: playing ? remainingColor : knownColor)
        }
    }

    /// Recorded is solid. Estimated is always dashed.
    private static func lineLayers(prefix: String, source: String, color: String, casing: String?, width: CGFloat) -> [[String: Any]] {
        let round: [String: Any] = ["line-cap": "round", "line-join": "round"]
        var layers: [[String: Any]] = []
        if let casing {
            layers.append(["id": "\(prefix)-casing", "type": "line", "source": source, "layout": round,
                           "paint": ["line-color": casing, "line-width": width + MB.RouteMark.casingExtra]])
        }
        layers.append(["id": "\(prefix)-solid", "type": "line", "source": source, "layout": round,
                       "filter": ["==", ["get", "estimated"], false],
                       "paint": ["line-color": color, "line-width": width]])
        layers.append(["id": "\(prefix)-dashed", "type": "line", "source": source, "layout": round,
                       "filter": ["==", ["get", "estimated"], true],
                       "paint": ["line-color": color, "line-width": width,
                                 "line-dasharray": [MB.RouteMark.dashOn, MB.RouteMark.dashOff]]])
        return layers
    }

    /// Main roads ship with the app in squares of 10 degrees. Only the ones around the route are opened.
    private static func roadFiles(near route: [RoutePiece]) -> [URL] {
        var squares = Set<[Int]>()
        for c in route.flatMap(\.points) {
            for dx in [-2.0, 2.0] { for dy in [-1.5, 1.5] {
                squares.insert([Int(((c.longitude + dx) / 10).rounded(.down)) * 10, Int(((c.latitude + dy) / 10).rounded(.down)) * 10])
            } }
        }
        return squares.sorted { $0.lexicographicallyPrecedes($1) }.prefix(12).compactMap {
            Bundle.main.url(forResource: "roads_\($0[0])_\($0[1])", withExtension: "geojson")
        }
    }

    private static func hex(_ color: UIColor) -> String {
        var (r, g, b, a) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    /// The style holds the route, so it lives in the app's own temporary folder and older ones are cleared.
    private static func write(_ style: [String: Any], name: String) -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "styles", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let old = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        for file in old {
            let made = (try? file.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .now
            if made.timeIntervalSinceNow < -600 { try? FileManager.default.removeItem(at: file) }
        }
        let url = folder.appending(path: "\(name).json")
        try? JSONSerialization.data(withJSONObject: style).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return url
    }
}
