import MilebookCore
import MilebookStore
import Observation
import Photos
import SwiftUI
import Vision

/// Shows the person's own photos on their days and in Memories, once they ask for it. Nothing is read before that,
/// and nothing is copied: the photos stay in the library.
@MainActor @Observable final class MyPhotos {
    /// What the iPhone allows. Only looked at for people who want this: the first look can take a moment.
    private(set) var access = PHAuthorizationStatus.notDetermined
    private(set) var isLooking = false
    /// They turned it on a moment ago, so say when nothing came of it.
    var justTurnedOn = false
    /// They let Milebook see only some photos and then picked none, or the iPhone's own page for picking them did not open.
    private(set) var pickedNone = false
    /// The best photo of each trip, for Memories. Names out of the photo library.
    private(set) var ofTrip: [UUID: String] = [:]
    /// The best photo of each day that comes back in Memories today.
    private(set) var ofDay: [Day: String] = [:]
    @ObservationIgnored weak var model: AppModel?
    /// Trips that were looked at, and how many journeys they had then.
    @ObservationIgnored private var tried: [UUID: Int] = [:]
    @ObservationIgnored private var asksAgain = false

    /// The person wants it and the iPhone allows it.
    var isOn: Bool { AppSettings.shared.usesPhotos && (access == .authorized || access == .limited) }
    /// Milebook only sees the photos they picked.
    var isLimited: Bool { access == .limited }

    /// Returns false when the iPhone says no.
    func turnOn() async -> Bool {
        AppSettings.shared.usesPhotos = true
        _ = await PhotoPlaces.ask()
        access = PhotoPlaces.status
        guard isOn else { return false }
        #if DEBUG
        await SamplePhotos.addIfAsked()
        #endif
        await look()
        return true
    }

    func turnOff() {
        AppSettings.shared.usesPhotos = false
        clear()
    }

    /// When Milebook comes to the front: access may have changed in Settings, and new photos may be there.
    func check() async {
        guard AppSettings.shared.usesPhotos else { return }
        access = await Task.detached { PhotoPlaces.status }.value
        guard isOn else { return clear() }
        // Photos that were deleted or are no longer shared go away, and trips without one are looked at again.
        let ids = Set(ofTrip.values).union(ofDay.values), left = await Task.detached { PhotoPlaces.existing(ids) }.value
        ofTrip = ofTrip.filter { left.contains($0.value) }
        ofDay = ofDay.filter { left.contains($0.value) }
        tried = tried.filter { ofTrip[$0.key] != nil }
        await fill()
    }

    /// They just let Milebook see their photos, or more of them.
    func look() async {
        justTurnedOn = true
        (tried, ofTrip, ofDay) = ([:], [:], [:])
        pickedNone = isLimited ? await Task.detached { PhotoPlaces.isEmpty }.value : false
        await fill()
    }

    private func clear() { (justTurnedOn, tried, ofTrip, ofDay) = (false, [:], [:], [:]) }

    /// Looks for a photo of the newest trips, and of the days that come back today.
    func fill() async {
        guard let model, isOn, !model.atlas.isExample else { return }
        guard !isLooking else { asksAgain = true; return }
        isLooking = true
        defer { isLooking = false }
        repeat {
            asksAgain = false
            let atlas = model.atlas, home = atlas.places.values.filter { $0.isPrivate || $0.kind == .home }.map(\.coordinate)
            var trips = ofTrip.filter { atlas.trip($0.key) != nil }, days: [Day: String] = [:]
            for m in atlas.memories(on: model.today) where m.entry?.photo == nil {
                guard isOn, let trip = m.trip?.id else { continue }
                days[m.day] = await Self.best(of: trip, on: m.day, atlas, store: model.store, home: home)
            }
            for trip in atlas.trips.prefix(24) where trip.coverPhoto == nil {
                let count = atlas.journeys(in: trip.id).count
                guard isOn, tried[trip.id] != count else { continue }
                tried[trip.id] = count
                trips[trip.id] = await Self.best(of: trip.id, on: nil, atlas, store: model.store, home: home)
            }
            // All at once, so that a page doesn't change under somebody's finger again and again.
            if isOn { (ofTrip, ofDay) = (trips, days) }
        } while asksAgain
    }

    private nonisolated static func best(of trip: UUID, on day: Day?, _ atlas: Atlas, store: TravelStore?, home: [Coordinate]) async -> String? {
        await Task.detached(priority: .utility) {
            let journeys = atlas.journeys(in: trip)
            guard let detail = atlas.detail(trip, routes: (try? store?.routes(of: journeys.map(\.id))) ?? [:]), var span = detail.span else { return nil }
            if let day {
                let zone = atlas.journeys(on: day).first?.timeZone ?? journeys.first?.timeZone ?? "GMT"
                span = (max(span.start, day.start(in: zone)), min(span.end, (day + 1).start(in: zone)))
                guard span.start < span.end else { return nil }
            }
            return await PhotoLook.sorted(PhotoFinder.best(PhotoPlaces.photos(from: span.start, to: span.end), for: detail, home: home)).first?.id
        }.value
    }
}

