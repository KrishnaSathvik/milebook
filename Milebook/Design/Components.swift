import MilebookCore
import SwiftUI

// MARK: - Tab bar

struct TabBar: View {
    let selected: Tab
    let select: (Tab) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { tab in
                let active = tab == selected
                Button { select(tab) } label: {
                    VStack(spacing: 3) {
                        Image(systemName: active ? tab.activeSymbol : tab.symbol)
                            .font(.system(size: 20, weight: active ? .semibold : .regular))
                            .frame(height: MB.Size.tabIcon)
                        Text(tab.title).mbType(.tabLabel, maxLines: 1)
                    }
                    .foregroundStyle(active ? MB.Colors.accentText : MB.Colors.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 9)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? [.isSelected] : [])
                .accessibilityIdentifier("tab-\(tab.rawValue)")
            }
        }
        // The bar stays readable without covering the screen at the largest text sizes.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .background(alignment: .top) { MB.Colors.divider.frame(height: MB.Size.hairline) }
        .background(MB.Colors.background)
        .accessibilityElement(children: .contain)
    }
}

extension Tab {
    var title: String {
        switch self {
        case .home: "Home"
        case .map: "Map"
        case .timeline: "Timeline"
        case .insights: "Insights"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .map: "map"
        case .timeline: "list.bullet"
        case .insights: "chart.bar"
        }
    }

    var activeSymbol: String {
        switch self {
        case .home: "house.fill"
        case .map: "map.fill"
        case .timeline: "list.bullet"
        case .insights: "chart.bar.fill"
        }
    }
}

// MARK: - Buttons

/// Full-width button. Blue for the main action, black while getting started, a thin edge for the quiet one.
struct WideButtonStyle: ButtonStyle {
    enum Kind { case main, strong, outline }
    let kind: Kind
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.button, style: .continuous)
        configuration.label
            .mbType(.button)
            .multilineTextAlignment(.center)
            .foregroundStyle(isEnabled ? text : MB.Colors.textSecondary)
            .padding(.vertical, 8)
            .padding(.horizontal, MB.Spacing.margin)
            .frame(maxWidth: .infinity, minHeight: MB.Size.buttonHeight)
            .background {
                shape.fill(isEnabled ? fill(pressed: configuration.isPressed) : MB.Colors.fill)
                if kind != .outline && configuration.isPressed { shape.fill(.black.opacity(0.18)) }
                if kind == .outline { shape.strokeBorder(MB.Colors.buttonOutline, lineWidth: MB.Size.outline) }
            }
            .contentShape(shape)
    }

    private var text: Color {
        switch kind {
        case .main: MB.Colors.onAccent
        case .strong: MB.Colors.onButtonStrong
        case .outline: MB.Colors.textPrimary
        }
    }

    private func fill(pressed: Bool) -> Color {
        switch kind {
        case .main: MB.Colors.accent
        case .strong: MB.Colors.buttonStrong
        case .outline: pressed ? MB.Colors.fill : .clear
        }
    }
}

extension ButtonStyle where Self == WideButtonStyle {
    static var main: Self { .init(kind: .main) }
    static var strong: Self { .init(kind: .strong) }
    static var outline: Self { .init(kind: .outline) }
}

/// The drawing of a round button. White over photos and light screens.
struct RoundIcon: View {
    let symbol: String
    var size = MB.Size.roundButton
    var overPhoto = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(overPhoto ? MB.Colors.stopRing : MB.Colors.textPrimary)
            .frame(width: size, height: size)
            .background(overPhoto ? MB.Colors.onPhoto : MB.Colors.surface, in: Circle())
            .mbShadow(MB.Shadow.floating)
            .frame(width: max(size, MB.Size.touchTarget), height: max(size, MB.Size.touchTarget))
            .contentShape(Circle())
    }
}

struct BackButton: View {
    var overPhoto = false
    /// Over a dark map.
    var dark = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button { dismiss() } label: { if dark { DarkRound(symbol: "chevron.left") } else { RoundIcon(symbol: "chevron.left", overPhoto: overPhoto) } }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")
            .accessibilityIdentifier("back")
    }
}

/// Rows go gray while you press them.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .background(configuration.isPressed ? MB.Colors.fill : .clear)
    }
}

