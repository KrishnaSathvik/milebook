import Foundation
import MilebookCore
import Observation

/// What the person has chosen. Kept in the phone's own settings, nowhere else.
@Observable final class AppSettings: @unchecked Sendable {
    static let shared = AppSettings()

    enum FirstChoice: String { case track, add }
    enum UnitChoice: String, CaseIterable { case automatic, miles, kilometers }

    @ObservationIgnored private let saved: UserDefaults
    /// True only while pictures and tests are made.
    let isTesting: Bool

    var units: UnitChoice { didSet { saved.set(units.rawValue, forKey: "units") } }
    /// Relief and streets come from the internet. Off means that no map ever asks for anything.
    var loadsMaps: Bool { didSet { saved.set(loadsMaps, forKey: "loadsMaps") } }
    /// Asks Apple for the name of a place when it is opened.
    var looksUpNames: Bool { didSet { saved.set(looksUpNames, forKey: "looksUpNames") } }
    var isLocked: Bool { didSet { saved.set(isLocked, forKey: "isLocked") } }
    var tellsMemories: Bool { didSet { saved.set(tellsMemories, forKey: "tellsMemories") } }
    var tellsRecap: Bool { didSet { saved.set(tellsRecap, forKey: "tellsRecap") } }
    var tellsJourneys: Bool { didSet { saved.set(tellsJourneys, forKey: "tellsJourneys") } }
    /// The person turned automatic tracking on. The phone may still say no.
    var tracks: Bool { didSet { saved.set(tracks, forKey: "tracks") } }
    var hasStarted: Bool { didSet { saved.set(hasStarted, forKey: "hasStarted") } }
    /// They have seen the tracking screen, so it is not offered again and again.
    var wasOfferedTracking: Bool { didSet { saved.set(wasOfferedTracking, forKey: "wasOfferedTracking") } }

    /// They want to see their own photos on their days and in Memories. The phone may still say no.
    var usesPhotos: Bool { didSet { saved.set(usesPhotos, forKey: "usesPhotos") } }
    /// They closed the offer to use their photos. It stays in Settings.
    var hidesPhotoOffer: Bool { didSet { saved.set(hidesPhotoOffer, forKey: "hidesPhotoOffer") } }

    /// What they chose on the first page, so that Home goes on from there.
    var firstChoice: FirstChoice? { didSet { saved.set(firstChoice?.rawValue, forKey: "firstChoice") } }

    private init() {
        #if DEBUG
        isTesting = UserDefaults.standard.bool(forKey: "mbReset")
        #else
        isTesting = false
        #endif
        if isTesting {
            saved = UserDefaults(suiteName: "testing")!
            saved.removePersistentDomain(forName: "testing")
        } else {
            saved = .standard
        }
        saved.register(defaults: ["loadsMaps": true, "looksUpNames": true, "tellsRecap": true])
        units = UnitChoice(rawValue: saved.string(forKey: "units") ?? "") ?? .automatic
        loadsMaps = saved.bool(forKey: "loadsMaps")
        looksUpNames = saved.bool(forKey: "looksUpNames")
        isLocked = saved.bool(forKey: "isLocked")
        tellsMemories = saved.bool(forKey: "tellsMemories")
        tellsRecap = saved.bool(forKey: "tellsRecap")
        tellsJourneys = saved.bool(forKey: "tellsJourneys")
        tracks = saved.bool(forKey: "tracks")
        hasStarted = saved.bool(forKey: "hasStarted")
        wasOfferedTracking = saved.bool(forKey: "wasOfferedTracking")
        usesPhotos = saved.bool(forKey: "usesPhotos")
        hidesPhotoOffer = saved.bool(forKey: "hidesPhotoOffer")
        firstChoice = FirstChoice(rawValue: saved.string(forKey: "firstChoice") ?? "")
    }

    /// What was saved, once more: right after the iPhone starts and before it is unlocked, nothing can be read.
    func readAgain() {
        units = UnitChoice(rawValue: saved.string(forKey: "units") ?? "") ?? .automatic
        (loadsMaps, looksUpNames, isLocked) = (saved.bool(forKey: "loadsMaps"), saved.bool(forKey: "looksUpNames"), saved.bool(forKey: "isLocked"))
        (tellsMemories, tellsRecap, tellsJourneys) = (saved.bool(forKey: "tellsMemories"), saved.bool(forKey: "tellsRecap"), saved.bool(forKey: "tellsJourneys"))
        (tracks, hasStarted, wasOfferedTracking) = (saved.bool(forKey: "tracks"), saved.bool(forKey: "hasStarted"), saved.bool(forKey: "wasOfferedTracking"))
        (usesPhotos, hidesPhotoOffer) = (saved.bool(forKey: "usesPhotos"), saved.bool(forKey: "hidesPhotoOffer"))
        firstChoice = FirstChoice(rawValue: saved.string(forKey: "firstChoice") ?? "")
    }

    func forgetEverything() {
        (units, loadsMaps, looksUpNames, isLocked) = (.automatic, true, true, false)
        (tellsMemories, tellsRecap, tellsJourneys, tracks) = (false, true, false, false)
        (hasStarted, wasOfferedTracking, usesPhotos, hidesPhotoOffer, firstChoice) = (false, false, false, false, nil)
    }
}

/// Distances and heights in the unit the person uses.
enum Units {
    static var text: DistanceText {
        switch AppSettings.shared.units {
        case .automatic: DistanceText()
        case .miles: DistanceText(unit: .miles)
        case .kilometers: DistanceText(unit: .kilometers)
        }
    }
}

/// Copies and pictures on their way out of the app. The iPhone can still be saving one after the share page has closed,
/// so a new one is left alone and goes a while later.
enum SharedFiles {
    static func tidy(olderThan seconds: TimeInterval = 3_600, in folders: [URL] = [.temporaryDirectory]) {
        for folder in folders {
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for file in files where !file.hasDirectoryPath && file.lastPathComponent != "empty.json" {
                guard let made = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, made.timeIntervalSinceNow <= -seconds else { continue }
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    /// Everything that is there now goes, but a backup that was made a moment ago is given the time to be saved.
    static func empty() {
        // The lines of the big map are in the second folder.
        tidy(olderThan: 60)
        tidy(olderThan: 0, in: [.temporaryDirectory.appending(path: "styles")])
        Task {
            try? await Task.sleep(for: .seconds(60))
            tidy(olderThan: 60)
        }
    }
}

/// Where the app keeps its files.
enum Folder {
    static let base = URL.applicationSupportDirectory
    static let travels = base.appending(path: "Travels", directoryHint: .isDirectory)
    static let originals = base.appending(path: "Originals", directoryHint: .isDirectory)
    static let photos = base.appending(path: "Photos", directoryHint: .isDirectory)
    static let elevation = base.appending(path: "Elevation", directoryHint: .isDirectory)
}
