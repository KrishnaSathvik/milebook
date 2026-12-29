import MilebookCore
import SwiftUI

extension CheckReason {
    var title: String {
        switch self {
        case .missingRoute: "Missing route"
        case .duplicate: "Same journey twice?"
        case .distance: "Check distance"
        }
    }
}

extension AppModel {
    /// Counts a journey from now on, with these miles.
    /// - Parameter typed: The person typed the distance, so it is an estimate and not a recording.
    func count(_ journey: Journey, meters: Double? = nil, typed: Bool = false, mode: TravelMode? = nil) {
        var j = journey
        if let meters {
            if j.originalMeters == nil { j.originalMeters = j.distance.total }
            j.distance = typed ? DistanceSum(estimated: meters) : DistanceSum(recorded: meters)
        }
        if let mode { (j.mode, j.isModeSure) = (mode, true) }
        (j.needsCheck, j.leftOut) = (false, false)
        let new = j
        perform { try $0.save(journeys: [new]); try $0.regroup() }
    }

    func leaveOut(_ journeys: [Journey]) {
        let new = journeys.map { j in var j = j; (j.leftOut, j.needsCheck) = (true, false); return j }
        perform { try $0.save(journeys: new) }
    }
}

/// A short list of things only the person can settle.
struct ReviewScreen: View {
    @Environment(AppModel.self) private var model
    @State private var list = Atlas.ReviewList.uncertain
    @State private var asksEstimates = false
    @State private var asksDoubles = false

