import MilebookCore
import MilebookStore
import PhotosUI
import SwiftUI

/// A photo between two slanted edges. `top` and `bottom` say how much lower the left end of an edge is than the right end.
private struct Slanted: Shape {
    var top: CGFloat = 0
    var bottom: CGFloat = 0
    /// How far the right edge leans in at the bottom, and the left edge.
    var right: CGFloat = 0
    var left: CGFloat = 0

    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX + left, y: r.minY + top))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - right, y: r.maxY - bottom))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

/// What happened on this day in other years, and the trips you have photos of. Without photos, their maps.
struct MemoriesScreen: View {
    @Environment(AppModel.self) private var model
    @State private var writes: JournalEntry?

    private struct Hero { var overline: String, title: String, photo: MemoryPhoto?, page: Page, trip: UUID?, text = "" }

    var body: some View {
        let hero = self.hero, trips = self.trips(without: hero?.trip)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    BackButton()
                    Spacer()
                    Button { write() } label: { PlainIcon(symbol: "plus") }.buttonStyle(.plain).accessibilityLabel("Write something down").accessibilityIdentifier("write-memory")
                    MoreMenu {
                        Button("All journal entries", systemImage: "book") { model.go(.journal(nil)) }
                    }
                }
                .padding(.horizontal, 13).padding(.top, 3)
                Text("Memories").mbType(.memoriesTitle).foregroundStyle(MB.Colors.textPrimary).accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 16).padding(.top, 6)
                if let hero {
                    Button { model.go(hero.page) } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(hero.overline).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.top, 1)
                            Text(hero.title).mbType(.memoryPlace).foregroundStyle(MB.Colors.textPrimary).multilineTextAlignment(.leading).padding(.top, 7).padding(.bottom, 11)
                            let route = hero.photo == nil ? route(of: hero.trip) : []
                            if hero.photo != nil || !route.isEmpty {
                                GeometryReader { space in
                                    Group {
                                        if let photo = hero.photo { MemoryPicture(photo: photo) } else { TripMap(route: route, sides: 70) }
                                    }
                                    .clipShape(Slanted(top: 54, bottom: 54)).frame(width: space.size.width)
                                }
                                .frame(height: 424)
                                .padding(.horizontal, -18)
                            } else if !hero.text.isEmpty {
                                Text(hero.text).mbType(.journalBody).foregroundStyle(MB.Colors.textPrimary).multilineTextAlignment(.leading).lineLimit(8)
                            }
                        }
                        .padding(.horizontal, 18)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(hero.overline), \(hero.title)")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("memory")
                    if !trips.isEmpty { pairs(trips, isUnderPhoto: hero.photo != nil || !route(of: hero.trip).isEmpty) }
                } else { nothing }
                if !model.atlas.isEmpty { PhotoOffer(place: .memories).padding(.horizontal, MB.Spacing.margin).padding(.top, MB.Spacing.margin).padding(.bottom, 44) }
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .coversStatusBar()
        .sheet(item: $writes) { EntrySheet(entry: $0, isNew: true) }
    }

    private var nothing: some View {
        VStack(alignment: .leading, spacing: MB.Spacing.row) {
            Text(model.atlas.isEmpty ? "Once you have travels, this page brings back what you did on the same day in other years."
                 : "Your trips and what you write about a day come back here on the same day in later years.")
                .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            if model.atlas.isEmpty {
                Button("Add past travels") { model.go(.bringHistory) }.buttonStyle(.main).padding(.top, MB.Spacing.row)
            } else {
                Button("Write something down") { write() }.buttonStyle(.main).padding(.top, MB.Spacing.row).accessibilityIdentifier("write")
                if !model.atlas.trips.isEmpty { Button("See your trips") { model.go(.trips) }.buttonStyle(.outline) }
            }
        }
        .padding(.horizontal, MB.Spacing.margin)
        .padding(.top, MB.Spacing.row)
    }

    /// Two trips side by side, with a slanted cut between them.
    private func pairs(_ trips: [TripDetail], isUnderPhoto: Bool) -> some View {
        VStack(spacing: -46) {
            ForEach(Array(stride(from: 0, to: trips.count, by: 2)), id: \.self) { i in
                let isLast = i + 2 >= trips.count, height: CGFloat = isLast ? 262 : 270
                GeometryReader { space in
                    let w = space.size.width, two = i + 1 < trips.count, middle: CGFloat = w * 0.573
                    ZStack(alignment: .topLeading) {
                        // One slanted cut runs along the top of both, and one along the bottom.
                        tile(trips[i], isLast: isLast, width: two ? middle : w, height: two ? height - 23 : height, shape: two ? Slanted(top: 30, bottom: isLast ? 0 : 30, right: 27) : Slanted(top: 53, bottom: isLast ? 0 : 53))
                            .offset(y: two ? 23 : 0)
                        if two {
                            tile(trips[i + 1], isLast: isLast, width: w - middle + 21, height: isLast ? height : height - 30, shape: Slanted(top: 23, bottom: isLast ? 0 : 23, left: 27))
                                .offset(x: middle - 21)
                        }
                    }
                }
                .frame(height: height)
            }
        }
        .padding(.top, isUnderPhoto ? -46 : MB.Spacing.margin)
    }

    private func tile(_ detail: TripDetail, isLast: Bool, width: CGFloat, height: CGFloat, shape: Slanted) -> some View {
        Button { model.go(.trip(detail.trip.id, playing: false)) } label: {
            let photo = self.photo(of: detail.trip), hasPhoto = photo != nil
            Group {
                if let photo { MemoryPicture(photo: photo) } else {
                    // The route sits above the name.
                    let sides: CGFloat = shape.left == 0 && shape.right == 0 ? 112 : 84
                    TripMap(route: route(of: detail.trip.id), sides: sides).frame(width: width + 2 * sides - 80, height: height + 50).offset(y: -25)
                }
            }
            .frame(width: width, height: height)
            .overlay(alignment: .bottom) {
                if hasPhoto { MB.Colors.photoFade.frame(height: height * 0.6) } else {
                    LinearGradient(colors: [MB.Colors.background.opacity(0), MB.Colors.background.opacity(0.92)], startPoint: .top, endPoint: .bottom).frame(height: height * 0.36)
                }
            }
            .overlay(alignment: .bottomLeading) {
                Text(detail.trip.name).mbType(.memoryCaption).foregroundStyle(hasPhoto ? MB.Colors.onPhoto : MB.Colors.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.leading, shape.left > 0 ? 25 : 18).padding(.trailing, 30).padding(.bottom, isLast ? 54 : 34)
            }
            .frame(width: width, height: height)
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(detail.trip.name)
        .accessibilityValue(photo(of: detail.trip) == nil ? "Map" : "Photo")
        .accessibilityIdentifier("memory-\(detail.trip.name)")
    }

    /// The trip's own photo, or the best one out of the library when the person lets Milebook use it.
    private func photo(of trip: Trip?) -> MemoryPhoto? {
        guard let trip else { return nil }
        return trip.coverPhoto.map { .added($0) } ?? model.photos.ofTrip[trip.id].map { .library($0) }
    }

    private func trips(without id: UUID?) -> [TripDetail] {
        let others = model.atlas.trips.filter { $0.id != id }, withPhoto = others.filter { photo(of: $0) != nil }.prefix(12)
        // Maps only as long as there are no photos at all, and only a few.
        let shown = withPhoto.isEmpty ? Array(others.prefix(12).filter { !route(of: $0.id).isEmpty }.prefix(4)) : Array(withPhoto)
        return shown.compactMap { model.atlas.detail($0.id) }
    }

    private func route(of trip: UUID?) -> [RoutePiece] {
        guard let trip else { return [] }
        let ids = model.atlas.journeys(in: trip).filter { !$0.leftOut }.map(\.id), routes = model.routes(ids)
        return ids.flatMap { routes[$0] ?? [] }
    }

    /// Today in another year. Otherwise the newest thing with a photo.
    private var hero: Hero? {
        let atlas = model.atlas
        func photo(_ m: (day: Day, entry: JournalEntry?, trip: Trip?)) -> MemoryPhoto? {
            m.entry?.photo.map { .added($0) } ?? model.photos.ofDay[m.day].map { .library($0) } ?? (m.entry == nil ? self.photo(of: m.trip) : nil)
        }
        if let m = atlas.memories(on: model.today).max(by: { photo($0) == nil && photo($1) != nil }) {
            let date = "On this day, \(DateText.longDay(m.day.noon, timeZone: "GMT"))"
            if let e = m.entry { return Hero(overline: date, title: e.placeName.isEmpty ? e.title : e.placeName, photo: photo(m), page: .entry(e.id), trip: m.trip?.id, text: e.text) }
            if let t = m.trip { return Hero(overline: date, title: t.name, photo: photo(m), page: .trip(t.id, playing: false), trip: t.id) }
        }
        if let e = atlas.entries.last(where: { $0.photo != nil }) {
            return Hero(overline: DateText.longDay(e.date, timeZone: e.timeZone), title: e.placeName.isEmpty ? e.title : "\(e.title), \(e.placeName)", photo: e.photo.map { .added($0) }, page: .entry(e.id), trip: nil)
        }
        if let t = atlas.trips.first(where: { self.photo(of: $0) != nil }), let d = atlas.detail(t.id) {
            return Hero(overline: tripDates(d), title: t.name, photo: self.photo(of: t), page: .trip(t.id, playing: false), trip: t.id)
        }
        if let e = atlas.entries.last { return Hero(overline: DateText.longDay(e.date, timeZone: e.timeZone), title: e.placeName.isEmpty ? e.title : "\(e.title), \(e.placeName)", photo: nil, page: .entry(e.id), trip: e.tripID, text: e.text) }
        if let t = atlas.trips.first(where: { !route(of: $0.id).isEmpty }), let d = atlas.detail(t.id) {
            return Hero(overline: tripDates(d), title: t.name, photo: nil, page: .trip(t.id, playing: false), trip: t.id)
        }
        return nil
    }

    private func write() { writes = model.newEntry(on: model.today, trip: nil) }
}

