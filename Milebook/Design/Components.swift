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
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button { dismiss() } label: { RoundIcon(symbol: "chevron.left", overPhoto: overPhoto) }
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

    var body: some View {
        let parts = text.parts(sum)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 28) { recorded(parts.recorded); estimated(parts.estimated) }.fixedSize()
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
            Image(name)
                .resizable()
                .scaledToFill()
                .frame(width: space.size.width, height: space.size.height)
                .clipped()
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

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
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
                Button("See an example") { model.loadExample() }.buttonStyle(.main)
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
