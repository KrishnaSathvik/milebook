import MilebookCore
import MilebookStore
import SwiftUI
import UniformTypeIdentifiers

/// The one question at the start: what do you want to do first? Everything else can wait.
struct FirstChoiceScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Spacing.row) {
                VStack(alignment: .leading, spacing: 0) {
                    BackButton().padding(.leading, -5).padding(.top, 3)
                    PageTitle(title: "How do you want to start?", detail: "Pick one. You can do the others later.")
                }
                .padding(.bottom, MB.Spacing.tight)
                card("Track from now on", "Milebook saves your drives, walks and flights by itself.", id: "choose-track") {
                    // The drawn street map from the next page.
                    Image(.streets).resizable().scaledToFill()
                } action: {
                    model.settings.firstChoice = .track
                    model.go(.tracking)
                }
                card("Add past travels", "From Google Maps, your photos, a backup or by hand.", id: "choose-add") {
                    MB.Colors.fill.overlay { Image(.paperMap).resizable().scaledToFit().padding(8) }
                } action: {
                    model.settings.firstChoice = .add
                    model.go(.bringHistory)
                }
                // Somebody who came back here after adding travels has no use for made-up ones.
                if model.atlas.isEmpty {
                    card("See an example", "Look around with made-up trips first.", id: "choose-example") {
                        Image(.exampleMaroonBells).resizable().scaledToFill()
                    } action: { model.loadExample() }
                }
                Button(model.atlas.isEmpty ? "Skip for now" : "See my travels") { model.openAtlas() }
                    .buttonStyle(.link).frame(maxWidth: .infinity)
                    .accessibilityIdentifier("skip")
            }
            .padding(.horizontal, 18)
            .padding(.bottom, MB.Spacing.margin)
        }
        .coversStatusBar()
    }

    private func card(_ title: String, _ detail: String, id: String, @ViewBuilder picture: () -> some View, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.photo, style: .continuous)
        return Button(action: action) {
            HStack(spacing: MB.Spacing.margin) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).mbType(.tripName).foregroundStyle(MB.Colors.textPrimary)
                    Text(detail).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, MB.Spacing.margin)
                // Large text needs the whole width.
                if !textSize.isAccessibilitySize {
                    Color.clear.frame(width: 112).overlay { picture() }.clipped().accessibilityHidden(true)
                }
            }
            .padding(.leading, MB.Spacing.margin)
            .frame(maxWidth: .infinity, minHeight: 136, alignment: .leading)
            .background(MB.Colors.surface)
            .clipShape(shape)
            .overlay { shape.strokeBorder(MB.Colors.divider, lineWidth: MB.Size.hairline) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

/// Where old travels come from.
struct BringHistoryScreen: View {
    @Environment(AppModel.self) private var model
    @State private var picksFiles = false
    /// The files they choose from are backups, not routes.
    @State private var wantsBackup = false
    @State private var adds = false
    /// The page for adding by hand is open, or still closing.
    @State private var isAdding = false
    @State private var routesBefore: Int?
    @State private var photosDenied = false
    /// A photo library of many years takes a moment.
    @State private var isReadingPhotos = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackButton().padding(.leading, -5).padding(.top, 3)
                VStack(alignment: .leading, spacing: -5) { Text("Add your"); Text("past travels") }
                    .mbType(.screenTitle).foregroundStyle(MB.Colors.textPrimary)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                Text("Choose where they are. You can add more later.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                    .padding(.top, 5)
                Image(.paperMap).resizable().scaledToFit()
                    .frame(maxWidth: .infinity).frame(height: 196)
                    .padding(.top, 12).padding(.bottom, 4)
                    .accessibilityHidden(true)
                row("pin", "Google Maps Timeline", "The file you export from your phone", id: "bring-google") { model.go(.importSteps) }
                line
                row("point.topleft.down.to.point.bottomright.curvepath", "Routes from other apps", "Files from hiking or running apps", id: "bring-files") { (wantsBackup, picksFiles) = (false, true) }
                line
                row("photo", "Photos", isReadingPhotos ? "Looking for places in your photos" : "Where your pictures were taken", id: "bring-photos") { readPhotos() }
                    .disabled(isReadingPhotos)
                line
                row("pencil", "Add by hand", "Old trips and flights you remember", id: "bring-hand") { (routesBefore, isAdding, adds) = (model.atlas.journeys.count, true, true) }
                line
                row("archivebox", "Open a backup", "A copy you saved from Milebook", id: "bring-backup") { (wantsBackup, picksFiles) = (true, true) }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, MB.Spacing.margin)
        }
        .coversStatusBar()
        .fileImporter(isPresented: $picksFiles, allowedContentTypes: wantsBackup ? FileKinds.backup : FileKinds.all, allowsMultipleSelection: !wantsBackup) { result in
            if case .success(let urls) = result, !urls.isEmpty { model.importer.open(urls, onlyBackup: wantsBackup) }
        }
        .sheet(isPresented: $adds, onDismiss: { isAdding = false; goOn() }) { AddJourneySheet() }
        // Saving can take a moment longer than the sheet needs to close.
        .onChange(of: model.atlas.journeys.count) { goOn() }
        .safeAreaInset(edge: .bottom) {
            if !model.hasStarted && !model.atlas.isEmpty {
                Button("See my travels") { model.offerTrackingOrOpen() }
                    .buttonStyle(.main)
                    .accessibilityIdentifier("see-travels")
                    .padding(.horizontal, MB.Spacing.margin)
                    .padding(.vertical, MB.Spacing.row)
                    .background(MB.Colors.background)
            }
        }
        .alert("Milebook can't see your photos", isPresented: $photosDenied) {
            Button("Open Settings") { openSettings() }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Allow photos in Settings to find places in them. Milebook only reads where and when they were taken.")
        }
    }

    /// At the start, on to the next page once a route has really been added by hand.
    private func goOn() {
        guard let before = routesBefore, !isAdding, !model.hasStarted, model.path.last == .bringHistory, model.atlas.journeys.count > before else { return }
        routesBefore = nil
        model.offerTrackingOrOpen()
    }

    private var line: some View { Hairline().padding(.leading, 45) }

    private func row(_ symbol: String, _ title: String, _ detail: String, id: String, action: @escaping () -> Void) -> some View {
        // Only a route that is added by hand right now leads on by itself.
        Button { routesBefore = nil; action() } label: { IconRow(symbol: symbol, title: title, detail: detail) }
            .buttonStyle(RowButtonStyle())
            .accessibilityIdentifier(id)
    }

    private func readPhotos() {
        Task {
            guard await PhotoPlaces.ask() else { photosDenied = true; return }
            isReadingPhotos = true
            let raw = await PhotoPlaces.read()
            isReadingPhotos = false
            model.importer.add(photos: raw)
        }
    }
}

