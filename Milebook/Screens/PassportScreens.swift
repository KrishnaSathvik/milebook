import MilebookCore
import SwiftUI

/// Places as stamps and counts.
struct PassportScreen: View {
    @Environment(AppModel.self) private var model
    @State private var shown: String?

    var body: some View {
        let counts = model.atlas.counts, parks = counts.parks
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    BackButton()
                    Spacer()
                    MoreMenu {
                        Button("Airports", systemImage: "airplane") { model.go(.places(.airports)) }
                        Button("Milestones", systemImage: "flag") { model.go(.milestones) }
                    }
                }
                .padding(.horizontal, -5).padding(.top, 3)
                PageTitle(title: "Places", detail: "Where you have stopped, with a stamp for each US national park.").padding(.bottom, 10)
                if parks.isEmpty {
                    HStack(spacing: 20) {
                        EmptyStamp().frame(width: 112)
                        Text("Visit a US national park and its stamp appears here, with the date of your first day there.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                    }
                    .padding(.bottom, MB.Spacing.section)
                } else {
                    let now = parks.firstIndex { $0.code == shown } ?? 0
                    TabView(selection: .init(get: { shown ?? parks[0].code }, set: { shown = $0 })) {
                        ForEach(parks) { park in
                            Button { model.go(.spot(.park(park.code))) } label: { ParkStamp(park: park.code, day: park.first).frame(width: 265) }
                                .buttonStyle(.plain)
                                .tag(park.code)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(height: 336)
                    .padding(.horizontal, -18)
                    .accessibilityIdentifier("stamps")
                    Text("\(now + 1) of \(parks.count)").mbType(.caption).foregroundStyle(MB.Colors.textSecondary).frame(maxWidth: .infinity).padding(.top, 1).padding(.bottom, 8)
                }
                Hairline()
                row("Countries", counts.countries.count, .countries)
                if counts.countries.contains(where: { $0.code == "US" }) || counts.states.count > 0 { row("US states", counts.states.count, .states) }
                row("Cities", counts.cities.count, .cities)
                row("National parks", parks.count, .parks)
                if !counts.airports.isEmpty { row("Airports", counts.airports.count, .airports) }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, MB.Spacing.section)
        }
        .coversStatusBar()
    }

    private func row(_ title: String, _ count: Int, _ list: PlaceList) -> some View {
        VStack(spacing: 0) {
            NavigationLink(value: Page.places(list)) { LinkRow(title: title, value: count.formatted(), isBig: true) }.buttonStyle(RowButtonStyle()).accessibilityIdentifier("passport-\(title)")
            Hairline()
        }
    }
}

/// The edge of a stamp: small round bites, the same distance apart on every side.
struct StampShape: Shape {
    func path(in rect: CGRect) -> Path {
        let r = rect.width / 59, across = 16, down = Int((Double(across) * rect.height / rect.width).rounded())
        var p = Path()
        p.move(to: rect.origin)
        func side(_ from: CGPoint, _ to: CGPoint, _ n: Int, _ angle: Double) {
            for i in 0..<n {
                let t = (Double(i) + 0.5) / Double(n), c = CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)
                p.addArc(center: c, radius: r, startAngle: .degrees(angle + 180), endAngle: .degrees(angle), clockwise: true)
            }
            p.addLine(to: to)
        }
        side(CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), across, 0)
        side(CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY), down, 90)
        side(CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY), across, 180)
        side(CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.minY), down, 270)
        p.closeSubpath()
        return p
    }
}

/// An engraved stamp for one national park. Original drawings, made for Milebook.
struct ParkStamp: View {
    let park: String
    let day: Day?
    static let ratio = 795.0 / 986.0

