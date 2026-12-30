import MilebookCore
import SwiftUI

/// A journey or a whole trip as something that can be played.
struct ReplayTrack {
    struct Leg { var journey: Journey, from: Double, to: Double }
    var legs: [Leg] = []
    var route: [RoutePiece] = []
    var meters = 0.0
    var title = "", detail = "", start = "", end = ""

    @MainActor init(_ what: Playable, _ model: AppModel) {
        let journeys: [Journey]
        switch what {
        case .journey(let id): journeys = [model.atlas.journey(id)].compactMap { $0 }
        case .trip(let id): journeys = model.atlas.journeys(in: id).filter { $0.counted.total > 0 }
        }
        let routes = model.routes(journeys.map(\.id)), playable = journeys.filter { !(routes[$0.id] ?? []).isEmpty }
        // Miles along the line decide where each journey begins, so the spot and the numbers stay together.
        let lengths = playable.map { RouteWalk(routes[$0.id]!).total }, all = max(lengths.reduce(0, +), 1)
        var sum = 0.0
        for (j, l) in zip(playable, lengths) {
            legs.append(Leg(journey: j, from: sum / all, to: (sum + l) / all))
            route += routes[j.id]!
            sum += l
        }
        meters = playable.reduce(0) { $0 + $1.distance.total }
        guard let first = playable.first, let last = playable.last else { return }
        start = model.atlas.place(first.fromPlaceID).map(placeName) ?? "Start"
        end = model.atlas.place(last.toPlaceID).map(placeName) ?? "End"
        switch what {
        case .journey:
            title = model.atlas.title(first)
            if let trip = first.tripID.flatMap({ model.atlas.detail($0) }), let n = trip.dayNumber(first.day), n.1 > 1 { detail = "Day \(n.0) of \(n.1), \(trip.trip.name)" } else { detail = DateText.longDay(first.startedAt, timeZone: first.timeZone) }
        case .trip(let id):
            title = model.atlas.trip(id)?.name ?? ""
            detail = model.atlas.detail(id).map(tripDates) ?? ""
        }
    }

    /// The journey at a share of the whole way, and how far along that journey it is.
    func at(_ share: Double) -> (journey: Journey, share: Double)? {
        guard let leg = legs.first(where: { share <= $0.to }) ?? legs.last else { return nil }
        return (leg.journey, leg.to > leg.from ? min(max((share - leg.from) / (leg.to - leg.from), 0), 1) : 1)
    }

    func meters(at share: Double) -> Double {
        legs.reduce(0) { sum, leg in
            sum + (share >= leg.to ? leg.journey.distance.total : share <= leg.from ? 0 : leg.journey.distance.total * (share - leg.from) / (leg.to - leg.from))
        }
    }

    @MainActor func profile(_ model: AppModel) async -> ElevationProfile? {
        if legs.count == 1 { return await model.profile(legs[0].journey) }
        var parts: [(Leg, ElevationProfile)] = []
        for leg in legs.prefix(40) { if let p = await model.profile(leg.journey) { parts.append((leg, p)) } }
        guard let last = parts.last, parts.count == legs.count else { return nil }
        return ElevationProfile(samples: (0..<600).map { i in
            let t = Double(i) / 599
            let part = parts.first { t <= $0.0.to } ?? last
            return part.1.height(at: part.0.to > part.0.from ? (t - part.0.from) / (part.0.to - part.0.from) : 0)
        })
    }
}