@MainActor func openSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
}

enum FileKinds {
    /// Some apps save routes with no type at all, so a plain file may be chosen too. What is in it decides.
    static let all: [UTType] = [.json, UTType(filenameExtension: "gpx") ?? .xml, UTType(filenameExtension: "kml") ?? .xml, UTType(filenameExtension: "geojson") ?? .json, .xml, .zip, .data]
    /// Without a password a backup is a .json file, with one a .milebook file.
    static let backup: [UTType] = [.json, UTType(filenameExtension: "milebook") ?? .data]
}

/// How to get the file out of Google Maps.
struct ImportStepsScreen: View {
    @Environment(AppModel.self) private var model
    @State private var picksFile = false

    private let steps = [("Open Google Maps", "Tap your profile picture"), ("Your Timeline", "Tap the three dots at the top"),
                         ("Location and privacy settings", "Tap Export Timeline data"), ("Save the file", "Then choose it here")]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackButton().padding(.leading, -5).padding(.top, 3)
                VStack(alignment: .leading, spacing: -5) { Text("Get your"); Text("Google Timeline") }
                    .mbType(.screenTitle).foregroundStyle(MB.Colors.textPrimary)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                Text("On the phone where you use Google Maps:").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                    .padding(.top, 5)
                FileDrawing().frame(width: 104, height: 136).frame(maxWidth: .infinity).padding(.top, 20).padding(.bottom, 26)
                ForEach(steps.indices, id: \.self) { i in
                    HStack(alignment: .top, spacing: 16) {
                        Text("\(i + 1)").font(.system(size: 16, weight: .bold)).foregroundStyle(MB.Colors.onAccent)
                            .frame(width: 29, height: 29).background(MB.Colors.accent, in: Circle())
                            .padding(.top, 5)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 0) {
                            if i > 0 { Hairline() }
                            VStack(alignment: .leading, spacing: 1) {
                                Text(steps[i].0).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                                Text(steps[i].1).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                            }
                            .padding(.vertical, i == 0 ? 0 : 14)
                            .padding(.bottom, i == 0 ? 14 : 0)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Step \(i + 1). \(steps[i].0). \(steps[i].1).")
                }
                Text("On Android: Settings, Location, Location services, Timeline, Export Timeline data. A file you downloaded with Google Takeout works too.")
                    .mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, MB.Spacing.margin)
        }
        .coversStatusBar()
        .safeAreaInset(edge: .bottom) {
            Button("Choose file") { picksFile = true }
                .buttonStyle(.strong)
                .accessibilityIdentifier("choose-file")
                .padding(.horizontal, MB.Spacing.margin)
                .padding(.vertical, MB.Spacing.row)
                .background(MB.Colors.background)
        }
        .fileImporter(isPresented: $picksFile, allowedContentTypes: FileKinds.all, allowsMultipleSelection: true) { result in
            if case .success(let urls) = result, !urls.isEmpty { model.importer.open(urls) }
        }
    }
}