    var body: some View {
        GeometryReader { space in
            let w = space.size.width, h = space.size.height
            ZStack {
                StampShape().fill(MB.Colors.stampPaper).shadow(color: .black.opacity(0.22), radius: 1.2, y: 1)
                // Frame, picture and lettering at the same places on every stamp.
                Rectangle().stroke(MB.Colors.stampInk, lineWidth: w * 0.0085).frame(width: w * 0.887, height: h * 0.909).position(x: w * 0.5, y: h * 0.4999)
                Rectangle().stroke(MB.Colors.stampInk, lineWidth: w * 0.0033).frame(width: w * 0.8535, height: h * 0.8816).position(x: w * 0.5, y: h * 0.4999)
                Image(uiImage: Self.picture(park)).resizable().renderingMode(.template).foregroundStyle(MB.Colors.stampInk)
                    .frame(width: w * 0.8264, height: h * 0.6116).position(x: w * 0.5, y: h * 0.535)
                ArchedText(text: park.uppercased(), size: w * 0.123, width: w * 0.80, rise: w * 0.052, tracking: 0.03, weight: 850).frame(width: w * 0.82, height: h * 0.14).position(x: w * 0.5, y: h * 0.177)
                ArchedText(text: "NATIONAL PARK", size: w * 0.066, width: w * 0.5, rise: w * 0.014, tracking: 0.09, weight: 700).frame(width: w * 0.5, height: h * 0.06).position(x: w * 0.5, y: h * 0.247)
                HStack {
                    Tree().fill(MB.Colors.stampInk).frame(width: w * 0.054, height: h * 0.064)
                    Spacer()
                    if let day {
                        Text(day.noon.formatted(Date.FormatStyle(timeZone: .gmt).month(.abbreviated).day().year()).uppercased())
                            .font(MB.TypeToken(face: .stamp, size: 1, weight: 750, tracking: 0, lineSpacing: 0, scalesWith: .body, staysOnOneLine: true).font(size: w * 0.075))
                            .tracking(w * 0.008).lineLimit(1).fixedSize()
                    }
                    Spacer()
                    Tree().fill(MB.Colors.stampInk).frame(width: w * 0.054, height: h * 0.064)
                }
                .foregroundStyle(MB.Colors.stampInk)
                .frame(width: w * 0.725).position(x: w * 0.5, y: h * 0.885)
            }
        }
        .aspectRatio(Self.ratio, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stamp of \(park) National Park\(day.map { ", " + $0.noon.formatted(Date.FormatStyle(timeZone: .gmt).month(.wide).day().year()) } ?? "")")
    }

    static func picture(_ park: String) -> UIImage {
        let plain = park.replacingOccurrences(of: "ʻ", with: "").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
        let name = plain.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
        return UIImage(named: "stamp-\(name).png") ?? UIImage()
    }
}

/// Letters on a gentle arch, made narrower when a name is long.
private struct ArchedText: View {
    let text: String
    let size: CGFloat, width: CGFloat, rise: CGFloat, tracking: CGFloat, weight: CGFloat

