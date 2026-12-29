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
    }

    private(set) var state = State.idle
    private(set) var name = ""
    /// What is being read, for the first line on the screen.
    private(set) var isPhotos = false
    @ObservationIgnored weak var model: AppModel?
    /// Files that need an answer first: a date, or a password.
    @ObservationIgnored private var waiting: [(data: Data, name: String, needs: ImportProblem)] = []
    /// What the other files brought, until every question is answered.
    @ObservationIgnored private var outcomes: [ImportOutcome] = []
    @ObservationIgnored private var unreadable = 0

    /// Reads one file, or a few route files at once.
    func open(_ urls: [URL]) {
        guard let model, let first = urls.first else { return }
        if case .working = state { model.problem = "Milebook is still adding your other travels. Open this file again when it is done."; return }
        if model.path.last != .importing { model.go(.importing) }
        (state, name, isPhotos) = (.working(0), urls.count == 1 ? first.lastPathComponent : "\(urls.count) files", false)
        (waiting, outcomes, unreadable) = ([], [], 0)
        Task {
            var last: Error?
            for (i, url) in urls.enumerated() {
                do {
                    let data = try await Task.detached(priority: .userInitiated) { try Self.read(url) }.value
                    do {
                        outcomes.append(try await add(data, name: url.lastPathComponent) { [weak self] p in
                            self?.state = .working((Double(i) + p) / Double(urls.count))
                        })
                    } catch let problem as ImportProblem where problem == .needsDate || problem == .wrongPassword {
                        waiting.append((data, url.lastPathComponent, problem))
                    }
                } catch {
                    unreadable += 1
                    last = error
                }
            }
            if outcomes.isEmpty, waiting.isEmpty, let last { fail(last) } else { await next() }
        }
    }

    /// Asks about the next file that needs it, or shows what came of all of them.
    private func next() async {
        guard let first = waiting.first else { await finish(outcomes, problems: unreadable); return }
        name = first.name
        state = first.needs == .needsDate ? .needsDate : .needsPassword(wrong: false)
    }

    func add(date: Date) { if let file = waiting.first { answered(file.data, date: date) } }

    func unlock(password: String) {
        guard let locked = waiting.first?.data else { return }
        state = .working(0)
        Task {
            let opened = await Task.detached(priority: .userInitiated) { try? LockedBackup.open(locked, password: password) }.value
            guard let opened else { state = .needsPassword(wrong: true); return }
            answered(opened, date: nil)
        }
    }

    /// The question about the first file is answered.
    private func answered(_ data: Data, date: Date?) {
        state = .working(0)
        Task {
            do {
                outcomes.append(try await add(data, name: name, date: date) { [weak self] in self?.state = .working($0) })
                waiting.removeFirst()
                await next()
            } catch {
                waiting.removeFirst()
                unreadable += 1
                if waiting.isEmpty && outcomes.isEmpty { fail(error) } else { await next() }
            }
        }
    }

    /// Adds places from the photo library.
    func add(photos raw: RawHistory) {
        guard let model else { return }
        if case .working = state { model.problem = "Milebook is still adding your other travels. Try again when it is done."; return }
        (state, name, isPhotos) = (.working(0.3), "Photos", true)
        if model.path.last != .importing { model.go(.importing) }
        Task {
            guard !raw.visits.isEmpty else {
                state = .failed("No places in your photos", "None of the photos Milebook may see has a location. You can allow more photos in Settings.")
                return
            }
            let outcome = await model.change { try $0.add(raw, from: Source(kind: .photos, name: "Photos", importedAt: .now)) }
            if let outcome { await finish([outcome], problems: 0) } else { stop() }
        }
    }

    func stop() {
        // Some of the files may be in already, although one was given up.
        if !outcomes.isEmpty, let model { Task { await model.reload() } }
        (state, waiting, outcomes, unreadable) = (.idle, [], [], 0)
    }

    private func add(_ data: Data, name: String, date: Date? = nil, progress: @escaping @MainActor (Double) -> Void) async throws -> ImportOutcome {
        guard let store = model?.store else { throw CocoaError(.fileReadUnknown) }
        return try await Task.detached(priority: .userInitiated) {
            var shown = -1.0
            let outcome = try store.importFile(data, name: name, date: date, originals: Folder.originals) { p in
                guard p - shown > 0.01 || p == 1 else { return }
                shown = p
                Task { @MainActor in progress(p) }
            }
            // The originals are large and can be had again, so they stay out of the iPhone's backup.
            var folder = Folder.originals, values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? folder.setResourceValues(values)
            // Photos that came with a backup go back where they were.
            if let backup = try? JSONDecoder.photosOnly(data) { PhotoFiles.restore(backup) }
            return outcome
        }.value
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
        switch error as? ImportProblem {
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

    private nonisolated static func read(_ url: URL) throws -> Data {
        let allowed = url.startAccessingSecurityScopedResource()
        defer { if allowed { url.stopAccessingSecurityScopedResource() } }
        var result: Result<Data, Error> = .failure(CocoaError(.fileReadUnknown)), problem: NSError?
        // A file in iCloud Drive is downloaded first.
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &problem) { real in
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
