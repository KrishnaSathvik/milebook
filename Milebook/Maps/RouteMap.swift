import MapLibre
import MilebookCore
import SwiftUI

/// Extra marks around a route.
struct MapExtras: OptionSet, Hashable {
    let rawValue: Int
    /// Two or three mountains with their heights.
    static let peaks = MapExtras(rawValue: 1)
    /// Road numbers.
    static let signs = MapExtras(rawValue: 2)
    /// A plane in the middle of a flight.
    static let plane = MapExtras(rawValue: 4)
}

/// Routes on shaded relief or on a street map, light or dark.
struct RouteMap: UIViewRepresentable {
    var lines: [MapLine]
    var stops: [MapStop] = []
    var base = MapBase.relief
    var alwaysDark = false
    var lineWidth = MB.RouteWidth.tripOverview
    var isInteractive = false
    /// Parts of the map that something else sits on top of.
    var covered = UIEdgeInsets.zero
    /// Space at each side of the route, when there are no names to make room for.
    var sides: CGFloat?
    var extras: MapExtras = []
    /// Goes up by one each time the route should be drawn from its start.
    var playCount = 0
    /// How much of the way is done, from 0 to 1. The rest is pale.
    var progress: Double?
    /// The orange spot, when it is not at a stop.
    var current: Coordinate?
    var pin = false
    var pulses = false
    /// Keeps the orange spot in view while it moves.
    var follows = false
    /// Goes up by one each time the map should go back to the whole route.
    var centerCount = 0
    /// A file with every line, for the map of everything. `lines` is empty then.
    var file: URL?
    /// What to show when there is a file.
    var area: [Coordinate] = []
    var tapped: ((String?) -> Void)?
    /// What VoiceOver says for the whole map.
    var summary: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeUIView(context: Context) -> RouteMapView { RouteMapView() }

    func updateUIView(_ view: RouteMapView, context: Context) { view.show(self, reduceMotion: reduceMotion) }

    static func dismantleUIView(_ view: RouteMapView, coordinator: ()) { view.stopPlaying() }
}

final class RouteMapView: UIView, MLNMapViewDelegate {
    private let map: MLNMapView
    private let marks = MapMarksView()
    private var now: RouteMap?
    private var styleKey = ""
    private var isStyleReady = false
    private var fitted: (points: [Coordinate], size: CGSize, covered: UIEdgeInsets)?
    private var centered = 0
    private var reduceMotion = false
    /// The person moved the map, so it stays where they put it.
    private var isMoved = false

    private var walk = RouteWalk([])
    private var clock: CADisplayLink?
    private var playedCount = 0
    private var playStart: CFTimeInterval = 0
    private static let playSeconds = 7.0