    var body: some View {
        Canvas { context, space in
            func letters(_ size: CGFloat) -> [(GraphicsContext.ResolvedText, CGFloat)] {
                let font = MB.TypeToken(face: .stamp, size: 1, weight: weight, tracking: 0, lineSpacing: 0, scalesWith: .body, staysOnOneLine: true).font(size: size)
                return text.map { c in
                    let t = context.resolve(Text(String(c)).font(font).foregroundStyle(MB.Colors.stampInk))
                    return (t, t.measure(in: CGSize(width: 500, height: 500)).width + size * tracking)
                }
            }
            var used = size, all = letters(size), length = all.reduce(0) { $0 + $1.1 }
            if length > width { used = size * width / length; all = letters(used); length = all.reduce(0) { $0 + $1.1 } }
            // A circle through the ends and the top of the arch.
            let half = min(length, width) / 2, lift = rise * (length / width), radius = (half * half + lift * lift) / (2 * max(lift, 0.1))
            var x = -length / 2
            for (t, w) in all {
                let angle = (x + w / 2) / radius
                var c = context
                c.translateBy(x: space.width / 2 + sin(angle) * radius, y: space.height / 2 + (1 - cos(angle)) * radius - lift / 2)
                c.rotate(by: .radians(angle))
                c.draw(t, at: .zero, anchor: .center)
                x += w
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Tree: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        p.addLines([at(0.5, 0), at(0.78, 0.32), at(0.64, 0.32), at(0.88, 0.58), at(0.72, 0.58), at(1, 0.86), at(0.57, 0.86), at(0.57, 1), at(0.43, 1), at(0.43, 0.86), at(0, 0.86), at(0.28, 0.58), at(0.12, 0.58), at(0.36, 0.32), at(0.22, 0.32)])
        p.closeSubpath()
        return p
    }
}

/// Where a stamp will go.
struct EmptyStamp: View {
    var body: some View {
        StampShape().stroke(MB.Colors.textSecondary.opacity(0.7), style: StrokeStyle(lineWidth: 1.4, dash: [4, 4]))
            .overlay { Tree().fill(MB.Colors.textSecondary.opacity(0.5)).frame(width: 22, height: 32) }
            .aspectRatio(ParkStamp.ratio, contentMode: .fit)
            .accessibilityHidden(true)
    }
}

// MARK: - United States

struct StateShape: Shape {
    let rings: [[USMap.Point]]
    /// The part of the big map to fill the space with. Nil fits this state alone.
    var frame: (x: Double, y: Double, width: Double, height: Double)?

    func path(in rect: CGRect) -> Path {
        var f = frame
        if f == nil {
            let all = rings.flatMap { $0 }
            guard let x0 = all.map(\.x).min(), let x1 = all.map(\.x).max(), let y0 = all.map(\.y).min(), let y1 = all.map(\.y).max() else { return Path() }
            f = (x0, y0, max(x1 - x0, 1), max(y1 - y0, 1))
        }
        let scale = min(rect.width / f!.width, rect.height / f!.height)
        let dx = rect.midX - (f!.x + f!.width / 2) * scale, dy = rect.midY - (f!.y + f!.height / 2) * scale
        var p = Path()
        for r in rings { p.addLines(r.map { CGPoint(x: $0.x * scale + dx, y: $0.y * scale + dy) }); p.closeSubpath() }
        return p
    }
}

struct StatesScreen: View {
    @Environment(AppModel.self) private var model
    @State private var showsAll = false

    var body: some View {
        let counts = model.atlas.counts, visited = Set(counts.states.map(\.code)), passed = Set(counts.passedStates)
        TitledPage(title: "United States") {
            MoreMenu { Button("Countries", systemImage: "globe") { model.go(.places(.countries)) }; Button("National parks", systemImage: "tree") { model.go(.places(.parks)) } }
        } content: {
            Text("\(visited.count) of 50 states").mbType(.tripName).foregroundStyle(MB.Colors.accentText).padding(.top, -13).padding(.bottom, 21)
            map(visited, passed)
            HStack(spacing: 24) {
                legend(MB.Colors.regionVisited, "Visited \(visited.count)")
                if !passed.isEmpty { legend(MB.Colors.regionPassed, "Passed through \(passed.count)", isStriped: true) }
            }
            .padding(.top, 22).padding(.bottom, 20)
            if counts.states.isEmpty {
                Text("A state counts once you stop there. Driving or flying through doesn't.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            } else {
                Text("Newest states").mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary).padding(.bottom, 12).accessibilityAddTraits(.isHeader)
                Hairline()
                ForEach(showsAll ? counts.states : Array(counts.states.prefix(6))) { s in
                    NavigationLink(value: Page.spot(.state(s.code))) { row(s) }.buttonStyle(RowButtonStyle()).accessibilityIdentifier("state-\(s.code)")
                    Hairline()
                }
                if counts.states.count > 6 && !showsAll { Button("Show all \(counts.states.count)") { showsAll = true }.buttonStyle(.link).padding(.top, 8) }
                if !passed.isEmpty {
                    Text("Only passed through").mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary).padding(.top, MB.Spacing.section).padding(.bottom, 6)
                    Text(passed.compactMap { Geography.shared.states.name($0) }.sorted().formatted(.list(type: .and))).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                }
            }
        }
    }

    private func map(_ visited: Set<String>, _ passed: Set<String>) -> some View {
        let f = USMap.frame, latest = model.atlas.latestPlace
        return ZStack {
            ForEach(USMap.shared.states.keys.sorted(), id: \.self) { code in
                let shape = StateShape(rings: USMap.shared.states[code]!, frame: f)
                shape.fill(visited.contains(code) ? MB.Colors.regionVisited : passed.contains(code) ? MB.Colors.regionPassed : MB.Colors.regionNotVisited)
                    // Fine lines as well, so color is not the only sign.
                    .overlay { if passed.contains(code) { Stripes().foregroundStyle(MB.Colors.accent).opacity(0.22).clipShape(shape) } }
                    .overlay { shape.stroke(MB.Colors.background, lineWidth: 1.1) }
                    .contentShape(shape)
                    .onTapGesture { if visited.contains(code) { model.go(.spot(.state(code))) } }
                    .accessibilityElement()
                    .accessibilityLabel(Geography.shared.states.name(code) ?? code)
                    .accessibilityValue(visited.contains(code) ? "Visited" : passed.contains(code) ? "Only passed through" : "Not visited")
            }
            if let latest, latest.country == "US", let region = latest.region {
                GeometryReader { space in
                    let scale = min(space.size.width / f.width, space.size.height / f.height), p = USMap.point(latest.coordinate, state: region)
                    Circle().fill(MB.Colors.selected).frame(width: 9.5, height: 9.5).background { Circle().fill(MB.Colors.stopFill).frame(width: 14, height: 14) }
                        .position(x: space.size.width / 2 + (p.x - f.x - f.width / 2) * scale, y: space.size.height / 2 + (p.y - f.y - f.height / 2) * scale)
                }
                .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .aspectRatio(f.width / f.height, contentMode: .fit)
        .padding(.horizontal, -4)
    }

    private func legend(_ color: Color, _ text: String, isStriped: Bool = false) -> some View {
        HStack(spacing: 8) { RoundedRectangle(cornerRadius: 3.5).fill(color).frame(width: 14, height: 14).overlay { if isStriped { Stripes().opacity(0.22).clipShape(RoundedRectangle(cornerRadius: 3.5)) } }; Text(text).mbType(.label).foregroundStyle(MB.Colors.textPrimary) }
            .accessibilityElement(children: .combine)
    }

    private func row(_ s: PlaceCounts.Area) -> some View {
        HStack(spacing: 20) {
            StateShape(rings: USMap.shared.states[s.code] ?? []).fill(MB.Colors.regionVisited).frame(width: 59, height: 52)
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Geography.shared.states.name(s.code) ?? s.code).mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary)
                    Spacer(minLength: 4)
                    Text(s.arrivedBy?.by ?? "").mbType(.label).foregroundStyle(MB.Colors.textSecondary)
                }
                Text("First visit \(shortDate(s.first))").mbType(.label).foregroundStyle(MB.Colors.textSecondary)
            }
            Chevron()
        }
        .frame(minHeight: 77)
        .accessibilityElement(children: .combine)
    }
}

