import MilebookCore
import SwiftUI

/// The land under a route. Drag along it to look at any spot.
struct ElevationChart: View {
    let profile: ElevationProfile
    /// The chosen spot, from 0 to 1.
    var share: Double
    /// The part after the chosen spot is pale: it is still to come, or it belongs to the second half.
    var isSplit = false
    /// White line inside the chart (Journey) or orange line over it (replay, split).
    var hasOrangeLine = false
    /// The round handle of Split journey.
    var hasHandle = false
    var paleColor = MB.Colors.activity1
    var changed: ((Double) -> Void)?
    var ended: (() -> Void)?

    var body: some View {
        GeometryReader { space in
            let w = space.size.width, h = space.size.height
            let low = profile.lowest, range = max(profile.highest - low, 60)
            // Some land is left under the lowest point, so the chart always reads as ground.
            let floor = low - range * 0.18
            let y: (Double) -> CGFloat = { h - CGFloat(($0 - floor) / (range * 1.18)) * h * 0.94 }
            let area = Path { p in
                p.move(to: CGPoint(x: 0, y: h))
                for i in 0...120 { let t = Double(i) / 120; p.addLine(to: CGPoint(x: w * t, y: y(profile.height(at: t)))) }
                p.addLine(to: CGPoint(x: w, y: h))
                p.closeSubpath()
            }
            let x = w * share, top = y(profile.height(at: share))
            ZStack(alignment: .topLeading) {
                area.fill(isSplit ? paleColor : MB.Colors.accent)
                if isSplit { area.fill(MB.Colors.accent).mask(alignment: .leading) { Rectangle().frame(width: x) } }
                if hasOrangeLine {
                    Path { $0.move(to: CGPoint(x: x, y: hasHandle ? -2 : min(top - 30, 0))); $0.addLine(to: CGPoint(x: x, y: h + (hasHandle ? 6 : 0))) }
                        .stroke(MB.Colors.selected, lineWidth: hasHandle ? 3 : 2)
                } else {
                    Path { $0.move(to: CGPoint(x: x, y: top)); $0.addLine(to: CGPoint(x: x, y: h)) }.stroke(MB.Colors.background, lineWidth: 1.5)
                }
                if hasHandle {
                    Circle().fill(MB.Colors.selected).frame(width: 21, height: 21)
                        .overlay { Image(systemName: "arrow.left.and.right").font(.system(size: 10, weight: .bold)).foregroundStyle(MB.Colors.stopFill) }
                        .background { Circle().fill(MB.Colors.stopFill).frame(width: 27, height: 27) }
                        .position(x: x, y: h * 0.72)
                } else {
                    Circle().fill(MB.Colors.selected).frame(width: 11, height: 11)
                        .background { Circle().fill(MB.Colors.stopFill).frame(width: 16, height: 16) }
                        .position(x: x, y: top)
                }
            }
            .contentShape(Rectangle().inset(by: -10))
            .gesture(DragGesture(minimumDistance: changed == nil ? .infinity : 0)
                .onChanged { changed?(min(max($0.location.x / max(w, 1), 0), 1)) }
                .onEnded { _ in ended?() })
        }
        .accessibilityElement()
        .accessibilityLabel("Elevation, from \(Units.text.height(profile.lowest)) to \(Units.text.height(profile.highest))")
        .accessibilityValue("\(Int(share * 100)) percent of the way, \(Units.text.height(profile.height(at: share)))")
        .accessibilityAdjustableAction { direction in
            changed?(min(max(share + (direction == .increment ? 0.05 : -0.05), 0), 1))
            ended?()
        }
    }
}

extension DistanceText {
    /// Round numbers for the side of a chart, in the unit on screen.
    static func ticks(from low: Double, to high: Double, about count: Int) -> [Double] {
        let raw = max(high - low, 1) / Double(max(count, 1)), power = pow(10, floor(log10(raw)))
        let step = [1, 2, 2.5, 5, 10].map { $0 * power }.min { abs(log($0 / raw)) < abs(log($1 / raw)) } ?? raw
        return stride(from: (low / step).rounded(.up) * step, through: high, by: step).map { $0 }
    }
}

/// Twelve bars. The chosen month is orange and shows its number.
struct MonthBars: View {
    /// In the unit on screen.
    let values: [Double]
    @Binding var selected: Int
    var spokenUnit: String
    @ScaledMetric(relativeTo: .caption) private var numbers: CGFloat = 37

