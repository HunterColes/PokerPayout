// Ports tools-feature's presentation/HistoryPlayers.kt (MergeCandidate, PlayerPanel).

/// Someone the player opened could be (S26b, PP-110): `name` as the regulars have them, and the saved
/// nights they played (none: only the Bank has used the name).
public struct MergeCandidate: Equatable, Sendable {
    public var name: String
    public var nights: Int

    public init(name: String, nights: Int) {
        self.name = name
        self.nights = nights
    }
}

/// A player opened from the standings (S26b, PP-110): their season, all time; the other names counted as
/// them, each of which can be separated again; and everyone they could be the same person as, likely
/// spellings first ("Mike", "Mike R."), then by name. Players who played a night with them can't be them,
/// so they aren't offered (`leftOut` says how many). `picked` is the one picked as the same person: the
/// sheet then asks which name to keep.
public struct PlayerPanel: Equatable, Sendable {
    public var name: String
    public var standing: Standing?
    public var aliases: [String]
    public var candidates: [MergeCandidate]
    public var leftOut: Int
    public var picked: MergeCandidate?

    /// `name`'s panel over these nights, names and merges, or nil when no regular has that name.
    public static func of(_ name: String, nights: [SavedNight], known: [KnownPlayer], merges: PlayerMerges, picked: String? = nil) -> PlayerPanel? {
        let person = merges.key(name)
        let roster = Roster.of(nights, known: known, merges: merges)
        guard let me = roster.first(where: { $0.key == person }) else { return nil }
        let others = roster.filter { $0.key != person }
        let free = others.filter { Roster.sharedNight(nights, me.name, $0.name, merges: merges) == nil }
        let clash = others.count - free.count
        // Likely spellings first, then by key (a stable sort, as Kotlin's sortedWith)
        let candidates = free.enumerated().sorted { a, b in
            let alikeA = Roster.looksAlike(me.name, a.element.name), alikeB = Roster.looksAlike(me.name, b.element.name)
            if alikeA != alikeB { return alikeA }
            if a.element.key != b.element.key { return a.element.key < b.element.key }
            return a.offset < b.offset
        }.map { MergeCandidate(name: $0.element.name, nights: $0.element.nights) }
        return PlayerPanel(
            name: me.name,
            standing: Season.standings(nights, merges: merges).first { Season.key($0.name) == person },
            aliases: merges.aliasesOf(me.name),
            candidates: candidates,
            leftOut: clash,
            picked: picked.flatMap { other in candidates.first { merges.same($0.name, other) } }
        )
    }
}
