// The backup's JSON, kept in order (Android's kotlinx JsonElement), so the file this app writes opens
// with its format and schema as Android's does, indented the same way.
import Foundation

/// A JSON value. Objects keep their keys in the order they were made.
public indirect enum JSONValue: Equatable, Sendable {
    case object([(String, JSONValue)])
    case array([JSONValue])
    case string(String)
    case integer(Int64)
    case number(Double)
    case bool(Bool)
    case null

    public static func == (a: JSONValue, b: JSONValue) -> Bool {
        switch (a, b) {
        case let (.object(x), .object(y)): x.count == y.count && zip(x, y).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
        case let (.array(x), .array(y)): x == y
        case let (.string(x), .string(y)): x == y
        case let (.integer(x), .integer(y)): x == y
        case let (.number(x), .number(y)): x == y
        case let (.integer(x), .number(y)), let (.number(y), .integer(x)): Double(x) == y
        case let (.bool(x), .bool(y)): x == y
        case (.null, .null): true
        default: false
        }
    }

    /// An object's value for `key`.
    public subscript(key: String) -> JSONValue? {
        guard case let .object(pairs) = self else { return nil }
        return pairs.first { $0.0 == key }?.1
    }

    public var objectPairs: [(String, JSONValue)]? { if case let .object(pairs) = self { pairs } else { nil } }
    public var arrayValue: [JSONValue]? { if case let .array(items) = self { items } else { nil } }
    public var stringValue: String? { if case let .string(text) = self { text } else { nil } }

    /// A whole number (not a string): JSON's 9 or 9.0.
    public var integerValue: Int64? {
        switch self {
        case let .integer(value): value
        case let .number(value): value.rounded() == value && abs(value) < 9.2e18 ? Int64(value) : nil
        default: nil
        }
    }

    /// Any number (not a string).
    public var doubleValue: Double? {
        switch self {
        case let .integer(value): Double(value)
        case let .number(value): value
        default: nil
        }
    }

    // MARK: - Reading

    /// The value in `text`, or nil when it isn't JSON.
    public static func parse(_ text: String) -> JSONValue? {
        guard let object = try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed]) else { return nil }
        return from(object)
    }

    /// The value for something JSONSerialization read.
    public static func from(_ object: Any) -> JSONValue {
        switch object {
        case let dictionary as [String: Any]:
            return .object(dictionary.keys.sorted().map { ($0, from(dictionary[$0]!)) })
        case let array as [Any]:
            return .array(array.map(from))
        case let text as String:
            return .string(text)
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return .bool(number.boolValue) }
            let type = String(cString: number.objCType)
            if ["c", "s", "i", "l", "q", "C", "S", "I", "L", "Q"].contains(type) { return .integer(number.int64Value) }
            return .number(number.doubleValue)
        default:
            return .null
        }
    }

    // MARK: - Writing

    /// Compact, as an item's own text (a preset or a night as its codec writes it).
    public var compact: String { write(indent: nil, level: 0) }

    /// Indented two spaces, as Android's prettyPrint writes a backup.
    public var pretty: String { write(indent: "  ", level: 0) }

    private func write(indent: String?, level: Int) -> String {
        let pad = indent.map { String(repeating: $0, count: level + 1) } ?? ""
        let close = indent.map { String(repeating: $0, count: level) } ?? ""
        let newline = indent == nil ? "" : "\n"
        let colon = indent == nil ? ":" : ": "
        switch self {
        case let .object(pairs):
            if pairs.isEmpty { return "{}" }
            let body = pairs.map { "\(pad)\(Self.quote($0.0))\(colon)\($0.1.write(indent: indent, level: level + 1))" }
            return "{\(newline)\(body.joined(separator: ",\(newline)"))\(newline)\(close)}"
        case let .array(items):
            if items.isEmpty { return "[]" }
            let body = items.map { "\(pad)\($0.write(indent: indent, level: level + 1))" }
            return "[\(newline)\(body.joined(separator: ",\(newline)"))\(newline)\(close)]"
        case let .string(text): return Self.quote(text)
        case let .integer(value): return String(value)
        case let .number(value):
            if value.isFinite, value.rounded() == value, abs(value) < 1e15 { return String(format: "%.1f", value) }
            return value.isFinite ? "\(value)" : "null"
        case let .bool(value): return value ? "true" : "false"
        case .null: return "null"
        }
    }

    static func quote(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            default:
                if scalar.value < 0x20 { out += String(format: "\\u%04x", scalar.value) } else { out.unicodeScalars.append(scalar) }
            }
        }
        return out + "\""
    }
}