/// Three dots with a menu. White over a photo, plain on a page.
struct MoreMenu<Content: View>: View {
    var overPhoto = false
    /// Over a map it needs something behind it as well.
    var isRound = false
    @ViewBuilder var content: Content

    var body: some View {
        Menu { content } label: {
            if overPhoto || isRound { RoundIcon(symbol: "ellipsis", overPhoto: overPhoto) } else { PlainIcon(symbol: "ellipsis") }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("More")
        .accessibilityIdentifier("more")
    }
}

/// An icon with nothing around it, still 44 points to tap.
struct PlainIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol).font(.system(size: 19, weight: .medium)).foregroundStyle(MB.Colors.textPrimary)
            .frame(width: MB.Size.touchTarget, height: MB.Size.touchTarget)
            .contentShape(Rectangle())
    }
}

/// A small gray round button: close, the day before, swap.
struct QuietIcon: View {
    let symbol: String
    var size: CGFloat = 34

    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(MB.Colors.textPrimary)
            .frame(width: size, height: size)
            .background(MB.Colors.fill, in: Circle())
            .frame(width: max(size, MB.Size.touchTarget), height: max(size, MB.Size.touchTarget))
            .contentShape(Rectangle())
    }
}

/// Blue words that do something.
struct LinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.mbType(.button).foregroundStyle(MB.Colors.accentText)
            .opacity(configuration.isPressed ? 0.5 : 1)
            .frame(minWidth: MB.Size.touchTarget, minHeight: MB.Size.touchTarget)
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == LinkButtonStyle { static var link: Self { .init() } }

// MARK: - Whole pages

/// Back button, title and a list below: the frame of most pages.
struct TitledPage<Trailing: View, Content: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack { BackButton(); Spacer(); trailing }
                    .padding(.horizontal, -5)
                    .padding(.top, 3)
                PageTitle(title: title, detail: detail)
                    .padding(.top, 1)
                    .padding(.bottom, MB.Spacing.margin)
                content
            }
            .padding(.horizontal, 18)
            .padding(.bottom, MB.Spacing.section)
        }
        .coversStatusBar()
    }
}

extension TitledPage where Trailing == EmptyView {
    init(title: String, detail: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, detail: detail, trailing: { EmptyView() }, content: content)
    }
}

/// The top of a sheet: title and a cross.
struct SheetTop: View {
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack {
            Text(title).mbType(.sheetTitle).foregroundStyle(MB.Colors.textPrimary).accessibilityAddTraits(.isHeader)
            Spacer()
            Button { dismiss() } label: { QuietIcon(symbol: "xmark") }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                .accessibilityIdentifier("close")
        }
        .padding(.leading, 18)
        .padding(.trailing, 14)
        .padding(.top, 26)
        .padding(.bottom, 4)
    }
}

extension View {
    /// The look of every sheet: warm paper, a grab bar and large corners.
    func milebookSheet() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(MB.Colors.background)
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(MB.Radius.sheet)
            .presentationBackground(MB.Colors.background)
    }
}

/// A gray name on the left and a bold value on the right.
struct ValueRow<Value: View>: View {
    let name: String
    @ViewBuilder var value: Value

    var body: some View {
        HStack(spacing: MB.Spacing.row) {
            Text(name).mbType(.body).foregroundStyle(MB.Colors.textSecondary)
            Spacer(minLength: 0)
            value
        }
        .frame(minHeight: 48)
    }
}

/// How you traveled, in a box of the same size for every mode.
struct ModeIcon: View {
    let mode: TravelMode
    var isFilled = false
    var width: CGFloat = 25

    var body: some View {
        Image(systemName: isFilled ? mode.filledSymbol : mode.symbol).resizable().scaledToFit().frame(width: width, height: width * 0.76).accessibilityHidden(true)
    }
}

/// A place: a drop with a hole, in outline or filled.
struct PinIcon: View {
    var isFilled = false

