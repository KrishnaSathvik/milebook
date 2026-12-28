import Foundation

/// Works out a way of traveling from nothing but places and times. When it can't tell, it says so.
public struct ModeGuess: Hashable, Sendable {
    public var mode: TravelMode
    public var isSure: Bool

    public init(mode: TravelMode, isSure: Bool) { (self.mode, self.isSure) = (mode, isSure) }

    public init(_ path: [Sample]) {
        var speeds: [(speed: Double, seconds: Double)] = []
        // Over at least 30 seconds, so one jumpy sample does not make a race car.
        var last = path.first
        for s in path.dropFirst() {
            guard let from = last else { break }
            let seconds = s.time.timeIntervalSince(from.time)
            guard seconds >= 30 else { continue }
            speeds.append((Geo.quickDistance(from.coordinate, s.coordinate) / seconds, seconds))
            last = s
        }
        // Only the parts on the move say something about how.
        let moving = speeds.filter { $0.speed > 0.4 }.sorted { $0.speed < $1.speed }
        let total = moving.reduce(0) { $0 + $1.seconds }
        guard total >= 60 else { self.init(mode: .unknown, isSure: false); return }
        func share(_ part: Double) -> Double {
            var sum = 0.0
            for m in moving { sum += m.seconds; if sum >= total * part { return m.speed } }
            return moving.last?.speed ?? 0
        }
        let usual = share(0.5), top = share(0.95)
        switch top {
        case 85...: self.init(mode: .plane, isSure: top > 110)
        case 11...: self.init(mode: .car, isSure: usual > 6 && top < 60) // could be a train or a bus, which the person can say
        case ..<2.4: self.init(mode: .walk, isSure: true)
        case ..<4.2: self.init(mode: usual > 2.1 ? .run : .walk, isSure: usual < 1.9 || usual > 2.3)
        default: self.init(mode: .bike, isSure: false) // a bike, or a car in traffic
        }
    }
}

/// A line of samples with the mistakes taken out.
public struct CleanPath: Sendable {
    /// What is left, in order.
    public var samples: [Sample]
    /// Samples that jumped somewhere impossible.
    public var jumps: [Sample]

    public init(_ raw: [Sample], mode: TravelMode) {
        var sorted = raw.filter { $0.coordinate.isUsable }
        if !zip(sorted, sorted.dropFirst()).allSatisfy({ $0.0.time <= $0.1.time }) { sorted.sort { $0.time < $1.time } }
        // The same moment twice: keep the more accurate one.
        var line: [Sample] = []
        for s in sorted {
            if let last = line.last, s.time.timeIntervalSince(last.time) < 1 {
                if (s.accuracy ?? 50) < (last.accuracy ?? 50) { line[line.count - 1] = s }
            } else { line.append(s) }
        }
        (samples, jumps) = ([], [])
        let top = mode.topSpeed
        func isPossible(_ a: Sample, _ b: Sample) -> Bool {
            let meters = Geo.quickDistance(a.coordinate, b.coordinate) - (a.accuracy ?? 20) - (b.accuracy ?? 20) - 100
            // Many files give times in whole minutes, so half a minute either way is allowed for.
            return meters <= 0 || meters / max(b.time.timeIntervalSince(a.time) + 60, 1) <= top
        }
        guard var last = line.first else { return }
        var at = 1
        // A line can also begin with the bad sample: then the ones after it agree with each other and not with it.
        if line.count > 2, !isPossible(last, line[1]), !isPossible(last, line[2]), isPossible(line[1], line[2]) {
            jumps.append(last)
            last = line[1]
            at = 2
        }
        samples.append(last)
        while at < line.count {
            let s = line[at]
            if isPossible(last, s) {
                samples.append(s)
                last = s
            } else {
                jumps.append(s)
            }
            at += 1
        }
        // More thrown out than kept: this is not a line with a mistake in it, so nothing is touched.
        if jumps.count > samples.count { (samples, jumps) = (line, []) }
    }

    /// The line cut into parts with samples behind them, and gaps that are only a straight line.
    public func pieces(mode: TravelMode) -> [RoutePiece] {
        guard samples.count > 1 else { return [] }
        let farthest: Double = switch mode {
        case .plane: 250_000
        case .train: 25_000
        case .walk, .run: 1_500
        case .bike: 4_000
        default: 12_000
        }
        var result: [RoutePiece] = []
        var part = [samples[0].coordinate]
        for (a, b) in zip(samples, samples.dropFirst()) {
            if Geo.quickDistance(a.coordinate, b.coordinate) > farthest {
                if part.count > 1 { result.append(RoutePiece(isEstimated: false, points: part)) }
                let gap = mode == .plane ? Geo.shortestPath(a.coordinate, b.coordinate, steps: 24) : [a.coordinate, b.coordinate]
                result.append(RoutePiece(isEstimated: true, points: gap))
                part = [b.coordinate]
            } else {
                part.append(b.coordinate)
            }
        }
        if part.count > 1 { result.append(RoutePiece(isEstimated: false, points: part)) }
        return result
    }

    /// Time spent moving, without the parts where nothing moved for a while.
    public var movingTime: Double {
        zip(samples, samples.dropFirst()).reduce(0) { sum, pair in
            let seconds = pair.1.time.timeIntervalSince(pair.0.time)
            let speed = Geo.quickDistance(pair.0.coordinate, pair.1.coordinate) / max(seconds, 1)
            return seconds > 180 && speed < 0.5 ? sum : sum + seconds
        }
    }
}

extension Array where Element == Coordinate {
    /// The same line with fewer points, never more than `meters` off.
    public func simplified(_ meters: Double) -> [Coordinate] {
        guard count > 2 else { return self }
        let middle = cos(self[count / 2].latitude * .pi / 180) * 111_320
        let flat = map { (x: $0.longitude * middle, y: $0.latitude * 111_132) }
        var keep = [Bool](repeating: false, count: count)
        keep[0] = true
        keep[count - 1] = true
        var work = [(0, count - 1)]
        while let (a, b) = work.popLast() {
            guard b - a > 1 else { continue }
            let dx = flat[b].x - flat[a].x, dy = flat[b].y - flat[a].y
            let length = Swift.max(dx * dx + dy * dy, 1e-9)
            var worst = 0.0, at = a
            for i in (a + 1)..<b {
                let px = flat[i].x - flat[a].x, py = flat[i].y - flat[a].y
                let t = Swift.min(Swift.max((px * dx + py * dy) / length, 0), 1)
                let d = (px - t * dx) * (px - t * dx) + (py - t * dy) * (py - t * dy)
                if d > worst { (worst, at) = (d, i) }
            }
            if worst > meters * meters {
                keep[at] = true
                work.append((a, at))
                work.append((at, b))
            }
        }
        return zip(self, keep).compactMap { $1 ? $0 : nil }
    }
}
