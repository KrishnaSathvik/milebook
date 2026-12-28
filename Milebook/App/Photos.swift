import CoreLocation
import ImageIO
import MilebookCore
import Photos
import SwiftUI
import UIKit

/// Photos the person added to trips and the journal. Small copies in the app's own folder: the photo library is never changed.
enum PhotoFiles {
    private static let kept: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 40
        return c
    }()

    /// Keeps a copy and returns its name.
    static func save(_ data: Data) -> String? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 2200, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
              // Written from the pixels alone, so the copy has no location and no camera data in it.
              let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.85) else { return nil }
        let name = UUID().uuidString + ".jpg"
        do {
            try FileManager.default.createDirectory(at: Folder.photos, withIntermediateDirectories: true)
            try jpeg.write(to: Folder.photos.appending(path: name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return name
        } catch { return nil }
    }

    static func image(_ name: String) -> UIImage? {
        if let known = kept.object(forKey: name as NSString) { return known }
        guard let image = name.hasPrefix("example-") ? UIImage(named: asset(name)) : UIImage(contentsOfFile: Folder.photos.appending(path: name).path) else { return nil }
        kept.setObject(image, forKey: name as NSString)
        return image
    }

    /// The example names its photos; the pictures themselves are in the asset catalog.
    private static func asset(_ name: String) -> String { name.split(separator: "-").map(\.capitalized).joined() }

    static func delete(_ name: String?) {
        guard let name, !name.hasPrefix("example-"), !name.contains("/") else { return }
        try? FileManager.default.removeItem(at: Folder.photos.appending(path: name))
    }

    static func all(_ names: Set<String>) -> [String: Data] {
        var result: [String: Data] = [:]
        for n in names where !n.hasPrefix("example-") { result[n] = try? Data(contentsOf: Folder.photos.appending(path: n)) }
        return result
    }

    static func restore(_ photos: [String: Data]) {
        try? FileManager.default.createDirectory(at: Folder.photos, withIntermediateDirectories: true)
        for (name, data) in photos where !name.contains("/") && !name.contains("..") { try? data.write(to: Folder.photos.appending(path: name), options: .atomic) }
    }
}

/// A photo that fills its space.
struct TravelPhoto: View {
    let name: String

    var body: some View {
        GeometryReader { space in
            if let image = PhotoFiles.image(name) {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: space.size.width, height: space.size.height).clipped()
            } else {
                MB.Colors.fill.overlay { Image(systemName: "photo").font(.system(size: 26)).foregroundStyle(MB.Colors.textSecondary) }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Reads where and when photos were taken. The pictures themselves are not opened.
enum PhotoPlaces {
    static var status: PHAuthorizationStatus { PHPhotoLibrary.authorizationStatus(for: .readWrite) }

    static func ask() async -> Bool {
        let answer = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return answer == .authorized || answer == .limited
    }

    /// Photos taken close together, in place and in time, are one visit.
    static func read() async -> RawHistory {
        await Task.detached(priority: .userInitiated) {
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
            var raw = RawHistory(), group: (start: Date, end: Date, at: Coordinate)?
            func close() {
                guard let g = group else { return }
                // One photo says that you were there, not that you only drove past.
                raw.visits.append(RawVisit(start: g.start, end: g.end.timeIntervalSince(g.start) < 1800 ? g.start : g.end, coordinate: g.at))
                group = nil
            }
            PHAsset.fetchAssets(with: options).enumerateObjects { asset, _, _ in
                guard let date = asset.creationDate, let c = asset.location?.coordinate, asset.sourceType == .typeUserLibrary else { return }
                let at = Coordinate(c.latitude, c.longitude)
                guard at.isUsable else { return }
                if let g = group, Geo.quickDistance(g.at, at) < 400, date.timeIntervalSince(g.end) < 6 * 3600 { group!.end = date } else {
                    close()
                    group = (date, date, at)
                }
            }
            close()
            return raw
        }.value
    }

    /// Photos of one day, for the timeline. Only asked for when access was given before.
    static func names(from start: Date, to end: Date) async -> [(id: String, date: Date)] {
        guard status == .authorized || status == .limited else { return [] }
        return await Task.detached {
            let options = PHFetchOptions()
            options.predicate = NSPredicate(format: "creationDate >= %@ AND creationDate < %@ AND mediaType = %d", start as NSDate, end as NSDate, PHAssetMediaType.image.rawValue)
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
            var result: [(String, Date)] = []
            PHAsset.fetchAssets(with: options).enumerateObjects { a, _, stop in
                if !a.mediaSubtypes.contains(.photoScreenshot), let d = a.creationDate { result.append((a.localIdentifier, d)) }
                if result.count >= 60 { stop.pointee = true }
            }
            return result.map { (id: $0.0, date: $0.1) }
        }.value
    }

    static func picture(_ id: String, points: CGFloat) async -> UIImage? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        let scale = await UIScreen.main.scale
        return await withCheckedContinuation { done in
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: points * scale, height: points * scale), contentMode: .aspectFill, options: options) { image, _ in done.resume(returning: image) }
        }
    }
}
