import Foundation

/// Follows someone through the day: notices when they set off, keeps the route, and closes the journey when they arrive.
/// It only knows samples and times, so it can be tested with a made-up drive.
public struct Recorder: Codable, Sendable {
    public enum Event: Equatable, Sendable {
        case nothing
        case started
        case moved
        /// The journey is over. It is in `finished`.
        case arrived
    }

    /// This far from where you were is setting off.
    static let leaves = 150.0
    /// Staying put this long is arriving.
    static let arrives: TimeInterval = 480

    /// The journey under way.
    public private(set) var samples: [Sample] = []
    public private(set) var meters = 0.0
    public private(set) var isMoving = false
    public private(set) var isPaused = false
    /// Started by hand: it ends by hand too.
    public private(set) var isManual = false
    /// Time spent paused, which is not travel time.
    public private(set) var pausedSeconds = 0.0
    /// What the phone's motion sensor or the person says, over what the speed suggests.
    public private(set) var toldMode: TravelMode?
    private var pausedAt: Date?
    private var hints: [TravelMode: Double] = [:]
    /// Where the last stay is, and the last moment there.
    private var anchor: Sample?
    private var arrivedAt: Date?
    /// The last place where nothing moved much, and since when.
    private var still: Sample?
    public private(set) var finished: RawHistory?

    public init() {}

    public var startedAt: Date? { samples.first?.time }

    /// Seconds on the way, without the pauses.
    public func seconds(now: Date) -> TimeInterval {
        guard let startedAt else { return 0 }
        return max((pausedAt ?? now).timeIntervalSince(startedAt) - pausedSeconds, 0)
    }

    public var mode: ModeGuess {
        if let toldMode { return ModeGuess(mode: toldMode, isSure: true) }
        let speed = ModeGuess(samples)
        let total = hints.values.reduce(0, +)
        if total >= 60, let best = hints.max(by: { $0.value < $1.value }), best.value > total * 0.5 {
            // The sensor calls every ride a car, also a plane and a fast train.
            if best.key == .car, speed.mode == .plane { return speed }
            return ModeGuess(mode: best.key, isSure: best.value > total * 0.7)
        }
        return speed
    }

    public mutating func tell(mode: TravelMode?) { toldMode = mode }

    /// - Parameter seconds: How long the sensor has been seeing this.
    public mutating func hint(_ mode: TravelMode, seconds: Double) { if isMoving { hints[mode, default: 0] += seconds } }

    /// Starts a journey now, without waiting for movement.
    public mutating func start(at s: Sample) {
        guard !isMoving else { return }
        begin(from: s)
        isManual = true
    }

    public mutating func pause(at now: Date) { if isMoving, !isPaused { (isPaused, pausedAt) = (true, now) } }

    public mutating func resume(at now: Date) {
        guard isPaused, let pausedAt else { return }
        pausedSeconds += now.timeIntervalSince(pausedAt)
        (isPaused, self.pausedAt, still) = (false, nil, nil)
    }

    public mutating func add(_ s: Sample) -> Event {
        // A place that is only known within 200 meters is no use for a route.
        guard s.coordinate.isUsable, (s.accuracy ?? 0) <= 200, !isPaused else { return .nothing }
        guard isMoving else {
            guard let from = anchor else { (anchor, arrivedAt) = (s, s.time); return .nothing }
            guard s.time > from.time else { return .nothing }
            let away = Geo.quickDistance(from.coordinate, s.coordinate)
            if away < Self.leaves + (s.accuracy ?? 0) + (from.accuracy ?? 0) {
                // Still here. A better fix makes a better anchor.
                let better = (s.accuracy ?? 50) < (from.accuracy ?? 50) ? s.coordinate : from.coordinate
                anchor = Sample(s.time, better, accuracy: min(s.accuracy ?? 50, from.accuracy ?? 50))
                return .nothing
            }
            // After a long silence nobody knows when the movement began, so it is estimated from the distance.
            var start = from
            let usual = max(away / 12, 60)
            if s.time.timeIntervalSince(from.time) > usual * 3 { start.time = s.time.addingTimeInterval(-usual) }
            begin(from: start)
            append(s)
            return .started
        }
        guard let last = samples.last, s.time > last.time else { return .nothing }
        let step = Geo.quickDistance(last.coordinate, s.coordinate), seconds = s.time.timeIntervalSince(last.time)
        // Impossible, even for a plane.
        if step / seconds > 340 { return .nothing }

        if let still, Geo.quickDistance(still.coordinate, s.coordinate) < 100 + min(s.accuracy ?? 0, 100) {
            if !isManual, s.time.timeIntervalSince(still.time) >= Self.arrives { finish(at: still.time); return .arrived }
        } else {
            still = s
        }
        // Small steps are mostly noise. The line goes on once there is something to add.
        guard step > max(12, (s.accuracy ?? 0) * 0.6) else { return .nothing }
        append(s)
        return .moved
    }

    /// Call this now and then while no samples come in: a phone on a table sends none.
    public mutating func check(now: Date) -> Event {
        guard isMoving, !isPaused, !isManual, let last = samples.last else { return .nothing }
        let since = still?.time ?? last.time
        guard now.timeIntervalSince(max(since, last.time)) >= Self.arrives + 120 else { return .nothing }
        finish(at: max(since, last.time))
        return .arrived
    }

    /// Ends the journey now.
    public mutating func end(at now: Date) { if isMoving { resume(at: now); finish(at: now) } }

    /// Forgets the journey under way.
    public mutating func discard() {
        let last = samples.last
        self = Recorder()
        anchor = last
    }

    public mutating func takeFinished() -> RawHistory? {
        defer { finished = nil }
        return finished
    }

    private mutating func begin(from s: Sample) {
        (samples, meters, isMoving, isPaused, isManual) = ([s], 0, true, false, false)
        (hints, toldMode, still, pausedSeconds, pausedAt) = ([:], nil, nil, 0, nil)
    }

    private mutating func append(_ s: Sample) {
        if let last = samples.last { meters += Geo.distance(last.coordinate, s.coordinate) }
        samples.append(s)
    }

    private mutating func finish(at end: Date) {
        let guess = mode
        // The last hundred meters, from the corner to the parking spot, still belong to the journey.
        var path = samples.filter { $0.time <= end.addingTimeInterval(180) }
        if path.count < 2 { path = samples }
        let end = isManual ? end : path.last?.time ?? end
        var history = RawHistory()
        if let first = path.first, let last = path.last {
            if let anchor, let arrivedAt, !isManual || Geo.quickDistance(anchor.coordinate, first.coordinate) < 300 {
                history.visits.append(RawVisit(start: arrivedAt, end: first.time, coordinate: anchor.coordinate))
            }
            // A walk around the living room is not a journey.
            let farthest = path.map { Geo.quickDistance($0.coordinate, first.coordinate) }.max() ?? 0
            if farthest > 200 || isManual, path.count > 1 {
                history.movements.append(RawMovement(start: first.time, end: max(end, last.time), from: first.coordinate, to: last.coordinate,
                                                     mode: guess.mode, isModeSure: guess.isSure, path: path))
            }
            anchor = Sample(max(end, last.time), last.coordinate, accuracy: last.accuracy)
            arrivedAt = max(end, last.time)
        }
        finished = history.movements.isEmpty ? nil : history
        (samples, meters, isMoving, isPaused, isManual) = ([], 0, false, false, false)
        (hints, toldMode, still, pausedSeconds, pausedAt) = ([:], nil, nil, 0, nil)
    }
}
