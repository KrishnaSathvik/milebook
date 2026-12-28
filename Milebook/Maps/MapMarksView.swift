import SwiftUI
import UIKit

/// Draws the stops, their names and the scale over a map. Names look for a free side, off the route.
final class MapMarksView: UIView {
    struct Stop {
        var name: String
        var point: CGPoint
        var isCurrent: Bool
    }

    var stops: [Stop] = []
    /// The orange dot while a route plays.
    var moving: CGPoint?
    var linePoints: [CGPoint] = []
    var metersPerPoint: Double = 0
    var covered = UIEdgeInsets.zero

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        for stop in stops where !stop.isCurrent { ring(context, stop.point) }
        for stop in stops where stop.isCurrent { currentDot(context, stop.point) }
        var taken = stops.map { CGRect(x: $0.point.x - 9, y: $0.point.y - 9, width: 18, height: 18) }
        // The end of the route gets the first pick, then the others from the outside in.
        let middle = CGPoint(x: bounds.midX, y: bounds.midY)
        for stop in stops.sorted(by: { ($0.isCurrent ? 1 : 0, abs($0.point.x - middle.x)) > ($1.isCurrent ? 1 : 0, abs($1.point.x - middle.x)) }) {
            if let place = name(stop, avoiding: taken) { taken.append(place) }
        }
        scaleBar(context, avoiding: taken)
        if let moving { currentDot(context, moving) }
    }

    private func color(_ c: Color) -> UIColor { UIColor(c).resolvedColor(with: traitCollection) }

    private func disk(_ context: CGContext, _ p: CGPoint, _ radius: CGFloat, _ fill: UIColor) {
        fill.setFill()
        context.fillEllipse(in: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
    }

    private func ring(_ context: CGContext, _ p: CGPoint) {
        // The ring needs an edge of its own to stay visible on dark relief.
        disk(context, p, MB.RouteMark.stopRadius + 0.2, color(MB.Colors.stopRing))
        disk(context, p, MB.RouteMark.stopRadius + 0.2 - MB.RouteMark.stopRing, color(MB.Colors.stopFill))
    }

    private func currentDot(_ context: CGContext, _ p: CGPoint) {
        disk(context, p, 6.4, color(MB.Colors.stopFill))
        disk(context, p, 4.7, color(MB.Colors.selected))
    }

    // MARK: Names

    private func font(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        // Names grow with the text size, up to a point: the map has to stay a map.
        UIFontMetrics(forTextStyle: .caption1).scaledFont(for: .systemFont(ofSize: size, weight: weight), maximumPointSize: size * 1.7,
                                                          compatibleWith: traitCollection)
    }

    private func name(_ stop: Stop, avoiding taken: [CGRect]) -> CGRect? {
        let words = stop.name.split(separator: " ")
        let isLong = stop.name.count > 12 && words.count > 1
        let half = (words.count + 1) / 2
        let twoLines = words.prefix(half).joined(separator: " ") + "\n" + words.dropFirst(half).joined(separator: " ")
        let text = isLong ? twoLines : stop.name
        let size = stop.isCurrent ? font(15, .bold) : font(13, .bold)
        let gap: CGFloat = stop.isCurrent ? 11 : 9.5

        var best: (cost: Double, rect: CGRect, align: NSTextAlignment)?
        let box = measure(text, size)
        let p = stop.point
        let choices: [(CGRect, NSTextAlignment)] = [
            (CGRect(x: p.x + gap, y: p.y - box.height / 2, width: box.width, height: box.height), .left),
            (CGRect(x: p.x - gap - box.width, y: p.y - box.height / 2, width: box.width, height: box.height), .right),
            (CGRect(x: p.x - box.width / 2, y: p.y - gap - box.height + 2, width: box.width, height: box.height), .center),
            (CGRect(x: p.x - box.width / 2, y: p.y + gap - 2, width: box.width, height: box.height), .center),
            (CGRect(x: p.x - gap - box.width + 2, y: p.y + 2, width: box.width, height: box.height), .right),
            (CGRect(x: p.x + gap - 2, y: p.y + 2, width: box.width, height: box.height), .left),
            (CGRect(x: p.x - gap - box.width + 2, y: p.y - box.height - 2, width: box.width, height: box.height), .right),
            (CGRect(x: p.x + gap - 2, y: p.y - box.height - 2, width: box.width, height: box.height), .left),
        ]
        for (order, choice) in choices.enumerated() {
            let r = choice.0
            var cost = Double(order) * 0.4
            cost += Double(linePoints.filter { r.insetBy(dx: -3, dy: -2).contains($0) }.count) * 1.5
            for t in taken where t.intersects(r) {
                let shared = t.intersection(r)
                cost += 12 + shared.width * shared.height / 20
            }
            let inside = bounds.insetBy(dx: 6, dy: 4)
            if !inside.contains(r) { cost += 60 }
            if best == nil || cost < best!.cost { best = (cost, r, choice.1) }
        }
        guard let best, bounds.insetBy(dx: -20, dy: -20).contains(p), best.cost < 70 else { return nil }
        halo(text, size, in: best.rect, best.align)
        return best.rect
    }

    private func measure(_ text: String, _ font: UIFont) -> CGSize {
        let size = (text as NSString).boundingRect(with: CGSize(width: 400, height: 200), options: .usesLineFragmentOrigin,
                                                   attributes: attributes(font, .left), context: nil).size
        return CGSize(width: size.width.rounded(.up) + 1, height: size.height.rounded(.up))
    }

    private func attributes(_ font: UIFont, _ align: NSTextAlignment) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = align
        paragraph.lineHeightMultiple = 0.92
        return [.font: font, .paragraphStyle: paragraph]
    }

    private func halo(_ text: String, _ font: UIFont, in rect: CGRect, _ align: NSTextAlignment) {
        var style = attributes(font, align)
        // Width of the edge is given as a share of the text size.
        style[.strokeColor] = color(MB.Colors.mapLabelHalo)
        style[.strokeWidth] = 4 / font.pointSize * 100
        (text as NSString).draw(with: rect, options: .usesLineFragmentOrigin, attributes: style, context: nil)
        style[.strokeColor] = nil
        style[.strokeWidth] = nil
        style[.foregroundColor] = color(MB.Colors.mapLabel)
        (text as NSString).draw(with: rect, options: .usesLineFragmentOrigin, attributes: style, context: nil)
    }

    // MARK: Scale

    private func scaleBar(_ context: CGContext, avoiding taken: [CGRect]) {
        guard metersPerPoint > 0 else { return }
        let unit = Locale.current.measurementSystem == .metric ? (1_000.0, "km") : (1_609.344, "mi")
        let longest = bounds.width * 0.29 * metersPerPoint / unit.0
        guard let whole = [2000, 1000, 500, 200, 100, 50, 20, 10, 4, 2].first(where: { Double($0) <= longest }) else { return }
        let width = Double(whole) * unit.0 / metersPerPoint
        let label = font(10.5, .semibold)
        let height = label.lineHeight + 9
        let y = bounds.height - covered.bottom - 13
        // The last number and its unit stick out past the end of the bar.
        let sticksOut = measure("\(whole)", label).width / 2 + measure(" " + unit.1, label).width
        let spots = [CGRect(x: bounds.width - 6 - sticksOut - width, y: y - height, width: width, height: height),
                     CGRect(x: 24, y: y - height, width: width, height: height)]
        // Whichever corner the route leaves free.
        let spot = spots.min { a, b in busy(a, taken) < busy(b, taken) }!
        guard busy(spot, taken) < 6 else { return }

        let line = UIBezierPath()
        line.move(to: CGPoint(x: spot.minX, y: y - 4))
        line.addLine(to: CGPoint(x: spot.minX, y: y))
        line.addLine(to: CGPoint(x: spot.maxX, y: y))
        line.addLine(to: CGPoint(x: spot.maxX, y: y - 4))
        line.move(to: CGPoint(x: spot.midX, y: y - 4))
        line.addLine(to: CGPoint(x: spot.midX, y: y))
        line.lineWidth = 3.5
        color(MB.Colors.mapLabelHalo).withAlphaComponent(0.8).setStroke()
        line.stroke()
        line.lineWidth = 1.4
        color(MB.Colors.mapLabel).setStroke()
        line.stroke()
        for (text, x) in [("0", spot.minX), ("\(whole / 2)", spot.midX), ("\(whole)", spot.maxX)] {
            let size = measure(text, label)
            halo(text, label, in: CGRect(x: x - size.width / 2, y: y - 6 - size.height, width: size.width, height: size.height), .center)
            if x == spot.maxX {
                let name = measure(" " + unit.1, label)
                halo(" " + unit.1, label, in: CGRect(x: x + size.width / 2 - 1, y: y - 6 - size.height, width: name.width, height: name.height), .left)
            }
        }
    }

    private func busy(_ r: CGRect, _ taken: [CGRect]) -> Int {
        linePoints.filter { r.insetBy(dx: -10, dy: -6).contains($0) }.count + taken.filter { $0.intersects(r.insetBy(dx: -8, dy: -2)) }.count * 4
    }
}
