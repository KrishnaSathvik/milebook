import MilebookCore
import SwiftUI
import UIKit

/// Draws the stops, their names and the scale over a map. Names look for a free side, off the route.
final class MapMarksView: UIView {
    struct Stop {
        var name: String
        var detail: String?
        var point: CGPoint
        var isCurrent: Bool
    }

    var stops: [Stop] = []
    /// The orange dot while a route plays.
    var moving: CGPoint?
    var linePoints: [CGPoint] = []
    var metersPerPoint: Double = 0
    var covered = UIEdgeInsets.zero
    /// Mountains with their heights.
    var peaks: [Stop] = []
    var peakLimit = 2
    var signs: [(sign: RoadSign, point: CGPoint)] = []
    /// Where a flight is halfway, and which way it goes there.
    var plane: (point: CGPoint, angle: CGFloat)?
    /// The orange spot as a pin instead of a dot.
    var usesPin = false
    var pulses = false
    /// Who made the street data. Their license asks for it on the map itself.
    var credit: String?
    private let pulse = CAShapeLayer()

    /// A soft ring that grows and fades around the place where you are now.
    func updatePulse() {
        guard pulses, let moving else { pulse.removeFromSuperlayer(); return }
        if pulse.superlayer == nil {
            let ring = UIBezierPath(ovalIn: CGRect(x: -23, y: -23, width: 46, height: 46))
            ring.append(UIBezierPath(ovalIn: CGRect(x: -9.5, y: -9.5, width: 19, height: 19)))
            pulse.path = ring.cgPath
            pulse.fillRule = .evenOdd
            layer.addSublayer(pulse)
            let size = CABasicAnimation(keyPath: "transform.scale"), fade = CABasicAnimation(keyPath: "opacity"), both = CAAnimationGroup()
            (size.fromValue, size.toValue, fade.fromValue, fade.toValue) = (0.8, 1.15, 1, 0.35)
            (both.animations, both.duration, both.autoreverses, both.repeatCount) = ([size, fade], 1.4, true, .infinity)
            both.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            both.isRemovedOnCompletion = false
            pulse.add(both, forKey: "pulse")
        }
        pulse.fillColor = color(MB.Colors.selected).withAlphaComponent(0.3).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pulse.position = moving
        CATransaction.commit()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        for (sign, point) in signs where bounds.contains(point) { shield(sign, point) }
        if let plane { flight(context, plane.point, plane.angle) }
        for stop in stops where !stop.isCurrent { ring(context, stop.point) }
        for stop in stops where stop.isCurrent { currentDot(context, stop.point) }
        var taken = stops.map { CGRect(x: $0.point.x - 9, y: $0.point.y - 9, width: 18, height: 18) }
        taken += signs.map { CGRect(x: $0.point.x - 14, y: $0.point.y - 14, width: 28, height: 28) }
        if let moving { taken.append(CGRect(x: moving.x - 14, y: moving.y - (usesPin ? 34 : 14), width: 28, height: usesPin ? 40 : 28)) }
        // The end of the route gets the first pick, then the others from the outside in.
        let middle = CGPoint(x: bounds.midX, y: bounds.midY)
        var names: [CGRect] = []
        for stop in stops.sorted(by: { ($0.isCurrent ? 1 : 0, abs($0.point.x - middle.x)) > ($1.isCurrent ? 1 : 0, abs($1.point.x - middle.x)) }) {
            if let place = name(stop, avoiding: taken, and: names) { taken.append(place); names.append(place) }
        }
        var mountains = 0
        for peak in peaks where mountains < peakLimit { if let place = mountain(peak, avoiding: taken) { taken.append(place); mountains += 1 } }
        let creditRect = credit.map { text in
            let size = measure(text, font(9, .medium))
            return CGRect(x: bounds.width - covered.right - size.width - 8, y: bounds.height - covered.bottom - size.height - 4, width: size.width, height: size.height)
        }
        if let creditRect { taken.append(creditRect.insetBy(dx: -4, dy: -3)) }
        scaleBar(context, avoiding: taken)
        if let moving { if usesPin { drawPin(context, moving) } else { currentDot(context, moving) } }
        if let credit, let creditRect { halo(credit, font(9, .medium), in: creditRect, .right) }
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

    private func drawPin(_ context: CGContext, _ p: CGPoint) {
        // The tip is on the spot.
        func drop(_ r: CGFloat, _ tip: CGFloat) -> UIBezierPath {
            let middle = CGPoint(x: p.x, y: p.y - 21), path = UIBezierPath()
            path.addArc(withCenter: middle, radius: r, startAngle: .pi * 0.82, endAngle: .pi * 0.18, clockwise: true)
            path.addQuadCurve(to: CGPoint(x: p.x, y: p.y + tip), controlPoint: CGPoint(x: p.x + r * 0.62, y: p.y - 21 + r * 0.98))
            path.addQuadCurve(to: CGPoint(x: middle.x + r * cos(.pi * 0.82), y: middle.y + r * sin(.pi * 0.82)), controlPoint: CGPoint(x: p.x - r * 0.62, y: p.y - 21 + r * 0.98))
            path.close()
            return path
        }
        color(MB.Colors.stopFill).setFill()
        drop(15.5, 3).fill()
        color(MB.Colors.selected).setFill()
        drop(13.4, 0).fill()
        disk(context, CGPoint(x: p.x, y: p.y - 21), 4.8, color(MB.Colors.stopFill))
    }

    private func flight(_ context: CGContext, _ p: CGPoint, _ angle: CGFloat) {
        disk(context, p, 15, color(MB.Colors.mapLabelHalo).withAlphaComponent(0.92))
        guard let symbol = UIImage(systemName: "airplane", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .bold))?
            .withTintColor(color(MB.Colors.mapLabel), renderingMode: .alwaysOriginal) else { return }
        context.saveGState()
        context.translateBy(x: p.x, y: p.y)
        context.rotate(by: angle) // the symbol points to the right
        symbol.draw(at: CGPoint(x: -symbol.size.width / 2, y: -symbol.size.height / 2))
        context.restoreGState()
    }

