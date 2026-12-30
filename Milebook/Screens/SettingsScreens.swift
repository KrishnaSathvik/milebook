import MilebookCore
import MilebookStore
import SwiftUI
import UserNotifications

/// A bold line above a group of rows.
private struct GroupTitle: View {
    let text: String
    var body: some View {
        Text(text).mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary).padding(.top, 30).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
    }
}

struct SettingsScreen: View {
    @Environment(AppModel.self) private var model
    @State private var notificationsDenied = false
    /// Nobody gets a recap before the iPhone may send something, so its switch is only on after that.
    @State private var isAllowed = true
    @State private var photosDenied = false

    var body: some View {
        @Bindable var settings = model.settings
        TitledPage(title: "Settings") {
            Hairline()
            ValueRow(name: "Distances") {
                Menu {
                    Picker("Distances", selection: $settings.units) {
                        Text("Automatic").tag(AppSettings.UnitChoice.automatic)
                        Text("Miles").tag(AppSettings.UnitChoice.miles)
                        Text("Kilometers").tag(AppSettings.UnitChoice.kilometers)
                    }
                } label: {
                    HStack(spacing: 7) {
                        ViewThatFits(in: .horizontal) { Text(unitName).mbType(.rowTitle).fixedSize(); Text(settings.units == .automatic ? "Automatic" : unitName).mbType(.rowTitle, maxLines: 1) }
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(MB.Colors.textPrimary).frame(minHeight: 44)
                }
                .buttonStyle(.plain).accessibilityIdentifier("units")
            }
            Hairline()
            link("Automatic tracking", tracking, .tracking)

            GroupTitle(text: "Notifications")
            Hairline()
            SwitchRow(title: "Finished journeys", detail: "When a recorded journey is saved", isOn: asking($settings.tellsJourneys))
            Hairline()
            SwitchRow(title: "Memories", detail: "What you did on this day in other years", isOn: asking($settings.tellsMemories))
            Hairline()
            SwitchRow(title: "Year recap", detail: "Once, at the end of December", isOn: asking($settings.tellsRecap, isAllowed: isAllowed))
            Hairline()
            if notificationsDenied {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Your iPhone does not let Milebook send notifications. Turn them on in Settings.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                    Button("Open Settings") { openSettings() }.buttonStyle(.link)
                }
                .padding(.top, 10)
            }

            GroupTitle(text: "Privacy")
            Hairline()
            SwitchRow(title: Lock.name == "Passcode" ? "Lock with your passcode" : "Lock with \(Lock.name)", detail: "Asked each time you open Milebook", isOn: .init(get: { settings.isLocked }, set: { on in
                // Turning it on or off both need the owner.
                Task { if await Lock.ask(on ? "Lock your travels" : "Unlock your travels") { settings.isLocked = on } }
            }))
            Hairline()
            link("Private places", privatePlaces, .privatePlaces)
            link("What leaves this iPhone", "", .privacy)

            GroupTitle(text: "Your travels")
            Hairline()
            if !model.atlas.isExample { link("Add past travels", "", .bringHistory) }
            if !model.atlas.isExample {
                SwitchRow(title: "Use my photos", detail: "On the days when you took them, and in Memories", isOn: .init(get: { model.photos.isOn }, set: { on in
                    if on { Task { photosDenied = await !model.photos.turnOn(); model.photos.justTurnedOn = false } } else { model.photos.turnOff() }
                }))
                if model.photos.isOn && model.photos.isLimited { MorePhotosButton().padding(.bottom, 6) }
                Hairline()
            }
            link("Added travels", model.atlas.sources.count.formatted(), .imports)
            link("Save a copy", "", .export)
            if model.atlas.isExample {
                Button { model.removeExample() } label: { LinkRow(title: "Remove the example") }.buttonStyle(RowButtonStyle())
                Hairline()
            }

            GroupTitle(text: "About")
            Hairline()
            link("Credits", "", .credits)
            ValueRow(name: "Version") { Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "").mbType(.secondary).foregroundStyle(MB.Colors.textPrimary) }
        }
        .task { await check() }
        .photosDenied($photosDenied)
    }

    private func link(_ title: String, _ value: String, _ page: Page) -> some View {
        VStack(spacing: 0) {
            Button { model.go(page) } label: { LinkRow(title: title, value: value) }.buttonStyle(RowButtonStyle()).accessibilityIdentifier("settings-\(title)")
            Hairline()
        }
    }

    private var unitName: String {
        switch model.settings.units {
        case .automatic: "Automatic, \(DistanceText().unit == .miles ? "miles" : "kilometers")"
        case .miles: "Miles"
        case .kilometers: "Kilometers"
        }
    }

    private var tracking: String {
        guard model.settings.tracks else { return "Off" }
        return switch model.tracker.permission {
        case .always: model.tracker.isRough ? "Needs a look" : "On"
        case .whileOpen: "Only while open"
        default: "Needs a look"
        }
    }

    private var privatePlaces: String { let n = model.atlas.places.values.count(where: \.isPrivate); return n == 0 ? "None" : n.formatted() }

    /// A switch that asks the iPhone first.
    private func asking(_ value: Binding<Bool>, isAllowed isKnown: Bool = true) -> Binding<Bool> {
        Binding { value.wrappedValue && isKnown } set: { on in
            value.wrappedValue = on
            Task {
                if on { isAllowed = await Reminders.ask(); if !isAllowed { notificationsDenied = true } }
                await Reminders.plan(model)
            }
        }
    }

    private func check() async {
        let s = model.settings
        isAllowed = await Reminders.isAllowed()
        if s.isTesting { isAllowed = true }
        notificationsDenied = (s.tellsJourneys || s.tellsMemories) && !isAllowed
        #if DEBUG
        if s.isTesting, UserDefaults.standard.bool(forKey: "mbDenied") { notificationsDenied = true }
        #endif
    }
}

