// Ports core/domain/players/PlayerMerges.kt.

/// One spelling counted as another person's (PP-110): "Mike R." (`from`) is "Mike" (`into`, the name kept).
public struct Merge: Equatable, Hashable, Sendable {
    public var from: String
    public var into: String

    public init(from: String, into: String) {
        self.from = from
        self.into = into
    }
}

/// Two spellings of one person, merged in History (PP-110), so that "Mike" and "Mike R." add up to one
/// season. Saved nights are never edited: a merge only says which name a spelling counts as, so Separate
/// (or Undo) gives the night's own spelling back exactly.
///
/// Names match as `Season.key` matches them (trimmed, ignoring case). Every spelling points straight at
/// the name kept: merging "Mike" into "Michael" moves "Mike R." along with it. Reading never loops, even
/// over a damaged file that does.
public struct PlayerMerges: Equatable, Sendable, CustomStringConvertible {
    /// Spelling key to its merge, in the order they were made (Kotlin's LinkedHashMap).
    private let keys: [String]
    private let byKey: [String: Merge]

    private init(keys: [String], byKey: [String: Merge]) {
        self.keys = keys
        self.byKey = byKey
    }

    public static let none = PlayerMerges(keys: [], byKey: [:])

    /// Every merge, oldest first.
    public var all: [Merge] { keys.map { byKey[$0]! } }

    public var isEmpty: Bool { byKey.isEmpty }

    /// The name `name` counts as: the name kept at the end of its merges, or `name` itself, trimmed.
    public func resolve(_ name: String) -> String {
        var current = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<String>()
        while seen.insert(Season.key(current)).inserted {
            guard let next = byKey[Season.key(current)]?.into.trimmingCharacters(in: .whitespacesAndNewlines) else { return current }
            current = next
        }
        // A loop (only a damaged file has one): stop where it closes
        return current
    }

    /// Who `name` is, as a key: names with the same key are one person.
    public func key(_ name: String) -> String { Season.key(resolve(name)) }

    /// True when `a` and `b` count as one person.
    public func same(_ a: String, _ b: String) -> Bool { key(a) == key(b) }

    /// The other spellings that count as `name`'s person, oldest merge first.
    public func aliasesOf(_ name: String) -> [String] {
        let person = key(name)
        return all.filter { key($0.from) == person && Season.key($0.from) != person }.map(\.from)
    }

    /// `from`'s person now counts as `into`'s, under `into`'s kept name. Merging two names that are one
    /// person already changes nothing, so a merge made twice is made once.
    public func merge(_ from: String, into: String) -> PlayerMerges {
        let person = resolve(from)
        let kept = resolve(into)
        let personKey = Season.key(person)
        if personKey.isEmpty || Season.key(kept).isEmpty || personKey == Season.key(kept) { return self }
        var nextKeys: [String] = []
        var next: [String: Merge] = [:]
        for spelling in keys {
            let merge = byKey[spelling]!
            next[spelling] = key(merge.into) == personKey ? Merge(from: merge.from, into: kept) : merge
            nextKeys.append(spelling)
        }
        if next[personKey] == nil { nextKeys.append(personKey) }
        next[personKey] = Merge(from: person, into: kept)
        return PlayerMerges(keys: nextKeys, byKey: next)
    }

    /// `spelling` counts as itself again.
    public func separate(_ spelling: String) -> PlayerMerges {
        let key = Season.key(spelling)
        guard byKey[key] != nil else { return self }
        var next = byKey
        next.removeValue(forKey: key)
        return PlayerMerges(keys: keys.filter { $0 != key }, byKey: next)
    }

    /// These merges, and the ones `other` has that these don't (a backup from another phone): a spelling
    /// merged here stays as it is, and a merge that would make two names one twice over is left out.
    public static func + (lhs: PlayerMerges, rhs: PlayerMerges) -> PlayerMerges {
        rhs.all.reduce(lhs) { merges, merge in
            merges.byKey[Season.key(merge.from)] != nil ? merges : merges.merge(merge.from, into: merge.into)
        }
    }

    /// Equal when they hold the same merges, whatever the order (like Kotlin's map equality).
    public static func == (lhs: PlayerMerges, rhs: PlayerMerges) -> Bool { lhs.byKey == rhs.byKey }

    public var description: String {
        "PlayerMerges(\(all.map { "\($0.from) -> \($0.into)" }.joined(separator: ", ")))"
    }

    /// The merges in `merges`, as saved: one per spelling (the later one wins), none of a name into itself
    /// or of a blank name.
    public static func of(_ merges: [Merge]) -> PlayerMerges {
        var keys: [String] = []
        var byKey: [String: Merge] = [:]
        for merge in merges {
            let from = Season.key(merge.from)
            let into = Season.key(merge.into)
            if !from.isEmpty && !into.isEmpty && from != into {
                // Kotlin removes then re-adds the key, so a later one moves to the end
                keys.removeAll { $0 == from }
                keys.append(from)
                byKey[from] = Merge(
                    from: merge.from.trimmingCharacters(in: .whitespacesAndNewlines),
                    into: merge.into.trimmingCharacters(in: .whitespacesAndNewlines)
                )
            }
        }
        return PlayerMerges(keys: keys, byKey: byKey)
    }
}