/// Plays a drive back over the land it crossed. Always dark.
struct ReplayScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let what: Playable
    @State private var track: ReplayTrack?
    @State private var profile: ElevationProfile?
    @State private var share = 0.0
    @State private var isPlaying = false
    @State private var speed = 2.0
    @State private var centers = 0
    @State private var base = MapBase.relief

    /// Seconds for the whole way at normal speed.
    private static let seconds = 44.0

    var body: some View {
        ZStack(alignment: .top) {
            if let track, !track.route.isEmpty {
                map(track)
                top(track)
                VStack { Spacer(); panel(track) }
            } else if track != nil {
                TitledPage(title: "Nothing to play", detail: "Milebook knows where this started and ended, but not the way in between.") { EmptyView() }
                    .environment(\.colorScheme, .dark)
            }
        }
        .background(Color(red: 0.17, green: 0.176, blue: 0.192), ignoresSafeAreaEdges: .all)
        .onAppear {
            model.hasLightStatusBar = true
            if track == nil { track = ReplayTrack(what, model); setUp() }
        }
        .onDisappear { model.hasLightStatusBar = false; isPlaying = false }
        .task(id: model.connection.isOnline) { profile = await track?.profile(model) }
        .task(id: isPlaying) {
            guard isPlaying else { return }
            if share >= 0.999 { share = 0 }
            var last = ContinuousClock.now
            while !Task.isCancelled && share < 1 {
                try? await Task.sleep(for: .milliseconds(reduceMotion ? 900 : 33))
                let now = ContinuousClock.now
                share = min(share + Double((now - last).components.attoseconds) / 1e18 * speed / Self.seconds + Double((now - last).components.seconds) * speed / Self.seconds, 1)
                last = now
            }
            if share >= 1 { isPlaying = false }
        }
        .sensoryFeedback(.selection, trigger: isPlaying)
    }

    private func setUp() {
        #if DEBUG
        // The spot in the design: at Leadville, half way.
        if AppSettings.shared.isTesting, let s = UserDefaults.standard.string(forKey: "mbShare").flatMap(Double.init) { share = s; return }
        #endif
        Task {
            try? await Task.sleep(for: .seconds(0.9))
            isPlaying = true
        }
    }

    private func map(_ t: ReplayTrack) -> some View {
        var stops: [MapStop] = []
        for leg in t.legs {
            let j = leg.journey
            if let p = model.atlas.place(j.fromPlaceID) { stops.append(MapStop(name: placeName(p), coordinate: p.coordinate)) }
            stops += j.stops.map { MapStop(name: $0.name, coordinate: $0.coordinate, detail: height(of: $0, in: leg)) }
        }
        if let p = model.atlas.place(t.legs.last?.journey.toPlaceID) { stops.append(MapStop(name: placeName(p), coordinate: p.coordinate)) }
        var seen = Set<String>()
        stops = stops.filter { seen.insert($0.name).inserted }
        if stops.count > 12 { stops = stops.enumerated().filter { $0.offset % (stops.count / 10 + 1) == 0 }.map(\.element) }
        return RouteMap(lines: t.route.lines(), stops: stops, base: base, alwaysDark: true, lineWidth: MB.RouteWidth.replay, isInteractive: true,
                        covered: UIEdgeInsets(top: 150, left: 0, bottom: 196, right: 0), extras: base == .relief ? [.peaks, .signs] : [], progress: share,
                        current: RouteWalk(t.route).point(at: share), pin: true, centerCount: centers,
                        summary: "\(t.title) on a dark map.")
            .ignoresSafeArea(edges: .top)
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black.opacity(0.55), .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 200).ignoresSafeArea(edges: .top).allowsHitTesting(false)
            }
            .accessibilityIdentifier("replay-map")
    }

    /// A pass is named with its height, a town is not.
    private func height(of stop: JourneyStop, in leg: ReplayTrack.Leg) -> String? {
        guard let profile, leg.journey.distance.total > 0, legsCount == 1 else { return nil }
        let at = stop.along / leg.journey.distance.total, h = profile.height(at: at)
        return h > 1500 && abs(at - profile.highestAt) < 0.02 ? model.text.height(h) : nil
    }

    private var legsCount: Int { track?.legs.count ?? 0 }

    private func top(_ t: ReplayTrack) -> some View {
        HStack(alignment: .top, spacing: 4) {
            BackButton(dark: true).padding(.leading, -7)
            VStack(alignment: .leading, spacing: 1) {
                Text(t.title).mbType(.sheetTitle).lineLimit(2).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                Text(t.detail).mbType(.secondary)
            }
            .foregroundStyle(MB.Colors.onPhoto)
            .shadow(color: .black.opacity(0.5), radius: 4)
            Spacer(minLength: 0)
            VStack(spacing: 6) {
                Button { centers += 1 } label: { DarkRound(symbol: "location.north.fill", turned: 45) }.accessibilityLabel("Show the whole route")
                Menu {
                    Picker("Map", selection: $base) {
                        Label("Mountains", systemImage: "mountain.2").tag(MapBase.relief)
                        Label("Streets", systemImage: "road.lanes").tag(MapBase.streets)
                    }
                } label: { DarkRound(symbol: "square.3.layers.3d") }.accessibilityLabel("Kind of map")
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func panel(_ t: ReplayTrack) -> some View {
        let now = t.at(share)
        return VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 13) {
                Text(now.map { DateText.time($0.journey.time(at: $0.share), timeZone: $0.journey.timeZone) } ?? "").mbType(.tripName).monospacedDigit().foregroundStyle(MB.Colors.textPrimary)
                    .accessibilityIdentifier("replay-time")
                Text(progress(t)).mbType(.label).monospacedDigit().foregroundStyle(MB.Colors.textSecondary)
                Spacer(minLength: 0)
                Button { speed = speed >= 8 ? 1 : speed * 2 } label: {
                    Text("\(Int(speed))×").mbType(.button).foregroundStyle(MB.Colors.textPrimary).frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(Rectangle())
                }
                .buttonStyle(.plain).padding(.vertical, -5).accessibilityLabel("Speed \(Int(speed)) times")
            }
            .padding(.top, 13)
            HStack(alignment: .center, spacing: 14) {
                Button { isPlaying.toggle() } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill").font(.system(size: 17, weight: .bold)).foregroundStyle(MB.Colors.onAccent)
                        .frame(width: 42, height: 42).background(MB.Colors.accent, in: Circle()).contentShape(Circle().inset(by: -4))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isPlaying ? "Pause" : "Play")
                .accessibilityIdentifier("play-pause")
                VStack(spacing: 6) {
                    if let profile {
                        ElevationChart(profile: profile, share: share, isSplit: true, hasOrangeLine: true) { isPlaying = false; share = $0 }.frame(height: 72)
                    } else {
                        Slider(value: .init(get: { share }, set: { isPlaying = false; share = $0 })).tint(MB.Colors.accent).frame(height: 72)
                    }
                    HStack { Text(t.start); Spacer(); Text(t.end) }.mbType(.caption, maxLines: 1).foregroundStyle(MB.Colors.textSecondary)
                }
            }
            .padding(.top, 5).padding(.bottom, 14)
        }
        .padding(.horizontal, 16)
        .background { RoundedRectangle(cornerRadius: MB.Radius.panel, style: .continuous).fill(MB.Colors.surface).mbShadow(MB.Shadow.panel) }
        .padding(.horizontal, 8)
        .padding(.bottom, 13)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func progress(_ t: ReplayTrack) -> String {
        let done = t.meters(at: share), text = model.text
        return t.meters / text.unit.meters < 10 ? "\(text.tenths(done).split(separator: " ")[0]) of \(text.tenths(t.meters))" : "\(text.number(done)) of \(text.text(t.meters))"
    }
}

