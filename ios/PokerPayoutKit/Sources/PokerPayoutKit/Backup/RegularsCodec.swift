// Ports core/domain/players/RegularsCodec.kt: the regulars as JSON, for backups.

/// The regulars (PP-110) as JSON: the names the Bank has used, `[{"name": "Dana", "seen": "2026-10-05"}]`,
/// and the merges made in History, `[{"from": "Mike R.", "into": "Mike"}]`. Reading never throws: an
/// entry that can't be read is left out and counted. Unknown fields are ignored.
public enum RegularsCodec {
    public struct Read<T: Sendable>: Sendable {
        public var items: [T]
        public var skipped: Int
    }

    public static func encodePlayers(_ players: [KnownPlayer]) -> JSONValue {
        .array(players.map { .object([("name", .string($0.name)), ("seen", .string($0.lastSeen.description))]) })
    }

    public static func encodeMerges(_ merges: PlayerMerges) -> JSONValue {
        .array(merges.all.map { .object([("from", .string($0.from)), ("into", .string($0.into))]) })
    }

    public static func decodePlayers(_ array: [JSONValue]) -> Read<KnownPlayer> {
        read(array) { entry in
            guard let raw = entry["name"]?.stringValue, let seen = entry["seen"]?.stringValue.flatMap(CalendarDay.init) else { return nil }
            let name = PlayerNames.clean(raw)
            return PlayerNames.isPlaceholder(name) ? nil : KnownPlayer(name: name, lastSeen: seen)
        }
    }

    public static func decodeMerges(_ array: [JSONValue]) -> Read<Merge> {
        read(array) { entry in
            let from = (entry["from"]?.stringValue ?? "").trimmingCharacters(in: .whitespaces)
            let into = (entry["into"]?.stringValue ?? "").trimmingCharacters(in: .whitespaces)
            return from.isEmpty || into.isEmpty ? nil : Merge(from: from, into: into)
        }
    }

    private static func read<T>(_ array: [JSONValue], _ entry: (JSONValue) -> T?) -> Read<T> {
        let items = array.compactMap { $0.objectPairs != nil ? entry($0) : nil }
        return Read(items: items, skipped: array.count - items.count)
    }
}