/// A photo that the person added to Milebook, or one that stays in their library.
private enum MemoryPhoto: Hashable { case added(String), library(String) }

private struct MemoryPicture: View {
    let photo: MemoryPhoto

    var body: some View {
        switch photo {
        case .added(let name): TravelPhoto(name: name)
        case .library(let id): LibraryPhoto(id: id, points: 420).accessibilityHidden(true)
        }
    }
}

/// A trip's route on the land, where a photo would be.
private struct TripMap: View {
    let route: [RoutePiece]
    let sides: CGFloat

    var body: some View { RoutePicture(lines: route.lines(), stops: [route.last?.points.last].compactMap { $0 }, endsOrange: true, sides: sides) }
}

extension AppModel {
    /// A blank page for a day, with the place filled in where it is known.
    func newEntry(on day: Day, trip: UUID?) -> JournalEntry {
        let j = atlas.journeys(on: day).last, place = atlas.place(j?.toPlaceID) ?? atlas.visits(on: day).last.flatMap { atlas.place($0.placeID) }
        let zone = j?.endTimeZone ?? j?.timeZone ?? place.map { Geography.shared.timeZone(at: $0.coordinate) } ?? TimeZone.current.identifier
        return JournalEntry(tripID: trip ?? j?.tripID, date: day.start(in: zone).addingTimeInterval(43_200), timeZone: zone, title: "", text: "",
                            placeName: place.map(placeName) ?? "", coordinate: place?.coordinate)
    }
}