/// Round button over a dark map.
struct DarkRound: View {
    let symbol: String
    var turned = 0.0

    var body: some View {
        Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(MB.Colors.onMapButton).rotationEffect(.degrees(turned))
            .frame(width: 40, height: 40).background(MB.Colors.mapButton, in: Circle())
            .frame(width: MB.Size.touchTarget, height: MB.Size.touchTarget).contentShape(Circle())
    }
}

/// Every journey on one map.
struct MapScreen: View {
    @Environment(AppModel.self) private var model
    @State private var year: Int?
    @State private var mode: TravelMode?
    @State private var drawn: (file: URL, area: [Coordinate], count: Int)?
    @State private var chosen: UUID?
    @State private var centers = 0
    @State private var isDrawing = false

    var body: some View {
        let atlas = model.atlas
        if atlas.isEmpty {
            NothingYet(title: "Map", explanation: "Every route you travel will be drawn here.")
        } else {
            ZStack(alignment: .bottom) {
                if let drawn, drawn.count > 0 {
                    RouteMap(lines: [], lineWidth: 2.6, isInteractive: true, covered: UIEdgeInsets(top: 110, left: 0, bottom: 120, right: 0), sides: 24, centerCount: centers,
                             file: drawn.file, area: drawn.area, tapped: { id in chosen = id.flatMap(UUID.init) },
                             summary: "Map with \(drawn.count) routes.")
                        .ignoresSafeArea(edges: .top)
                        .accessibilityIdentifier("all-routes")
                } else {
                    MB.Colors.fill.ignoresSafeArea(edges: .top)
                    if !isDrawing && drawn != nil {
                        Text(year == nil && mode == nil ? "None of your routes can be drawn yet." : "No routes for this choice.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                            .frame(maxHeight: .infinity)
                    }
                }
                VStack(spacing: 0) { filters; Spacer() }
                VStack(spacing: 0) { MapNote(); panel }
            }
            .task(id: "\(year ?? 0)\(mode?.rawValue ?? "")\(atlas.journeys.count)\(ObjectIdentifier(atlas))") { await draw() }
        }
    }

    private var filters: some View {
        HStack(spacing: 8) {
            Menu {
                Picker("Year", selection: $year) {
                    Text("All years").tag(Int?.none)
                    ForEach(model.atlas.years.reversed(), id: \.self) { Text(String($0)).tag(Int?.some($0)) }
                }
            } label: { pill(year.map(String.init) ?? "All years") }
                .accessibilityIdentifier("map-year")
            Menu {
                Picker("How you traveled", selection: $mode) {
                    Text("All travel").tag(TravelMode?.none)
                    ForEach(modes, id: \.self) { Label($0.name, systemImage: $0.symbol).tag(TravelMode?.some($0)) }
                }
            } label: { pill(mode?.name ?? "All travel") }
                .accessibilityIdentifier("map-mode")
            Spacer()
            Button { centers += 1 } label: { RoundIcon(symbol: "arrow.up.left.and.arrow.down.right") }.accessibilityLabel("Show all routes")
            Button { model.go(.recording) } label: { RoundIcon(symbol: "record.circle") }.accessibilityLabel("Record a route").accessibilityIdentifier("record")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 13)
        .padding(.top, 4)
    }

    private func pill(_ text: String) -> some View {
        HStack(spacing: 5) {
            Text(text).mbType(.caption, maxLines: 1).fontWeight(.semibold)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
        }
        .foregroundStyle(MB.Colors.textPrimary)
        .padding(.horizontal, 14).frame(height: 38)
        .background(MB.Colors.surface, in: Capsule())
        .mbShadow(MB.Shadow.floating)
        .frame(height: 44)
    }

    private var modes: [TravelMode] {
        let used = Set(model.atlas.journeys.map(\.mode))
        return TravelMode.allCases.filter { used.contains($0) && $0 != .unknown }
    }

    /// The journey that was tapped, or the latest trip.
    @ViewBuilder private var panel: some View {
        // Without a trip yet, the latest route stands in for it.
        if let j = chosen.flatMap(model.atlas.journey) ?? (model.atlas.trips.isEmpty ? model.atlas.journeys.last(where: { !$0.leftOut }) : nil) {
            card(model.atlas.title(j), "\(DateText.longDay(j.startedAt, timeZone: j.timeZone))   \(model.text.withKind(j.distance))", .journey(j.id), .journey(j.id))
        } else if let trip = model.atlas.recentTrip.flatMap({ model.atlas.detail($0.id) }) {
            card(trip.trip.name, "\(tripDates(trip))   \(model.text.withKind(trip.distance))", .trip(trip.trip.id, playing: false), .trip(trip.trip.id))
        }
    }

    private func hasRoute(_ play: Playable) -> Bool {
        switch play {
        case .journey(let id): !model.route(id).isEmpty
        case .trip(let id): model.trip(id)?.route.isEmpty == false
        }
    }

    private func card(_ title: String, _ detail: String, _ page: Page, _ play: Playable) -> some View {
        HStack(spacing: MB.Spacing.row) {
            if hasRoute(play) {
                Button { model.go(.replay(play)) } label: {
                    Image(systemName: "play.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(MB.Colors.onAccent).frame(width: 42, height: 42)
                        .background(MB.Colors.accent, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Play \(title)")
                .accessibilityIdentifier("map-play")
            }
            NavigationLink(value: page) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary)
                        Text(detail).mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Chevron()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("map-trip")
        }
        .padding(14)
        .background(MB.Colors.surface, in: RoundedRectangle(cornerRadius: MB.Radius.panel, style: .continuous))
        .mbShadow(MB.Shadow.floating)
        .padding(MB.Spacing.row)
    }

    /// Puts the lines into one file for the map. Short hops stay out of the big picture, and shapes are made simpler.
    private func draw() async {
        isDrawing = true
        defer { isDrawing = false }
        let atlas = model.atlas, year = year, mode = mode, store = model.store
        let result = await Task.detached(priority: .userInitiated) { () -> (URL, [Coordinate], Int)? in
            let shown = atlas.journeys.filter { !$0.leftOut && !$0.needsCheck && (year == nil || $0.day.year == year) && (mode == nil || $0.mode == mode) }
            guard let routes = try? store?.routes(of: shown.map(\.id)) else { return nil }
            let isLong = shown.count > 3000
            var features: [[String: Any]] = [], ends: [Coordinate] = [], count = 0
            for j in shown {
                guard let pieces = routes[j.id], !pieces.isEmpty, !isLong || j.distance.total > 1500 else { continue }
                count += 1
                if let a = pieces.first?.points.first, let b = pieces.last?.points.last { ends += [a, b] }
                for p in pieces where p.points.count > 1 {
                    let line = p.points.simplified(j.mode == .plane ? 500 : isLong ? 120 : 30), first = line[0].longitude
                    features.append(["type": "Feature", "properties": ["kind": p.isEstimated ? "estimated" : "recorded", "id": j.id.uuidString],
                                     "geometry": ["type": "LineString", "coordinates": line.map { [(MapFit.near($0.longitude, first) * 1e5).rounded() / 1e5, ($0.latitude * 1e5).rounded() / 1e5] }]])
                }
            }
            return (MapStyle.write(["type": "FeatureCollection", "features": features], name: "routes-\(UUID().uuidString.prefix(8))"), Self.home(ends), count)
        }.value
        guard !Task.isCancelled else { return }
        if let result { drawn = (result.0, result.1, result.2) } else { drawn = (MapStyle.empty, [], 0) }
        if let chosen, model.atlas.journey(chosen) == nil { self.chosen = nil }
    }

    /// The part of the world to start with: where most journeys are, so one far trip doesn't make everything else a dot.
    private nonisolated static func home(_ ends: [Coordinate]) -> [Coordinate] {
        guard ends.count > 24 else { return ends }
        let lat = ends.map(\.latitude).sorted(), lon = ends.map(\.longitude).sorted(), middle = Coordinate(lat[ends.count / 2], lon[ends.count / 2])
        let near = ends.sorted { Geo.quickDistance($0, middle) < Geo.quickDistance($1, middle) }
        return Array(near.prefix(ends.count * 7 / 10))
    }
}
