import Foundation
import ImageIO

/// Copied images, one file each, readable only by this account. All of them belong to the app.
nonisolated struct ImageFiles: Sendable {
    let folder: URL
    private static let queue = DispatchQueue(label: "clipboard.images", qos: .utility)

    func url(_ id: UUID) -> URL { folder.appending(path: id.uuidString) }

    /// In order, so a delete never overtakes the save before it.
    func save(_ data: Data, for id: UUID) {
        Self.queue.async {
            let disk = FileManager.default
            try? disk.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            guard !disk.fileExists(atPath: url(id).path) else { return }
            try? data.write(to: url(id), options: .atomic)
            try? disk.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url(id).path)
        }
    }

    func load(_ id: UUID) -> Data? { Self.queue.sync { try? Data(contentsOf: url(id)) } }

    func delete(_ ids: some Collection<UUID>) {
        guard !ids.isEmpty else { return }
        let urls = ids.map(url)
        Self.queue.async { for url in urls { try? FileManager.default.removeItem(at: url) } }
    }

    func keepOnly(_ ids: Set<UUID>) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        delete(names.compactMap(UUID.init).filter { !ids.contains($0) })
    }

    @concurrent func thumbnail(_ id: UUID, side: Int) async -> CGImage? {
        let source = Self.queue.sync { CGImageSourceCreateWithURL(url(id) as CFURL, nil) }
        return source.flatMap {
            CGImageSourceCreateThumbnailAtIndex($0, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: side,
            ] as CFDictionary)
        }
    }
}