    private struct Drop: Shape {
        func path(in r: CGRect) -> Path {
            let radius = r.height * 0.36, c = CGPoint(x: r.midX, y: r.minY + r.height * 0.42), tip = CGPoint(x: r.midX, y: r.maxY - r.height * 0.02)
            return Path { p in
                p.addArc(center: c, radius: radius, startAngle: .degrees(152), endAngle: .degrees(28), clockwise: false)
                p.addQuadCurve(to: tip, control: CGPoint(x: c.x + radius * 0.62, y: c.y + radius * 1.02))
                p.addQuadCurve(to: CGPoint(x: c.x + radius * cos(152 * .pi / 180), y: c.y + radius * sin(152 * .pi / 180)), control: CGPoint(x: c.x - radius * 0.62, y: c.y + radius * 1.02))
                p.closeSubpath()
            }
        }
    }

    private struct Hole: Shape {
        func path(in r: CGRect) -> Path { Path(ellipseIn: CGRect(x: r.midX - r.height * 0.125, y: r.minY + r.height * 0.295, width: r.height * 0.25, height: r.height * 0.25)) }
    }

    private struct Filled: Shape {
        func path(in r: CGRect) -> Path { var p = Drop().path(in: r); p.addPath(Hole().path(in: r)); return p }
    }

    var body: some View {
        Group {
            if isFilled { Filled().fill(style: FillStyle(eoFill: true)) } else {
                ZStack { Drop().stroke(style: StrokeStyle(lineWidth: 1.7, lineJoin: .round)); Hole().stroke(lineWidth: 1.7) }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Icon, title and one line about it.
struct IconRow: View {
    let symbol: String
    let title: String
    var detail: String?
    var hasChevron = true

    var body: some View {
        HStack(spacing: 15) {
            Group { if symbol == "pin" { PinIcon().frame(width: 25, height: 25) } else { Image(systemName: symbol).font(.system(size: 22, weight: .regular)) } }
                .foregroundStyle(MB.Colors.textPrimary)
                .frame(width: MB.Size.rowIcon)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                if let detail { Text(detail).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if hasChevron { Chevron() }
        }
        .padding(.vertical, 10)
        .frame(minHeight: 66)
        .accessibilityElement(children: .combine)
    }
}

/// Bold name, gray value, chevron.
struct LinkRow: View {
    let title: String
    var value = ""
    var isBig = false

    var body: some View {
        HStack(spacing: MB.Spacing.row) {
            Text(title).mbType(isBig ? .listTitle : .rowTitle).foregroundStyle(MB.Colors.textPrimary)
            Spacer(minLength: 0)
            Text(value).mbType(isBig ? .tripName : .secondary).foregroundStyle(isBig ? MB.Colors.textPrimary : MB.Colors.textSecondary)
                .multilineTextAlignment(.trailing)
            Chevron()
        }
        .frame(minHeight: isBig ? 58 : 54)
        .accessibilityElement(children: .combine)
    }
}

/// A dashed line and the word, wherever a number was worked out and not measured.
struct EstimatedTag: View {
    var isBold = false

    var body: some View {
        HStack(spacing: 7) {
            Path { $0.move(to: CGPoint(x: 1.5, y: 1.5)); $0.addLine(to: CGPoint(x: 21, y: 1.5)) }
                .stroke(MB.Colors.routeKnown, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [3.4, 5.2]))
                .frame(width: 22.5, height: 3)
            Text("Estimated").mbType(isBold ? .button : .secondary).foregroundStyle(isBold ? MB.Colors.textPrimary : MB.Colors.textSecondary)
        }
    }
}

/// A short remark under or over a map: no connection, maps are off.
struct MapNote: View {
    @Environment(AppModel.self) private var model
    /// Relief is kept on the phone, so the note is only for a map with a hole in it.
    var what: String?

    var body: some View {
        if let text {
            Text(text).mbType(.caption).foregroundStyle(MB.Colors.textPrimary)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(MB.Colors.surface, in: Capsule())
                .mbShadow(MB.Shadow.floating)
                .padding(8)
        }
    }

    private var text: String? {
        if what == nil && !MapGaps.shared.isOpen { return nil }
        if !model.settings.loadsMaps { return "Maps from the internet are off in Settings." }
        return model.connection.isOnline ? nil : "\(what ?? "The map") shows when you are online."
    }
}

/// Text to search for.
struct SearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).foregroundStyle(MB.Colors.textSecondary)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(MB.Colors.textSecondary))
                .mbType(.body).foregroundStyle(MB.Colors.textPrimary)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityIdentifier("search-field")
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(MB.Colors.textSecondary) }
                    .buttonStyle(.plain).accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 42)
        .background(MB.Colors.fill, in: RoundedRectangle(cornerRadius: MB.Radius.button, style: .continuous))
    }
}

