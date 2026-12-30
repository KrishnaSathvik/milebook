import CommonCrypto
import CryptoKit
import Foundation
import MilebookCore
import MilebookStore
import Observation

/// One import from start to finish: reading, asking for a date or a password, and saying what went wrong.
@MainActor @Observable final class ImportJob {
    enum State: Equatable {
        case idle
        case working(Double)
        case needsDate
        case needsPassword(wrong: Bool)
        case failed(String, String)
        case nothingNew
        /// Canceled by the person, with how many of the files were in already.
        case canceled(added: Int, of: Int)
    }

    private(set) var state = State.idle
    private(set) var name = ""
    /// What is being read, for the first line on the screen.
    private(set) var isPhotos = false
    private(set) var isBackup = false
    /// They pressed Cancel, and the work is about to end.
    private(set) var isStopping = false
    /// They came to open a backup, so any other file is a mistake.
    private(set) var wantsBackup = false
    @ObservationIgnored weak var model: AppModel?
    /// Files that need an answer first: a date, or a password.
    @ObservationIgnored private var waiting: [(data: Data, name: String, needs: ImportProblem)] = []
    /// What the other files brought, until every question is answered.
    @ObservationIgnored private var outcomes: [ImportOutcome] = []
    @ObservationIgnored private var unreadable = 0
    @ObservationIgnored private var total = 0
    @ObservationIgnored private var work: Task<Void, Never>?

    /// Reads one file, or a few route files at once.
    func open(_ urls: [URL], onlyBackup: Bool = false) {
        guard let model, let first = urls.first else { return }
        if case .working = state { model.problem = "Milebook is still adding your other travels. Open this file again when it is done."; return }
        if model.path.last != .importing { model.go(.importing) }
        (state, name, isPhotos) = (.working(0), urls.count == 1 ? first.lastPathComponent : "\(urls.count) files", false)
        (waiting, outcomes, unreadable, total) = ([], [], 0, urls.count)
        (wantsBackup, isStopping) = (onlyBackup, false)
        isBackup = onlyBackup || urls.allSatisfy { $0.pathExtension == "milebook" || $0.lastPathComponent.hasPrefix("Milebook backup") }
        work = Task {
            var last: Error?
            for (i, url) in urls.enumerated() where !Task.isCancelled {
                do {
                    let data = try await Self.read(url)
                    do {
                        outcomes.append(try await add(data, name: url.lastPathComponent, part: i, of: urls.count))
                    } catch let problem as ImportProblem where problem == .needsDate || problem == .wrongPassword {
                        waiting.append((data, url.lastPathComponent, problem))
                    }
                } catch {
                    unreadable += 1
                    last = error
                }
            }
            if Task.isCancelled, outcomes.count < total { await canceled() } else if outcomes.isEmpty, waiting.isEmpty, let last { fail(last) } else { await next() }
        }
    }

    /// Asks about the next file that needs it, or shows what came of all of them.
    private func next() async {
        guard let first = waiting.first else { await finish(outcomes, problems: unreadable); return }
        name = first.name
        state = first.needs == .needsDate ? .needsDate : .needsPassword(wrong: false)
    }

    func add(date: Date) {
        guard let file = waiting.first else { return }
        (state, isStopping) = (.working(0), false)
        work = Task { await answer(file.data, date: date) }
    }

    func unlock(password: String) {
        guard let locked = waiting.first?.data else { return }
        (state, isStopping) = (.working(0), false)
        work = Task {
            let opened = await Task.detached(priority: .userInitiated) { try? LockedBackup.open(locked, password: password) }.value
            if Task.isCancelled { await canceled(); return }
            guard let opened else { state = .needsPassword(wrong: true); return }
            await answer(opened, date: nil)
        }
    }

    /// The question about the first file is answered.
    private func answer(_ data: Data, date: Date?) async {
        do {
            outcomes.append(try await add(data, name: name, date: date))
            waiting.removeFirst()
            if Task.isCancelled, outcomes.count < total { await canceled() } else { await next() }
        } catch {
            if Task.isCancelled { await canceled(); return }
            waiting.removeFirst()
            unreadable += 1
            if waiting.isEmpty && outcomes.isEmpty { fail(error) } else { await next() }
        }
    }