/// Says in plain words what stays and what goes out, with a switch for each thing that does.
struct PrivacyScreen: View {
    @Environment(AppModel.self) private var model
    @State private var asks = false
    @State private var isDeleting = false

    var body: some View {
        @Bindable var settings = model.settings
        TitledPage(title: "Privacy", detail: "Your travels, photos and journal are kept on this iPhone. There is no account, and nobody at Milebook can see them.") {
            Hairline()
            SwitchRow(title: "Load maps", detail: "Maps come from the internet. The companies that send them can tell which areas you look at. When you add a journey, Apple gets its two ends to find the road.", isOn: $settings.loadsMaps).padding(.vertical, 8)
            Hairline()
            SwitchRow(title: "Find addresses", detail: "When you search for a place, what you type goes to Apple. Without this, you can still find towns.", isOn: $settings.looksUpNames).padding(.vertical, 8)
            Hairline()
            GroupTitle(text: "What Milebook may use")
            Hairline()
            Button { openSettings() } label: { LinkRow(title: "Location, photos and motion", value: "iPhone Settings") }.buttonStyle(RowButtonStyle())
            Hairline()
            Text("If you use your photos in Milebook, it looks at when and where they were taken, so it can show them on the right day. On this iPhone, it also picks the ones that look best. It keeps copies only of photos you add yourself. Nothing in your photo library is changed.")
                .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.top, MB.Spacing.row)
            GroupTitle(text: "iPhone backup")
            Text("If you back up this iPhone to iCloud or a computer, your travels are in that backup too. The files you added are not, because they are large.")
                .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            GroupTitle(text: "Start over")
            Text("This removes every journey, trip, photo and journal entry from Milebook. Your photo library and the files on your iPhone stay as they are.")
                .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            Button { asks = true } label: { if isDeleting { ProgressView().frame(maxWidth: .infinity) } else { Text("Delete everything") } }.buttonStyle(.outline).padding(.top, MB.Spacing.margin).accessibilityIdentifier("delete-everything")
                .disabled(isDeleting)
        }
        .confirmationDialog("Delete all of your travels?", isPresented: $asks, titleVisibility: .visible) {
            Button("Delete everything", role: .destructive) {
                Task {
                    guard await Lock.ask("Delete all of your travels") else { return }
                    isDeleting = true
                    await model.deleteEverything()
                    isDeleting = false
                }
            }
            Button("Make a backup first") { model.go(.export) }
            Button("Keep them", role: .cancel) {}
        } message: { Text("This can't be undone.") }
    }
}