/// A sheet of paper with a small route on it.
private struct FileDrawing: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width - 4, h = size.height - 4, fold: CGFloat = 36, r: CGFloat = 15
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: 2 + x, y: 2 + y) }
            var page = Path()
            page.move(to: at(r, 0))
            page.addLine(to: at(w - fold, 0))
            page.addLine(to: at(w, fold))
            page.addLine(to: at(w, h - r))
            page.addQuadCurve(to: at(w - r, h), control: at(w, h))
            page.addLine(to: at(r, h))
            page.addQuadCurve(to: at(0, h - r), control: at(0, h))
            page.addLine(to: at(0, r))
            page.addQuadCurve(to: at(r, 0), control: at(0, 0))
            context.fill(page, with: .color(MB.Colors.surface))
            var corner = Path()
            corner.move(to: at(w - fold, 0))
            corner.addLine(to: at(w - fold, fold - 9))
            corner.addQuadCurve(to: at(w - fold + 9, fold), control: at(w - fold, fold))
            corner.addLine(to: at(w, fold))
            let ink = StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round)
            context.stroke(page, with: .color(MB.Colors.textPrimary), style: ink)
            context.stroke(corner, with: .color(MB.Colors.textPrimary), style: ink)
            let stops = [at(20, 107), at(39, 79), at(58, 89), at(80, 59)]
            context.stroke(Path { $0.addLines(stops) }, with: .color(MB.Colors.routeKnown), style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round))
            for (i, s) in stops.enumerated() {
                context.fill(Path(ellipseIn: CGRect(x: s.x - 5.6, y: s.y - 5.6, width: 11.2, height: 11.2)), with: .color(MB.Colors.routeKnown))
                if i < 3 { context.fill(Path(ellipseIn: CGRect(x: s.x - 2.8, y: s.y - 2.8, width: 5.6, height: 5.6)), with: .color(MB.Colors.surface)) }
            }
        }
        .accessibilityHidden(true)
    }
}