// MARK: - Rows and numbers

struct Hairline: View {
    var body: some View { MB.Colors.divider.frame(height: MB.Size.hairline).accessibilityHidden(true) }
}

struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(MB.Colors.textSecondary)
            .accessibilityHidden(true)
    }
}

/// "Denver → Estes Park" on one line, or on two when it doesn't fit.
struct FromTo: View {
    let from: String
    let to: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { name(from); arrow; name(to) }.fixedSize()
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) { name(from); arrow }
                name(to)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(from) to \(to)")
    }

    private func name(_ text: String) -> some View {
        Text(text).mbType(.legTitle).foregroundStyle(MB.Colors.textPrimary)
    }

    private var arrow: some View {
        Image(systemName: "arrow.right").font(.system(size: 12, weight: .medium)).foregroundStyle(MB.Colors.textSecondary)
    }
}

/// A count with its name: "25 States".
struct StatValue: View {
    let value: Int
    let name: String

    var body: some View {
        VStack(alignment: .leading, spacing: -2.5) {
            Text(value.formatted()).mbType(.statValue).foregroundStyle(MB.Colors.textPrimary)
            Text(name).mbType(.label, maxLines: 1).foregroundStyle(MB.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// How much is recorded and how much is estimated. Shown beside every lifetime or yearly total.
struct RecordedEstimated: View {
    let sum: DistanceSum
    let text: DistanceText
    var gap: CGFloat = 28

    var body: some View {
        let parts = text.parts(sum)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: gap) { recorded(parts.recorded); estimated(parts.estimated) }.fixedSize()
            VStack(alignment: .leading, spacing: 4) { recorded(parts.recorded); estimated(parts.estimated) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.spoken(sum))
    }

    // A kind with no miles is left out, unless there are no miles at all.
    @ViewBuilder private func recorded(_ value: Int) -> some View {
        if value > 0 || sum.total == 0 { part(value, "recorded", dash: []) }
    }

    @ViewBuilder private func estimated(_ value: Int) -> some View {
        if value > 0 { part(value, "estimated", dash: [3.4, 5.2]) }
    }

    private func part(_ value: Int, _ name: String, dash: [CGFloat]) -> some View {
        HStack(spacing: 7) {
            Path { $0.move(to: CGPoint(x: 1.5, y: 1.5)); $0.addLine(to: CGPoint(x: 18.8, y: 1.5)) }
                .stroke(MB.Colors.routeKnown, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: dash))
                .frame(width: 20.5, height: 3)
            (Text(value.formatted()).fontWeight(.bold).foregroundStyle(MB.Colors.textPrimary)
                + Text(" \(name)").foregroundStyle(MB.Colors.textSecondary))
                .mbType(.caption)
        }
    }
}

/// Makes "recorded" and "estimated" something you can tap to find out what they mean.
struct ExplainsKinds<Content: View>: View {
    var hasSign = true
    @ViewBuilder var content: Content
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            HStack(spacing: 10) {
                content
                if hasSign { Image(systemName: "info.circle").font(.system(size: 14, weight: .medium)).foregroundStyle(MB.Colors.textSecondary).accessibilityHidden(true) }
            }
            .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Explains recorded and estimated miles")
        .accessibilityIdentifier("explain-kinds")
        .sheet(isPresented: $isOpen) { KindsSheet() }
    }
}

/// What the two kinds of miles are, in one sentence each.
struct KindsSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let miles = model.text.unit == .miles ? "miles" : "kilometers"
        VStack(spacing: 0) {
            SheetTop(title: "Your \(miles)")
            ScrollView {
                VStack(spacing: 0) {
                    kind("Recorded", [], "Your phone followed the way you went, so these \(miles) were measured.")
                    Hairline()
                    kind("Estimated", [3.4, 5.2], "Part of the way is not known. Milebook worked these \(miles) out from the places you were at. On maps their line is dashed.")
                    Hairline()
                    Text("They are always shown apart, so you know which is which.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).frame(maxWidth: .infinity, alignment: .leading).padding(.top, MB.Spacing.margin)
                }
                .padding(.horizontal, 18).padding(.bottom, MB.Spacing.section)
            }
        }
        .milebookSheet()
        .presentationDetents([.medium, .large])
    }