    /// Ends the work. A file that is not in yet leaves nothing behind.
    func cancel() {
        guard case .working = state else { return }
        isStopping = true
        work?.cancel()
    }

    private func canceled() async {
        if !outcomes.isEmpty { await model?.reload() }
        (waiting, unreadable, isStopping) = ([], 0, false)
        state = .canceled(added: outcomes.count, of: total)
    }

    /// After Cancel: on to the files that were in before.
    func showAdded() { Task { await finish(outcomes, problems: 0) } }

    /// Adds places from the photo library.
    func add(photos raw: RawHistory) {
        guard let model else { return }
        if case .working = state { model.problem = "Milebook is still adding your other travels. Try again when it is done."; return }
        (state, name, isPhotos) = (.working(0.3), "Photos", true)
        (waiting, outcomes, unreadable, total) = ([], [], 0, 1)
        (wantsBackup, isBackup, isStopping) = (false, false, false)
        if model.path.last != .importing { model.go(.importing) }
        work = Task {
            guard !raw.visits.isEmpty else {
                state = .failed("No places in your photos", "None of the photos Milebook may see has a location. You can allow more photos in Settings.")
                return
            }
            guard let store = model.store else { stop(); return }
            do {
                let outcome = try await Self.away { try store.add(raw, from: Source(kind: .photos, name: "Photos", importedAt: .now)) }
                await finish([outcome], problems: 0)
            } catch {
                if Task.isCancelled { await canceled(); return }
                state = .failed("Your photos could not be added", "Free some space on your iPhone and try again.")
            }
        }
    }

    func stop() {
        // Some of the files may be in already, although one was given up.
        if !outcomes.isEmpty, let model { Task { await model.reload() } }
        (state, waiting, outcomes, unreadable, isStopping) = (.idle, [], [], 0, false)
    }

    /// The bar only goes forward, and news from work that has ended doesn't start it again.
    private func show(_ share: Double) { if case .working(let old) = state, share > old { state = .working(share) } }

    private func add(_ data: Data, name: String, date: Date? = nil, part: Int = 0, of parts: Int = 1) async throws -> ImportOutcome {
        guard let store = model?.store else { throw CocoaError(.fileReadUnknown) }
        let onlyBackup = wantsBackup
        #if DEBUG
        // Stops there until Cancel is pressed, for pictures and tests.
        let hold = AppSettings.shared.isTesting ? UserDefaults.standard.double(forKey: "mbHold") : 0
        if hold > 0, UserDefaults.standard.bool(forKey: "mbCancel") { Task { try? await Task.sleep(for: .seconds(2)); cancel() } }
        #endif
        return try await Self.away {
            var shown = -1.0
            let outcome = try store.importFile(data, name: name, date: date, onlyBackup: onlyBackup, originals: Folder.originals) { p in
                let p = (Double(part) + p) / Double(parts)
                guard p - shown > 0.01 || p == 1 else { return }
                shown = p
                Task { @MainActor in self.show(p) }
                #if DEBUG
                while hold > 0, p >= hold, !Task.isCancelled { usleep(50_000) }
                #endif
            }
            // The originals are large and can be had again, so they stay out of the iPhone's backup.
            var folder = Folder.originals, values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? folder.setResourceValues(values)
            // Photos that came with a backup go back where they were.
            if let backup = try? JSONDecoder.photosOnly(data) { PhotoFiles.restore(backup) }
            return outcome
        }
    }

    /// Works away from the screen, and stops when the task that waits for it is canceled.
    private nonisolated static func away<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        let task = Task.detached(priority: .userInitiated) { try work() }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    private func finish(_ outcomes: [ImportOutcome], problems: Int) async {
        guard let model else { return }
        await model.reload()
        (waiting, self.outcomes, unreadable) = ([], [], 0)
        guard var all = outcomes.first else { return }
        for o in outcomes.dropFirst() {
            all.report.journeys += o.report.journeys
            all.report.visits += o.report.visits
            all.report.needsCheck += o.report.needsCheck
            all.report.alreadyHere += o.report.alreadyHere
            all.trips += o.trips
            all.newCountries += o.newCountries
            all.newStates += o.newStates
        }
        if all.report.journeys == 0 && all.report.visits == 0 { state = .nothingNew; return }
        if problems > 0 { model.problem = problems == 1 ? "One file could not be read. The others were added." : "\(problems) files could not be read. The others were added." }
        state = .idle
        if model.path.last == .importing { model.replace(with: .atlasReady(all)) }
    }