/// The entries of one trip, or all of them.
struct JournalScreen: View {
    @Environment(AppModel.self) private var model
    let tripID: UUID?
    @State private var writes: JournalEntry?

    var body: some View {
        let entries = model.atlas.entries.filter { tripID == nil || $0.tripID == tripID }.sorted { tripID == nil ? $0.date > $1.date : $0.date < $1.date }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack {
                    BackButton()
                    Spacer()
                    Button { write() } label: { PlainIcon(symbol: "plus") }.buttonStyle(.plain).accessibilityLabel("Write something down").accessibilityIdentifier("write")
                }
                .padding(.horizontal, -5).padding(.top, 3)
                Text(tripID == nil ? "Journal" : "Trip journal").mbType(.journalTitle).foregroundStyle(MB.Colors.textPrimary).accessibilityAddTraits(.isHeader).padding(.leading, -2).padding(.top, 8).padding(.bottom, 3)
                if let trip = model.atlas.trip(tripID) { Text(trip.name).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary) }
                if entries.isEmpty {
                    Text("Nothing here yet. A photo and two lines are enough to bring a day back.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.vertical, MB.Spacing.margin)
                    Button("Write something down") { write() }.buttonStyle(.main).accessibilityIdentifier("write-first")
                }
                ForEach(entries) { e in
                    Button { model.go(.entry(e.id)) } label: { row(e) }.buttonStyle(RowButtonStyle()).accessibilityIdentifier("entry-\(e.title)")
                    Hairline()
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, MB.Spacing.section)
        }
        .coversStatusBar()
        .sheet(item: $writes) { EntrySheet(entry: $0, isNew: true) }
    }

    private func row(_ e: JournalEntry) -> some View {
        HStack(spacing: 15) {
            if let photo = e.photo {
                TravelPhoto(name: photo).frame(width: 84, height: 84).clipShape(RoundedRectangle(cornerRadius: MB.Radius.button, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(DateText.longDay(e.date, timeZone: e.timeZone) + (e.placeName.isEmpty ? "" : ", \(e.placeName)")).mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
                Text(e.title).mbType(.memoryCaption).foregroundStyle(MB.Colors.textPrimary)
                Text(e.text).mbType(.secondary).lineLimit(2).foregroundStyle(MB.Colors.textSecondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Chevron()
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    private func write() { writes = model.newEntry(on: model.atlas.detail(tripID ?? UUID())?.firstDay ?? model.today, trip: tripID) }
}

/// One page of the journal.
struct EntryScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let entryID: UUID
    @State private var edits = false

    var body: some View {
        if let e = model.atlas.entries.first(where: { $0.id == entryID }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        BackButton()
                        Spacer()
                        Button { edits = true } label: {
                            SmallButton(symbol: "pencil", title: "Edit")
                        }
                        .buttonStyle(.plain).accessibilityIdentifier("edit-entry")
                    }
                    .padding(.horizontal, 15).padding(.top, 3)
                    Text(e.tripID == nil ? "Journal" : "Trip journal").mbType(.journalTitle).foregroundStyle(MB.Colors.textPrimary).padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 10)
                    if let photo = e.photo { TravelPhoto(name: photo).frame(height: 300) }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(DateText.longDay(e.date, timeZone: e.timeZone)).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                            Spacer()
                            if !e.placeName.isEmpty {
                                HStack(spacing: 9) { PinIcon(isFilled: true).frame(width: 14, height: 18); Text(e.placeName).mbType(.secondary, maxLines: 1) }.foregroundStyle(MB.Colors.textPrimary)
                            }
                        }
                        Text(e.title).mbType(.entryTitle).foregroundStyle(MB.Colors.textPrimary).accessibilityAddTraits(.isHeader).padding(.leading, -1).padding(.top, 8)
                        Text(e.text).mbType(.journalBody).foregroundStyle(MB.Colors.textPrimary).padding(.top, 13).padding(.trailing, 16).textSelection(.enabled)
                        if let d = e.tripID.flatMap({ model.atlas.detail($0) }) {
                            Hairline().padding(.top, 38)
                            Button { model.go(.trip(d.trip.id, playing: false)) } label: {
                                HStack(spacing: 10) {
                                    Text(d.trip.name).mbType(.memoryCaption).foregroundStyle(MB.Colors.textPrimary)
                                    Spacer()
                                    if let (day, all) = d.dayNumber(e.day) { Text("Day \(day) of \(all)").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary) }
                                    Chevron()
                                }
                                .frame(minHeight: 57)
                            }
                            .buttonStyle(RowButtonStyle())
                        }
                    }
                    .padding(.horizontal, 18).padding(.top, 17).padding(.bottom, MB.Spacing.section)
                }
            }
            .coversStatusBar()
            .sheet(isPresented: $edits) { EntrySheet(entry: e, isNew: false) }
        } else {
            TitledPage(title: "This page is gone", detail: "It was removed from your journal.") { EmptyView() }
        }
    }
}