    private func kind(_ name: String, _ dash: [CGFloat], _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 11) {
                Path { $0.move(to: CGPoint(x: 2, y: 2)); $0.addLine(to: CGPoint(x: 34, y: 2)) }
                    .stroke(MB.Colors.routeKnown, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: dash.map { $0 * 1.33 })).frame(width: 36, height: 4)
                Text(name).mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary)
            }
            Text(text).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, MB.Spacing.margin)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Photo card

/// A trip as a photo with its name on it. Without a photo, use a plain row and never a stock picture.
struct PhotoCard<Corner: View>: View {
    let photo: String
    let overline: String
    let title: String
    let detail: String
    @ViewBuilder var corner: Corner

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: MB.Spacing.row) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(overline).mbType(.caption)
                    Text(title).mbType(.cardTitle)
                    Text(detail).mbType(.caption)
                }
                .shadow(color: .black.opacity(0.25), radius: 4)
                Spacer(minLength: 0)
                corner
            }
        }
        .foregroundStyle(MB.Colors.onPhoto)
        .padding(EdgeInsets(top: 0, leading: MB.Spacing.margin, bottom: 14, trailing: 8))
        .frame(maxWidth: .infinity, minHeight: 254)
        .background {
            CoverPhoto(name: photo)
        }
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.photo, style: .continuous))
    }
}

/// A photo that fills its space, with the fade that keeps text readable.
struct CoverPhoto: View {
    let name: String
    /// A soft shade at the top as well, for a clock and battery that sit on the photo.
    var shadesTop = false

    var body: some View {
        GeometryReader { space in
            TravelPhoto(name: name)
                .frame(width: space.size.width, height: space.size.height)
                .overlay(alignment: .bottom) {
                    MB.Colors.photoFade.frame(height: space.size.height * 0.68)
                }
                .overlay(alignment: .top) {
                    if shadesTop {
                        LinearGradient(colors: [MB.Colors.photoScrim.opacity(0.5), MB.Colors.photoScrim.opacity(0)],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: 120)
                    }
                }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Page parts

struct PageTitle: View {
    let title: String
    var detail: String?
    var gap: CGFloat = 4

    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            Text(title).mbType(.screenTitle).foregroundStyle(MB.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Shown where there is nothing to show yet: what this screen is for, and one thing to do next.
struct NothingYet: View {
    @Environment(AppModel.self) private var model
    let title: String
    let explanation: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Spacing.section) {
                PageTitle(title: title, detail: explanation)
                VStack(spacing: MB.Spacing.row) {
                    Button("Add past travels") { model.go(.bringHistory) }.buttonStyle(.main)
                    Button("See an example") { model.loadExample() }.buttonStyle(.outline)
                }
            }
            .padding(.horizontal, MB.Spacing.margin)
            .padding(.top, MB.Spacing.section)
        }
        .coversStatusBar()
    }
}

/// Always in sight while the example is loaded, so nobody mistakes it for their own travels.
struct ExampleNote: View {
    @Environment(AppModel.self) private var model
    @State private var asks = false

    var body: some View {
        HStack(spacing: MB.Spacing.row) {
            Text("This is an example, not your travels.")
                .mbType(.caption).foregroundStyle(MB.Colors.textPrimary)
            Spacer(minLength: 0)
            Button("Remove") { asks = true }
                .buttonStyle(.plain)
                .mbType(.caption).fontWeight(.bold)
                .foregroundStyle(MB.Colors.accentText)
                .frame(minWidth: MB.Size.touchTarget, minHeight: MB.Size.touchTarget)
                .accessibilityLabel("Remove the example")
                .accessibilityIdentifier("remove-example")
        }
        .padding(.horizontal, MB.Spacing.margin)
        .background(MB.Colors.fill)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .confirmationDialog("Remove the example?", isPresented: $asks, titleVisibility: .visible) {
            Button("Remove the example", role: .destructive) { model.removeExample() }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("Milebook goes back to empty. You can open the example again later.")
        }
    }
}
