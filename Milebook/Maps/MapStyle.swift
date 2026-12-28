import MapLibre
import MilebookCore
import SwiftUI

/// Writes the map's look as a MapLibre style. Colors come from the design tokens.
enum MapStyle {
    static let routeID = "route", playedID = "played"

    /// A blank page to start from, so nothing is loaded before the real style is ready.
    static let empty: URL = write(["version": 8, "sources": [:], "layers": []], name: "empty")

    /// - Parameters:
    ///   - routeFile: Lines from a file, for the map with every journey on it. Otherwise the lines are put in later.
    ///   - roads: Files with main roads to draw on the relief.
    @MainActor static func file(base: MapBase, isDark: Bool, lineWidth: CGFloat, roads: [URL] = [], routeFile: URL? = nil, hasRoute: Bool = true) -> URL {
        let traits = UITraitCollection(userInterfaceStyle: isDark ? .dark : .light)
        func color(_ c: Color) -> String { hex(UIColor(c).resolvedColor(with: traits)) }
        var sources: [String: Any] = [:], layers: [[String: Any]] = []
        switch base {
        case .relief:
            layers.append(["id": "paper", "type": "background", "paint": ["background-color": isDark ? "#2B2D31" : "#E7E6E4"]])
            if AppSettings.shared.loadsMaps {
                sources["relief"] = ["type": "raster", "tiles": [ReliefTileProtocol.template(isDark ? .dark : .light)], "tileSize": 128, "minzoom": 0, "maxzoom": 13]
                layers.append(["id": "relief", "type": "raster", "source": "relief", "paint": ["raster-fade-duration": 0]])
            }
            for (index, file) in roads.enumerated() {
                sources["roads\(index)"] = ["type": "geojson", "data": file.absoluteString]
                layers.append(["id": "roads\(index)", "type": "line", "source": "roads\(index)", "minzoom": 4.4,
                               "layout": ["line-cap": "round", "line-join": "round"],
                               "paint": ["line-color": color(MB.Colors.mapRoad), "line-opacity": 0.6,
                                         // Main roads only fit the land roughly, so they fade out close up.
                                         "line-width": ["interpolate", ["linear"], ["zoom"], 4, 0.4, 6, 1.1, 9, 1.4],
                                         "line-opacity-transition": ["duration": 0]]])
            }
        case .streets:
            let look = Streets(isDark: isDark)
            layers.append(["id": "paper", "type": "background", "paint": ["background-color": look.blocks]])
            if AppSettings.shared.loadsMaps {
                sources["streets"] = StreetTiles.source
                layers += look.layers
            }
        }
        if hasRoute {
            let nothing: [String: Any] = ["type": "FeatureCollection", "features": [Any]()]
            sources[routeID] = ["type": "geojson", "data": routeFile.map { $0.absoluteString as Any } ?? nothing, "tolerance": 0.2]
            sources[playedID] = ["type": "geojson", "data": nothing]
            let known = color(MB.Colors.routeKnown), casing = color(MB.Colors.routeCasing)
            layers += lineLayers(prefix: routeID, source: routeID, color: known, casing: casing, width: lineWidth, unchecked: color(MB.Colors.routeUnchecked), pale: color(MB.Colors.routeRemaining))
            layers += lineLayers(prefix: playedID, source: playedID, color: known, casing: nil, width: lineWidth, unchecked: known, pale: known)
        }
        return write(["version": 8, "sources": sources, "layers": layers], name: "map-\(UUID().uuidString.prefix(8))")
    }

    /// While a route plays, the part still to come is pale.
    @MainActor static func setPlaying(_ playing: Bool, in style: MLNStyle, traits: UITraitCollection) {
        let color = UIColor(playing ? MB.Colors.routeRemaining : MB.Colors.routeKnown).resolvedColor(with: traits)
        for id in ["\(routeID)-solid", "\(routeID)-dashed"] {
            (style.layer(withIdentifier: id) as? MLNLineStyleLayer)?.lineColor = NSExpression(forConstantValue: color)
        }
    }

    /// Recorded is solid. Estimated is always dashed. Unchecked is gray.
    private static func lineLayers(prefix: String, source: String, color: String, casing: String?, width: CGFloat, unchecked: String, pale: String) -> [[String: Any]] {
        let round: [String: Any] = ["line-cap": "round", "line-join": "round"]
        var layers: [[String: Any]] = []
        if let casing {
            layers.append(["id": "\(prefix)-casing", "type": "line", "source": source, "layout": round,
                           "paint": ["line-color": casing, "line-width": width + MB.RouteMark.casingExtra]])
        }
        func line(_ name: String, _ kind: MapLine.Kind, _ color: String) -> [String: Any] {
            var paint: [String: Any] = ["line-color": color, "line-width": width]
            if kind == .estimated { paint["line-dasharray"] = [MB.RouteMark.dashOn, MB.RouteMark.dashOff] }
            return ["id": "\(prefix)-\(name)", "type": "line", "source": source, "layout": round, "filter": ["==", ["get", "kind"], kind.rawValue], "paint": paint]
        }
        return layers + [line("pale", .pale, pale), line("unchecked", .unchecked, unchecked), line("solid", .recorded, color), line("dashed", .estimated, color)]
    }

