import Foundation

/// One JSON file: `{ "version": n, "payload": … }`. Written atomically and readable only by
/// this account. A file it cannot understand is set aside under a new name, never overwritten.
public nonisolated struct VersionedStore<Payload: Codable & Sendable>: Sendable {
    /// Turns the payload of one version into the payload of the next.
    public typealias Migration = @Sendable (Any) throws -> Any

    public enum Loaded: Sendable {
        case nothing
        case payload(Payload)
        /// The file could not be used. It is kept at this place.
        case setAside(URL)

        public var value: Payload? {
            if case .payload(let payload) = self { payload } else { nil }
        }
    }

    public let url: URL
    let version: Int
    let migrations: [Int: Migration]

    /// - Parameter migrations: keyed by the version they start from.
    public init(name: String, in folder: URL, version: Int, migrations: [Int: Migration] = [:]) {
        url = folder.appending(path: name + ".json")
        self.version = version
        self.migrations = migrations
    }

    /// Throws only when the file exists and cannot be read at all, for example without access.
    public func load() throws -> Loaded {
        guard FileManager.default.fileExists(atPath: url.path) else { return .nothing }
        let data = try Data(contentsOf: url)
        do {
            guard let file = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  var found = file["version"] as? Int, var payload = file["payload"], found <= version
            else { throw CocoaError(.coderReadCorrupt) }
            while found < version {
                guard let migrate = migrations[found] else { throw CocoaError(.coderReadCorrupt) }
                payload = try migrate(payload)
                found += 1
            }
            let raw = try JSONSerialization.data(withJSONObject: payload, options: .fragmentsAllowed)
            return .payload(try JSONDecoder().decode(Payload.self, from: raw))
        } catch {
            return .setAside(try setAside())
        }
    }

    public func save(_ payload: Payload) throws {
        let files = FileManager.default
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                  attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(File(version: version, payload: payload))
        try data.write(to: url, options: .atomic)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private struct File: Encodable {
        let version: Int
        let payload: Payload
    }

    private func setAside() throws -> URL {
        let folder = url.deletingLastPathComponent()
        let name = url.deletingPathExtension().lastPathComponent
        var number = 1
        var target: URL
        repeat {
            target = folder.appending(path: "\(name).unreadable-\(number).json")
            number += 1
        } while FileManager.default.fileExists(atPath: target.path)
        try FileManager.default.moveItem(at: url, to: target)
        return target
    }
}
