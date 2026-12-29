import MilebookCore
import MilebookStore
import Observation
import Photos
import SwiftUI
import Vision

/// Puts the person's own photos on their trips and days, once they ask for it. Nothing is read before that,
/// and a photo or an empty cover that they chose themselves is never changed.
@MainActor @Observable final class MyPhotos {
    /// What the iPhone allows. Only looked at for people who want this: the first look can take a moment.
    private(set) var access = PHAuthorizationStatus.notDetermined
    private(set) var isLooking = false
    /// They turned it on a moment ago, so say what came of it.
    var justTurnedOn = false
    /// How many trips got a photo since then.
    private(set) var found = 0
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
        (justTurnedOn, found, tried) = (true, 0, [:])
        await fill()
        return true
    }

    /// The photos Milebook picked go away. The ones they added themselves stay.
    func turnOff() async {
        AppSettings.shared.usesPhotos = false
        await clear()
    }

    /// When Milebook comes to the front: access may have changed in Settings, and new photos may be there.
    func check() async {
        guard AppSettings.shared.usesPhotos else { return }
        access = await Task.detached { PhotoPlaces.status }.value
        if access == .denied || access == .restricted { await clear() } else { tried = [:]; await fill() }
    }

    /// They let Milebook see more photos.
    func look() async {
        (tried, found, justTurnedOn) = ([:], 0, true)
        await fill()
    }

    private func clear() async {
        (justTurnedOn, tried) = (false, [:])
        guard model?.atlas.trips.contains(where: { $0.coverChoice == .automatic }) == true else { return }
        let names = await model?.change { try $0.removeFoundCovers() } ?? []
        names.forEach { PhotoFiles.delete($0) }
    }

    /// Looks for a photo for every trip that has none and where the person has not decided.
    func fill() async {
        guard let model, isOn, !model.atlas.isExample else { return }
        guard !isLooking else { asksAgain = true; return }
        isLooking = true
        defer { isLooking = false }
        repeat {
            asksAgain = false
            let atlas = model.atlas, home = atlas.places.values.filter { $0.isPrivate || $0.kind == .home }.map(\.coordinate)
            let open = atlas.trips.filter { $0.coverChoice == .open && $0.coverPhoto == nil && tried[$0.id] != atlas.journeys(in: $0.id).count }
            var covers: [UUID: String] = [:]
            for trip in open {
                guard isOn else { break }
                let ids = atlas.journeys(in: trip.id).map(\.id)
                tried[trip.id] = ids.count
                if let name = await Self.cover(of: trip.id, ids, atlas, store: model.store, home: home) { covers[trip.id] = name }
                if covers.count >= 6 { await keep(covers); covers = [:] }
            }
            await keep(covers)
        } while asksAgain
    }

    private func keep(_ covers: [UUID: String]) async {
        guard !covers.isEmpty, let model else { return }
        let taken = isOn ? await model.change { try $0.addFound(covers: covers) } ?? [] : []
        for (trip, name) in covers where !taken.contains(trip) { PhotoFiles.delete(name) }
        found += taken.count
    }

    private nonisolated static func cover(of trip: UUID, _ journeys: [UUID], _ atlas: Atlas, store: TravelStore?, home: [Coordinate]) async -> String? {
        await Task.detached(priority: .utility) {
            guard let detail = atlas.detail(trip, routes: (try? store?.routes(of: journeys)) ?? [:]), let span = detail.span else { return nil }
            let best = CoverPicker.best(PhotoPlaces.photos(from: span.start, to: span.end), for: detail, home: home)
            for p in await PhotoLook.sorted(best) { if let data = await PhotoPlaces.data(p.id), let name = PhotoFiles.save(data) { return name } }
            return nil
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
        alert("Milebook may not see your photos", isPresented: isShown) {
            Button("Open Settings") { openSettings() }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("You can still add photos to your trips one at a time. To let Milebook find them for you, allow photos in Settings.")
        }
    }
}

/// Offers to use the person's photos, says why, and then says what came of it. Shown until they answer.
struct PhotoOffer: View {
    @Environment(AppModel.self) private var model
    enum Place { case trips, day(isEmpty: Bool), memories }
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
            if photos.isLooking {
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
        case .trips: "See your own photos on your trips"
        case .day: "See your photos from each day"
        case .memories: "Bring back your photos too"
        }
    }

    private var result: String? {
        let found = model.photos.found
        if case .day(let isEmpty) = place {
            return isEmpty ? model.photos.isLimited ? "None of the photos you picked are from this day." : "You have no photos from this day." : nil
        }
        if found == 1 { return "One trip has a photo of yours now. Open the trip to change it." }
        if found > 1 { return "\(found) trips have a photo of yours now. Open a trip to change it." }
        return model.photos.isLimited ? "None of the photos you picked are from a trip." : "Milebook found no photos from your trips. You can still add one to any trip."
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
