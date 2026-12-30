import CoreLocation
import CoreMotion
import MilebookCore
import MilebookStore
import Observation
import UIKit
import UserNotifications

/// Notices when a journey begins, records it, and saves it when it is over. Works with the app closed and without a signal.
///
/// Battery: while nothing moves, only the phone's own low-power signals are used (significant changes, visits and a small
/// circle around the place where you are). GPS runs from the moment you leave that circle until you have arrived.
@MainActor @Observable final class Tracker {
    enum Permission { case notAsked, always, whileOpen, denied, off }

    private(set) var recorder = Recorder()
    private(set) var permission = Permission.notAsked
    /// The phone only gives a rough area, which is no use for a route.
    private(set) var isRough = false
    private(set) var latest: Sample?
    private(set) var now = Date.now
    /// The journey that was just saved, so the recording screen can open it.
    private(set) var savedJourney: UUID?
    private(set) var wasTooShort = false

    @ObservationIgnored weak var model: AppModel?
    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private let motion = CMMotionActivityManager()
    @ObservationIgnored private var ears: Ears?
    @ObservationIgnored private var clock: Timer?
    @ObservationIgnored private var isPrecise = false
    @ObservationIgnored private var hearsMotion = false
    /// Until when GPS runs to find out whether a small movement is the start of a journey.
    @ObservationIgnored private var watchesUntil: Date?
    @ObservationIgnored private var lastActivity: (mode: TravelMode, since: Date)?
    @ObservationIgnored private var unsaved = 0
    @ObservationIgnored private var isSample = false
    /// Faster than a slow walk when the phone last knew its place.
    private var wasMoving = false
    @ObservationIgnored private var asksForAlways = false

    var isRecording: Bool { recorder.isMoving }
    var isPaused: Bool { recorder.isPaused }
    var isOn: Bool { AppSettings.shared.tracks }
    /// On, and the iPhone lets it do its work.
    var works: Bool { isOn && (permission == .always || permission == .whileOpen) && !isRough }
    /// No position for a while, although you were moving: a tunnel, a garage, a plane. Waiting at a light is not that.
    var hasNoSignal: Bool { isRecording && !isPaused && !isSample && wasMoving && now.timeIntervalSince(latest?.time ?? recorder.startedAt ?? now) > 90 }
    var seconds: TimeInterval { recorder.seconds(now: now) }

    init() {
        ears = Ears(self)
        manager.delegate = ears
        manager.pausesLocationUpdatesAutomatically = false
        manager.activityType = .otherNavigation
        manager.distanceFilter = 10
        readPermission()
    }

    // MARK: On and off

    /// Reads the journey that was going on, before anything else happens.
    func load() {
        guard !isSample, let kept = (try? model?.store?.note("recorder")).flatMap({ $0 }), let r = try? JSONDecoder().decode(Recorder.self, from: kept) else { return }
        recorder = r
    }

    /// Called when the app starts, also when the system starts it in the background because the phone moved.
    func wakeUp() {
        guard !isSample else { return }
        // A drive that ended while Milebook was closed is over, and a new one must not become part of it.
        if recorder.check(now: .now) == .arrived { finish() } else { keepFinished() }
        readPermission()
        if isRecording { goPrecise() } else if isOn { listen() }
    }

    func turnOn() {
        AppSettings.shared.tracks = true
        AppSettings.shared.wasOfferedTracking = true
        switch manager.authorizationStatus {
        case .notDetermined:
            asksForAlways = true
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            manager.requestAlwaysAuthorization()
            listen()
        default: listen()
        }
    }

    /// - Parameter discards: Forgets the journey that is going on. Otherwise it ends here and is saved.
    func turnOff(discards: Bool = false) {
        AppSettings.shared.tracks = false
        // One that was started by hand goes on until it is ended by hand.
        let goesOn = isRecording && recorder.isManual && !discards
        if isRecording && !goesOn { if discards { recorder.discard() } else { recorder.end(at: .now); finish() } }
        if !goesOn { rest() }
        manager.stopMonitoringSignificantLocationChanges()
        manager.stopMonitoringVisits()
        for r in manager.monitoredRegions { manager.stopMonitoring(for: r) }
        if !goesOn { recorder = Recorder() }
        if discards { finished = [] }
        save()
    }

