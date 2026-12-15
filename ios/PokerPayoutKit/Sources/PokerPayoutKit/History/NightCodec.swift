// Ports core/domain/history/NightCodec.kt: a saved night as text, one JSON object in format 1, the same
// keys Android writes, so nights move between the two apps (and their backups).
import Foundation

/// A saved night as text (PP-037): one JSON object, versioned by `formatKey`, as presets are.
///
/// Reading is strict and never throws: a night that isn't valid JSON, has another format number, lacks a
/// field or has one out of range (a date that isn't one, a negative amount, places that aren't 1 to the
/// number of players) comes back as nil, and the store skips it. Unknown fields are ignored, so a later
/// version can add fields under the same format number. The keys are the saved format: never rename one.
public enum NightCodec {
    public static let formatKey = "format"
    /// The format written. A change that older readers can't read takes the next number.
    public static let format = 1

    public static func encode(_ night: SavedNight) -> String {
        var json: [String: Any] = [
            formatKey: format, id: night.id, date: night.date.description, pool: night.prizePoolCents,
            players: night.players.map(player),
        ]
        if let name = night.structureName { json[structure] = name }
        // PP-145: only a night with a house rake has one, so a night without reads as it always did
        if night.rakeCents > 0 { json[rake] = night.rakeCents }
        let data = try! JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }

    /// The night in `text`, or nil when it can't be read.
    public static func decode(_ text: String?) -> SavedNight? {
        guard let text, !text.allSatisfy(\.isWhitespace),
              let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)),
              let json = object as? [String: Any],
              let version = json[formatKey] as? NSNumber, !version.isBool, version.intValue == format else { return nil }
        return try? read(json)
    }

    // The saved format's keys (format 1).
    static let id = "id", date = "date", structure = "structure", pool = "prizePool", players = "players"
    static let name = "name", place = "place", entry = "entry", rebuys = "rebuys", rebuyTotal = "rebuyCents"
    static let addOns = "addOns", addOnTotal = "addOnCents", prize = "prize", knockouts = "knockouts", bounties = "bounties"
    /// PP-145, added to format 1: older readers ignore it, and older nights lack it (no rake).
    static let rake = "rake"

    /// More players than any home game has: a list longer than this is corrupt.
    static let maxPlayers = 1_000

    private struct Unreadable: Error { let key: String }

    private static func player(_ player: NightPlayer) -> [String: Any] {
        [
            name: player.name, place: player.place, entry: player.entryCents, rebuys: player.rebuys,
            rebuyTotal: player.rebuyCents, addOns: player.addOns, addOnTotal: player.addOnCents,
            prize: player.prizeCents, knockouts: player.knockouts, bounties: player.bountyCents,
        ]
    }

    /// Format 1. Anything missing or out of range throws, which `decode` turns into a skip.
    private static func read(_ json: [String: Any]) throws -> SavedNight {
        guard let array = json[players] as? [Any] else { throw Unreadable(key: players) }
        try valid((1...maxPlayers).contains(array.count), players)
        let list = try array.map { element -> NightPlayer in
            guard let object = element as? [String: Any] else { throw Unreadable(key: players) }
            return try readPlayer(object)
        }.sorted { $0.place < $1.place }
        try valid(list.map(\.place) == Array(1...list.count), place)
        guard let dateText = json[date] as? String, let day = CalendarDay(dateText) else { throw Unreadable(key: date) }
        let name = ((json[structure] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return SavedNight(
            id: try atLeast(json, id, 1),
            date: day,
            structureName: name.isEmpty ? nil : name,
            prizePoolCents: try atLeast(json, pool, 0),
            players: list,
            rakeCents: json[rake] != nil ? try atLeast(json, rake, 0) : 0
        )
    }

    private static func readPlayer(_ json: [String: Any]) throws -> NightPlayer {
        guard let raw = json[name] as? String else { throw Unreadable(key: name) }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        try valid(!trimmed.isEmpty, name)
        return NightPlayer(
            name: trimmed,
            place: Int(try integer(json, place)),
            entryCents: try atLeast(json, entry, 0),
            rebuys: Int(try atLeast(json, rebuys, 0)),
            rebuyCents: try atLeast(json, rebuyTotal, 0),
            addOns: Int(try atLeast(json, addOns, 0)),
            addOnCents: try atLeast(json, addOnTotal, 0),
            prizeCents: try atLeast(json, prize, 0),
            knockouts: Int(try atLeast(json, knockouts, 0)),
            bountyCents: try atLeast(json, bounties, 0)
        )
    }

    /// As org.json's getLong: a missing or mistyped value throws.
    private static func integer(_ json: [String: Any], _ key: String) throws -> Int64 {
        guard let number = json[key] as? NSNumber, !number.isBool, let value = Int64(exactly: number.doubleValue.rounded(.towardZero)) else {
            throw Unreadable(key: key)
        }
        return value
    }

    private static func atLeast(_ json: [String: Any], _ key: String, _ minimum: Int64) throws -> Int64 {
        let value = try integer(json, key)
        try valid(value >= minimum, key)
        return value
    }

    /// A value out of range makes the whole night unreadable, as a missing one does.
    private static func valid(_ ok: Bool, _ key: String) throws {
        if !ok { throw Unreadable(key: key) }
    }
}