    override init(frame: CGRect) {
        map = MLNMapView(frame: CGRect(x: 0, y: 0, width: 320, height: 240), styleURL: MapStyle.empty)
        super.init(frame: frame)
        map.logoView.isHidden = true
        map.attributionButton.isHidden = true // Credits have their own page: CreditsScreen.
        map.compassView.isHidden = true
        map.allowsRotating = false
        map.allowsTilting = false
        map.maximumZoomLevel = 16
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
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        for other in map.gestureRecognizers ?? [] { if let other = other as? UITapGestureRecognizer, other.numberOfTapsRequired == 2 { tap.require(toFail: other) } }
        map.addGestureRecognizer(tap)
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitPreferredContentSizeCategory.self]) { (view: Self, _) in
            view.applyStyle()
            view.updateMarks()
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ next: RouteMap, reduceMotion: Bool) {
        let before = now
        now = next
        self.reduceMotion = reduceMotion
        accessibilityLabel = next.summary
        overrideUserInterfaceStyle = next.alwaysDark ? .dark : .unspecified
        map.isUserInteractionEnabled = next.isInteractive
        map.maximumZoomLevel = next.base == .streets ? 17.5 : 13.5
        marks.covered = next.covered
        marks.usesPin = next.pin
        marks.pulses = next.pulses && !reduceMotion
        marks.credit = next.base == .streets && AppSettings.shared.loadsMaps ? "© OpenStreetMap" : nil
        if before?.lines != next.lines || before == nil {
            walk = RouteWalk(next.lines.map { RoutePiece(isEstimated: $0.kind == .estimated, points: $0.points) })
            if isStyleReady { putLines() }
        }
        applyStyle()
        if next.centerCount != centered { (centered, isMoved, fitted) = (next.centerCount, false, nil) }
        if before?.lines != next.lines || before?.extras != next.extras { findExtras() }
        if next.playCount != playedCount {
            playedCount = next.playCount
            if next.playCount > 0 { startPlaying() }
        }
        if before?.progress != next.progress || before?.lines != next.lines { showProgress() }
        fit()
        updateMarks()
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
        guard let now, bounds.width > 40, bounds.height > 40 else { return }
        if now.follows, let c = now.current {
            guard !isMoved else { return }
            // The spot sits in the middle of the free part.
            let zoom = fitted == nil ? 14.2 : map.zoomLevel
            let shown = MapFit([c], size: bounds.size, covered: now.covered, sides: 0, maxZoom: zoom)
            map.setCenter(CLLocationCoordinate2D(latitude: shown.center.latitude, longitude: shown.center.longitude), zoomLevel: zoom, animated: fitted != nil && !reduceMotion)
            fitted = ([], bounds.size, now.covered)
            return
        }
        guard !isMoved || fitted == nil else { return }
        let all = now.file != nil ? now.area : now.lines.flatMap(\.points) + now.stops.map(\.coordinate)
        guard !all.isEmpty else { return }
        if let f = fitted, f.size == bounds.size, f.covered == now.covered, f.points == all { return }
        let isFirst = fitted == nil
        fitted = (all, bounds.size, now.covered)
        let f = MapFit(all, size: bounds.size, covered: now.covered, sides: now.sides, maxZoom: now.base == .streets ? 15 : 12)
        map.setCenter(CLLocationCoordinate2D(latitude: f.center.latitude, longitude: f.center.longitude), zoomLevel: f.zoom, animated: !isFirst && !reduceMotion && window != nil)
    }

    // MARK: Style

    private var isDark: Bool { now?.alwaysDark == true || traitCollection.userInterfaceStyle == .dark }

    private func applyStyle() {
        guard let now else { return }
        let points = now.file != nil ? [] : now.lines.flatMap(\.points)
        guard now.file != nil || !points.isEmpty || !now.stops.isEmpty || now.current != nil else { return }
        let roads = now.base == .relief && now.file == nil ? MapStyle.roadFiles(near: points) : []
        let key = "\(isDark)-\(now.base)-\(now.lineWidth)-\(roads.map(\.lastPathComponent))-\(now.file?.lastPathComponent ?? "")-\(AppSettings.shared.loadsMaps)"
        guard key != styleKey else { return }
        styleKey = key
        isStyleReady = false
        map.styleURL = MapStyle.file(base: now.base, isDark: isDark, lineWidth: now.lineWidth, roads: roads, routeFile: now.file)
    }

    private func putLines() {
        guard let now, now.file == nil, let source = map.style?.source(withIdentifier: MapStyle.routeID) as? MLNShapeSource else { return }
        source.shape = Self.shape(now.lines)
    }

    private static func shape(_ lines: [MapLine]) -> MLNShape {
        MLNShapeCollectionFeature(shapes: lines.filter { $0.points.count > 1 }.map { line in
            let first = line.points[0].longitude
            // A line over the date line goes on past 180 degrees instead of back around the world.
            var c = line.points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: MapFit.near($0.longitude, first)) }
            let feature = MLNPolylineFeature(coordinates: &c, count: UInt(c.count))
            feature.attributes = ["kind": line.kind.rawValue]
            return feature
        })
    }

    func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
        guard !styleKey.isEmpty, style.source(withIdentifier: MapStyle.routeID) != nil else { return }
        isStyleReady = true
        putLines()
        showProgress()
        updateMarks()
    }

    // MARK: Names, stops and the scale

    private func point(_ c: Coordinate) -> CGPoint {
        map.convert(CLLocationCoordinate2D(latitude: c.latitude, longitude: MapFit.near(c.longitude, map.centerCoordinate.longitude)), toPointTo: self)
    }

    private func updateMarks(playing: Coordinate? = nil) {
        guard let now else { return }
        let current = playing ?? now.current
        marks.stops = now.stops.map { .init(name: $0.name, detail: $0.detail, point: point($0.coordinate), isCurrent: $0.isCurrent && current == nil) }
        marks.moving = current.map(point)
        // A few hundred points are plenty for keeping names off the line.
        let step = max(now.lines.reduce(0) { $0 + $1.points.count } / 500, 1), near = bounds.insetBy(dx: -40, dy: -40)
        marks.linePoints = now.lines.flatMap { line -> [CGPoint] in
            var all: [CGPoint] = []
            for i in stride(from: 0, to: line.points.count, by: step) {
                let p = point(line.points[i])
                // Straight parts have few points of their own, so some are put in between.
                if let q = all.last, near.contains(p) || near.contains(q) {
                    let n = min(Int(hypot(p.x - q.x, p.y - q.y) / 7), 300)
                    if n > 1 { all += (1..<n).map { CGPoint(x: q.x + (p.x - q.x) * CGFloat($0) / CGFloat(n), y: q.y + (p.y - q.y) * CGFloat($0) / CGFloat(n)) } }
                }
                all.append(p)
            }
            return all
        }
        marks.metersPerPoint = map.metersPerPoint(atLatitude: map.centerCoordinate.latitude)
        marks.peakLimit = now.alwaysDark ? 3 : 2
        marks.peaks = peaks.map { .init(name: $0.name, detail: Units.text.height($0.height), point: point($0.coordinate), isCurrent: false) }
        marks.signs = signs.map { ($0, point($0.coordinate)) }
        if now.extras.contains(.plane), let a = walk.point(at: 0.47), let b = walk.point(at: 0.53), let c = walk.point(at: 0.5) {
            let p = point(a), q = point(b)
            marks.plane = (point(c), atan2(q.y - p.y, q.x - p.x))
        } else { marks.plane = nil }
        marks.setNeedsDisplay()
        marks.updatePulse()
    }

    private var peaks: [Geography.Peak] = []
    private var signs: [RoadSign] = []

    private func findExtras() {
        guard let now, !now.extras.isDisjoint(with: [.peaks, .signs]) else { (peaks, signs) = ([], []); return }
        let line = now.lines.flatMap(\.points), extras = now.extras, lines = now.lines, dark = now.alwaysDark
        guard line.count > 1 else { return }
        Task { [weak self] in
            let (p, s) = await Task.detached(priority: .userInitiated) { () -> ([Geography.Peak], [RoadSign]) in
                let lat = line.map(\.latitude), lon = line.map(\.longitude)
                let height = lat.max()! - lat.min()!, width = lon.max()! - lon.min()!
                let room = max(height, width, 0.05) * 0.18
                let box = (south: lat.min()! - room, west: lon.min()! - room, north: lat.max()! + room, east: lon.max()! + room)
                var chosen: [Geography.Peak] = []
                if extras.contains(.peaks), width < 8, height < 8 {
                    // The highest ones, well apart from each other and off the road.
                    let apart = Geo.quickDistance(Coordinate(box.south, box.west), Coordinate(box.north, box.east)) / 5
                    let road = line.evenly(count: 80)
                    for peak in Geography.shared.peaks(south: box.south, west: box.west, north: box.north, east: box.east, limit: 60) {
                        guard chosen.count < 9 else { break }
                        if chosen.allSatisfy({ Geo.quickDistance($0.coordinate, peak.coordinate) > apart }), road.allSatisfy({ Geo.quickDistance($0, peak.coordinate) > apart / 4.5 }) { chosen.append(peak) }
                    }
                }
                var signs: [RoadSign] = []
                if extras.contains(.signs) {
                    signs = Roads.shared.along(line, limit: 1)
                    if dark, let other = Roads.shared.nearby(line, south: box.south, west: box.west, north: box.north, east: box.east, except: signs) { signs.append(other) }
                }
                return (chosen, signs)
            }.value
            guard let self, self.now?.lines == lines else { return }
            (self.peaks, self.signs) = (p, s)
            self.updateMarks()
        }
    }

    func mapViewRegionIsChanging(_ mapView: MLNMapView) { updateMarks(playing: playSpot) }
    func mapView(_ mapView: MLNMapView, regionDidChangeWith reason: MLNCameraChangeReason, animated: Bool) {
        if !reason.isDisjoint(with: [.gesturePan, .gesturePinch, .gestureZoomIn, .gestureZoomOut, .gestureOneFingerZoom]) { isMoved = true }
        if clock == nil { updateMarks() }
    }

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        guard let action = now?.tapped else { return }
        let p = tap.location(in: map)
        let found = map.visibleFeatures(in: CGRect(x: p.x - 14, y: p.y - 14, width: 28, height: 28), styleLayerIdentifiers: ["\(MapStyle.routeID)-casing"])
        action(found.compactMap { $0.attribute(forKey: "id") as? String }.last)
    }

    // MARK: Showing how far you are

    private var playSpot: Coordinate?

    private func showProgress() {
        guard isStyleReady, let style = map.style, let now, clock == nil else { return }
        let source = style.source(withIdentifier: MapStyle.playedID) as? MLNShapeSource
        guard let share = now.progress else {
            source?.shape = nil
            MapStyle.setPlaying(false, in: style, traits: marks.traitCollection)
            return
        }
        MapStyle.setPlaying(true, in: style, traits: marks.traitCollection)
        source?.shape = Self.shape(walk.cut(at: share).0.lines())
    }

    private func startPlaying() {
        guard !walk.isEmpty else { return }
        stopPlaying()
        playStart = 0
        let clock = CADisplayLink(target: WeakClock(self), selector: #selector(WeakClock.tick(_:)))
        clock.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        clock.add(to: .main, forMode: .common)
        self.clock = clock
    }

    func stopPlaying() {
        clock?.invalidate()
        (clock, playSpot) = (nil, nil)
    }

    fileprivate func tick(_ link: CADisplayLink) {
        guard isStyleReady, let style = map.style, let source = style.source(withIdentifier: MapStyle.playedID) as? MLNShapeSource else { return }
        if playStart == 0 {
            playStart = link.timestamp
            MapStyle.setPlaying(true, in: style, traits: marks.traitCollection)
        }
        let t = min((link.timestamp - playStart) / Self.playSeconds, 1)
        if t >= 1 {
            stopPlaying()
            showProgress()
            updateMarks()
            return
        }
        // With Reduce Motion on, it jumps from journey to journey instead of gliding.
        let steps = Double(max(walk.route.count, 1))
        let share = reduceMotion ? (t * steps).rounded(.up) / steps : t * t * (3 - 2 * t)
        source.shape = Self.shape(walk.cut(at: share).0.lines())
        playSpot = walk.point(at: share)
        updateMarks(playing: playSpot)
    }
}

/// Keeps the display clock from holding on to a map that is gone.
private final class WeakClock: NSObject {
    weak var view: RouteMapView?
    init(_ view: RouteMapView) { self.view = view }

    @MainActor @objc func tick(_ link: CADisplayLink) {
        if let view { view.tick(link) } else { link.invalidate() }
    }
}