    /// Waits for the next movement with as little battery as possible.
    private func listen() {
        guard permission == .always || permission == .whileOpen else { return }
        manager.startMonitoringSignificantLocationChanges()
        manager.startMonitoringVisits()
        // One good look, so that the recorder knows where "here" is.
        watch(for: 120)
    }

    private func watch(for seconds: TimeInterval) {
        watchesUntil = max(watchesUntil ?? .now, .now.addingTimeInterval(seconds))
        goPrecise()
    }

    private func goPrecise() {
        guard !isSample, !isPrecise, permission == .always || permission == .whileOpen else { return }
        isPrecise = true
        manager.desiredAccuracy = kCLLocationAccuracyBest
        // Every position, also while standing still: that is how the end of a journey is noticed.
        manager.distanceFilter = kCLDistanceFilterNone
        // Without the "always" permission this keeps a journey going while the phone is in a pocket, with the blue sign at the top.
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = permission == .whileOpen
        manager.startUpdatingLocation()
        startMotion()
        clock?.invalidate()
        let clock = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        clock.tolerance = 0.2
        RunLoop.main.add(clock, forMode: .common)
        self.clock = clock
    }

    /// GPS off. A circle around this spot wakes the app when you leave it.
    private func rest() {
        manager.stopUpdatingLocation()
        manager.distanceFilter = 10
        manager.allowsBackgroundLocationUpdates = false
        // Even stopping asks for permission, so only what was started is stopped.
        if hearsMotion { motion.stopActivityUpdates(); hearsMotion = false }
        clock?.invalidate()
        (isPrecise, clock, watchesUntil, lastActivity) = (false, nil, nil, nil)
        guard isOn, let here = latest, CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else { return }
        let circle = CLCircularRegion(center: .init(latitude: here.coordinate.latitude, longitude: here.coordinate.longitude), radius: 150, identifier: "here")
        (circle.notifyOnEntry, circle.notifyOnExit) = (false, true)
        manager.startMonitoring(for: circle)
    }

    private func tick() {
        now = .now
        guard !isSample else { return }
        if recorder.check(now: now) == .arrived { finish() }
        if !isRecording, let until = watchesUntil, now > until { rest() }
        if isRecording, Int(now.timeIntervalSince1970) % 45 == 0 { save() }
    }

    // MARK: By hand

    /// Finds the place once, for the map before a journey begins. Never asks: it only does this when the iPhone already allows it.
    func look() {
        guard !isSample, !isPrecise, permission == .always || permission == .whileOpen else { return }
        // The last place is good enough for a few minutes.
        if let latest, Date.now.timeIntervalSince(latest.time) < 300 { return }
        manager.requestLocation()
    }