func shortDate(_ d: Day) -> String { d.noon.formatted(Date.FormatStyle(timeZone: .gmt).month(.abbreviated).day().year()) }

// MARK: - Lists

/// The countries, cities, parks or airports behind a number.
struct PlacesScreen: View {
    @Environment(AppModel.self) private var model
    let list: PlaceList
    @State private var search = ""

    private struct Row: Identifiable {
        var id: String
        var title: String
        var detail: String
        var value: String
        var spot: Spot
    }

    var body: some View {
        let all = rows, words = search.trimmingCharacters(in: .whitespaces)
        let shown = words.isEmpty ? all : all.filter { "\($0.title) \($0.detail)".range(of: words, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        TitledPage(title: title, detail: detail(all.count)) {
            if all.isEmpty { Text(empty).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary) }
            if all.count > 12 { SearchField(prompt: "Search \(title.lowercased())", text: $search).padding(.horizontal, -2).padding(.bottom, 10) }
            ForEach(shown) { r in
                Hairline()
                NavigationLink(value: Page.spot(r.spot)) {
                    HStack(spacing: MB.Spacing.row) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(r.title).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                            Text(r.detail).mbType(.caption, maxLines: list == .airports ? 1 : nil).foregroundStyle(MB.Colors.textSecondary)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Text(r.value).mbType(.label).foregroundStyle(MB.Colors.textSecondary)
                        Chevron()
                    }
                    .frame(minHeight: 60)
                    .accessibilityElement(children: .combine)
                }
                .buttonStyle(RowButtonStyle())
                .accessibilityIdentifier("place-\(r.title)")
            }
            if list == .parks && !all.isEmpty {
                Hairline()
                Text("\(63 - all.count) of the 63 US national parks are still ahead of you.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.top, MB.Spacing.margin)
            }
        }
    }

    private var title: String {
        switch list {
        case .countries: "Countries"
        case .states: "States"
        case .cities: "Cities"
        case .parks: "National parks"
        case .airports: "Airports"
        }
    }

    private func detail(_ n: Int) -> String? {
        switch list {
        case .parks: "\(n) of 63 visited"
        case .airports: n == 0 ? nil : "Airports you flew from or to"
        default: n == 0 ? nil : "\(n.formatted()) visited"
        }
    }

    private var empty: String {
        switch list {
        case .parks: "Stop in a US national park and it shows up here with a stamp."
        case .airports: "Your flights fill this list."
        default: "A place counts once you stop there. Passing through doesn't."
        }
    }

    private var rows: [Row] {
        let c = model.atlas.counts
        func days(_ n: Int) -> String { n == 1 ? "1 day" : "\(n.formatted()) days" }
        switch list {
        case .countries: return c.countries.map { Row(id: $0.code, title: countryName($0.code), detail: "First visit \(shortDate($0.first))", value: days($0.days), spot: .country($0.code)) }
        case .states: return c.states.map { Row(id: $0.code, title: Geography.shared.states.name($0.code) ?? $0.code, detail: "First visit \(shortDate($0.first))", value: days($0.days), spot: .state($0.code)) }
        case .cities: return c.cities.map { Row(id: $0.id, title: $0.name, detail: area($0), value: days($0.days), spot: .city($0)) }
        case .parks: return c.parks.map { Row(id: $0.code, title: $0.code, detail: "First visit \(shortDate($0.first))", value: days($0.days), spot: .park($0.code)) }
        case .airports: return c.airports.map { a in Row(id: a.code, title: a.code, detail: airportName(a.code), value: days(a.days), spot: .airport(a.code)) }
        }
    }
}

func countryName(_ code: String) -> String { Locale.current.localizedString(forRegionCode: code) ?? Geography.shared.countries.name(code) ?? code }

/// "Colorado" or "Italy"
func area(_ c: PlaceCounts.City) -> String {
    c.country == "US" ? c.region.flatMap { Geography.shared.states.name($0) } ?? "United States" : countryName(c.country ?? "")
}

/// The city and the airport's own name, short enough for one line.
@MainActor private func airportName(_ code: String) -> String {
    guard let airport = Geography.shared.airport(code) else { return "" }
    let name = airport.name.replacingOccurrences(of: " International", with: "").replacingOccurrences(of: " Airport", with: "")
    return name.localizedStandardContains(airport.city) ? name : "\(airport.city), \(name)"
}

/// One country, state, city, park or airport: when you were there, and what you did.
struct SpotScreen: View {
    @Environment(AppModel.self) private var model
    let spot: Spot

