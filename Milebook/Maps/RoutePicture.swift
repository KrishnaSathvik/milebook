import MapLibre
import MilebookCore
import SwiftUI

/// A small map that doesn't move. The route is drawn right away and the land or the streets follow when they are ready,
/// so a list of them stays quick and still says something without a connection.
struct RoutePicture: View {
    let lines: [MapLine]
    /// Where rings go. The last one is orange when `endsOrange` is set.
    var stops: [Coordinate] = []
    var endsOrange = false
    var base = MapBase.relief
    var lineWidth: CGFloat = 3.6
    var sides: CGFloat = 20
    /// Shows that something is wrong with this route.
    var hasQuestion = false
    /// A second line beside the first: the same journey from another file.
    var isDoubled = false
    @State private var picture: UIImage?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { space in
            let fit = MapFit(lines.flatMap(\.points) + stops, size: space.size, sides: sides, maxZoom: base == .streets ? 14.5 : 12)
            ZStack {
                (base == .streets ? Color(uiColor: scheme == .dark ? UIColor(red: 0.106, green: 0.114, blue: 0.129, alpha: 1) : UIColor(red: 0.894, green: 0.890, blue: 0.871, alpha: 1)) : MB.Colors.fill)
                if let picture { Image(uiImage: picture).resizable().scaledToFill().frame(width: space.size.width, height: space.size.height).clipped() }
                Canvas { context, _ in
                    func path(_ points: [Coordinate]) -> Path { Path { p in p.addLines(points.map(fit.point)) } }
                    if isDoubled {
                        for l in lines {
                            let p = path(l.points).offsetBy(dx: 5, dy: 6)
                            context.stroke(p, with: .color(MB.Colors.routeCasing), style: MB.RouteKind.casing(width: lineWidth))
                            context.stroke(p, with: .color(MB.Colors.routeRemaining), style: MB.RouteKind.recorded.stroke(width: lineWidth))
                        }
                    }
                    for l in lines { context.stroke(path(l.points), with: .color(MB.Colors.routeCasing), style: MB.RouteKind.casing(width: lineWidth)) }
                    for l in lines {
                        let kind: MB.RouteKind = l.kind == .estimated ? .estimated : l.kind == .unchecked ? .unchecked : .recorded
                        context.stroke(path(l.points), with: .color(l.kind == .pale ? MB.Colors.routeRemaining : kind.color), style: kind.stroke(width: lineWidth))
                    }
                    for (i, stop) in stops.enumerated() {
                        let p = fit.point(stop), isEnd = endsOrange && i == stops.count - 1
                        func disk(_ r: CGFloat, _ c: Color) { context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(c)) }
                        if isEnd { disk(6, MB.Colors.stopFill); disk(4.4, MB.Colors.selected) } else { disk(5.2, MB.Colors.stopRing); disk(3, MB.Colors.stopFill) }
                    }
                    if hasQuestion, let middle = RouteWalk(lines.map { RoutePiece(isEstimated: false, points: $0.points) }).point(at: 0.5) {
                        let p = fit.point(middle)
                        context.fill(Path(ellipseIn: CGRect(x: p.x - 13, y: p.y - 13, width: 26, height: 26)), with: .color(MB.Colors.routeCasing))
                        context.fill(Path(ellipseIn: CGRect(x: p.x - 11, y: p.y - 11, width: 22, height: 22)), with: .color(MB.Colors.buttonStrong))
                        context.draw(Text("?").font(.system(size: 14, weight: .heavy)).foregroundStyle(MB.Colors.onButtonStrong), at: p)
                    }
                }
            }
            .task(id: "\(fit.hashValue)\(scheme)") {
                guard !lines.isEmpty || !stops.isEmpty else { return }
                picture = await MapPictures.shared.picture(fit, base: base, isDark: scheme == .dark)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Makes pictures of the land or the streets, one after the other, and keeps the last ones.
@MainActor final class MapPictures {
    static let shared = MapPictures()
    private let kept = NSCache<NSString, UIImage>()
    private var running: [ObjectIdentifier: MLNMapSnapshotter] = [:]

    private init() { kept.countLimit = 80 }

    func picture(_ fit: MapFit, base: MapBase, isDark: Bool) async -> UIImage? {
        guard AppSettings.shared.loadsMaps, fit.size.width > 10, fit.size.height > 10 else { return nil }
        let key = "\(fit.hashValue)-\(base)-\(isDark)" as NSString
        if let known = kept.object(forKey: key) { return known }
        let roads = base == .relief ? MapStyle.roadFiles(near: [fit.center]) : []
        let style = MapStyle.file(base: base, isDark: isDark, lineWidth: 1, roads: roads, hasRoute: false)
        let camera = MLNMapCamera(lookingAtCenter: CLLocationCoordinate2D(latitude: fit.center.latitude, longitude: fit.center.longitude), altitude: 1000, pitch: 0, heading: 0)
        let options = MLNMapSnapshotOptions(styleURL: style, camera: camera, size: fit.size)
        options.zoomLevel = fit.zoom
        options.showsLogo = false
        let maker = MLNMapSnapshotter(options: options)
        running[ObjectIdentifier(maker)] = maker
        let image = await withCheckedContinuation { (done: CheckedContinuation<UIImage?, Never>) in
            maker.start { snapshot, _ in done.resume(returning: snapshot?.image) }
        }
        running[ObjectIdentifier(maker)] = nil
        if let image { kept.setObject(image, forKey: key) }
        return image
    }
}