    /// Main roads ship with the app in squares of 10 degrees. Only the ones around the route are opened.
    static func roadFiles(near points: [Coordinate]) -> [URL] {
        var squares = Set<[Int]>()
        for c in points {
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

    /// Styles live in the app's own temporary folder, and older ones are cleared.
    static func write(_ style: Any, name: String) -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "styles", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let old = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        for file in old where file.lastPathComponent != "empty.json" {
            let made = (try? file.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .now
            if made.timeIntervalSinceNow < -3600 { try? FileManager.default.removeItem(at: file) }
        }
        let url = folder.appending(path: "\(name).json")
        try? JSONSerialization.data(withJSONObject: style).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return url
    }
}

/// The quiet street map: white streets on warm gray, or gray on near black. No names of shops, no colors.
private struct Streets {
    let isDark: Bool
    var blocks: String { isDark ? "#1B1D21" : "#E4E3DE" }

    var layers: [[String: Any]] {
        let green = isDark ? "#22282A" : "#CFD1CA", water = isDark ? "#1C2A38" : "#BFC6D0"
        let main = isDark ? "#3A3F46" : "#FFFFFF", small = isDark ? "#2B2E34" : "#F6F5F2"
        func width(_ stops: [Double]) -> [Any] { ["interpolate", ["exponential", 1.55], ["zoom"]] + stops.map { $0 as Any } }
        func roads(_ id: String, _ classes: [String], _ color: String, _ stops: [Double], from: Double) -> [String: Any] {
            ["id": id, "type": "line", "source": "streets", "source-layer": "transportation", "minzoom": from,
             "filter": ["all", ["match", ["get", "class"], classes, true, false], ["!=", ["get", "brunnel"], "tunnel"]],
             "layout": ["line-cap": "round", "line-join": "round"], "paint": ["line-color": color, "line-width": width(stops)]]
        }
        return [
            ["id": "green", "type": "fill", "source": "streets", "source-layer": "park", "paint": ["fill-color": green]],
            ["id": "woods", "type": "fill", "source": "streets", "source-layer": "landcover",
             "filter": ["match", ["get", "class"], ["wood", "grass"], true, false], "paint": ["fill-color": green, "fill-opacity": 0.7]],
            ["id": "yards", "type": "fill", "source": "streets", "source-layer": "landuse",
             "filter": ["match", ["get", "class"], ["cemetery", "stadium", "pitch", "zoo", "golf_course"], true, false], "paint": ["fill-color": green]],
            ["id": "water", "type": "fill", "source": "streets", "source-layer": "water", "paint": ["fill-color": water]],
            ["id": "rivers", "type": "line", "source": "streets", "source-layer": "waterway", "paint": ["line-color": water, "line-width": width([9, 0.6, 14, 3, 18, 14])]],
            roads("paths", ["path", "track"], small, [14, 0.7, 18, 3], from: 14),
            roads("lanes", ["minor", "service", "tertiary"], small, [11, 0.5, 13, 1.7, 15, 5, 18, 22], from: 11),
            roads("roads", ["secondary", "primary"], main, [8, 0.7, 11, 1.7, 13, 4, 15, 8.5, 18, 30], from: 8),
            roads("highways", ["trunk", "motorway"], main, [5, 0.7, 9, 2, 12, 5, 15, 12, 18, 36], from: 4),
        ]
    }
}

/// Street data from OpenFreeMap: free, without an account and without cookies.
enum StreetTiles {
    private static let list = URL(string: "https://tiles.openfreemap.org/planet")!
    private static let key = "streetTiles"

    /// The address of the newest tiles changes every week, so it is asked for once a day.
    static var source: [String: Any] {
        if let known = UserDefaults.standard.string(forKey: key) { return ["type": "vector", "tiles": [known], "minzoom": 0, "maxzoom": 14] }
        return ["type": "vector", "url": list.absoluteString]
    }

    static func refresh() async {
        let settings = UserDefaults.standard
        guard AppSettings.shared.loadsMaps, settings.double(forKey: key + "Date") < Date.now.timeIntervalSince1970 - 86_400,
              let (data, _) = try? await URLSession.shared.data(from: list),
              let tiles = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["tiles"] as? [String],
              let first = tiles.first, first.hasPrefix("https://tiles.openfreemap.org/") else { return }
        settings.set(first, forKey: key)
        settings.set(Date.now.timeIntervalSince1970, forKey: key + "Date")
    }
}
