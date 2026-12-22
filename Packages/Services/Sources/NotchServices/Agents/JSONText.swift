import Foundation

/// JSON that keeps the order of its keys and the exact spelling of its values, so changing one part of
/// someone's settings file leaves the rest as it was.
nonisolated indirect enum JSONText: Equatable, Sendable {
    struct Member: Equatable, Sendable { let key: String; var value: JSONText }
    case object([Member])
    case array([JSONText])
    /// A string with its quotes, a number, true, false or null, as written.
    case literal(String)

    init(_ data: Data) throws {
        // Foundation decides what is valid. The reader below only has to find its way through that.
        _ = try JSONSerialization.jsonObject(with: data)
        var reader = Reader(bytes: Array(data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data))
        self = try reader.value()
    }

    static func string(_ text: String) -> JSONText {
        let data = (try? JSONSerialization.data(withJSONObject: text, options: [.fragmentsAllowed, .withoutEscapingSlashes])) ?? Data()
        return .literal(String(decoding: data, as: UTF8.self))
    }

    var text: String? {
        guard case .literal(let raw) = self else { return nil }
        return (try? JSONSerialization.jsonObject(with: Data(raw.utf8), options: .fragmentsAllowed)) as? String
    }

    subscript(key: String) -> JSONText? {
        get {
            guard case .object(let members) = self else { return nil }
            return members.last { $0.key == key }?.value
        }
        set {
            guard case .object(var members) = self else { return }
            if let index = members.lastIndex(where: { $0.key == key }) {
                if let newValue { members[index].value = newValue } else { members.remove(at: index) }
            } else if let newValue {
                members.append(Member(key: key, value: newValue))
            }
            self = .object(members)
        }
    }

    func written(indent: String = "  ", level: Int = 0) -> String {
        let inner = "\n" + String(repeating: indent, count: level + 1), end = "\n" + String(repeating: indent, count: level)
        switch self {
        case .literal(let raw): return raw
        case .array(let items):
            return items.isEmpty ? "[]" : "[" + items.map { inner + $0.written(indent: indent, level: level + 1) }.joined(separator: ",") + end + "]"
        case .object(let members):
            return members.isEmpty ? "{}" : "{" + members.map { member in
                inner + Self.string(member.key).written() + ": " + member.value.written(indent: indent, level: level + 1)
            }.joined(separator: ",") + end + "}"
        }
    }

    private struct Reader {
        let bytes: [UInt8]
        var at = 0

        mutating func value() throws -> JSONText {
            switch try next() {
            case UInt8(ascii: "{"):
                at += 1
                var members: [Member] = []
                while try next() != UInt8(ascii: "}") {
                    let raw = JSONText.literal(try string())
                    guard let key = raw.text, try next() == UInt8(ascii: ":") else { throw CocoaError(.propertyListReadCorrupt) }
                    at += 1
                    members.append(Member(key: key, value: try value()))
                    if try next() == UInt8(ascii: ",") { at += 1 }
                }
                at += 1
                return .object(members)
            case UInt8(ascii: "["):
                at += 1
                var items: [JSONText] = []
                while try next() != UInt8(ascii: "]") {
                    items.append(try value())
                    if try next() == UInt8(ascii: ",") { at += 1 }
                }
                at += 1
                return .array(items)
            case UInt8(ascii: "\""): return .literal(try string())
            default:
                let start = at
                while at < bytes.count, !" \t\r\n,]}".utf8.contains(bytes[at]) { at += 1 }
                guard at > start else { throw CocoaError(.propertyListReadCorrupt) }
                return .literal(String(decoding: bytes[start..<at], as: UTF8.self))
            }
        }

        mutating func next() throws -> UInt8 {
            while at < bytes.count, " \t\r\n".utf8.contains(bytes[at]) { at += 1 }
            guard at < bytes.count else { throw CocoaError(.propertyListReadCorrupt) }
            return bytes[at]
        }

        mutating func string() throws -> String {
            guard try next() == UInt8(ascii: "\"") else { throw CocoaError(.propertyListReadCorrupt) }
            let start = at
            at += 1
            while at < bytes.count, bytes[at] != UInt8(ascii: "\"") { at += bytes[at] == UInt8(ascii: "\\") ? 2 : 1 }
            guard at < bytes.count else { throw CocoaError(.propertyListReadCorrupt) }
            at += 1
            return String(decoding: bytes[start..<at], as: UTF8.self)
        }
    }
}