    private func fail(_ error: Error) {
        let problem = error as? ImportProblem
        if wantsBackup || isBackup, problem == .unknownFormat {
            state = .failed("This backup is damaged", "Part of the file is missing or was changed. If you have another copy, choose that one.")
            return
        }
        switch problem {
        case .notBackup: state = .failed("This is not a backup", "Choose the file you saved with Make a backup. Its name starts with Milebook backup, unless you renamed it.")
        case .needsDate: state = .needsDate
        case .wrongPassword: state = .needsPassword(wrong: false)
        case .zip: state = .failed("This file is packed", "Tap it once in the Files app to unpack it, then choose the file that comes out.")
        case .empty: state = .failed("There is nothing in this file", "Export your Timeline again on the phone that has your Google history, then choose the new file.")
        case .newerBackup: state = .failed("This backup is from a newer Milebook", "Update Milebook in the App Store, then open the backup again.")
        case .noTravels: state = .failed("This file holds settings, not travels", "Look in the same folder for a file called Timeline.json, location-history.json or Records.json, and choose that one.")
        case .unknownFormat: state = .failed("Milebook can't read this file", "Choose the file from Google Timeline, or a route saved from another app. Route files end in .gpx, .kml or .geojson.")
        case nil: state = .failed("The file could not be opened", "Check that it is still in the Files app and that your iPhone has free space, then try again.")
        }
    }

    private nonisolated static func read(_ url: URL) async throws -> Data {
        nonisolated(unsafe) let coordinator = NSFileCoordinator()
        let task = Task.detached(priority: .userInitiated) { try read(url, with: coordinator) }
        // A download that takes long ends with Cancel too. This may be called from anywhere.
        return try await withTaskCancellationHandler { try await task.value } onCancel: { coordinator.cancel() }
    }

    private nonisolated static func read(_ url: URL, with coordinator: NSFileCoordinator) throws -> Data {
        let allowed = url.startAccessingSecurityScopedResource()
        defer { if allowed { url.stopAccessingSecurityScopedResource() } }
        var result: Result<Data, Error> = .failure(CocoaError(.fileReadUnknown)), problem: NSError?
        // A file in iCloud Drive is downloaded first.
        coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &problem) { real in
            result = Result { try Data(contentsOf: real, options: .mappedIfSafe) }
        }
        if let problem { throw problem }
        return try result.get()
    }
}

private extension JSONDecoder {
    struct Photos: Decodable { var milebook: Int, photos: [String: Data] }
    static func photosOnly(_ data: Data) throws -> [String: Data]? {
        // Only a backup has this mark, so other files are not read twice.
        guard data.first == UInt8(ascii: "{"), data.range(of: Data("\"milebook\":".utf8)) != nil else { return nil }
        return try JSONDecoder().decode(Photos.self, from: data).photos
    }
}

/// A backup that only opens with its password: AES with 256 bits, and a key that is slow to guess.
enum LockedBackup {
    private static let rounds = 310_000

    static func lock(_ data: Data, password: String) throws -> Data {
        let salt = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
        let box = try AES.GCM.seal(data, using: try key(password, salt))
        return Backup.lockedMark + salt + box.combined!
    }

    static func open(_ data: Data, password: String) throws -> Data {
        let body = data.dropFirst(Backup.lockedMark.count)
        guard Backup.isLocked(data), body.count > 44 else { throw ImportProblem.unknownFormat }
        return try AES.GCM.open(.init(combined: body.dropFirst(16)), using: try key(password, Data(body.prefix(16))))
    }

    private static func key(_ password: String, _ salt: Data) throws -> SymmetricKey {
        let secret = Array(password.precomposedStringWithCanonicalMapping.utf8).map { CChar(bitPattern: $0) }, salt = [UInt8](salt)
        var key = [UInt8](repeating: 0, count: 32)
        let status = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), secret, secret.count, salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(rounds), &key, key.count)
        guard status == kCCSuccess else { throw CocoaError(.fileWriteUnknown) }
        return SymmetricKey(data: key)
    }
}