    var body: some View {
        let days = days, trips = trips(days)
        TitledPage(title: title, detail: days.isEmpty ? nil : "\(days.count == 1 ? "1 day" : "\(days.count.formatted()) days"), first visit \(shortDate(days.last!))") {
            switch spot {
            case .park(let name):
                ParkStamp(park: name, day: days.last).frame(width: 265).frame(maxWidth: .infinity).padding(.bottom, MB.Spacing.section)
            case .state(let code):
                StateShape(rings: USMap.shared.states[code] ?? []).fill(MB.Colors.regionVisited).frame(height: 150).frame(maxWidth: .infinity).padding(.vertical, MB.Spacing.section).accessibilityHidden(true)
            case .city(let c):
                RoutePicture(lines: [], stops: [c.coordinate], endsOrange: true, sides: 60).frame(height: 190).clipShape(RoundedRectangle(cornerRadius: MB.Radius.photo, style: .continuous)).padding(.bottom, MB.Spacing.section)
            case .airport(let code):
                if let a = Geography.shared.airport(code) { Text("\(a.name), \(a.city)").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.bottom, MB.Spacing.margin) }
            case .country: EmptyView()
            }
            if !cities.isEmpty {
                heading("Cities")
                Text(cities.formatted(.list(type: .and))).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.bottom, MB.Spacing.section)
            }
            if !trips.isEmpty {
                heading(trips.count == 1 ? "Trip" : "Trips")
                ForEach(trips) { t in
                    Hairline()
                    if let d = model.atlas.detail(t.id) {
                        Button { model.go(.trip(t.id, playing: false)) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) { Text(t.name).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary); Text(tripDates(d)).mbType(.caption).foregroundStyle(MB.Colors.textSecondary) }
                                Spacer()
                                Text(model.text.text(d.distance.total)).mbType(.label).foregroundStyle(MB.Colors.textPrimary)
                                Chevron()
                            }
                            .frame(minHeight: 60)
                        }
                        .buttonStyle(RowButtonStyle())
                    }
                }
                Hairline().padding(.bottom, MB.Spacing.section)
            }
            if !days.isEmpty {
                heading("Days")
                ForEach(days.prefix(60), id: \.number) { d in
                    Hairline()
                    Button { model.go(.day(d)) } label: { LinkRow(title: shortDate(d), value: model.atlas.byDay[d.number].map { model.text.short($0.total) } ?? "") }.buttonStyle(RowButtonStyle()).accessibilityIdentifier("spot-day")
                }
                if days.count > 60 { Hairline(); Text("And \(days.count - 60) earlier days.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.top, MB.Spacing.row) }
            }
        }
    }

    private func heading(_ text: String) -> some View { Text(text).mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary).padding(.bottom, 8).accessibilityAddTraits(.isHeader) }

    private var title: String {
        switch spot {
        case .country(let c): countryName(c)
        case .state(let s): Geography.shared.states.name(s) ?? s
        case .city(let c): c.name
        case .park(let p): p
        case .airport(let a): a
        }
    }

    private func isHere(_ p: Place) -> Bool {
        switch spot {
        case .country(let c): p.country == c
        case .state(let s): p.country == "US" && p.region == s
        case .city(let c): (p.kind == .city ? p.name : p.city) == c.name && p.region == c.region && p.country == c.country
        case .park(let k): p.park == k
        case .airport(let a): p.kind == .airport && p.name == a
        }
    }

    /// Newest first.
    private var days: [Day] {
        let atlas = model.atlas
        if case .airport = spot {
            return Set(atlas.journeys.filter { $0.mode == .plane && !$0.leftOut && !$0.needsCheck && [atlas.place($0.fromPlaceID), atlas.place($0.toPlaceID)].contains { $0.map(isHere) ?? false } }.map(\.day)).sorted(by: >)
        }
        return Set(atlas.visits.filter { !$0.onlyPassedThrough && atlas.place($0.placeID).map(isHere) ?? false }.map { Day($0.arrivedAt, in: $0.timeZone) }).sorted(by: >)
    }

    private func trips(_ days: [Day]) -> [Trip] {
        let atlas = model.atlas, known = Set(days)
        return atlas.trips.filter { t in atlas.journeys(in: t.id).contains { j in known.contains(j.day) || atlas.place(j.toPlaceID).map(isHere) ?? false } }
    }

    private var cities: [String] {
        switch spot {
        case .country(let c): model.atlas.counts.cities.filter { $0.country == c }.map(\.name)
        case .state(let s): model.atlas.counts.cities.filter { $0.country == "US" && $0.region == s }.map(\.name)
        default: []
        }
    }
}