    var body: some View {
        let axis = min(max(numbers, 37), 52)
        let top = max(values.max() ?? 0, 1), ticks = DistanceText.ticks(from: 0, to: top, about: 2)
        let height: CGFloat = 122, scale = height / top
        HStack(alignment: .bottom, spacing: 8) {
            // Numbers beside the lines.
            ZStack(alignment: .bottomTrailing) {
                ForEach(ticks, id: \.self) { t in
                    Text(Int(t).formatted()).mbType(.chartLabel, maxLines: 1).foregroundStyle(MB.Colors.textSecondary)
                        .fixedSize()
                        .offset(y: 8 - t * scale)
                }
            }
            .frame(width: axis, height: height, alignment: .bottomTrailing)
            .padding(.bottom, 24)
            VStack(spacing: 7) {
                ZStack(alignment: .bottom) {
                    ForEach(ticks, id: \.self) { t in Hairline().offset(y: -t * scale) }
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(0..<12, id: \.self) { m in
                            let isOn = m == selected
                            VStack(spacing: 4) {
                                if isOn {
                                    Text(Int(values[m].rounded()).formatted()).mbType(.legTitle, maxLines: 1).foregroundStyle(MB.Colors.textPrimary).fixedSize()
                                        .background { MB.Colors.background.opacity(0.85).blur(radius: 3) }
                                }
                                UnevenRoundedRectangle(topLeadingRadius: MB.Radius.chartBar, topTrailingRadius: MB.Radius.chartBar, style: .continuous)
                                    .fill(isOn ? MB.Colors.selected : MB.Colors.accent)
                                    .frame(width: 19.5, height: max(values[m] * scale, values[m] > 0 ? 2 : 0))
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: height + 20, alignment: .bottom)
                            .contentShape(Rectangle())
                            .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { selected = m } }
                            .accessibilityElement()
                            .accessibilityLabel(Calendar.current.monthSymbols[m])
                            .accessibilityValue("\(Int(values[m].rounded()).formatted()) \(spokenUnit)")
                            .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
                            .accessibilityIdentifier("month-\(m + 1)")
                        }
                    }
                }
                .frame(height: height, alignment: .bottom)
                HStack(spacing: 0) {
                    ForEach(0..<12, id: \.self) { m in
                        Text(Calendar.current.veryShortMonthSymbols[m]).mbType(.chartLabel, maxLines: 1).fontWeight(m == selected ? .bold : .medium)
                            .foregroundStyle(m == selected ? MB.Colors.textPrimary : MB.Colors.textSecondary).frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 17)
                .accessibilityHidden(true)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// Slanted stripes: how an estimated part looks in a bar.
struct Stripes: View {
    var body: some View {
        Canvas { context, size in
            var x = -size.height
            while x < size.width {
                context.stroke(Path { $0.move(to: CGPoint(x: x, y: size.height)); $0.addLine(to: CGPoint(x: x + size.height * 0.62, y: 0)) }, with: .color(MB.Colors.accent), lineWidth: 1.7)
                x += 4.6
            }
        }
    }
}

/// All miles up to now as a growing hill.
struct GrowthChart: View {
    /// One total at the end of each year, in the unit on screen, with the start in front.
    let totals: [Double]
    let years: [Int]

    var body: some View {
        let top = (totals.last ?? 1) * 1.02, ticks = DistanceText.ticks(from: 0, to: top, about: 3)
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                GeometryReader { space in
                    ForEach(ticks, id: \.self) { t in
                        Text(short(t)).mbType(.chartLabel, maxLines: 1).foregroundStyle(MB.Colors.textSecondary).fixedSize()
                            .position(x: 13, y: space.size.height * (1 - t / top))
                    }
                }
                .frame(width: 36)
                GeometryReader { space in
                    let w = space.size.width - 4, h = space.size.height
                    let points = totals.enumerated().map { CGPoint(x: w * Double($0.offset) / Double(max(totals.count - 1, 1)), y: h * (1 - $0.element / top)) }
                    ForEach(ticks, id: \.self) { t in Hairline().offset(y: h * (1 - t / top)) }
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: h))
                        p.addLines(points)
                        p.addLine(to: CGPoint(x: w, y: h))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [MB.Colors.accent.opacity(0.55), MB.Colors.accent.opacity(0.04)], startPoint: .top, endPoint: .bottom))
                    Path { $0.addLines(points) }.stroke(MB.Colors.accent, style: StrokeStyle(lineWidth: 3.6, lineCap: .round, lineJoin: .round))
                    if let end = points.last {
                        Circle().fill(MB.Colors.selected).frame(width: 11, height: 11)
                            .background { Circle().fill(MB.Colors.stopFill).frame(width: 16, height: 16) }.position(end)
                    }
                }
            }
            .frame(height: 146)
            HStack {
                let shown = years.count < 5 ? years : [0, years.count / 3, years.count * 2 / 3, years.count - 1].map { years[$0] }
                ForEach(shown, id: \.self) { y in
                    Text(String(y)).mbType(.chartLabel, maxLines: 1).foregroundStyle(MB.Colors.textSecondary)
                    if y != shown.last { Spacer() }
                }
            }
            .padding(.leading, 45)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityHidden(true)
    }

    private func short(_ value: Double) -> String { value >= 1000 ? "\((value / 1000).formatted(.number.precision(.fractionLength(0...1))))k" : Int(value).formatted() }
}