/// Home, work and other places that stay out of pictures you share.
struct PrivatePlacesScreen: View {
    @Environment(AppModel.self) private var model
    @State private var picks = false

    var body: some View {
        let all = model.atlas.places.values, chosen = all.filter(\.isPrivate).sorted { $0.name < $1.name }
        let ideas = all.filter { !$0.isPrivate && ($0.kind == .home || $0.kind == .work) }.sorted { $0.name < $1.name }.prefix(4)
        TitledPage(title: "Private places", detail: "Shared pictures leave out these places. A route stops about a mile before them, so nobody can see where it leads.") {
            Hairline()
            if chosen.isEmpty && ideas.isEmpty { Text("None yet. Your home is a good one to start with.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).frame(minHeight: 54); Hairline() }
            ForEach(chosen) { p in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(placeName(p)).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                        if let city = p.city, city != p.name { Text(city).mbType(.caption).foregroundStyle(MB.Colors.textSecondary) }
                    }
                    Spacer()
                    Button { set(p, false) } label: { Image(systemName: "minus.circle").font(.system(size: 20)).foregroundStyle(MB.Colors.textSecondary).frame(width: 44, height: 44) }.buttonStyle(.plain).accessibilityLabel("\(p.name) is not private")
                }
                .padding(.trailing, -10).frame(minHeight: 58)
                Hairline()
            }
            ForEach(Array(ideas)) { p in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(placeName(p)).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                        Text(p.kind == .home ? "Looks like your home" : "Looks like your work").mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
                    }
                    Spacer()
                    Button("Make private") { set(p, true) }.buttonStyle(.link)
                }
                .frame(minHeight: 58)
                Hairline()
            }
            Button("Add a place") { picks = true }.buttonStyle(.main).padding(.top, MB.Spacing.section).accessibilityIdentifier("add-private")
        }
        .sheet(isPresented: $picks) { PlacePicker(title: "Which place?") { set($0, true) } }
    }

    private func set(_ p: Place, _ on: Bool) {
        var p = p
        p.isPrivate = on
        let changed = p
        model.perform { try $0.save(places: [changed]) }
    }
}

/// Where everything came from, and a way to take one import out again.
struct ImportsScreen: View {
    @Environment(AppModel.self) private var model
    @State private var asks: Source?

