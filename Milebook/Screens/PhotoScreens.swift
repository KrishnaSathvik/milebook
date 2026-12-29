import MilebookCore
import PhotosUI
import SwiftUI

/// Chooses the photo of a trip: one from its days, any other one, or none.
struct TripPhotoSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let tripID: UUID
    /// The photo it has now.
    let photo: String?
    /// Gets the name of the new photo, or nil when the trip should show its map.
    let done: (String?) -> Void
    @State private var photos: [FoundPhoto]?
    @State private var chosen: PhotosPickerItem?
    /// The photo that is on its way, from the phone or from iCloud.
    @State private var loading: String?
    @State private var failed = false

    var body: some View {
        VStack(spacing: 0) {
            SheetTop(title: "Trip photo")
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if model.photos.isOn { fromTrip } else { ask }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, MB.Spacing.margin)
            }
            if photo != nil {
                Button("Show the map instead") { finish(nil) }.buttonStyle(.link).accessibilityIdentifier("remove-photo").padding(.bottom, 10)
            }
        }
        .milebookSheet()
        .presentationDetents(model.photos.isOn ? [.large] : [.medium, .large])
        .disabled(loading != nil)
        .overlay { if loading == "" { ProgressView().controlSize(.large) } }
        .task(id: model.photos.isOn ? model.photos.found : -1) { await read() }
        .onChange(of: chosen) { _, item in
            guard let item else { return }
            loading = ""
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                use(data)
            }
        }
        .alert("That photo could not be opened", isPresented: $failed) { Button("OK", role: .cancel) {} } message: { Text("It may still be in iCloud. Check your connection and try again, or choose another one.") }
    }

    /// Without access: choosing one by hand comes first, and works without asking for anything.
    private var ask: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Choose any photo. Milebook sees only the one you pick.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.bottom, 14)
            PhotosPicker(selection: $chosen, matching: .images) { Text("Choose a photo") }.buttonStyle(.main).accessibilityIdentifier("choose-photo")
            Text("Or let Milebook find them").mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary).padding(.top, 28)
            Text("It looks at when and where your photos were taken and puts one on each trip. Your photos stay on this iPhone.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.top, 2).padding(.bottom, 14)
            UsePhotosButton(style: .outline)
        }
        .padding(.top, 2)
    }

    @ViewBuilder private var fromTrip: some View {
        PhotosPicker(selection: $chosen, matching: .images) { Text("Choose from all photos") }.buttonStyle(.outline).accessibilityIdentifier("choose-photo").padding(.bottom, 18)
        if let photos {
            if photos.isEmpty {
                Text(model.photos.isLimited ? "None of the photos you picked for Milebook are from this trip." : "You have no photos from the days of this trip.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            } else {
                Text("From this trip").mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary).padding(.bottom, 10)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(photos) { p in
                        Button { pick(p) } label: {
                            Color.clear.aspectRatio(1, contentMode: .fit).overlay { LibraryPhoto(id: p.id, points: 130) }
                                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.tag, style: .continuous))
                                .overlay { if loading == p.id { ProgressView().tint(.white).padding(10).background(.black.opacity(0.5), in: Circle()) } }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Photo from \(p.date.formatted(date: .abbreviated, time: .shortened))")
                        .accessibilityIdentifier("trip-photo-\(photos.firstIndex(of: p) ?? 0)")
                    }
                }
            }
            if model.photos.isLimited { MorePhotosButton().padding(.top, 6) }
        } else { ProgressView().frame(maxWidth: .infinity, minHeight: 120) }
    }

    private func read() async {
        guard model.photos.isOn, let span = model.atlas.detail(tripID)?.span else { photos = []; return }
        photos = await Task.detached { PhotoPlaces.photos(from: span.start, to: span.end) }.value
    }

    private func pick(_ p: FoundPhoto) {
        loading = p.id
        Task { use(await PhotoPlaces.data(p.id)) }
    }

    private func use(_ data: Data?) {
        (loading, chosen) = (nil, nil)
        if let data, let name = PhotoFiles.save(data) { finish(name) } else { failed = true }
    }

    private func finish(_ name: String?) {
        done(name)
        dismiss()
    }
}

extension AppModel {
    /// A photo that the person chose, or none. From then on Milebook leaves it alone.
    func setCover(_ name: String?, of id: UUID) {
        guard var trip = atlas.trip(id) else { return }
        let old = trip.coverPhoto
        (trip.coverPhoto, trip.coverChoice) = (name, .byHand)
        let changed = trip
        Task {
            await change { try $0.save(trips: [changed]) }
            if old != name { PhotoFiles.delete(old) }
        }
    }
}

/// A photo out of the person's own library.
struct LibraryPhoto: View {
    let id: String
    var points: CGFloat = 110
    @State private var image: UIImage?

    var body: some View {
        MB.Colors.fill.overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } }.clipped()
            .task(id: id) { image = await PhotoPlaces.picture(id, points: points) }
    }
}

/// The photos of a day in a row. A tap opens them.
struct PhotoStrip: View {
    let photos: [FoundPhoto]
    @State private var opened: FoundPhoto?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 8) {
                ForEach(photos) { p in
                    Button { opened = p } label: {
                        LibraryPhoto(id: p.id, points: 130).frame(width: photos.count < 3 ? 156 : 116, height: 116).clipShape(RoundedRectangle(cornerRadius: MB.Radius.button, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Photo \((photos.firstIndex(of: p) ?? 0) + 1) of \(photos.count)")
                    .accessibilityIdentifier("day-photo-\(photos.firstIndex(of: p) ?? 0)")
                }
            }
            .padding(.horizontal, 18)
        }
        .frame(height: 116)
        .padding(.horizontal, -18)
        .fullScreenCover(item: $opened) { PhotoPages(photos: photos, shown: $0.id) }
    }
}

/// One photo after the other, over the whole screen.
private struct PhotoPages: View {
    @Environment(\.dismiss) private var dismiss
    let photos: [FoundPhoto]
    @State var shown: String

    var body: some View {
        TabView(selection: $shown) {
            ForEach(photos) { p in WholePhoto(id: p.id).tag(p.id) }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .background(.black)
        .ignoresSafeArea()
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: { RoundIcon(symbol: "xmark", overPhoto: true) }.buttonStyle(.plain).padding(.trailing, 13).accessibilityLabel("Close").accessibilityIdentifier("close-photo")
        }
        .preferredColorScheme(.dark)
    }

    private struct WholePhoto: View {
        let id: String
        @State private var image: UIImage?
        @State private var isMissing = false

        var body: some View {
            ZStack {
                if let image { Image(uiImage: image).resizable().scaledToFit() }
                else if isMissing { Text("This photo is still in iCloud. Check your connection and try again.").mbType(.secondary).foregroundStyle(.white).multilineTextAlignment(.center).padding(40) }
                else { ProgressView().tint(.white) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task {
                image = await PhotoPlaces.picture(id, points: 900, fills: false)
                isMissing = image == nil
            }
        }
    }
}
