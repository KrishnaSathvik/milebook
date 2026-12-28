import Foundation

/// Finds the stays and the movements in a bare list of samples, for files that hold nothing else.
struct Segments {
    var visits: [RawVisit] = []
    var movements: [RawMovement] = []

    /// Staying within this distance for ten minutes is a stay.
    static let radius = 180.0
    static let shortestStay = 600.0
    /// Without a sample for this long, the line is cut.
    static let longestGap = 3.0 * 3600

    init(_ samples: [Sample]) {
        guard samples.count > 1 else { return }
        var way: [Sample] = []
        var i = 0
        func isStay(_ from: Int, _ to: Int) -> Bool { samples[to].time.timeIntervalSince(samples[from].time) >= Self.shortestStay }
        while i < samples.count {
            // The middle of the stay moves along with it, so a scattered signal does not end it.
            var middle = samples[i].coordinate, n = 1.0, j = i + 1, strays = 0, last = i
            while j < samples.count {
                let reach = Self.radius + min(samples[j].accuracy ?? 0, 150)
                if Geo.quickDistance(middle, samples[j].coordinate) <= reach {
                    n += 1
                    middle = Coordinate(middle.latitude + (samples[j].coordinate.latitude - middle.latitude) / n,
                                        middle.longitude + (samples[j].coordinate.longitude - middle.longitude) / n)
                    (last, strays) = (j, 0)
                } else {
                    strays += 1
                    if strays > 1 { break } // one sample out of place is noise, two are a departure
                }
                j += 1
            }
            if last > i, isStay(i, last) {
                way.append(samples[i])
                finish(&way)
                visits.append(RawVisit(start: samples[i].time, end: samples[last].time, coordinate: middle))
                way = [samples[last]]
                i = last + 1
            } else {
                if let before = way.last, samples[i].time.timeIntervalSince(before.time) > Self.longestGap {
                    finish(&way)
                    way = []
                }
                way.append(samples[i])
                i += 1
            }
        }
        finish(&way)
    }

    private mutating func finish(_ way: inout [Sample]) {
        defer { way = [] }
        guard way.count > 1, let first = way.first, let last = way.last else { return }
        let farthest = way.lazy.map { Geo.quickDistance($0.coordinate, first.coordinate) }.max() ?? 0
        guard farthest > 250 else { return }
        let guess = ModeGuess(way)
        movements.append(RawMovement(start: first.time, end: last.time, from: first.coordinate, to: last.coordinate,
                                     mode: guess.mode, isModeSure: guess.isSure, path: way))
    }
}
