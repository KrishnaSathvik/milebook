import MilebookCore
import SwiftUI

/// The year in five pages. White on deep blue, in light and dark mode alike.
struct RecapScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let year: Int
    @State private var page = 0
    @State private var land: Land?
    @State private var picture: SharedPicture?

    /// The land behind the longest trip, drawn once.
    struct Land {
        var lines: UIImage?
        var parts: [(isEstimated: Bool, points: [CGPoint])]
        var stops: [CGPoint]
        var end: CGPoint?
    }

    private let count = 5

    var body: some View {
        Group {
            if let recap = model.atlas.recap(year) { story(recap) } else {
                VStack(spacing: MB.Spacing.section) {
                    Text("No miles in \(String(year)) yet.").mbType(.sectionTitle)
                    Button("Close") { dismiss() }.buttonStyle(.plain).mbType(.button).frame(minHeight: 44)
                }
            }
        }
        .foregroundStyle(MB.Colors.onRecap)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MB.Colors.recapBackground)
        .environment(\.colorScheme, .dark)
        .onAppear {
            model.hasLightStatusBar = true
            #if DEBUG
            if AppSettings.shared.isTesting { page = max(UserDefaults.standard.integer(forKey: "mbPage") - 1, 0) }
            #endif
        }
        .onDisappear { model.hasLightStatusBar = false }
        .sheet(item: $picture) { ShareSheet(items: [$0.url]).presentationDetents([.medium, .large]) }
    }

    private func story(_ recap: Recap) -> some View {
        ZStack(alignment: .top) {
            Group {
                switch page {
                case 0: opening(recap)
                case 1: miles(recap)
                case 2: places(recap)
                case 3: moving(recap)
                default: ending(recap)
                }
            }
            .id(page)
            .transition(.opacity)
            // A tap on the left side goes back, as in other stories.
            HStack(spacing: 0) {
                Color.clear.contentShape(Rectangle()).frame(width: 110).onTapGesture { turn(-1) }
                Color.clear.contentShape(Rectangle()).onTapGesture { turn(1) }
            }
            .accessibilityHidden(true)
            .allowsHitTesting(page < count - 1)
            VStack {
                HStack(spacing: 5) { ForEach(0..<count, id: \.self) { Capsule().fill(.white.opacity($0 <= page ? 1 : 0.35)).frame(height: 3) } }
                    .padding(.horizontal, 18).padding(.top, 7)
                    .accessibilityElement(children: .ignore).accessibilityLabel("Page \(page + 1) of \(count)")
                Spacer()
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).frame(width: 44, height: 44).background(.white.opacity(0.16), in: Circle())
                    }
                    .accessibilityLabel("Close").accessibilityIdentifier("recap-close")
                    Spacer()
                    if page < count - 1 {
                        Button { turn(1) } label: {
                            Image(systemName: "chevron.right").font(.system(size: 21, weight: .semibold)).foregroundStyle(MB.Colors.recapBackground).frame(width: 50, height: 50).background(.white, in: Circle())
                        }
                        .accessibilityLabel("Next").accessibilityIdentifier("recap-next")
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 19).padding(.bottom, 8)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: page)
        .gesture(DragGesture(minimumDistance: 40).onEnded { g in
            if g.translation.height > 120 { dismiss() } else if abs(g.translation.width) > 50 { turn(g.translation.width < 0 ? 1 : -1) }
        })
        .task(id: year) { await draw(recap) }
    }

    private func turn(_ by: Int) { page = min(max(page + by, 0), count - 1) }

    // MARK: The pages

    private func bigYear(_ y: Int) -> some View {
        Text(String(y)).mbType(.recapYear, maxLines: 1).padding(.horizontal, -8).accessibilityAddTraits(.isHeader)
    }

    private func opening(_ r: Recap) -> some View {
        VStack(spacing: 0) {
            Spacer()
            bigYear(r.year)
            Text("Your year in \(model.text.unit == .miles ? "miles" : "kilometers")").mbType(.memoryPlace).padding(.top, 4)
            Text("\(r.journeys.formatted()) \(r.journeys == 1 ? "journey" : "journeys") on \(r.travelDays.formatted()) \(r.travelDays == 1 ? "day" : "days")").mbType(.memoryCaption).opacity(0.85).padding(.top, 10)
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 18)
    }

    /// The drawn page.
    private func miles(_ r: Recap) -> some View {
        VStack(spacing: 0) {
            bigYear(r.year).padding(.top, 38)
            Text(model.text.text(r.distance.total)).mbType(.recapMiles, maxLines: 1).minimumScaleFactor(0.6).padding(.top, -14)
            let p = model.text.parts(r.distance)
            Text(p.estimated == 0 ? "All recorded" : p.recorded == 0 ? "All estimated" : "\(p.recorded.formatted()) recorded, \(p.estimated.formatted()) estimated").mbType(.memoryCaption, maxLines: 1).minimumScaleFactor(0.7).padding(.top, 3)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) { terrain }
    }

    private var terrain: some View {
        GeometryReader { space in
            let full = space.size.height, h = full - 322
            if let land, h > 100 {
                ZStack(alignment: .topLeading) {
                    if let lines = land.lines { Image(uiImage: lines).resizable().frame(width: space.size.width, height: h) }
                    Canvas { context, size in
                        let kx = size.width, ky = size.height
                        func path(_ points: [CGPoint]) -> Path { Path { $0.addLines(points.map { CGPoint(x: $0.x * kx, y: $0.y * ky) }) } }
                        for part in land.parts { context.stroke(path(part.points), with: .color(MB.Colors.recapBackground), style: StrokeStyle(lineWidth: MB.RouteWidth.recap + 6, lineCap: .round, lineJoin: .round)) }
                        for part in land.parts { context.stroke(path(part.points), with: .color(.white), style: (part.isEstimated ? MB.RouteKind.estimated : .recorded).stroke(width: MB.RouteWidth.recap)) }
                        func dot(_ p: CGPoint, _ r: CGFloat, _ c: Color) { context.fill(Path(ellipseIn: CGRect(x: p.x * kx - r, y: p.y * ky - r, width: 2 * r, height: 2 * r)), with: .color(c)) }
                        for s in land.stops { dot(s, 6, .white); dot(s, 3.4, MB.Colors.recapBackground) }
                        if let e = land.end { dot(e, 13, MB.Colors.recapBackground); dot(e, 11, .white); dot(e, 8, MB.Colors.selected) }
                    }
                }
                .frame(width: space.size.width, height: h)
                .offset(y: full - h)
                .transition(.opacity)
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .accessibilityHidden(true)
    }

    private func places(_ r: Recap) -> some View {
        let states = r.newStates.map { Geography.shared.states.name($0) ?? $0 }, countries = r.newCountries.map(countryName), parks = r.newParks
        return leaf("Where you were") {
            big(r.countries.formatted(), r.countries == 1 ? "country" : "countries")
            if r.states > 0 { big(r.states.formatted(), r.states == 1 ? "state" : "states") }
            Rectangle().fill(.white.opacity(0.35)).frame(height: 1).padding(.vertical, 22)
            if countries.isEmpty && states.isEmpty && parks.isEmpty && r.newCities == 0 {
                Text("All of them were places you know.").mbType(.memoryPlace)
            } else {
                Text("For the first time").mbType(.memoryCaption).opacity(0.85).padding(.bottom, 6)
                ForEach((countries + states + parks.map { "\($0) National Park" }).prefix(5), id: \.self) { Text($0).mbType(.memoryPlace).padding(.vertical, 2) }
                let more = countries.count + states.count + parks.count - 5
                if more > 0 { Text("and \(more) more").mbType(.memoryCaption).padding(.top, 4) }
                if r.newCities > 0 { Text("\(r.newCities.formatted()) new \(r.newCities == 1 ? "city" : "cities")").mbType(.memoryCaption).padding(.top, 12) }
            }
        }
    }

    private func moving(_ r: Recap) -> some View {
        leaf("On the way") {
            if let j = r.longest {
                Text("The longest journey").mbType(.memoryCaption).opacity(0.85)
                Text(model.atlas.title(j)).mbType(.memoryPlace)
                Text(model.text.text(j.distance.total)).mbType(.recapMiles, maxLines: 1).padding(.top, 4)
            }
            Rectangle().fill(.white.opacity(0.35)).frame(height: 1).padding(.vertical, 20)
            if let m = r.busiestMonth {
                Text("The busiest month").mbType(.memoryCaption).opacity(0.85)
                Text("\(Calendar.current.standaloneMonthSymbols[m - 1]), \(model.text.text(model.atlas.totals.byMonth[r.year * 100 + m]?.total ?? 0))").mbType(.memoryPlace)
            }
            Rectangle().fill(.white.opacity(0.35)).frame(height: 1).padding(.vertical, 20)
            ForEach(r.byMode.prefix(4), id: \.mode) { m in
                HStack(spacing: 12) {
                    Image(systemName: m.mode.filledSymbol).font(.system(size: 17)).frame(width: 28)
                    GeometryReader { s in Capsule().fill(.white).frame(width: max(s.size.width * m.meters / max(r.byMode[0].meters, 1), 6), height: 8).frame(maxHeight: .infinity) }
                    Text(model.text.text(m.meters)).mbType(.button, maxLines: 1).fixedSize()
                }
                .frame(height: 36)
                .accessibilityElement(children: .ignore).accessibilityLabel("\(m.mode.name), \(model.text.text(m.meters))")
            }
        }
    }

    private func ending(_ r: Recap) -> some View {
        VStack(spacing: MB.Spacing.row) {
            Spacer(minLength: 30)
            RecapPoster(recap: r, text: model.text, land: land).scaleEffect(0.86).frame(width: 300 * 0.86, height: 470 * 0.86).shadow(color: .black.opacity(0.35), radius: 22, y: 6)
            Spacer(minLength: 0)
            Text("That was \(String(r.year)).").mbType(.memoryPlace).padding(.bottom, 6)
            Button { picture = SharedPicture(RecapPoster(recap: r, text: model.text, land: land), name: "My \(r.year)", scale: 4) } label: {
                Label("Share", systemImage: "square.and.arrow.up").mbType(.button).foregroundStyle(MB.Colors.recapBackground).frame(maxWidth: .infinity, minHeight: MB.Size.buttonHeight).background(.white, in: RoundedRectangle(cornerRadius: MB.Radius.button, style: .continuous))
            }
            .buttonStyle(.plain).accessibilityIdentifier("recap-share")
            Button("See it again") { page = 0 }.buttonStyle(.plain).mbType(.button).frame(minHeight: 44)
        }
        .padding(.horizontal, 18).padding(.top, 24).padding(.bottom, 58)
    }

    private func leaf(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).mbType(.memoriesTitle).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader).padding(.bottom, 26)
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22).padding(.top, 44).padding(.bottom, 90)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func big(_ number: String, _ name: String) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 14) { Text(number).mbType(.recapMiles).monospacedDigit(); Text(name).mbType(.memoryPlace) }.accessibilityElement(children: .combine)
    }

    // MARK: The land

    private func draw(_ r: Recap) async {
        guard land == nil, let trip = r.bestTrip, let detail = model.trip(trip.id) else { return }
        // Private places stay out, because this picture is made for sharing.
        let secret = model.atlas.places.values.filter(\.isPrivate).map(\.coordinate)
        // Flights are left out when there is something on the ground: they would make the land a dot.
        let ground = detail.legs.filter { $0.journey.mode != .plane && $0.journey.counted.total > 0 }, legs = ground.isEmpty ? detail.legs.filter { $0.journey.counted.total > 0 } : ground
        let route = Sharing.hide(legs.flatMap(\.route), near: secret), points = route.flatMap(\.points), stops = Sharing.hide(legs.compactMap(\.to), secret).map(\.coordinate)
        guard points.count > 1, let area = TerrainView.area(of: points) else { return }
        let grid = AppSettings.shared.loadsMaps ? await Heights.grid(area, side: 900) : nil
        let made = await Task.detached(priority: .userInitiated) { () -> Land in
            let w = 786, h = 1000
            // Without a connection the way is still there, over empty land.
            let flat = TerrainView.Grid(side: 40, meters: [Float](repeating: 0, count: 1600), south: area.south, west: area.west, north: area.north, east: area.east)
            let view = TerrainView(grid: grid ?? flat, route: points, width: w, height: h)
            func at(_ c: Coordinate) -> CGPoint? { view.point(c).map { CGPoint(x: $0.x / Double(w), y: $0.y / Double(h)) } }
            var parts: [(isEstimated: Bool, points: [CGPoint])] = []
            for piece in route {
                var part: [CGPoint] = []
                for c in piece.points { if let p = at(c) { part.append(p) } else { if part.count > 1 { parts.append((piece.isEstimated, part)) }; part = [] } }
                if part.count > 1 { parts.append((piece.isEstimated, part)) }
            }
            return Land(lines: grid == nil ? nil : Self.image(view), parts: parts, stops: stops.dropLast().compactMap(at), end: stops.last.flatMap(at))
        }.value
        withAnimation(.easeOut(duration: 0.5)) { land = made }
    }

    /// White lines on nothing.
    private nonisolated static func image(_ v: TerrainView) -> UIImage? {
        var pixels = [UInt8](repeating: 0, count: v.width * v.height * 4)
        for (i, a) in v.lines.enumerated() { for k in 0..<4 { pixels[i * 4 + k] = a } }
        guard let data = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: v.width, height: v.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: v.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        return UIImage(cgImage: image, scale: 2, orientation: .up)
    }
}