/// Writes or changes one page.
struct EntrySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let isNew: Bool
    @State private var entry: JournalEntry
    private let old: JournalEntry
    @State private var chosen: PhotosPickerItem?
    @State private var picks = false
    @State private var asks = false
    @State private var asksToStop = false
    /// The photo is still on its way, or the entry is being saved.
    @State private var isBusy = false
    @FocusState private var isTyping: Bool

    init(entry: JournalEntry, isNew: Bool) {
        (self.isNew, old) = (isNew, entry)
        _entry = State(initialValue: entry)
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetTop(title: isNew ? "New entry" : "Edit entry") { if entry == old { dismiss() } else { isTyping = false; asksToStop = true } }
                .alert(isNew ? "Discard this entry?" : "Discard your changes?", isPresented: $asksToStop) {
                    // Both answers show, which a menu of actions no longer does since iOS 26.
                    Button("Discard", role: .destructive) { dismiss() }
                    Button("Keep writing", role: .cancel) {}
                }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    photo
                    if entry.photo != nil { Button("Remove photo") { (entry.photo, chosen) = (nil, nil) }.buttonStyle(.link).accessibilityIdentifier("remove-photo") }
                    TextField("Title", text: $entry.title, prompt: Text("Title").foregroundStyle(MB.Colors.textSecondary), axis: .vertical)
                        .mbType(.memoryPlace).foregroundStyle(MB.Colors.textPrimary).focused($isTyping).padding(.top, 14).padding(.bottom, 6).accessibilityIdentifier("entry-title")
                    TextField("What do you want to remember?", text: $entry.text, prompt: Text("What do you want to remember?").foregroundStyle(MB.Colors.textSecondary), axis: .vertical)
                        .mbType(.journalBody).foregroundStyle(MB.Colors.textPrimary).lineLimit(4...).padding(.bottom, MB.Spacing.row).accessibilityIdentifier("entry-text")
                    Hairline()
                    ValueRow(name: "Date") {
                        DateValue(date: $entry.date, part: .date, zone: entry.timeZone)
                    }
                    Hairline()
                    Button { picks = true } label: {
                        ValueRow(name: "Place") {
                            Text(entry.placeName.isEmpty ? "Choose a place" : entry.placeName).mbType(.rowTitle).foregroundStyle(entry.placeName.isEmpty ? MB.Colors.accentText : MB.Colors.textPrimary)
                            Chevron()
                        }
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("entry-place")
                    Hairline()
                    ValueRow(name: "Trip") {
                        Menu {
                            Button("No trip") { entry.tripID = nil }
                            ForEach(nearTrips) { t in Button(t.name) { entry.tripID = t.id } }
                        } label: {
                            HStack(spacing: 7) { Text(model.atlas.trip(entry.tripID)?.name ?? "No trip").mbType(.rowTitle); Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold)) }.foregroundStyle(MB.Colors.textPrimary).frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                    Hairline()
                    if !isNew { Button("Delete this entry") { asks = true }.buttonStyle(.link).padding(.top, MB.Spacing.tight) }
                }
                .padding(.horizontal, 18).padding(.bottom, MB.Spacing.margin)
            }
            .scrollDismissesKeyboard(.interactively)
            Button("Save") { save() }.buttonStyle(.main).disabled(!canSave || isBusy)
                .padding(.horizontal, MB.Spacing.margin).padding(.vertical, MB.Spacing.row).accessibilityIdentifier("save-entry")
        }
        .milebookSheet()
        .interactiveDismissDisabled(entry != old)
        .sheet(isPresented: $picks) { PlacePicker(title: "Where was it?") { p in (entry.placeName, entry.coordinate) = (placeName(p), p.coordinate) } }
        .onChange(of: chosen) { _, item in
            guard let item else { return }
            isBusy = true
            Task { if let data = try? await item.loadTransferable(type: Data.self), let name = PhotoFiles.save(data) { entry.photo = name } else { model.problem = "That photo could not be used. Choose another one." }; isBusy = false }
        }
        .confirmationDialog("Delete this entry?", isPresented: $asks, titleVisibility: .visible) {
            Button("Delete it", role: .destructive) {
                let gone = old
                finish { try $0.delete(entries: [gone.id]) } then: { PhotoFiles.delete(gone.photo) }
            }
            Button("Keep it", role: .cancel) {}
        }
    }

    private var canSave: Bool { !entry.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !entry.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || entry.photo != nil }

    /// Trips around that day first, then the newest.
    private var nearTrips: [Trip] {
        let day = entry.day, atlas = model.atlas
        let far = atlas.trips.map { t in (trip: t, days: atlas.journeys(in: t.id).first.map { abs($0.day.number - day.number) } ?? .max) }
        return far.sorted { $0.days < $1.days }.prefix(12).map(\.trip)
    }

    private var photo: some View {
        PhotosPicker(selection: $chosen, matching: .images) {
            if let name = entry.photo {
                TravelPhoto(name: name)
                    .frame(height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.photo, style: .continuous))
                    .overlay(alignment: .bottomTrailing) {
                        Text("Change").mbType(.button).foregroundStyle(MB.Colors.stopRing).padding(.horizontal, 13).frame(height: 35).background(MB.Colors.onPhoto, in: Capsule()).padding(12)
                    }
            } else {
                HStack(spacing: 8) { Image(systemName: "photo").font(.system(size: 15, weight: .semibold)); Text("Add a photo").mbType(.button, maxLines: 1) }
                    .foregroundStyle(MB.Colors.textPrimary).frame(maxWidth: .infinity, minHeight: MB.Size.buttonHeight)
                    .overlay { RoundedRectangle(cornerRadius: MB.Radius.button, style: .continuous).strokeBorder(MB.Colors.buttonOutline, lineWidth: MB.Size.outline) }
                    .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(entry.photo == nil ? "Add a photo" : "Change the photo")
    }

    private func save() {
        var e = entry
        (e.title, e.text) = (e.title.trimmingCharacters(in: .whitespacesAndNewlines), e.text.trimmingCharacters(in: .whitespacesAndNewlines))
        if e.title.isEmpty { e.title = e.placeName.isEmpty ? DateText.longDay(e.date, timeZone: e.timeZone) : e.placeName }
        let saved = e, oldPhoto = old.photo
        finish { try $0.save(entries: [saved]) } then: { if oldPhoto != saved.photo { PhotoFiles.delete(oldPhoto) } }
    }

    /// The page stays open, with everything on it, until the change is really kept.
    private func finish(_ work: @escaping @Sendable (TravelStore) throws -> Void, then: @escaping () -> Void) {
        isBusy = true
        Task {
            if await model.change({ try work($0); return true }) != nil { then(); dismiss() }
            isBusy = false
        }
    }
}

