import CoreGraphics
import Foundation
import ImageIO
import MapLibre
import MilebookCore
import Observation
import UniformTypeIdentifiers

/// Gives the map its relief. The map asks for pictures at an address that does not exist on the internet,
/// this class answers on the phone, and only the raw elevation tiles come from outside.
final class ReliefTileProtocol: URLProtocol {
    static let host = "relief.invalid"
    private var work: Task<Void, Never>?

    static func template(_ look: Relief.Look) -> String { "https://\(host)/\(look.rawValue)/{z}/{x}/{y}.png" }

    /// Call once, before the first map appears.
    static func connectToMaps() {
        let configuration = URLSessionConfiguration.default
        configuration.protocolClasses = [ReliefTileProtocol.self]
        MLNNetworkConfiguration.sharedManager.sessionConfiguration = configuration
    }

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == host }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let (tile, look) = Self.parse(url) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        // URLProtocol is not Sendable, but its client may be called from any thread.
        nonisolated(unsafe) let this = self
        work = Task.detached(priority: .userInitiated) {
            do {
                let png = try await ReliefRenderer.picture(tile, look: look)
                try Task.checkCancellation()
                let answer = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
                    "Content-Type": "image/png", "Cache-Control": "max-age=31536000", "Content-Length": "\(png.count)",
                ])!
                this.client?.urlProtocol(this, didReceive: answer, cacheStoragePolicy: .notAllowed)
                this.client?.urlProtocol(this, didLoad: png)
                this.client?.urlProtocolDidFinishLoading(this)
            } catch is CancellationError {
            } catch {
                this.client?.urlProtocol(this, didFailWithError: error)
            }
        }
    }

    override func stopLoading() { work?.cancel() }

    private static func parse(_ url: URL) -> (Tile, Relief.Look)? {
        let parts = url.deletingPathExtension().pathComponents.dropFirst()
        guard parts.count == 4, let look = Relief.Look(rawValue: parts[1]),
              let z = Int(parts[2]), let x = Int(parts[3]), let y = Int(parts[4]) else { return nil }
        return (Tile(z: z, x: x, y: y), look)
    }
}

enum ReliefRenderer {
    static func picture(_ tile: Tile, look: Relief.Look) async throws -> Data {
        let elevation = try await elevationWithMargin(tile)
        try Task.checkCancellation()
        let pixels = Relief.shade(elevation: elevation, lakes: Lakes.mask(tile), zoom: tile.z, latitude: tile.middleLatitude, look: look)
        return try png(pixels, side: Relief.pictureSize)
    }

    /// The tile and a strip of each neighbour, so that the shading has no seams.
    private static func elevationWithMargin(_ tile: Tile) async throws -> [Float] {
        let size = Relief.tileSize, margin = Relief.margin, side = size + 2 * margin
        var tiles: [Int: [Float]] = [:]
        try await withThrowingTaskGroup(of: (Int, [Float]?).self) { group in
            for dy in -1...1 {
                for dx in -1...1 {
                    guard let near = tile.neighbor(dx, dy) else { continue }
                    let key = (dy + 1) * 3 + dx + 1
                    group.addTask {
                        if dx == 0 && dy == 0 { return (key, try await ElevationTiles.shared.meters(near)) }
                        return (key, try? await ElevationTiles.shared.meters(near))
                    }
                }
            }
            for try await (key, meters) in group { tiles[key] = meters }
        }
        guard let middle = tiles[4] else { throw URLError(.cannotDecodeContentData) }
        var result = [Float](repeating: 0, count: side * side)
        for y in 0..<side {
            let ty = y - margin, row = ty < 0 ? 0 : (ty >= size ? 2 : 1)
            for x in 0..<side {
                let tx = x - margin, column = tx < 0 ? 0 : (tx >= size ? 2 : 1)
                if let t = tiles[row * 3 + column] {
                    result[y * side + x] = t[((ty + size) % size) * size + (tx + size) % size]
                } else {
                    // No neighbour: carry on with the nearest edge.
                    result[y * side + x] = middle[min(max(ty, 0), size - 1) * size + min(max(tx, 0), size - 1)]
                }
            }
        }
        return result
    }

    private static func png(_ pixels: [UInt8], side: Int) throws -> Data {
        let data = NSMutableData()
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { throw URLError(.cannotDecodeContentData) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw URLError(.cannotDecodeContentData) }
        return data as Data
    }
}

/// Whether the last square of land that was asked for could not be loaded.
@MainActor @Observable final class MapGaps {
    static let shared = MapGaps()
    private(set) var isOpen = false

    func set(_ open: Bool) { if isOpen != open { isOpen = open } }
}

/// Open elevation data, one square at a time. Each square is kept on the phone after the first time,
/// so a trip you have looked at once also has its map without a connection.
actor ElevationTiles {
    static let shared = ElevationTiles()

    private let folder: URL
    private let session: URLSession
    private var loading: [Tile: Task<[Float], Error>] = [:]
    private var recent: [(Tile, [Float])] = []

    init() {
        var folder = Folder.elevation
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // It can always be downloaded again, so it stays out of the phone's backup.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        self.folder = folder

        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpMaximumConnectionsPerHost = 6
        configuration.timeoutIntervalForRequest = 20
        configuration.httpCookieStorage = nil
        session = URLSession(configuration: configuration)
    }

    func meters(_ tile: Tile) async throws -> [Float] {
        if let index = recent.firstIndex(where: { $0.0 == tile }) { return recent[index].1 }
        if let task = loading[tile] { return try await task.value }
        let file = folder.appending(path: "\(tile.z)-\(tile.x)-\(tile.y).png")
        let task = Task.detached { [session] in
            if let saved = try? Data(contentsOf: file), let meters = Self.decode(saved) { return meters }
            guard AppSettings.shared.loadsMaps else { await MapGaps.shared.set(true); throw URLError(.dataNotAllowed) }
            // Terrain Tiles on AWS: open data, no account and no key.
            let url = URL(string: "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/\(tile.z)/\(tile.x)/\(tile.y).png")!
            let data: Data, response: URLResponse
            do { (data, response) = try await session.data(from: url) } catch {
                if (error as? URLError)?.code != .cancelled { await MapGaps.shared.set(true) }
                throw error
            }
            await MapGaps.shared.set(false)
            guard (response as? HTTPURLResponse)?.statusCode == 200, let meters = Self.decode(data) else {
                throw URLError(.badServerResponse)
            }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
            return meters
        }
        loading[tile] = task
        defer { loading[tile] = nil }
        let meters = try await task.value
        recent.append((tile, meters))
        if recent.count > 60 { recent.removeFirst(recent.count - 60) }
        return meters
    }

    private static func decode(_ data: Data) -> [Float]? {
        let size = Relief.tileSize
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              image.width == size, image.height == size else { return nil }
        // Drawn in the picture's own color space, so the numbers in it are not changed.
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let space = image.colorSpace?.model == .rgb ? image.colorSpace! : CGColorSpaceCreateDeviceRGB()
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: size, height: size, bitsPerComponent: 8,
                                          bytesPerRow: size * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
            return true
        }
        guard drawn else { return nil }
        return (0..<size * size).map {
            Relief.meters(red: pixels[$0 * 4], green: pixels[$0 * 4 + 1], blue: pixels[$0 * 4 + 2])
        }
    }
}