    var body: some View {
        let shown = model.atlas.review(list), waiting = model.atlas.review(.uncertain)
        let missing = waiting.filter { $0.checkReason == .missingRoute }, doubles = waiting.filter { $0.checkReason == .duplicate }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack {
                    BackButton()
                    Spacer()
                    if missing.count > 3 || doubles.count > 3 {
                        MoreMenu {
                            if !missing.isEmpty { Button("Count all missing routes", systemImage: "checkmark.circle") { asksEstimates = true } }
                            if !doubles.isEmpty { Button("Leave out every second copy", systemImage: "minus.circle") { asksDoubles = true } }
                        }
                    }
                }
                .padding(.horizontal, -5).padding(.top, 3)
                PageTitle(title: "Review journeys").padding(.top, 1).padding(.bottom, 9)
                filters.padding(.horizontal, -2).padding(.bottom, 18)
                if shown.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(emptyTitle).mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary)
                        Text(emptyText).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                    }
                    .padding(.vertical, MB.Spacing.section)
                    .accessibilityIdentifier("nothing-to-check")
                }
                ForEach(shown) { j in
                    Button { model.go(j.needsCheck || j.leftOut ? .check(j.id) : .journey(j.id)) } label: { ReviewCard(journey: j) }
                        .buttonStyle(RowButtonStyle())
                        .accessibilityIdentifier("review-\(j.checkReason?.rawValue ?? "")")
                    if j.id != shown.last?.id { Hairline().padding(.vertical, 16) }
                }
                if list == .uncertain && !shown.isEmpty {
                    Hairline().padding(.top, 36)
                    Text("None of these count until you check them.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.top, 18)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, MB.Spacing.block)
        }
        .coversStatusBar()
        .confirmationDialog("Count \(missing.count) missing routes?", isPresented: $asksEstimates, titleVisibility: .visible) {
            Button("Count them") {
                let new = missing.map { j in var j = j; j.needsCheck = false; return j }
                model.perform { try $0.save(journeys: new); try $0.regroup() }
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Milebook estimates their miles from where you were before and after.") }
        .confirmationDialog("Leave out \(doubles.count) second copies?", isPresented: $asksDoubles, titleVisibility: .visible) {
            Button("Leave them out") { model.leaveOut(doubles) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("One of each stays in your miles. The others wait under Left out, in case you want them back.") }
    }

    private var emptyTitle: String {
        switch list {
        case .uncertain: "Everything is checked"
        case .leftOut: "Nothing is left out"
        default: "Nothing here"
        }
    }

    private var emptyText: String {
        switch list {
        case .uncertain: "When a new journey has a gap or an odd distance, it waits here and stays out of your miles."
        case .leftOut: "Journeys you leave out of your miles are kept here, so you can bring them back."
        default: "Journeys that needed a look are listed here."
        }
    }

    private var filters: some View {
        HStack(spacing: 0) {
            ForEach(Atlas.ReviewList.allCases, id: \.self) { l in
                let isOn = l == list
                Button { withAnimation(.easeOut(duration: 0.15)) { list = l } } label: {
                    VStack(spacing: 1) {
                        Text(name(l)).mbType(.caption, maxLines: 1).fontWeight(isOn ? .semibold : .regular)
                            .foregroundStyle(isOn ? MB.Colors.textPrimary : MB.Colors.textSecondary)
                        Text(model.atlas.review(l).count.formatted()).mbType(.legTitle, maxLines: 1)
                            .foregroundStyle(isOn ? MB.Colors.accentText : MB.Colors.textSecondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background { if isOn { RoundedRectangle(cornerRadius: 11, style: .continuous).fill(MB.Colors.surface).mbShadow(MB.ShadowToken(opacity: 0.14, radius: 3, y: 1)) } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("filter-\(l.rawValue)")
            }
        }
        .padding(3)
        .background(MB.Colors.fill, in: RoundedRectangle(cornerRadius: MB.Radius.button, style: .continuous))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func name(_ l: Atlas.ReviewList) -> String {
        switch l {
        case .all: "All"
        case .uncertain: "To check"
        case .confirmed: "Checked"
        case .leftOut: "Left out"
        }
    }
}

/// Streets for a trip across town, land for anything longer.
@MainActor func mapBase(_ route: [RoutePiece]) -> MapBase { route.reduce(0) { $0 + $1.meters } < 40_000 ? .streets : .relief }

private struct ReviewCard: View {
    @Environment(AppModel.self) private var model
    let journey: Journey

    var body: some View {
        let j = journey, route = model.route(j.id), reason = j.checkReason ?? .distance
        let isGray = j.needsCheck && reason == .distance
        HStack(alignment: .center, spacing: 16) {
            RoutePicture(lines: route.lines(check: isGray), stops: ends(route), base: mapBase(route), hasQuestion: isGray, isDoubled: j.needsCheck && reason == .duplicate)
                .frame(width: 136, height: 124)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.button, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(j.checkReason != nil && (j.needsCheck || j.leftOut) ? reason.title : model.atlas.title(j)).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                if j.checkReason != nil && (j.needsCheck || j.leftOut) { Text(model.atlas.title(j)).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary) }
                Text(miles).mbType(.legTitle).foregroundStyle(MB.Colors.textPrimary).padding(.top, 6)
                Text(date).mbType(.label).foregroundStyle(MB.Colors.textSecondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Chevron()
        }
        .accessibilityElement(children: .combine)
    }

    private func ends(_ route: [RoutePiece]) -> [Coordinate] { [route.first?.points.first, route.last?.points.last].compactMap { $0 } }

    private var date: String {
        let year = journey.day.year == model.today.year || model.atlas.isExample ? "" : ", \(journey.day.year)"
        return DateText.day(journey.startedAt, timeZone: journey.timeZone) + year
    }

    private var miles: String {
        let j = journey, text = model.text
        switch j.checkReason {
        case .missingRoute: return "\(text.short(j.distance.total)) estimated"
        case .duplicate where j.needsCheck: return "\(text.short(j.distance.total)), saved twice"
        case .distance where j.needsCheck: return "\(text.short(j.originalMeters ?? j.distance.total)) recorded"
        default: return text.withKind(j.distance)
        }
    }
}

/// Settles one journey: a wrong distance, a missing route or a duplicate.
struct CheckScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let journeyID: UUID
    @State private var types = false
    @State private var typed = ""
    @State private var mode: TravelMode?

    var body: some View {
        if let j = model.atlas.journey(journeyID) {
            let route = model.route(j.id), reason = j.checkReason ?? .distance
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    map(j, route)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(isMine(j) ? model.atlas.title(j) : reason.title).mbType(.coverTitle).foregroundStyle(MB.Colors.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, 14)
                        Text(isMine(j) ? "You left this journey out of your totals. You can count it again." : explanation(j, reason)).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.top, 3).padding(.bottom, 19)
                        Hairline()
                        numbers(j, reason)
                        Hairline()
                        if reason == .missingRoute {
                            Text("How did you travel?").mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary).padding(.top, MB.Spacing.margin).padding(.bottom, MB.Spacing.tight)
                            ModeTiles(mode: .init(get: { mode ?? j.mode }, set: { mode = $0 }))
                        }
                        VStack(spacing: 11) { buttons(j, reason) }.padding(.top, 26).padding(.horizontal, -2)
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, MB.Spacing.section)
                }
            }
            .ignoresSafeArea(edges: .top)
            .overlay(alignment: .topLeading) { BackButton().padding(.horizontal, 13).padding(.top, 3) }
            .alert("Enter distance", isPresented: $types) {
                TextField(model.text.unit == .miles ? "Miles" : "Kilometers", text: $typed).keyboardType(.decimalPad)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    guard let value = typedNumber(typed), value > 0, value < 30_000 else { model.problem = "Type the distance as a number, like 3.8."; return }
                    model.count(j, meters: value * model.text.unit.meters, typed: true, mode: mode)
                    dismiss()
                }
            } message: { Text("Milebook marks it as estimated.") }
        } else {
            TitledPage(title: "This journey is gone", detail: "It was removed from your travels.") { EmptyView() }
        }
    }

    /// Nothing is wrong with it. The person left it out.
    private func isMine(_ j: Journey) -> Bool { j.leftOut && j.checkReason == nil }

    private func map(_ j: Journey, _ route: [RoutePiece]) -> some View {
        let from = model.atlas.place(j.fromPlaceID), to = model.atlas.place(j.toPlaceID)
        let stops = [from.map { MapStop(name: $0.name, coordinate: route.first?.points.first ?? $0.coordinate) },
                     to.map { MapStop(name: $0.name, coordinate: route.last?.points.last ?? $0.coordinate, isCurrent: true) }].compactMap { $0 }
        return RouteMap(lines: route.lines(), stops: stops, base: mapBase(route), lineWidth: MB.RouteWidth.journey, isInteractive: false,
                        covered: UIEdgeInsets(top: 96, left: 0, bottom: 22, right: 0), summary: "\(model.atlas.title(j)) on a map.")
            .frame(height: 337)
            .overlay(alignment: .top) {
                LinearGradient(colors: [MB.Colors.background.opacity(0.9), MB.Colors.background.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 110).allowsHitTesting(false)
            }
            .overlay(alignment: .bottom) { MapNote(what: "The street map") }
    }

    private func explanation(_ j: Journey, _ reason: CheckReason) -> String {
        if let detail = j.checkDetail, reason != .missingRoute { return detail }
        switch reason {
        case .missingRoute: return "You were at one place and later at the other, and nothing was recorded in between."
        case .duplicate: return "This journey was saved twice. Counting both would double its miles."
        case .distance: return "The saved distance doesn't match the route on the map."
        }
    }

    @ViewBuilder private func numbers(_ j: Journey, _ reason: CheckReason) -> some View {
        HStack(alignment: .bottom) {
            switch reason {
            case .distance where j.originalMeters != nil:
                number("Recorded", model.text.short(j.originalMeters!), isWrong: true)
                Spacer()
                arrow
                Spacer()
                number("Along the route", model.text.short(j.distance.total))
            case .duplicate:
                number(DateText.day(j.startedAt, timeZone: j.timeZone), model.text.short(j.distance.total))
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(DateText.time(j.startedAt, timeZone: j.timeZone)) to \(DateText.time(j.endedAt, timeZone: j.timeZone))")
                    if let other = j.duplicateOf.flatMap(model.atlas.journey) {
                        Text("Also \(DateText.time(other.startedAt, timeZone: other.timeZone)), \(model.text.short(other.distance.total))")
                    }
                }
                .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            default:
                number(reason == .missingRoute ? "Estimated" : "Distance", model.text.short(j.distance.total))
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(DateText.longDay(j.startedAt, timeZone: j.timeZone))
                    Text("\(DateText.time(j.startedAt, timeZone: j.timeZone)) to \(DateText.time(j.endedAt, timeZone: j.endTimeZone ?? j.timeZone))")
                }
                .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            }
        }
        .padding(.vertical, 15)
    }

    private var arrow: some View {
        Image(systemName: "arrow.right").font(.system(size: 19, weight: .semibold)).foregroundStyle(MB.Colors.textPrimary).padding(.bottom, 10).accessibilityHidden(true)
    }

    private func number(_ name: String, _ value: String, isWrong: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            Text(value).font(.system(size: isWrong ? 32 : 40, weight: .heavy)).tracking(isWrong ? -1.4 : -1.8)
                .strikethrough(isWrong)
                .foregroundStyle(isWrong ? MB.Colors.routeUnchecked : MB.Colors.accent)
                .frame(minHeight: 44)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isWrong ? "\(name) \(value), not right" : "\(name) \(value)")
    }

    @ViewBuilder private func buttons(_ j: Journey, _ reason: CheckReason) -> some View {
        switch reason {
        case .duplicate where !j.leftOut:
            Button("Keep only one") { model.leaveOut([j]); dismiss() }.buttonStyle(.main).accessibilityIdentifier("keep-one")
            Button("Keep both") { model.count(j); dismiss() }.buttonStyle(.outline).accessibilityIdentifier("keep-both")
        default:
            Button("\(reason == .missingRoute || isMine(j) ? "Count" : "Use") \(model.text.short(j.distance.total))") { model.count(j, mode: mode); dismiss() }
                .buttonStyle(.main).accessibilityIdentifier("use-distance")
            Button("Enter distance") { typed = ""; types = true }.buttonStyle(.outline).accessibilityIdentifier("enter-distance")
            if j.leftOut && !isMine(j) {
                Text("This journey is left out of your totals.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.top, 6)
            } else if !j.leftOut {
                Button("Leave out of totals") { model.leaveOut([j]); dismiss() }.buttonStyle(.outline).accessibilityIdentifier("leave-out")
            }
        }
    }
}