// MARK: - Sharing

/// A trip as a poster, made for sending to somebody.
struct TripPoster: View {
    let detail: TripDetail
    let photo: String?
    let route: [RoutePiece]
    let stops: [Place]
    let hidesDates: Bool
    let text: DistanceText

    static let size = CGSize(width: 289, height: 452)

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let photo {
                TravelPhoto(name: photo)
                LinearGradient(colors: [MB.Colors.photoScrim.opacity(0.58), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.5))
                LinearGradient(colors: [.clear, MB.Colors.photoScrim.opacity(0.55)], startPoint: .init(x: 0.5, y: 0.62), endPoint: .bottom)
            } else { MB.Colors.recapBackground }
            line
            VStack(alignment: .leading, spacing: 0) {
                Text(hidesDates ? String(detail.firstDay?.year ?? 0) : tripDates(detail)).mbType(.memoryCaption)
                Text(detail.trip.name).mbType(.posterTitle).lineSpacing(-8).lineLimit(3).minimumScaleFactor(0.5).padding(.leading, -2).padding(.top, 2)
                Spacer()
                HStack(alignment: .lastTextBaseline) {
                    Text("MILEBOOK").mbType(.wordmark).scaleEffect(0.79, anchor: .bottomLeading)
                    Spacer(minLength: 0)
                    Text(text.text(detail.distance.total)).mbType(.posterMiles).lineLimit(1).fixedSize()
                }
            }
            .foregroundStyle(MB.Colors.onPhoto)
            .padding(EdgeInsets(top: 22, leading: 21, bottom: 14, trailing: 18))
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
        .dynamicTypeSize(.large)
        .environment(\.colorScheme, .light)
    }

    private var line: some View {
        Canvas { context, _ in
            let area = CGRect(x: 44, y: 226, width: 196, height: 154)
            let fit = MapFit(route.flatMap(\.points), size: area.size, sides: 0.5, maxZoom: 14)
            func at(_ c: Coordinate) -> CGPoint { let p = fit.point(c); return CGPoint(x: area.minX + p.x, y: area.minY + p.y) }
            let isBlue = photo == nil
            for piece in route {
                let p = Path { $0.addLines(piece.points.map(at)) }
                if !isBlue { context.stroke(p, with: .color(.white), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round)) }
                context.stroke(p, with: .color(isBlue ? .white : MB.Colors.routeKnown), style: (piece.isEstimated ? MB.RouteKind.estimated : .recorded).stroke(width: 4))
            }
            for s in stops {
                let c = at(s.coordinate)
                context.fill(Path(ellipseIn: CGRect(x: c.x - 5.4, y: c.y - 5.4, width: 10.8, height: 10.8)), with: .color(isBlue ? MB.Colors.recapBackground : MB.Colors.stopRing))
                context.fill(Path(ellipseIn: CGRect(x: c.x - 3.4, y: c.y - 3.4, width: 6.8, height: 6.8)), with: .color(MB.Colors.stopFill))
            }
        }
        .accessibilityHidden(true)
    }
}