/// The year on one card, for sending.
private struct RecapPoster: View {
    let recap: Recap
    let text: DistanceText
    let land: RecapScreen.Land?

    var body: some View {
        ZStack(alignment: .top) {
            Color(red: 0.03, green: 0.095, blue: 0.70)
            if let land {
                ZStack {
                    if let lines = land.lines { Image(uiImage: lines).resizable() }
                    Canvas { context, size in
                        for part in land.parts {
                            let p = Path { $0.addLines(part.points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }) }
                            context.stroke(p, with: .color(MB.Colors.recapBackground), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                            context.stroke(p, with: .color(.white), style: (part.isEstimated ? MB.RouteKind.estimated : .recorded).stroke(width: 4))
                        }
                        if let e = land.end {
                            let c = CGPoint(x: e.x * size.width, y: e.y * size.height)
                            context.fill(Path(ellipseIn: CGRect(x: c.x - 8, y: c.y - 8, width: 16, height: 16)), with: .color(.white))
                            context.fill(Path(ellipseIn: CGRect(x: c.x - 5.5, y: c.y - 5.5, width: 11, height: 11)), with: .color(MB.Colors.selected))
                        }
                    }
                }
                .frame(width: 300, height: 275).frame(maxHeight: .infinity, alignment: .bottom)
            }
            VStack(spacing: 0) {
                Text(String(recap.year)).mbType(.recapYear, maxLines: 1).scaleEffect(0.62).frame(width: 260, height: 96)
                Text(text.text(recap.distance.total)).mbType(.posterMiles, maxLines: 1)
                Text(line).mbType(.caption, maxLines: 1).opacity(0.9).padding(.top, 5)
                Spacer()
                Text("MILEBOOK").mbType(.wordmark).scaleEffect(0.79).padding(.bottom, 12)
            }
            .padding(.top, 12)
        }
        .foregroundStyle(.white)
        .frame(width: 300, height: 470)
        .clipped()
        .dynamicTypeSize(.large)
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("A card with \(recap.year), \(text.spoken(recap.distance))")
    }

    private var line: String {
        [recap.countries > 1 ? "\(recap.countries) countries" : nil, recap.states > 1 ? "\(recap.states) states" : nil, recap.travelDays == 1 ? "1 day" : "\(recap.travelDays) days"].compactMap { $0 }.joined(separator: ", ")
    }
}
