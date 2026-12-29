import MilebookCore
import SwiftUI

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