struct ShareScreen: View {
    @Environment(AppModel.self) private var model
    let tripID: UUID
    @State private var hidesPlaces = true
    @State private var hidesDates = true
    @State private var photo: String?
    @State private var chosen: PhotosPickerItem?
    @State private var picks = false
    @State private var picture: SharedPicture?

    var body: some View {
        if let detail = model.trip(tripID) {
            let secret = model.atlas.places.values.filter(\.isPrivate).map(\.coordinate)
            let whole = detail.legs.filter { $0.journey.counted.total > 0 }.flatMap(\.route), near = Sharing.hide(whole, near: secret) != whole
            let poster = TripPoster(detail: detail, photo: photo, route: hidesPlaces ? Sharing.hide(whole, near: secret) : whole,
                                    stops: posterStops(hidesPlaces ? Sharing.hide(detail.stops, secret) : detail.stops), hidesDates: hidesDates, text: model.text)
            VStack(spacing: 0) {
                HStack(spacing: 9) {
                    BackButton()
                    Text("Share trip").mbType(.sheetTitle).foregroundStyle(MB.Colors.textPrimary).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    photoButton
                }
                .padding(.horizontal, 13).padding(.top, 3)
                GeometryReader { space in
                    let k = min(space.size.height / (TripPoster.size.height + 26), space.size.width / TripPoster.size.width)
                    poster.shadow(color: .black.opacity(0.22), radius: 5, y: 2).scaleEffect(min(k, 1)).frame(width: space.size.width, height: space.size.height)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("A poster of \(detail.trip.name) with the route, \(model.text.spoken(detail.distance)).")
                VStack(spacing: 0) {
                    SwitchRow(title: "Hide private places", detail: secret.isEmpty ? "None chosen yet" : near ? "The route stops well before them." : nil, isOn: $hidesPlaces)
                    if secret.isEmpty { Button("Choose places") { model.go(.privatePlaces) }.buttonStyle(.link).frame(maxWidth: .infinity, alignment: .leading).padding(.top, -10).accessibilityIdentifier("choose-private") }
                    Hairline()
                    SwitchRow(title: "Hide exact dates", isOn: $hidesDates)
                    Hairline()
                    Button { share(poster, detail.trip.name) } label: { Label("Share", systemImage: "square.and.arrow.up.fill") }.buttonStyle(.main)
                        .padding(.horizontal, -2).padding(.top, 34).padding(.bottom, 20).accessibilityIdentifier("share-button")
                }
                .padding(.horizontal, 18)
            }
            .photosPicker(isPresented: $picks, selection: $chosen, matching: .images)
            #if DEBUG
            .onAppear { if model.settings.isTesting, let name = UserDefaults.standard.string(forKey: "mbPoster") { photo = name } }
            #endif
            .onChange(of: chosen) { _, item in
                guard let item else { return }
                Task { if let data = try? await item.loadTransferable(type: Data.self), let name = PhotoFiles.save(data) { photo = name } else { model.problem = "That photo could not be used. Choose another one." } }
            }
            .sheet(item: $picture) { ShareSheet(items: [$0.url]).presentationDetents([.medium, .large]) }
        }
    }

    /// The poster is plain until somebody wants a photo on it.
    @ViewBuilder private var photoButton: some View {
        if photo == nil {
            Button { picks = true } label: { SmallButton(symbol: "photo", title: "Add a photo") }.buttonStyle(.plain).accessibilityIdentifier("poster-photo")
        } else {
            Menu {
                Button("Choose another photo", systemImage: "photo") { picks = true }
                Button("Remove photo", systemImage: "xmark") { (photo, chosen) = (nil, nil) }
            } label: { SmallButton(symbol: "photo", title: "Change") }
            .buttonStyle(.plain).accessibilityIdentifier("poster-photo")
        }
    }

    private func posterStops(_ all: [Place]) -> [Place] {
        guard all.count > 9 else { return all }
        return all.enumerated().filter { $0.offset % (all.count / 8 + 1) == 0 }.map(\.element)
    }

    private func share(_ poster: TripPoster, _ name: String) {
        // Three times the size on screen. The file holds pixels only: no place, no date, no route.
        picture = SharedPicture(poster, name: name, scale: 4)
        if picture == nil { model.problem = "The picture could not be made. Free some space on your iPhone and try again." }
    }
}

/// A picture on its way out, as a file.
struct SharedPicture: Identifiable {
    let id = UUID()
    let url: URL

    @MainActor init?(_ view: some View, name: String, scale: CGFloat) {
        let maker = ImageRenderer(content: view)
        maker.scale = scale
        maker.isOpaque = true
        let safe = name.components(separatedBy: CharacterSet(charactersIn: "/:\\?*|\"<>")).joined(separator: " ")
        let url = URL.temporaryDirectory.appending(path: "\(safe.isEmpty ? "Milebook" : safe).jpg")
        guard let data = maker.uiImage?.jpegData(compressionQuality: 0.92), (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        self.url = url
    }
}

/// The iPhone's own share sheet.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    var done: (() -> Void)?

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let c = UIActivityViewController(activityItems: items, applicationActivities: nil)
        c.completionWithItemsHandler = { _, _, _, _ in done?() }
        return c
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// A name, maybe a line about it, and a switch.
struct SwitchRow: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                if let detail { Text(detail).mbType(.caption).foregroundStyle(MB.Colors.textSecondary) }
            }
        }
        .tint(MB.Colors.accent)
        .frame(minHeight: 55)
        .accessibilityIdentifier("switch-\(title)")
    }
}
