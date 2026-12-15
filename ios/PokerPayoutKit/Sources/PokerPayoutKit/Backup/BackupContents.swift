// Ports core/backup/Backups.kt and the sections' read and export (PresetsBackup.kt, HistoryBackup.kt,
// RegularsBackup.kt, SettingsSection.kt) for what the iPhone keeps: a whole backup, opened for its preview
// and written from what's saved here. The tools' settings are Android's alone for now: a backup's section
// for them is counted as left out.
import Foundation

/// The regulars in a backup: the names the Bank has used and the names merged in History.
public struct BackupRegulars: Equatable, Sendable {
    public var players: [KnownPlayer]
    public var merges: PlayerMerges

    public init(players: [KnownPlayer], merges: PlayerMerges) {
        self.players = players
        self.merges = merges
    }

    /// "12 names in Regulars": each person once, under any of their spellings.
    public var count: Int {
        Set((players.map(\.name) + merges.all.flatMap { [$0.from, $0.into] }).map(merges.key)).count
    }
}

/// A backup file read, or about to be written, as the iPhone's data.
public struct BackupContents: Equatable, Sendable {
    // The sections' keys and the versions this app reads and writes (never rename a key).
    public static let presetsKey = "presets", historyKey = "history", regularsKey = "regulars"
    public static let gameKey = "game", soundKey = "sound", chipSetKey = "chipSet", toolsKey = "tools"
    static let version = 1
    public static let soundFile = "audio_prefs"
    /// The music's settings (volume, play with the clock, breaks); its playlist is this phone's alone.
    public static let musicFile = "music_prefs"

    public var meta: BackupMeta
    /// Each nil when the file has no such section (or nothing in it).
    public var presets: [TournamentPreset]?
    public var nights: [SavedNight]?
    public var regulars: BackupRegulars?
    public var game: AndroidGame?
    /// The chip set in Tools (`chip_calculator_prefs`).
    public var chipSet: ChipSetSettings?
    /// The cue sounds' settings, `audio_prefs` as Android keeps it.
    public var sound: [String: PrefValue]?
    /// The music's settings, `music_prefs` as Android keeps them.
    public var music: [String: PrefValue]?
    /// Sections and items this iPhone version can't read or keep (a later version's, or Android's
    /// tools); they are left out.
    public var unread = 0

    public init(meta: BackupMeta, presets: [TournamentPreset]? = nil, nights: [SavedNight]? = nil, regulars: BackupRegulars? = nil,
                game: AndroidGame? = nil, chipSet: ChipSetSettings? = nil, sound: [String: PrefValue]? = nil,
                music: [String: PrefValue]? = nil) {
        self.meta = meta
        self.presets = presets
        self.nights = nights
        self.regulars = regulars
        self.game = game
        self.chipSet = chipSet
        self.sound = sound
        self.music = music
    }

    // MARK: - Opening

    /// The backup in `text`, each section read, for a preview. Throws a `BackupProblem` when it isn't a
    /// backup, is damaged, or holds nothing this app can put back (`.empty`).
    public static func open(_ text: String) throws -> BackupContents {
        let raw = try BackupJson.read(text)
        var contents = BackupContents(meta: raw.meta)
        for (key, section) in raw.sections {
            guard section.version <= version else {
                contents.unread += 1
                continue
            }
            switch key {
            case presetsKey:
                guard let items = section.payload["presets"]?.arrayValue else { throw BackupProblem.damaged }
                let presets = items.compactMap { PresetCodec.decode($0.compact) }
                if Set(presets.map(\.id)).count != presets.count { throw BackupProblem.damaged }
                contents.unread += items.count - presets.count
                contents.presets = presets.isEmpty ? nil : presets
            case historyKey:
                guard let items = section.payload["nights"]?.arrayValue else { throw BackupProblem.damaged }
                let nights = items.compactMap { NightCodec.decode($0.compact) }
                if Set(nights.map(\.id)).count != nights.count { throw BackupProblem.damaged }
                contents.unread += items.count - nights.count
                contents.nights = nights.isEmpty ? nil : nights
            case regularsKey:
                guard let players = section.payload["players"]?.arrayValue, let merges = section.payload["merges"]?.arrayValue else {
                    throw BackupProblem.damaged
                }
                let readPlayers = RegularsCodec.decodePlayers(players)
                let readMerges = RegularsCodec.decodeMerges(merges)
                var seen = Set<String>()
                let unique = readPlayers.items.filter { seen.insert(Season.key($0.name)).inserted }
                let regulars = BackupRegulars(players: unique, merges: PlayerMerges.of(readMerges.items))
                contents.unread += readPlayers.skipped + readMerges.skipped
                contents.regulars = regulars.count > 0 ? regulars : nil
            case gameKey:
                let files = try settingsFiles(section.payload)
                let known = [AndroidGame.tournamentFile, AndroidGame.timerFile, AndroidGame.bankFile]
                if known.contains(where: { files[$0]?.isEmpty == false }) { contents.game = AndroidGame.read(files) }
            case chipSetKey:
                let files = try settingsFiles(section.payload)
                if let values = files[ChipSetPrefs.file], !values.isEmpty { contents.chipSet = ChipSetPrefs.decode(values) }
            case soundKey:
                let files = try settingsFiles(section.payload)
                if let sound = files[soundFile], !sound.isEmpty { contents.sound = sound }
                // Only the settings: an older Android version kept its playlist here too, which names its own files
                let musicKeys: Set = ["volume", "auto_play", "break_music"]
                if let music = files[musicFile]?.filter({ musicKeys.contains($0.key) }), !music.isEmpty { contents.music = music }
            default:
                // Android's tools, and sections from a later version
                if (try? settingsFiles(section.payload))?.values.contains(where: { !$0.isEmpty }) ?? true { contents.unread += 1 }
            }
        }
        if contents.lines.isEmpty { throw BackupProblem.empty }
        return contents
    }

