// Ports core/backup/BackupJson.kt: the backup file's envelope.
import Foundation

/// Why a file can't be read or written (Android's BackupProblem), each with a plain message.
public enum BackupProblem: String, Error, Sendable, CaseIterable {
    /// Not a Poker Payout file at all (a photo, another app's JSON).
    case notBackup
    /// A Poker Payout file that has been cut short or changed by hand.
    case damaged
    /// Written by a later version, in a layout this one can't read.
    case newer
    case tooBig
    /// Read fine, but holds nothing this version can put back (or not the kind asked for).
    case empty
    case cantRead
    case cantWrite

    public var message: String {
        switch self {
        case .notBackup: "This isn't a Poker Payout backup."
        case .damaged: "This backup is damaged and can't be read."
        case .newer: "This backup is from a newer Poker Payout. Update the app, then try again."
        case .tooBig: "This file is too big to be a backup."
        case .empty: "There's nothing in this file to restore."
        case .cantRead: "Couldn't open that file. Try again, or pick another."
        case .cantWrite: "Couldn't save the file there. Try another place."
        }
    }
}

/// When and by which version a file was written. Either can be missing from a file written by hand.
public struct BackupMeta: Equatable, Sendable {
    public var appVersion: String?
    public var created: Date?

    public init(appVersion: String?, created: Date?) {
        self.appVersion = appVersion
        self.created = created
    }
}

/// One section as it stands in a file: the version it was written at and its fields.
public struct RawSection: Equatable, Sendable {
    public var version: Int
    public var payload: JSONValue

    public init(version: Int, payload: JSONValue) {
        self.version = version
        self.payload = payload
    }
}

/// A file's header and sections, before any section has read its own.
public struct RawBackup: Equatable, Sendable {
    public var meta: BackupMeta
    public var sections: [String: RawSection]
}

/// The backup file (and a preset file, which is a backup with only its presets): UTF-8 JSON.
///
/// ```
/// { "format": "com.huntercoles.pokerpayout.backup", "schema": 1, "appVersion": "1.4.0",
///   "created": "2026-10-08T21:14:03Z", "sections": { "presets": { "version": 1, "presets": [...] }, ... } }
/// ```
/// `schema` only goes up for a change older versions can't read (a higher one is refused as newer).
/// Each section carries its own version; unknown fields and sections are ignored. Amounts are whole
/// cents, dates ISO 8601, settings typed values (`PrefsJson`).
public enum BackupJson {
    public static let format = "com.huntercoles.pokerpayout.backup"
    public static let schema = 1
    /// Far more than ten years of weekly nights; a bigger file isn't a backup.
    public static let maxBytes = 10 * 1024 * 1024
    /// The deepest a backup nests is about six; anything far deeper is damaged, not read.
    static let maxDepth = 32
    public static let versionKey = "version"

    /// The file for `sections` (key, the version it is written at, its fields), in that order.
    public static func write(_ meta: BackupMeta, _ sections: [(key: String, version: Int, payload: JSONValue)]) -> String {
        var header: [(String, JSONValue)] = [("format", .string(format)), ("schema", .integer(Int64(schema)))]
        if let version = meta.appVersion { header.append(("appVersion", .string(version))) }
        if let created = meta.created { header.append(("created", .string(Self.iso(created)))) }
        let body = sections.map { section -> (String, JSONValue) in
            (section.key, .object([(versionKey, .integer(Int64(section.version)))] + (section.payload.objectPairs ?? [])))
        }
        return JSONValue.object(header + [("sections", .object(body))]).pretty + "\n"
    }

    /// The header and sections of `text`; throws a `BackupProblem` when it isn't a backup this version reads.
    public static func read(_ text: String) throws -> RawBackup {
        if text.utf8.count > maxBytes { throw BackupProblem.tooBig }
        let trimmed = String(text.drop { $0 == "\u{FEFF}" || $0 == " " || $0 == "\n" || $0 == "\r" || $0 == "\t" })
        guard trimmed.hasPrefix("{") else { throw BackupProblem.notBackup }
        if depth(of: trimmed) > maxDepth { throw BackupProblem.damaged }
        // A file that starts like a backup but won't parse was cut short or edited: damaged
        guard let root = JSONValue.parse(trimmed) else { throw trimmed.contains(format) ? BackupProblem.damaged : BackupProblem.notBackup }
        guard root.objectPairs != nil else { throw BackupProblem.notBackup }
        guard root["format"]?.stringValue == format else { throw BackupProblem.notBackup }
        guard let schemaValue = root["schema"], schemaValue.stringValue == nil, let found = schemaValue.integerValue else { throw BackupProblem.damaged }
        if found > Int64(schema) { throw BackupProblem.newer }
        if found < 1 { throw BackupProblem.damaged }
        guard let sections = root["sections"]?.objectPairs else { throw BackupProblem.damaged }
        var read: [String: RawSection] = [:]
        for (key, section) in sections {
            guard let fields = section.objectPairs, let version = section[versionKey], version.stringValue == nil,
                  let number = version.integerValue, number >= 1 else { throw BackupProblem.damaged }
            read[key] = RawSection(version: Int(number), payload: .object(fields.filter { $0.0 != versionKey }))
        }
        let created = root["created"]?.stringValue.flatMap(Self.date)
        return RawBackup(meta: BackupMeta(appVersion: root["appVersion"]?.stringValue, created: created), sections: read)
    }

    /// "2026-10-08T21:14:03Z".
    static func iso(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    static func date(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = plain.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }

    /// How deeply `text`'s objects and arrays nest, outside strings, so a hostile file can't exhaust the stack.
    static func depth(of text: String) -> Int {
        var depth = 0, deepest = 0
        var inString = false, escaped = false
        for char in text.utf8 {
            if escaped { escaped = false; continue }
            if inString {
                if char == UInt8(ascii: "\\") { escaped = true } else if char == UInt8(ascii: "\"") { inString = false }
                continue
            }
            switch char {
            case UInt8(ascii: "\""): inString = true
            case UInt8(ascii: "{"), UInt8(ascii: "["): depth += 1; deepest = max(deepest, depth)
            case UInt8(ascii: "}"), UInt8(ascii: "]"): depth -= 1
            default: break
            }
        }
        return deepest
    }
}