/// A number as people type it: "1,377" is more than a thousand, and "3,8" is almost four where that is how it is written.
func typedNumber(_ text: String) -> Double? {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    return f.number(from: text.trimmingCharacters(in: .whitespaces))?.doubleValue ?? Double(text.replacingOccurrences(of: ",", with: "."))
}

/// Car, train, plane, walk and bike, and the rarer ones when you slide them over.
struct ModeTiles: View {
    @Binding var mode: TravelMode
    static let all: [TravelMode] = [.car, .train, .plane, .walk, .bike, .bus, .boat, .subway, .motorcycle, .run, .other]

    var body: some View {
        GeometryReader { space in
            let width = (space.size.width - 4 * 6) / 5
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Self.all, id: \.self) { m in
                            let isOn = m == mode
                            Button { mode = m } label: {
                                VStack(spacing: 5) {
                                    Image(systemName: isOn ? m.filledSymbol : m.symbol).font(.system(size: 21, weight: .medium)).frame(height: 26)
                                    Text(m.shortName).mbType(.caption, maxLines: 1).fontWeight(isOn ? .bold : .medium)
                                }
                                .foregroundStyle(isOn ? MB.Colors.onAccent : MB.Colors.textPrimary)
                                .frame(width: width, height: 68)
                                .background(isOn ? MB.Colors.accent : MB.Colors.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isOn ? .isSelected : [])
                            .accessibilityIdentifier("mode-\(m.rawValue)")
                            .id(m)
                        }
                    }
                }
                .onAppear { if let i = Self.all.firstIndex(of: mode), i > 4 { reader.scrollTo(mode, anchor: .trailing) } }
            }
        }
        .frame(height: 68)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

