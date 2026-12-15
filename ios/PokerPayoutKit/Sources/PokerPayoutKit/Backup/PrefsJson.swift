// Ports core/backup/PrefsJson.kt: Android settings values with their types.

/// A SharedPreferences value, with its type, so it goes back exactly as it was saved.
public enum PrefValue: Equatable, Sendable {
    case string(String)
    case int(Int32)
    case long(Int64)
    case float(Float)
    case boolean(Bool)
    case strings(Set<String>)

    /// Any whole number, as Android's typed getters read it.
    public var integer: Int64? {
        switch self {
        case let .int(value): Int64(value)
        case let .long(value): value
        default: nil
        }
    }

    public var string: String? { if case let .string(text) = self { text } else { nil } }
    public var boolean: Bool? { if case let .boolean(value) = self { value } else { nil } }
    public var float: Float? { if case let .float(value) = self { value } else { nil } }
}

/// A settings file's values as JSON, each with its type: `{"player_count": {"int": 9}, "buy_in_cents":
/// {"long": 4000}, "volume": {"float": 0.8}, "is_muted": {"boolean": false}, "break_message": {"string":
/// "Last rebuy"}}`; a set of strings is `{"strings": ["a", "b"]}`. Reading is strict about the types it
/// knows (an "int" that isn't a whole number in range makes the file damaged) and skips a value of a type
/// it doesn't know, so a later version could add one.
public enum PrefsJson {
    /// `values` as one JSON object, keys in order.
    public static func encode(_ values: [String: PrefValue]) -> JSONValue {
        .object(values.keys.sorted().compactMap { key in typed(values[key]!).map { (key, $0) } })
    }

    /// The values in `json`; throws `BackupProblem.damaged` for a value that isn't what its type says.
    public static func decode(_ json: JSONValue) throws -> [String: PrefValue] {
        guard let pairs = json.objectPairs else { throw BackupProblem.damaged }
        var values: [String: PrefValue] = [:]
        for (key, element) in pairs {
            guard let typed = element.objectPairs, typed.count == 1 else { throw BackupProblem.damaged }
            if let value = try read(typed[0].0, typed[0].1) { values[key] = value }
        }
        return values
    }

    private static func typed(_ value: PrefValue) -> JSONValue? {
        switch value {
        case let .string(text): .object([("string", .string(text))])
        case let .int(number): .object([("int", .integer(Int64(number)))])
        case let .long(number): .object([("long", .integer(number))])
        case let .float(number): number.isFinite ? .object([("float", .number(Double("\(number)") ?? Double(number)))]) : nil
        case let .boolean(flag): .object([("boolean", .bool(flag))])
        case let .strings(items): .object([("strings", .array(items.sorted().map(JSONValue.string)))])
        }
    }

    private static func read(_ type: String, _ value: JSONValue) throws -> PrefValue? {
        switch type {
        case "string":
            guard let text = value.stringValue else { throw BackupProblem.damaged }
            return .string(text)
        case "int":
            guard let number = value.integerValue, let int = Int32(exactly: number) else { throw BackupProblem.damaged }
            return .int(int)
        case "long":
            guard let number = value.integerValue else { throw BackupProblem.damaged }
            return .long(number)
        case "float":
            guard let number = value.doubleValue, Float(number).isFinite else { throw BackupProblem.damaged }
            return .float(Float(number))
        case "boolean":
            guard case let .bool(flag) = value else { throw BackupProblem.damaged }
            return .boolean(flag)
        case "strings":
            guard let items = value.arrayValue else { throw BackupProblem.damaged }
            return .strings(Set(try items.map { item in
                guard let text = item.stringValue else { throw BackupProblem.damaged }
                return text
            }))
        default:
            return nil // a type from a later version: skipped
        }
    }
}