/// While a file is read, and when something about it needs an answer.
struct ImportingScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date.now
    @State private var password = ""
    @State private var picksFile = false

    var body: some View {
        let job = model.importer
        VStack(alignment: .leading, spacing: 0) {
            BackButton().padding(.leading, -5).padding(.top, 3)
                .opacity(isWorking ? 0 : 1).disabled(isWorking)
            switch job.state {
            case .idle, .working:
                let share = if case .working(let p) = job.state { p } else { 1.0 }
                PageTitle(title: job.isBackup ? "Opening your backup" : "Adding your travels", detail: job.isPhotos ? "Finding the places in your photos." : "Reading \(job.name).")
                ProgressView(value: share).progressViewStyle(.linear).tint(MB.Colors.accent)
                    .scaleEffect(y: 2.2)
                    .padding(.vertical, MB.Spacing.section)
                    .accessibilityLabel("Progress")
                Text(step(share)).mbType(.body).foregroundStyle(MB.Colors.textPrimary)
                    .contentTransition(.opacity)
                Text("Everything happens on this iPhone. Nothing is sent anywhere.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                    .padding(.top, MB.Spacing.tight)
                Spacer()
                Button(job.isStopping ? "Canceling" : "Cancel") { job.cancel() }
                    .buttonStyle(.outline).disabled(job.isStopping || !isWorking || share >= 1)
                    .accessibilityIdentifier("cancel-import")
            case .canceled(let added, let total):
                PageTitle(title: added == 0 ? "Nothing was added" : "Stopped", detail: canceled(added, total))
                Spacer()
                VStack(spacing: MB.Spacing.row) {
                    if added > 0 { Button("See your travels") { job.showAdded() }.buttonStyle(.main).accessibilityIdentifier("see-added") } else {
                        if !job.isPhotos { Button("Choose another file") { picksFile = true }.buttonStyle(.main).accessibilityIdentifier("choose-another") }
                        Button("Not now") { leave() }.buttonStyle(.outline).accessibilityIdentifier("not-now")
                    }
                }
            case .needsDate:
                PageTitle(title: "When was this?", detail: "\(job.name) has a route but no dates in it.")
                DatePicker("Day", selection: $date, in: ...Date.now, displayedComponents: .date).datePickerStyle(.graphical).tint(MB.Colors.accent).padding(.top, MB.Spacing.row)
                Spacer()
                Button("Add this route") { job.add(date: date) }.buttonStyle(.main)
            case .needsPassword(let wrong):
                PageTitle(title: "Locked backup", detail: wrong ? "That password did not open the file. Try again." : "Enter the password you chose when you saved \(job.name).")
                SecureField("Password", text: $password).mbType(.body)
                    .padding(.horizontal, 14).frame(minHeight: 50)
                    .background(MB.Colors.fill, in: RoundedRectangle(cornerRadius: MB.Radius.button, style: .continuous))
                    .padding(.top, MB.Spacing.section)
                    .onSubmit { if !password.isEmpty { job.unlock(password: password) } }
                Spacer()
                Button("Open backup") { job.unlock(password: password) }.buttonStyle(.main).disabled(password.isEmpty)
                    .onChange(of: wrong, initial: true) { if wrong { password = "" } }
            case .failed(let title, let fix):
                PageTitle(title: title, detail: fix)
                Spacer()
                VStack(spacing: MB.Spacing.row) {
                    if job.isPhotos { Button("Open Settings") { openSettings() }.buttonStyle(.main) } else { Button("Choose another file") { picksFile = true }.buttonStyle(.main).accessibilityIdentifier("choose-another") }
                    Button("Not now") { leave() }.buttonStyle(.outline).accessibilityIdentifier("not-now")
                }
            case .nothingNew:
                PageTitle(title: "Nothing new here", detail: job.isPhotos ? "The places in your photos are already in Milebook." : "Everything in \(job.name) is already in Milebook, so nothing was added twice.")
                Spacer()
                Button("Done") { leave() }.buttonStyle(.main).accessibilityIdentifier("import-done")
            }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, MB.Spacing.row)
        .animation(.easeOut(duration: 0.2), value: job.state)
        .fileImporter(isPresented: $picksFile, allowedContentTypes: job.wantsBackup ? FileKinds.backup : FileKinds.all, allowsMultipleSelection: !job.wantsBackup) { result in
            if case .success(let urls) = result, !urls.isEmpty { job.open(urls, onlyBackup: job.wantsBackup) }
        }
        .onDisappear { if !isWorking { job.stop() } }
        .interactiveDismissDisabled(isWorking)
    }

    private var isWorking: Bool { if case .working = model.importer.state { true } else { false } }

    private func leave() {
        model.importer.stop()
        dismiss()
    }

    private func canceled(_ added: Int, _ total: Int) -> String {
        let job = model.importer
        if added > 0 { return "\(added) of \(total) files \(added == 1 ? "was" : "were") added before you canceled, and \(added == 1 ? "it stays" : "they stay") in Milebook. To take \(added == 1 ? "it" : "them") out again, open Settings, then Added travels." }
        let rest = model.atlas.isEmpty ? "" : " Everything you already had is unchanged."
        if job.isPhotos { return "You canceled, so no places from your photos were added." + rest }
        return "You canceled, so nothing from \(total == 1 ? job.name : "these files") was added." + rest
    }

    private func step(_ share: Double) -> String {
        if model.importer.isBackup { return share < 0.5 ? "Reading your file" : "Putting everything back" }
        return switch share {
        case ..<0.5: model.importer.isPhotos ? "Looking through your photos" : "Reading your file"
        case ..<0.72: "Finding your routes"
        case ..<0.88: "Fixing mistakes"
        default: "Finding your trips"
        }
    }
}

/// What the import found.
struct AtlasReadyScreen: View {
    @Environment(AppModel.self) private var model
    let outcome: ImportOutcome