extension TravelMode {
    var name: String {
        switch self {
        case .plane: "Plane"
        case .car: "Car"
        case .train: "Train"
        case .walk: "Walk"
        case .bike: "Bike"
        case .run: "Run"
        case .motorcycle: "Motorcycle"
        case .bus: "Bus"
        case .subway: "Subway"
        case .boat: "Boat"
        case .other: "Other"
        case .unknown: "Not sure"
        }
    }

    var shortName: String { self == .motorcycle ? "Motorbike" : name }

    var symbol: String {
        switch self {
        case .run: "figure.run"
        case .motorcycle: "motorcycle"
        case .bus: "bus"
        case .subway: "tram.fill.tunnel"
        case .boat: "ferry"
        case .other, .unknown: "questionmark.circle"
        default: MB.TravelMode(rawValue: rawValue)?.symbol ?? "questionmark.circle"
        }
    }

    var filledSymbol: String {
        switch self {
        case .motorcycle: "motorcycle.fill"
        case .bus: "bus.fill"
        case .boat: "ferry.fill"
        case .run, .subway: symbol
        case .other, .unknown: "questionmark.circle.fill"
        default: MB.TravelMode(rawValue: rawValue)?.selectedSymbol ?? "questionmark.circle"
        }
    }

    /// "By car", "On foot"
    var by: String {
        switch self {
        case .walk, .run: "On foot"
        case .other, .unknown: ""
        default: "By \(name.lowercased())"
        }
    }
}