    var body: some View {
        let atlas = model.atlas
        var counts: [UUID: Int] = [:]
        for j in atlas.journeys { counts[j.sourceID, default: 0] += 1 }
        return TitledPage(title: "Added travels", detail: atlas.sources.isEmpty ? "Nothing yet. What you add is listed here." : "Remove one of these and the others stay as they are.") {
            Hairline()
            ForEach(atlas.sources) { s in
                HStack(spacing: 15) {
                    Image(systemName: symbol(s.kind)).font(.system(size: 21)).foregroundStyle(MB.Colors.textPrimary).frame(width: MB.Size.rowIcon)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.name).mbType(.rowTitle, maxLines: 1).foregroundStyle(MB.Colors.textPrimary)
                        Text([count(counts[s.id] ?? 0, s, atlas), s.kind == .byHand || s.kind == .recordedHere || s.kind == .example ? nil : DateText.longDay(s.importedAt, timeZone: TimeZone.current.identifier)].compactMap { $0 }.joined(separator: ", "))
                            .mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
                    }
                    Spacer(minLength: 0)
                    MoreMenu { Button(s.kind == .example ? "Remove the example" : "Remove", systemImage: "trash", role: .destructive) { asks = s } }
                }
                .padding(.trailing, -10).frame(minHeight: 66)
                Hairline()
            }
            if !atlas.isExample { Button("Add past travels") { model.go(.bringHistory) }.buttonStyle(.main).padding(.top, MB.Spacing.section) }
        }
        .confirmationDialog("Remove \(asks?.name ?? "this")?", isPresented: .init(get: { asks != nil }, set: { if !$0 { asks = nil } }), titleVisibility: .visible, presenting: asks) { s in
            Button("Remove it", role: .destructive) {
                if s.kind == .example { model.removeExample(); return }
                let original = s.original
                Task {
                    await model.change { try $0.delete(sources: [s.id]); try $0.regroup() }
                    if let original { try? FileManager.default.removeItem(at: Folder.originals.appending(path: original)) }
                }
            }
            Button("Keep it", role: .cancel) {}
        } message: { s in
            Text(s.kind == .byHand || s.kind == .recordedHere ? "Its journeys and their miles are deleted. This can't be undone."
                 : files > 1 ? "Its journeys and their miles go with it, also the days that your other files have too. To get them back, add the files again."
                 : "Its journeys and their miles go with it. To get them back, add it again.")
        }
    }

    private var files: Int { model.atlas.sources.count { $0.kind == .googleTimeline || $0.kind == .routeFile || $0.kind == .backup } }

    private func count(_ n: Int, _ s: Source, _ atlas: Atlas) -> String {
        if n == 0 { let v = atlas.visits.count { $0.sourceID == s.id }; return v == 1 ? "1 place" : "\(v.formatted()) places" }
        return n == 1 ? "1 journey" : "\(n.formatted()) journeys"
    }

    private func symbol(_ k: Source.Kind) -> String {
        switch k {
        case .googleTimeline: "clock.arrow.circlepath"
        case .routeFile: "point.topleft.down.to.point.bottomright.curvepath"
        case .photos: "photo"
        case .byHand: "pencil"
        case .recordedHere: "location"
        case .example: "book"
        case .backup: "archivebox"
        }
    }
}

/// Everything out again, in files that other apps can read.
struct ExportScreen: View {
    @Environment(AppModel.self) private var model
    @State private var hasPassword = false
    @State private var password = ""
    @State private var again = ""
    @State private var working: Kind?
    @State private var file: ExportedFile?

    private enum Kind: String { case backup, csv, gpx, geoJSON }
    private struct ExportedFile: Identifiable { let id = UUID(); let url: URL }