    func start() {
        savedJourney = nil
        wasTooShort = false
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization(); startsWhenAllowed = true
        case .denied, .restricted: readPermission()
        default: begin()
        }
    }

    @ObservationIgnored private var startsWhenAllowed = false

    private func begin() {
        if let latest, Date.now.timeIntervalSince(latest.time) < 30 { recorder.start(at: latest) } else { startsAtNext = true }
        goPrecise()
    }

    /// Start was pressed before there was a position.
    private(set) var startsAtNext = false

    func pause() { recorder.pause(at: .now); save() }
    func resume() { recorder.resume(at: .now); goPrecise(); save() }
    func tell(_ mode: TravelMode?) { recorder.tell(mode: mode); save() }

    func end() {
        guard isRecording else { startsAtNext = false; return }
        recorder.end(at: .now)
        finish()
    }

    func discard() {
        recorder.discard()
        startsAtNext = false
        save()
        if isOn { watch(for: 60) } else { rest() }
    }

    // MARK: What the phone says

    fileprivate func heard(_ locations: [CLLocation]) {
        guard !isSample else { return }
        for l in locations.sorted(by: { $0.timestamp < $1.timestamp }) where l.horizontalAccuracy >= 0 && abs(l.timestamp.timeIntervalSinceNow) < 600 {
            let s = Sample(l.timestamp, Coordinate(l.coordinate.latitude, l.coordinate.longitude), accuracy: l.horizontalAccuracy, altitude: l.verticalAccuracy > 0 ? l.altitude : nil)
            if l.horizontalAccuracy <= 200 { latest = s; wasMoving = l.speed > 0.7 }
            if startsAtNext, l.horizontalAccuracy <= 100 { recorder.start(at: s); startsAtNext = false; save(); continue }
            // Without automatic tracking only a journey that was started by hand is recorded.
            guard isOn || isRecording else { continue }
            switch recorder.add(s) {
            case .started:
                savedJourney = nil
                watchesUntil = nil
                goPrecise()
                save()
            case .moved:
                unsaved += 1
                if unsaved >= 25 { save() }
            case .arrived: finish()
            case .nothing: break
            }
        }
        now = .now
        // A rough position from the low-power signals: look closer for a few minutes.
        if isOn && !isRecording && !isPrecise { watch(for: 240) }
    }

    fileprivate func left() { if isOn && !isRecording { watch(for: 300) } }

    fileprivate func readPermission() {
        guard !isSample else { return }
        #if DEBUG
        // A phone that said no, for pictures.
        if AppSettings.shared.isTesting, UserDefaults.standard.bool(forKey: "mbDenied") { permission = .denied; return }
        if AppSettings.shared.isTesting, UserDefaults.standard.bool(forKey: "mbAllowed") { permission = .always; return }
        // One that only shares the rough area.
        if AppSettings.shared.isTesting, UserDefaults.standard.bool(forKey: "mbRough") { (permission, isRough) = (.whileOpen, true); return }
        #endif
        let status = manager.authorizationStatus
        permission = switch status {
        case .notDetermined: .notAsked
        case .authorizedAlways: .always
        case .authorizedWhenInUse: .whileOpen
        default: .denied
        }
        isRough = (permission == .always || permission == .whileOpen) && manager.accuracyAuthorization == .reducedAccuracy
        guard permission == .always || permission == .whileOpen else { return }
        if asksForAlways, status == .authorizedWhenInUse { asksForAlways = false; manager.requestAlwaysAuthorization() }
        if startsWhenAllowed { startsWhenAllowed = false; begin() }
        if isOn && !isPrecise { listen() }
    }

    private func startMotion() {
        guard CMMotionActivityManager.isActivityAvailable(), isOn || isRecording else { return }
        hearsMotion = true
        motion.startActivityUpdates(to: .main) { [weak self] activity in
            guard let activity, activity.confidence != .low else { return }
            let mode: TravelMode? = activity.automotive ? .car : activity.cycling ? .bike : activity.running ? .run : activity.walking ? .walk : nil
            MainActor.assumeIsolated {
                guard let self else { return }
                if let last = self.lastActivity { self.recorder.hint(last.mode, seconds: activity.startDate.timeIntervalSince(last.since)) }
                self.lastActivity = mode.map { ($0, activity.startDate) }
            }
        }
    }

    // MARK: Keeping

    func save() {
        guard !isSample else { return }
        unsaved = 0
        // A long drive has thousands of positions, so they are written away from the screen, one after the other.
        guard let store = model?.store else { return }
        let now = recorder
        Self.writer.async { try? store.save(note: "recorder", try? JSONEncoder().encode(now)) }
    }

    private static let writer = DispatchQueue(label: "recorder", qos: .userInitiated)

    func comeBack() {
        now = .now
        readPermission()
        if isRecording { goPrecise() } else { keepFinished() }
    }

    private func finish() {
        if let last = lastActivity { recorder.hint(last.mode, seconds: Date.now.timeIntervalSince(last.since)); lastActivity = nil }
        let raw = recorder.takeFinished()
        // Kept as it was recorded until it is one of the journeys, so a full or a busy iPhone loses nothing.
        if let raw { finished.append(raw) } else { wasTooShort = true }
        if let store = model?.store, raw != nil { try? store.save(note: "finished", try? JSONEncoder().encode(finished)) }
        save()
        if isOn { watchesUntil = .now.addingTimeInterval(180) } else { rest() }
        keepFinished()
    }

    @ObservationIgnored private var finished: [RawHistory] = []
    @ObservationIgnored private var isKeeping = false

    /// Makes journeys out of what was recorded, also out of what could not be saved the last time.
    private func keepFinished() {
        guard let model, let store = model.store, !isKeeping else { return }
        if finished.isEmpty, let kept = (try? store.note("finished")).flatMap({ $0 }) { finished = (try? JSONDecoder().decode([RawHistory].self, from: kept)) ?? [] }
        guard !finished.isEmpty else { return }
        isKeeping = true
        Task {
            defer { isKeeping = false }
            // The app may be in the background, with only a few seconds to finish.
            let time = UIApplication.shared.beginBackgroundTask()
            defer { UIApplication.shared.endBackgroundTask(time) }
            while let raw = finished.first {
                let known = Set(model.atlas.journeys.map(\.id))
                var source = AppModel.recordedHere
                source.importedAt = .now
                let from = source
                guard await model.change({ try $0.add(raw, from: from) }) != nil else { return }
                finished.removeFirst()
                try? store.save(note: "finished", finished.isEmpty ? nil : try? JSONEncoder().encode(finished))
                let new = model.atlas.journeys.last { !known.contains($0.id) && $0.sourceID == from.id }
                savedJourney = new?.id
                wasTooShort = new == nil
                if let new, AppSettings.shared.tellsJourneys { Reminders.tell(journey: new, model) }
            }
        }
    }

    // MARK: A made-up drive, for pictures

    func showSample(paused: Bool = false) {
        guard let drive = try? ExampleData().demoDrive, drive.count > 1 else { return }
        isSample = true
        rest()
        let start = Day(year: 2026, month: 8, day: 14).start(in: TimeZone.current.identifier).addingTimeInterval(9 * 3600 + 28 * 60), time = 756.0
        let points = drive.evenly(count: 120)
        recorder = Recorder()
        recorder.start(at: Sample(start, points[0], accuracy: 5))
        for (i, p) in points.enumerated().dropFirst() { _ = recorder.add(Sample(start.addingTimeInterval(time * Double(i) / 119), p, accuracy: 5)) }
        recorder.tell(mode: .car)
        now = start.addingTimeInterval(time)
        latest = Sample(now, points[119], accuracy: 5)
        if paused { recorder.pause(at: now) }
        permission = .always
    }
}