    /// Shields in the shape of the real signs, with nothing on them but the number.
    private func shield(_ sign: RoadSign, _ p: CGPoint) {
        let isLong = sign.number.count > 2, w: CGFloat = isLong ? 27 : 22, h: CGFloat = 22
        let r = CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h)
        let path = UIBezierPath()
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * w, y: r.minY + y * h) }
        if sign.kind == .interstate {
            path.move(to: at(0.13, 0.02))
            path.addQuadCurve(to: at(0.5, 0.06), controlPoint: at(0.32, 0.12))
            path.addQuadCurve(to: at(0.87, 0.02), controlPoint: at(0.68, 0.12))
            path.addCurve(to: at(0.5, 1), controlPoint1: at(1.12, 0.42), controlPoint2: at(0.94, 0.82))
            path.addCurve(to: at(0.13, 0.02), controlPoint1: at(0.06, 0.82), controlPoint2: at(-0.12, 0.42))
        } else {
            path.move(to: at(0.16, 0))
            path.addQuadCurve(to: at(0.5, 0.05), controlPoint: at(0.34, 0.1))
            path.addQuadCurve(to: at(0.84, 0), controlPoint: at(0.66, 0.1))
            path.addLine(to: at(1, 0.16))
            path.addCurve(to: at(0.94, 0.72), controlPoint1: at(0.86, 0.38), controlPoint2: at(1.08, 0.5))
            path.addQuadCurve(to: at(0.5, 1), controlPoint: at(0.82, 0.9))
            path.addQuadCurve(to: at(0.06, 0.72), controlPoint: at(0.18, 0.9))
            path.addCurve(to: at(0, 0.16), controlPoint1: at(-0.08, 0.5), controlPoint2: at(0.14, 0.38))
        }
        path.close()
        let blue = UIColor(red: 0.10, green: 0.25, blue: 0.70, alpha: 1)
        (sign.kind == .interstate ? blue : UIColor.white).setFill()
        path.fill()
        path.lineWidth = 1.6
        (sign.kind == .interstate ? UIColor.white : UIColor(white: 0.05, alpha: 1)).setStroke()
        path.stroke()
        let text = sign.number as NSString
        let style: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 10.5, weight: .bold), .foregroundColor: sign.kind == .interstate ? UIColor.white : UIColor(white: 0.05, alpha: 1)]
        let size = text.size(withAttributes: style)
        text.draw(at: CGPoint(x: p.x - size.width / 2, y: p.y - size.height / 2 + (sign.kind == .interstate ? 0.5 : -0.5)), withAttributes: style)
    }

    private func mountain(_ peak: Stop, avoiding taken: [CGRect]) -> CGRect? {
        let label = font(11.5, .semibold), text = peak.name.count > 14 ? broken(peak.name) + "\n" + (peak.detail ?? "") : peak.name + "\n" + (peak.detail ?? "")
        let box = measure(text, label), p = peak.point
        let free = bounds.inset(by: covered).insetBy(dx: 8, dy: 8), triangle = CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 13)
        guard !taken.contains(where: { $0.intersects(triangle) }) else { return nil }
        for (rect, align) in [(CGRect(x: p.x - box.width / 2, y: p.y + 6, width: box.width, height: box.height), NSTextAlignment.center),
                              (CGRect(x: p.x - box.width / 2, y: p.y - 9 - box.height, width: box.width, height: box.height), .center),
                              (CGRect(x: p.x - 9 - box.width, y: p.y - box.height / 2, width: box.width, height: box.height), .right),
                              (CGRect(x: p.x + 9, y: p.y - box.height / 2, width: box.width, height: box.height), .left)] {
            let around = rect.insetBy(dx: -4, dy: -3)
            guard free.contains(rect), !taken.contains(where: { $0.intersects(around) }), !linePoints.contains(where: { around.contains($0) }) else { continue }
            let sign = UIBezierPath()
            sign.move(to: CGPoint(x: p.x, y: p.y - 5.5))
            sign.addLine(to: CGPoint(x: p.x + 5.2, y: p.y + 4))
            sign.addLine(to: CGPoint(x: p.x - 5.2, y: p.y + 4))
            sign.close()
            sign.lineWidth = 2.4
            color(MB.Colors.mapLabelHalo).setStroke()
            sign.stroke()
            color(MB.Colors.mapLabel).setFill()
            sign.fill()
            halo(text, label, in: rect, align)
            return rect.union(CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12))
        }
        return nil
    }

    private func broken(_ name: String) -> String {
        let words = name.split(separator: " "), half = (words.count + 1) / 2
        return words.count < 2 ? name : words.prefix(half).joined(separator: " ") + "\n" + words.dropFirst(half).joined(separator: " ")
    }

    // MARK: Names

    private func font(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        // Names grow with the text size, up to a point: the map has to stay a map.
        UIFontMetrics(forTextStyle: .caption1).scaledFont(for: .systemFont(ofSize: size, weight: weight), maximumPointSize: size * 1.7,
                                                          compatibleWith: traitCollection)
    }

    /// - Parameter names: Names that are already there. A second one never goes on top of them.
    private func name(_ stop: Stop, avoiding all: [CGRect], and names: [CGRect]) -> CGRect? {
        guard !stop.name.isEmpty else { return nil }
        let size = stop.isCurrent ? font(15, .bold) : font(stops.count > 4 ? 13 : 14.5, .bold)
        let gap: CGFloat = stop.isCurrent ? 11 : 9.5, p = stop.point
        // Its own ring is not in the way: the name is drawn right beside it.
        let taken = all.filter { $0.midX != p.x || $0.midY != p.y }
        var best: (cost: Double, rect: CGRect, align: NSTextAlignment, text: String)?
        // A long name may go on two lines where that keeps it off the route.
        for (extra, words) in [(0.0, stop.name)] + (stop.name.count > 12 && stop.detail == nil && stop.name.contains(" ") ? [(1.0, broken(stop.name))] : []) {
        let text = words + (stop.detail.map { "\n" + $0 } ?? "")
        let box = measure(text, size)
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
            if !stop.isCurrent, names.contains(where: { let both = $0.intersection(r); return both.width > 3 && both.height > 3 }) { continue }
            var cost = Double(order) * 0.4 + extra
            cost += Double(linePoints.filter { r.insetBy(dx: -3, dy: -2).contains($0) }.count) * 0.8
            for t in taken where t.intersects(r) {
                let shared = t.intersection(r)
                cost += 12 + shared.width * shared.height / 20
            }
            let inside = bounds.insetBy(dx: 6, dy: 4)
            if !inside.contains(r) { cost += 60 }
            if best == nil || cost < best!.cost { best = (cost, r, choice.1, text) }
        }
        }
        guard let best, bounds.insetBy(dx: -20, dy: -20).contains(p), best.cost < 70 else { return nil }
        halo(best.text, size, in: best.rect, best.align)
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
        // Without this the edge of sharp letters sticks out like a thorn.
        UIGraphicsGetCurrentContext()?.setLineJoin(.round)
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
        let unit = (Units.text.unit.meters, Units.text.unit.symbol)
        let longest = bounds.width * 0.29 * metersPerPoint / unit.0
        guard let whole = [2000, 1000, 500, 200, 100, 50, 20, 10, 4, 2, 1].first(where: { Double($0) <= longest }) else { return }
        let width = Double(whole) * unit.0 / metersPerPoint
        let label = font(10.5, .semibold)
        let height = label.lineHeight + 9
        let y = bounds.height - covered.bottom - 13
        // The last number and its unit stick out past the end of the bar.
        let sticksOut = measure("\(whole)", label).width / 2 + measure(" " + unit.1, label).width
        let spots = [CGRect(x: bounds.width - 6 - sticksOut - width, y: y - height, width: width, height: height),
                     CGRect(x: 24 + covered.left, y: y - height, width: width, height: height)]
        // Whichever corner the route leaves free.
        let spot = spots.min { a, b in busy(a, taken) < busy(b, taken) }!
        guard busy(spot, taken) < 6 else { return }

        let line = UIBezierPath()
        line.move(to: CGPoint(x: spot.minX, y: y - 4))
        line.addLine(to: CGPoint(x: spot.minX, y: y))
        line.addLine(to: CGPoint(x: spot.maxX, y: y))
        line.addLine(to: CGPoint(x: spot.maxX, y: y - 4))
        if whole > 1 {
            line.move(to: CGPoint(x: spot.midX, y: y - 4))
            line.addLine(to: CGPoint(x: spot.midX, y: y))
        }
        line.lineWidth = 3.5
        color(MB.Colors.mapLabelHalo).withAlphaComponent(0.8).setStroke()
        line.stroke()
        line.lineWidth = 1.4
        color(MB.Colors.mapLabel).setStroke()
        line.stroke()
        for (text, x) in [("0", spot.minX), (whole > 1 ? "\(whole / 2)" : "", spot.midX), ("\(whole)", spot.maxX)] where !text.isEmpty {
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