    var body: some View {
        TitledPage(title: "Save a copy", detail: "Your travels belong to you. Keep a copy, move to another iPhone, or use them in other apps.") {
            GroupTitle(text: "Backup").padding(.top, -24)
            Text("One file with all your journeys, trips, photos and journal. To get everything back, also on a new iPhone, go to Add past travels and tap Open a backup.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.bottom, 8)
            Hairline()
            SwitchRow(title: "Lock it with a password", detail: hasPassword ? "Nobody can open the file without it, and nobody can reset it. Write it down." : nil, isOn: $hasPassword)
            if hasPassword {
                Hairline()
                field("Password", $password)
                Hairline()
                field("Password again", $again)
                if !again.isEmpty && again != password { Text("The two passwords are not the same.").mbType(.caption).foregroundStyle(MB.Colors.textPrimary).padding(.bottom, 8) }
            }
            Hairline()
            Button { make(.backup) } label: { label("Make a backup", .backup) }.buttonStyle(.main).padding(.vertical, MB.Spacing.margin)
                .disabled(isOff || (hasPassword && (password.count < 6 || again != password))).accessibilityIdentifier("make-backup")
            if model.atlas.isEmpty { Text("There is nothing to save yet.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.top, -6).padding(.bottom, MB.Spacing.margin) }
            if hasPassword && password.count < 6 { Text("Use at least 6 characters.").mbType(.caption).foregroundStyle(MB.Colors.textSecondary) }
            GroupTitle(text: "For other apps").padding(.top, -14)
            Hairline()
            row("Spreadsheet", "Opens in Excel or Google Sheets", "tablecells", .csv)
            row("Routes for sports apps", "Opens in most hiking and running apps", "point.topleft.down.to.point.bottomright.curvepath", .gpx)
            row("Routes for map software", "For people who make their own maps", "map", .geoJSON)
            if !model.atlas.isEmpty {
                Text("These files hold every place you have been, private places included. Send them only to people you trust.").mbType(.caption).foregroundStyle(MB.Colors.textSecondary).padding(.top, MB.Spacing.row)
            }
        }
        .sheet(item: $file, onDismiss: { if let last = lastFile { try? FileManager.default.removeItem(at: last) } }) { ShareSheet(items: [$0.url]).presentationDetents([.medium, .large]) }
    }

    @State private var lastFile: URL?
    private var isOff: Bool { working != nil || model.atlas.isEmpty }

    private func field(_ name: String, _ text: Binding<String>) -> some View {
        SecureField(name, text: text, prompt: Text(name).foregroundStyle(MB.Colors.textSecondary)).textContentType(.newPassword).mbType(.body).foregroundStyle(MB.Colors.textPrimary).frame(minHeight: 50)
    }

    @ViewBuilder private func label(_ text: String, _ kind: Kind) -> some View {
        if working == kind { ProgressView().tint(MB.Colors.textSecondary) } else { Text(text) }
    }

    private func row(_ title: String, _ detail: String, _ symbol: String, _ kind: Kind) -> some View {
        VStack(spacing: 0) {
            Button { make(kind) } label: {
                IconRow(symbol: symbol, title: title, detail: detail, hasChevron: working != kind).overlay(alignment: .trailing) { if working == kind { ProgressView() } }
            }
            .buttonStyle(RowButtonStyle()).disabled(isOff).accessibilityIdentifier("export-\(kind.rawValue)")
            Hairline()
        }
    }

    private func make(_ kind: Kind) {
        guard let store = model.store else { return }
        working = kind
        let atlas = model.atlas, text = model.text, password = hasPassword ? password : nil, day = model.today.parts
        let stamp = String(format: "%04d-%02d-%02d", day.year, day.month, day.day)
        Task {
            let made = await Task.detached(priority: .userInitiated) { () -> URL? in
                do {
                    let data: Data, name: String
                    switch kind {
                    case .csv: (data, name) = (Data(Export.csv(atlas, text).utf8), "Milebook \(stamp).csv")
                    case .gpx: (data, name) = (Data(Export.gpx(atlas, try store.allRoutes()).utf8), "Milebook \(stamp).gpx")
                    case .geoJSON: (data, name) = (try Export.geoJSON(atlas, try store.allRoutes()), "Milebook \(stamp).geojson")
                    case .backup:
                        let photos = PhotoFiles.all(Set((atlas.trips.map(\.coverPhoto) + atlas.entries.map(\.photo) + atlas.journeys.flatMap { $0.stops.map(\.photo) }).compactMap { $0 }))
                        var all = Backup(atlas: atlas, routes: try store.allRoutes(), photos: photos, at: .now)
                        (all.deletedTimes, all.looseJourneys) = try store.takenAway()
                        let plain = try all.json()
                        (data, name) = (try password.map { try LockedBackup.lock(plain, password: $0) } ?? plain, "Milebook backup \(stamp).\(password == nil ? "json" : "milebook")")
                    }
                    let url = URL.temporaryDirectory.appending(path: name)
                    try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                    return url
                } catch { return nil }
            }.value
            working = nil
            #if DEBUG
            // A test can't take a file out of the share sheet, so it gets a second copy.
            if AppSettings.shared.isTesting, let made, let copy = UserDefaults.standard.string(forKey: "mbCopy") {
                try? FileManager.default.removeItem(atPath: copy)
                try? FileManager.default.copyItem(at: made, to: URL(filePath: copy))
            }
            #endif
            if let made { (lastFile, file) = (made, ExportedFile(url: made)) } else { model.problem = "The file could not be made. Free some space on your iPhone and try again." }
        }
    }
}

/// What is new: finished journeys, first visits, and things that need a look.
struct NotificationsScreen: View {
    @Environment(AppModel.self) private var model
    /// Which ones were new when the page was opened. They stay marked until you leave.
    @State private var new: Set<UUID> = []

    var body: some View {
        TitledPage(title: "Notifications", detail: model.notices.isEmpty ? "Nothing new. A finished journey, a first visit to a state or a trip that needs a look will show up here." : nil) {
            ForEach(model.notices) { n in
                Hairline()
                if let open = target(n) {
                    Button { open() } label: { row(n, true) }.buttonStyle(RowButtonStyle()).accessibilityIdentifier("notice-\(n.kind.rawValue)")
                } else { row(n, false) }
            }
        }
        .onAppear {
            new = Set(model.notices.filter { !$0.isRead }.map(\.id))
            model.readNotices()
        }
    }

    private func row(_ n: Notice, _ opens: Bool) -> some View {
        HStack(spacing: 15) {
            Image(systemName: symbol(n.kind)).font(.system(size: 21)).foregroundStyle(MB.Colors.textPrimary).frame(width: MB.Size.rowIcon)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 7) {
                    Text(n.title).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                    if new.contains(n.id) { Circle().fill(MB.Colors.accent).frame(width: 8, height: 8).accessibilityLabel("New") }
                }
                Text(n.detail).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                Text(DateText.longDay(n.date, timeZone: TimeZone.current.identifier)).mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if opens { Chevron() }
        }
        .padding(.vertical, 13)
        .accessibilityElement(children: .combine)
    }

    private func symbol(_ k: Notice.Kind) -> String {
        switch k {
        case .importDone: "tray.and.arrow.down"
        case .review: "questionmark.circle"
        case .newState: "map"
        case .newCountry: "globe"
        case .park: "mountain.2"
        case .milestone: "flag"
        case .journeyDone: "checkmark.circle"
        case .recap: "sparkles"
        case .tracking: "location"
        }
    }

    private func target(_ n: Notice) -> (() -> Void)? {
        func go(_ p: Page) -> () -> Void { { model.go(p) } }
        switch n.kind {
        case .importDone: return go(.imports)
        case .review: return go(.review)
        case .newState: return n.about.map { go(.spot(.state($0))) }
        case .newCountry: return n.about.map { go(.spot(.country($0))) }
        case .park: return n.about.map { go(.spot(.park($0))) }
        case .milestone: return go(.milestones)
        case .journeyDone: return n.about.flatMap(UUID.init).flatMap { model.atlas.journey($0) == nil ? nil : go(.journey($0)) }
        case .recap: return n.about.flatMap(Int.init).map { y in { model.recapYear = y } }
        case .tracking: return go(.tracking)
        }
    }
}

/// Names the people and projects whose work is in the app. Their licenses ask for it.
struct CreditsScreen: View {
    private let credits: [(String, String)] = [
        ("Mountains and sea floor", "Terrain Tiles on AWS by Mapzen and Tilezen, from public sources that include USGS, SRTM, GMTED2010 and ETOPO1."),
        ("Street map", "OpenFreeMap, © OpenMapTiles, data © OpenStreetMap contributors, Open Database License."),
        ("Mountain names, park borders and example routes", "© OpenStreetMap contributors, Overture Maps Foundation, Open Database License."),
        ("Cities", "GeoNames, Creative Commons Attribution 4.0."),
        ("Airports", "OurAirports, public domain."),
        ("Roads, coasts, lakes, countries and states", "Natural Earth, public domain."),
        ("Example photos", "Maroon Bells by Rhododendrites, CC BY-SA 4.0. Bixby Creek Bridge by David Iliff, CC BY-SA 3.0. Independence Pass by Daniel Case, CC BY-SA 3.0. All three from Wikimedia Commons, cropped and retouched. Dream Lake by the National Park Service, public domain, cropped."),
        ("Map software", "MapLibre Native, BSD 2-Clause License."),
        ("Database software", "GRDB.swift by Gwendal Roué, MIT License."),
        ("Fonts", "Newsreader, Archivo and Sofia Sans Extra Condensed, SIL Open Font License 1.1."),
    ]

    var body: some View {
        TitledPage(title: "Credits", detail: "Milebook is built on the work of these people and projects.") {
            ForEach(credits, id: \.0) { credit in
                Hairline()
                VStack(alignment: .leading, spacing: 2) {
                    Text(credit.0).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                    Text(credit.1).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                }
                .padding(.vertical, MB.Spacing.row)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