    /// A settings section's files, each file's typed values.
    static func settingsFiles(_ payload: JSONValue) throws -> [String: [String: PrefValue]] {
        guard let files = payload["files"]?.objectPairs else { throw BackupProblem.damaged }
        var read: [String: [String: PrefValue]] = [:]
        for (name, values) in files { read[name] = try PrefsJson.decode(values) }
        return read
    }

    /// The preview, in Android's words and order: "3 presets", "12 nights in History", "Tournament setup
    /// and tonight's game"…
    public var lines: [String] {
        var lines: [String] = []
        if let presets { lines.append("\(presets.count) \(presets.count == 1 ? "preset" : "presets")") }
        if let nights { lines.append("\(nights.count) \(nights.count == 1 ? "night" : "nights") in History") }
        if let regulars { lines.append("\(regulars.count) \(regulars.count == 1 ? "name" : "names") in Regulars") }
        if chipSet != nil { lines.append("Chip set") }
        if game != nil { lines.append("Tournament setup and tonight's game") }
        if sound != nil || music != nil { lines.append("Sound settings") }
        return lines
    }

    /// True when "Add to this phone" has something to add from (presets, nights or names).
    public var canMerge: Bool { presets != nil || nights != nil || regulars != nil }

    // MARK: - Writing

    /// The file: every section there is, in Android's order.
    public func write() -> String {
        var sections: [(key: String, version: Int, payload: JSONValue)] = []
        if let presets {
            let items = presets.sorted { $0.id < $1.id }.compactMap { JSONValue.parse(PresetCodec.encode($0)) }
            sections.append((Self.presetsKey, Self.version, .object([("presets", .array(items))])))
        }
        if let nights {
            let items = nights.sorted { $0.id < $1.id }.compactMap { JSONValue.parse(NightCodec.encode($0)) }
            sections.append((Self.historyKey, Self.version, .object([("nights", .array(items))])))
        }
        if let regulars {
            sections.append((Self.regularsKey, Self.version, .object([
                ("players", RegularsCodec.encodePlayers(regulars.players)), ("merges", RegularsCodec.encodeMerges(regulars.merges)),
            ])))
        }
        if let chipSet {
            sections.append((Self.chipSetKey, Self.version, .object([("files", .object([(ChipSetPrefs.file, PrefsJson.encode(ChipSetPrefs.encode(chipSet)))]))])))
        }
        if let game {
            let files = game.files()
            sections.append((Self.gameKey, Self.version, .object([("files", .object(files.keys.sorted().map { ($0, PrefsJson.encode(files[$0]!)) }))])))
        }
        if sound != nil || music != nil {
            var files: [(String, JSONValue)] = []
            if let sound { files.append((Self.soundFile, PrefsJson.encode(sound))) }
            if let music { files.append((Self.musicFile, PrefsJson.encode(music))) }
            sections.append((Self.soundKey, Self.version, .object([("files", .object(files))])))
        }
        return BackupJson.write(meta, sections)
    }
}
