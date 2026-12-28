import MapLibre
import MilebookCore
import SwiftUI

/// A stop with its name on the map.
struct MapStop: Hashable {
    var name: String
    var coordinate: Coordinate
    /// The one orange dot: where the route ends, or where you are now.
    var isCurrent = false
}

/// Routes on shaded relief, light or dark. Used for trips and journeys and, with `isInteractive`, for a map you can move.
struct ReliefMap: UIViewRepresentable {
    var route: [RoutePiece]
    var stops: [MapStop]
    var lineWidth = MB.RouteWidth.tripOverview
    var isInteractive = false
    /// Parts of the map that something else sits on top of.
    var covered = UIEdgeInsets.zero
    /// Goes up by one each time the route should be drawn from its start.
    var playCount = 0
    /// What VoiceOver says for the whole map.
    var summary: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeUIView(context: Context) -> ReliefMapView { ReliefMapView() }

    func updateUIView(_ view: ReliefMapView, context: Context) {
        view.accessibilityLabel = summary
        view.show(route: route, stops: stops, lineWidth: lineWidth, isInteractive: isInteractive, covered: covered)
        view.play(count: playCount, reduceMotion: reduceMotion)
    }

    static func dismantleUIView(_ view: ReliefMapView, coordinator: ()) { view.stopPlaying() }
}

final class ReliefMapView: UIView, MLNMapViewDelegate {
    private let map: MLNMapView
    private let marks = MapMarksView()
    private var route: [RoutePiece] = []
    private var stops: [MapStop] = []
    private var lineWidth: CGFloat = 0
    private var fittedSize = CGSize.zero
    private var covered = UIEdgeInsets.zero
    private var styleKey = ""

    private var clock: CADisplayLink?
    private var playedCount = 0
    private var playStart: CFTimeInterval = 0
    private var stepsOnly = false
    private var lengths: [Double] = []
    private static let playSeconds = 7.0