/// Puts the photos that look best first, and leaves out receipts, tickets and notes.
private enum PhotoLook {
    static func sorted(_ photos: [FoundPhoto]) async -> [FoundPhoto] {
        guard #available(iOS 18, *) else { return photos }
        var scored: [(photo: FoundPhoto, score: Float)] = []
        for (i, p) in photos.enumerated() {
            let place = -Float(i) * 0.15
            guard let image = await PhotoPlaces.picture(p.id, points: 200)?.cgImage else { scored.append((p, place)); continue }
            let request = VNCalculateImageAestheticsScoresRequest()
            // An iPhone that can't judge keeps the order it had.
            guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil, let look = request.results?.first else { scored.append((p, place)); continue }
            if !look.isUtility { scored.append((p, place + look.overallScore)) }
        }
        return scored.sorted { $0.score > $1.score }.map(\.photo)
    }
}

/// The one button that asks for the photos, with what happens when the iPhone says no.
struct UsePhotosButton<Style: ButtonStyle>: View {
    @Environment(AppModel.self) private var model
    let style: Style
    @State private var isDenied = false
    @State private var isAsking = false

    var body: some View {
        Button {
            isAsking = true
            Task {
                let isAllowed = await model.photos.turnOn()
                (isAsking, isDenied) = (false, !isAllowed)
            }
        } label: { Text("Use my photos") }
        .buttonStyle(style)
        .disabled(isAsking)
        .accessibilityIdentifier("use-photos")
        .photosDenied($isDenied)
    }
}

extension View {
    /// What happens when the iPhone says no.
    func photosDenied(_ isShown: Binding<Bool>) -> some View {
        alert("Milebook can't see your photos", isPresented: isShown) {
            Button("Open Settings") { openSettings() }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("You can still add photos to your journal one at a time. To let Milebook find them for you, allow photos in Settings.")
        }
    }
}

/// Offers to use the person's photos, says why, and then says so when there are none. Shown until they answer.
struct PhotoOffer: View {
    @Environment(AppModel.self) private var model
    enum Place { case day(isEmpty: Bool), memories }
    let place: Place

    var body: some View {
        let photos = model.photos
        if model.atlas.isExample { EmptyView() } else if !photos.isOn {
            if !model.settings.hidesPhotoOffer {
                card {
                    Text(title).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                    Text("Milebook finds them by when and where you took them. They stay on this iPhone.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                    UsePhotosButton(style: .outline).padding(.top, 10)
                } close: { model.settings.hidesPhotoOffer = true }
                .accessibilityIdentifier("photo-offer")
            }
        } else if photos.justTurnedOn {
            if photos.isLooking, case .memories = place {
                HStack(spacing: MB.Spacing.row) {
                    ProgressView()
                    Text("Looking through your photos").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                }
                .frame(minHeight: 44)
            } else if let result {
                card {
                    Text(result).mbType(.secondary).foregroundStyle(MB.Colors.textPrimary)
                    if photos.isLimited { MorePhotosButton() }
                } close: { photos.justTurnedOn = false }
                .accessibilityIdentifier("photo-result")
            }
        }
    }

    private var title: String {
        switch place {
        case .day: "See your photos from each day"
        case .memories: "Bring back your photos too"
        }
    }

    /// Photos speak for themselves. Only their absence needs words.
    private var result: String? {
        if model.photos.isLimited && model.photos.pickedNone { return "You haven't picked any photos yet." }
        return switch place {
        case .day(let isEmpty):
            isEmpty ? model.photos.isLimited ? "None of the photos you picked are from this day." : "You have no photos from this day." : nil
        case .memories:
            !model.photos.ofTrip.isEmpty ? nil : model.photos.isLimited ? "None of the photos you picked are from a trip." : "Milebook found no photos from your trips. You can still add one when you write something down."
        }
    }

    private func card(@ViewBuilder _ content: () -> some View, close: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 2, content: content)
            .padding(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topTrailing) {
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(MB.Colors.textSecondary).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Close").accessibilityIdentifier("close-offer")
            }
            .background { RoundedRectangle(cornerRadius: MB.Radius.photo, style: .continuous).strokeBorder(MB.Colors.buttonOutline, lineWidth: MB.Size.outline) }
            .accessibilityElement(children: .contain)
    }
}

/// For somebody who let Milebook see only some photos.
struct MorePhotosButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button("Pick more photos for Milebook") {
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first, var top = scene.keyWindow?.rootViewController else { return }
            while let next = top.presentedViewController { top = next }
            PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: top) { _ in Task { @MainActor in await model.photos.look() } }
        }
        .buttonStyle(.link)
    }
}
