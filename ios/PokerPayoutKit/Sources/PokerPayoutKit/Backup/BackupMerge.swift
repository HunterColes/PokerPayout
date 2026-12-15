// Ports the merge rules of PresetsBackup.kt (with PresetStore.freeName), HistoryBackup.kt and
// RegularsBackup.kt: what "Add to this phone" adds from a backup.

public enum BackupMerge {
    /// The presets from a file this phone doesn't have: one here already with its setup, under its name or
    /// the "Friday 2" a merge before gave it, is left out; one whose name is taken by another setup comes in
    /// as "Friday 2". Presets here never change.
    public static func presets(here: [TournamentPreset], from file: [TournamentPreset]) -> [TournamentPreset] {
        var new: [TournamentPreset] = []
        for preset in file.sorted(by: { $0.id < $1.id }) where !(here + new).contains(where: { isCopy($0, of: preset) }) {
            var added = preset
            added.name = freeName(preset.name, taken: (here + new).map(\.name))
            new.append(added)
        }
        return new
    }

    /// `name`, or "Name 2", "Name 3"… when it is taken (ignoring case), kept within the longest name.
    public static func freeName(_ name: String, taken: [String]) -> String {
        let clean = TournamentPreset.cleanName(name)
        let used = Set(taken.map { $0.lowercased() })
        if !used.contains(clean.lowercased()) { return clean }
        var number = 2
        while true {
            let suffix = " \(number)"
            let candidate = TournamentPreset.cleanName(String(clean.prefix(TournamentPreset.maxNameLength - suffix.count)) + suffix)
            if !used.contains(candidate.lowercased()) { return candidate }
            number += 1
        }
    }

    /// This preset is `other` already: the same setup, under its name or the "Name 2" a merge gives it.
    static func isCopy(_ preset: TournamentPreset, of other: TournamentPreset) -> Bool {
        guard preset.setup == other.setup else { return false }
        let name = preset.name.lowercased(), base = other.name.lowercased()
        if name == base { return true }
        guard name.hasPrefix(base + " ") else { return false }
        let rest = name.dropFirst(base.count + 1)
        return !rest.isEmpty && rest.allSatisfy(\.isNumber)
    }

    /// The nights from a file this phone doesn't have. A night is the same night when everything about it
    /// matches (the day, the setup's name, the pool, the rake and every player's line); its number doesn't
    /// count, since two phones number their nights separately.
    public static func nights(here: [SavedNight], from file: [SavedNight]) -> [SavedNight] {
        func plain(_ night: SavedNight) -> SavedNight {
            var copy = night
            copy.id = 0
            return copy
        }
        var seen = here.map(plain)
        var new: [SavedNight] = []
        for night in file.sorted(by: { $0.id < $1.id }) where !seen.contains(plain(night)) {
            seen.append(plain(night))
            new.append(night)
        }
        return new
    }

    /// The regulars from a file added to these: the names not known here (one per person), and the merges
    /// of spellings this phone hasn't merged itself.
    public static func regulars(
        players here: [KnownPlayer], merges hereMerges: PlayerMerges, from players: [KnownPlayer], _ merges: PlayerMerges
    ) -> (players: [KnownPlayer], merges: PlayerMerges, added: Int) {
        var all = here
        var added = 0
        for player in players where !all.contains(where: { Season.key($0.name) == Season.key(player.name) }) {
            all.append(player)
            added += 1
        }
        let after = hereMerges + merges
        added += after.all.filter { merge in !hereMerges.all.contains { Season.key($0.from) == Season.key(merge.from) } }.count
        return (all, after, added)
    }
}