    override init(frame: CGRect) {
        map = MLNMapView(frame: CGRect(x: 0, y: 0, width: 320, height: 240), styleURL: MapStyle.empty)
        super.init(frame: frame)
        map.logoView.isHidden = true
        map.attributionButton.isHidden = true // Credits have their own page: CreditsScreen.
        map.compassView.isHidden = true
        map.allowsRotating = false
        map.allowsTilting = false
        map.maximumZoomLevel = 13
        map.minimumZoomLevel = 0.5
        map.automaticallyAdjustsContentInset = false
        map.delegate = self
        addSubview(map)
        marks.isUserInteractionEnabled = false
        marks.isOpaque = false
        marks.backgroundColor = .clear
        marks.contentMode = .redraw
        addSubview(marks)
        clipsToBounds = true
        isAccessibilityElement = true
        accessibilityTraits = .image
        map.accessibilityElementsHidden = true
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitPreferredContentSizeCategory.self]) { (view: Self, _) in
            view.applyStyle()
            view.updateMarks()
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(route: [RoutePiece], stops: [MapStop], lineWidth: CGFloat, isInteractive: Bool, covered: UIEdgeInsets) {
        map.isUserInteractionEnabled = isInteractive
        self.covered = covered
        marks.covered = covered
        guard route != self.route || stops != self.stops || lineWidth != self.lineWidth else { return }
        (self.route, self.stops, self.lineWidth) = (route, stops, lineWidth)
        styleKey = ""
        fittedSize = .zero
        applyStyle()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        map.frame = bounds
        marks.frame = bounds
        fit()
        updateMarks()
    }

    // MARK: Camera

    private func fit() {
        guard bounds.width > 40, bounds.height > 40, bounds.size != fittedSize else { return }
        let all = route.flatMap(\.points) + stops.map(\.coordinate)
        guard let first = all.first else { return }
        fittedSize = bounds.size
        var box = (south: first.latitude, west: first.longitude, north: first.latitude, east: first.longitude)
        for c in all {
            box = (min(box.south, c.latitude), min(box.west, c.longitude), max(box.north, c.latitude), max(box.east, c.longitude))
        }
        // Room at the sides for names, which are longer than they are high.
        let free = bounds.inset(by: covered)
        let side = min(free.width * 0.215, 120), edge = min(free.height * 0.13, 90)
        func down(_ latitude: Double) -> Double { (1 - asinh(tan(latitude * .pi / 180)) / .pi) / 2 }
        let wide = max((box.east - box.west) / 360, 1e-6), high = max(down(box.south) - down(box.north), 1e-6)
        let world = min((free.width - 2 * side) / wide, (free.height - 2 * edge) / high) // width of the whole world, in points
        let zoom = min(max(log2(world / 512), 0.5), 12)
        let used = 512 * pow(2, zoom)
        // The middle of the route goes to the middle of the part that nothing covers.
        let x = (box.west + box.east) / 2 - (free.midX - bounds.midX) / used * 360
        let y = (down(box.south) + down(box.north)) / 2 - (free.midY - bounds.midY) / used
        let latitude = atan(sinh(.pi * (1 - 2 * y))) * 180 / .pi
        map.setCenter(CLLocationCoordinate2D(latitude: latitude, longitude: x), zoomLevel: zoom, animated: false)
    }

    // MARK: Style

    private func applyStyle() {
        let isDark = traitCollection.userInterfaceStyle == .dark
        let key = "\(isDark)-\(lineWidth)-\(route.count)"
        guard key != styleKey, !route.isEmpty || !stops.isEmpty else { return }
        styleKey = key
        map.styleURL = MapStyle.file(route: route, lineWidth: lineWidth, traits: traitCollection)
    }

    // MARK: Names, stops and the scale

    private func updateMarks(current: Coordinate? = nil) {
        func point(_ c: Coordinate) -> CGPoint {
            map.convert(CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude), toPointTo: self)
        }
        marks.stops = stops.map { .init(name: $0.name, point: point($0.coordinate), isCurrent: $0.isCurrent && current == nil) }
        marks.moving = current.map(point)
        // Every tenth point is plenty for keeping names off the line.
        marks.linePoints = route.flatMap(\.points).enumerated().compactMap { $0.offset % 10 == 0 ? point($0.element) : nil }
        marks.metersPerPoint = map.metersPerPoint(atLatitude: map.centerCoordinate.latitude)
        marks.setNeedsDisplay()
    }

    func mapViewRegionIsChanging(_ mapView: MLNMapView) { updateMarks() }
    func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool) { if clock == nil { updateMarks() } }
    func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) { updateMarks() }

    // MARK: Playing the route

    func play(count: Int, reduceMotion: Bool) {
        guard count != playedCount else { return }
        playedCount = count
        guard count > 0, !route.isEmpty else { return }
        stopPlaying()
        stepsOnly = reduceMotion
        lengths = route.map(\.meters)
        playStart = 0
        let clock = CADisplayLink(target: WeakClock(self), selector: #selector(WeakClock.tick(_:)))
        clock.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        clock.add(to: .main, forMode: .common)
        self.clock = clock
    }

    func stopPlaying() {
        clock?.invalidate()
        clock = nil
    }

    fileprivate func tick(_ link: CADisplayLink) {
        guard let style = map.style, let source = style.source(withIdentifier: MapStyle.playedID) as? MLNShapeSource else { return }
        if playStart == 0 {
            playStart = link.timestamp
            MapStyle.setPlaying(true, in: style)
        }
        let t = min((link.timestamp - playStart) / Self.playSeconds, 1)
        if t >= 1 {
            stopPlaying()
            MapStyle.setPlaying(false, in: style)
            source.shape = nil
            updateMarks()
            return
        }
        // With Reduce Motion on, it jumps from stop to stop instead of gliding.
        let share = stepsOnly ? (t * Double(route.count)).rounded(.up) / Double(route.count) : t * t * (3 - 2 * t)
        var left = share * lengths.reduce(0, +)
        var features: [MLNPolylineFeature] = []
        var now = route[0].points.first
        for (piece, length) in zip(route, lengths) where left > 0 {
            var points: [Coordinate] = []
            if left >= length {
                points = piece.points
            } else {
                var walked = 0.0
                for p in piece.points {
                    if let last = points.last { walked += Geo.distance(last, p) }
                    if walked > left { break }
                    points.append(p)
                }
            }
            left -= length
            now = points.last ?? now
            guard points.count > 1 else { continue }
            var line = points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
            let feature = MLNPolylineFeature(coordinates: &line, count: UInt(line.count))
            feature.attributes = ["estimated": piece.isEstimated]
            features.append(feature)
        }
        source.shape = MLNShapeCollectionFeature(shapes: features)
        updateMarks(current: now)
    }
}

/// Keeps the display clock from holding on to a map that is gone.
private final class WeakClock: NSObject {
    weak var view: ReliefMapView?
    init(_ view: ReliefMapView) { self.view = view }

    @MainActor @objc func tick(_ link: CADisplayLink) {
        if let view { view.tick(link) } else { link.invalidate() }
    }
}