/// The part that the location manager talks to.
private final class Ears: NSObject, CLLocationManagerDelegate {
    private weak var tracker: Tracker?
    init(_ tracker: Tracker) { self.tracker = tracker }

    // The manager was made on the main thread, so it calls back there.
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { MainActor.assumeIsolated { tracker?.heard(locations) } }
    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) { MainActor.assumeIsolated { tracker?.left() } }
    func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) { MainActor.assumeIsolated { if visit.departureDate != .distantFuture { tracker?.left() } } }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { MainActor.assumeIsolated { tracker?.readPermission() } }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

/// Notifications the person asked for. All of them are made on the phone.
enum Reminders {
    static func ask() async -> Bool { (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false }

    static func isAllowed() async -> Bool {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional
    }

    @MainActor static func tell(journey: Journey, _ model: AppModel) {
        let content = UNMutableNotificationContent()
        content.title = model.atlas.title(journey)
        content.body = "\(model.text.short(journey.distance.total)), \(travelTime([journey]))"
        content.userInfo = ["journey": journey.id.uuidString]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: journey.id.uuidString, content: content, trigger: nil))
    }

    /// Plans the memories of the next weeks and the recap. Done again each time the app is opened, because a plan can't look things up later.
    @MainActor static func plan(_ model: AppModel) async {
        let center = UNUserNotificationCenter.current(), settings = AppSettings.shared
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("memory") || $0.hasPrefix("recap") }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard await isAllowed(), !model.atlas.isExample else { return }
        if settings.tellsMemories {
            for n in 1...45 {
                let day = model.today + n
                guard let m = model.atlas.memories(on: day).first else { continue }
                let content = UNMutableNotificationContent()
                content.title = "On this day in \(m.day.year)"
                content.body = m.entry?.title ?? m.trip?.name ?? "A day from your travels"
                content.userInfo = ["page": "memories"]
                await add("memory-\(day.number)", content, day, hour: 9)
            }
        }
        if settings.tellsRecap {
            let year = model.today.year, content = UNMutableNotificationContent()
            content.title = "Your \(year) recap is ready"
            content.body = "See the miles, the places and the longest route of the year."
            content.userInfo = ["recap": "\(year)"]
            if !model.atlas.isEmpty { await add("recap-\(year)", content, Day(year: year, month: 12, day: 28), hour: 10) }
        }
    }

    private static func add(_ id: String, _ content: UNNotificationContent, _ day: Day, hour: Int) async {
        let p = day.parts
        guard day.start(in: TimeZone.current.identifier).addingTimeInterval(Double(hour) * 3600) > .now else { return }
        let when = UNCalendarNotificationTrigger(dateMatching: DateComponents(year: p.year, month: p.month, day: p.day, hour: hour), repeats: false)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: when))
    }

    static func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }
}