    private func found(_ atlas: Atlas) -> String {
        let routes = atlas.journeys.count == 1 ? "1 route" : "\(atlas.journeys.count.formatted()) routes"
        let trips = atlas.trips.count == 1 ? "1 trip" : "\(atlas.trips.count.formatted()) trips"
        return "Milebook found \(routes) and \(trips). A route is one drive, walk or flight. A trip is a time away from home, made of routes."
    }

    var body: some View {
        let atlas = model.atlas, years = atlas.days.first.map { ($0.year, atlas.days.last!.year) }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    BackButton().padding(.leading, -5).padding(.top, 3)
                    VStack(alignment: .leading, spacing: -5) { Text("Your travels"); Text("are ready") }
                        .mbType(.screenTitle).foregroundStyle(MB.Colors.textPrimary)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                    if let years {
                        let count = years.1 - years.0 + 1
                        HStack(alignment: .lastTextBaseline, spacing: 12) {
                            Text("\(count)").font(.system(size: 128, weight: .bold)).tracking(-7).foregroundStyle(MB.Colors.accent)
                                .minimumScaleFactor(0.5)
                            Text(count == 1 ? "year" : "years").font(.system(size: 50, weight: .heavy)).tracking(-2).foregroundStyle(MB.Colors.textPrimary)
                        }
                        .lineLimit(1)
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        .padding(.top, -10).padding(.bottom, -20)
                        .accessibilityElement(children: .combine)
                        Text(years.0 == years.1 ? String(years.0) : "\(String(years.0)) to \(String(years.1))").mbType(.body).foregroundStyle(MB.Colors.textSecondary)
                    }
                }
                .padding(.horizontal, 18)
                WorldMap(flights: atlas.flights, cities: atlas.counts.cities.map(\.coordinate), latest: atlas.latestPlace?.coordinate)
                    .padding(.top, 26).padding(.bottom, 32)
                    .accessibilityHidden(true)
                VStack(spacing: 0) {
                    Hairline()
                    HStack {
                        Text(model.text.text(atlas.totals.lifetime.total)).mbType(.tripName).foregroundStyle(MB.Colors.textPrimary)
                        Spacer()
                        Text(places(atlas.counts)).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                    }
                    .frame(minHeight: 57)
                    Hairline()
                    let waiting = atlas.totals.waitingForCheck
                    if waiting > 0 || (atlas.isExample && outcome.report.needsCheck > 0) {
                        let count = atlas.isExample ? atlas.review(.all).count : waiting
                        Button { model.go(.review) } label: {
                            LinkRow(title: count == 1 ? "Check 1 route" : "Check \(count.formatted()) routes").frame(minHeight: 57)
                        }
                        .buttonStyle(RowButtonStyle())
                        .accessibilityIdentifier("review")
                        Hairline()
                    }
                    if atlas.totals.lifetime.estimated > 0 {
                        ExplainsKinds { RecordedEstimated(sum: atlas.totals.lifetime, text: model.text, gap: 19) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, MB.Spacing.row)
                    }
                    if !atlas.trips.isEmpty {
                        // The two words that the rest of Milebook uses, explained where they are met first.
                        Text(found(atlas))
                            .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, MB.Spacing.row)
                    }
                    let fixed = outcome.report.corrected + outcome.report.jumpsRemoved
                    if fixed > 0 {
                        HStack { Text(fixed == 1 ? "1 mistake in the file was corrected." : "\(fixed.formatted()) mistakes in the file were corrected.").mbType(.caption).foregroundStyle(MB.Colors.textSecondary); Spacer() }
                            .padding(.top, MB.Spacing.row)
                    }
                }
                .padding(.horizontal, 18)
            }
        }
        .coversStatusBar()
        .safeAreaInset(edge: .bottom) {
            Button("See my travels") { model.offerTrackingOrOpen() }
                .buttonStyle(.main)
                .accessibilityIdentifier("open-atlas")
                .padding(.horizontal, MB.Spacing.margin)
                .padding(.vertical, MB.Spacing.row)
                .background(MB.Colors.background)
        }
    }

    private func places(_ counts: PlaceCounts) -> String {
        let c = counts.countries.count, s = counts.states.count
        let countries = c == 1 ? "1 country" : "\(c) countries"
        return s == 0 ? countries : "\(countries), \(s == 1 ? "1 state" : "\(s) states")"
    }
}
