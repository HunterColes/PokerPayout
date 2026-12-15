import Foundation
import PokerPayoutKit

/// Backups (Android's Backups.kt, phase 6): everything the app saves in one file Android reads too, and
/// a file from either app put back here. "Add to this phone" adds the presets, nights and names this
/// phone doesn't have (Undo takes them out); "Replace" puts what the file holds in place of what's here,
/// section by section. A restored clock comes back paused. Android's tools' settings aren't on the
/// iPhone yet: a backup's section for them is left out.
@MainActor
enum Backups {
    /// What's saved here, as a backup.
    static func export(_ store: AppStore, now: Date = .now) -> BackupContents {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        return BackupContents(
            meta: BackupMeta(appVersion: version.map { "\($0) (iPhone)" }, created: now),
            presets: store.presets.isEmpty ? nil : store.presets,
            nights: store.nights.isEmpty ? nil : store.nights,
            regulars: BackupRegulars(players: store.regulars.knownPlayers, merges: store.merges),
            game: game(store), chipSet: store.chipSet, sound: sound(), music: music()
        )
    }

    /// "poker-payout-2026-11-24.json", as Android names it.
    static func fileName(_ now: Date = .now) -> String {
        "poker-payout-\(CalendarDay(wallClockMillis: Int64(now.timeIntervalSince1970 * 1_000)).description).json"
    }

    // MARK: - Add to this phone

    /// Adds what the file has that this phone doesn't. Returns what was added, in the preview's words,
    /// and how to take it out again.
    static func merge(_ contents: BackupContents, into store: AppStore) -> (added: [String], undo: () -> Void) {
        let before = (presets: store.presets, nights: store.nights, regulars: store.regulars)
        var added: [String] = []
        if let presets = contents.presets {
            let new = BackupMerge.presets(here: store.presets, from: presets)
            var next = (store.presets.map(\.id).max() ?? 0) + 1
            store.presets += new.map { preset in
                var copy = preset
                copy.id = next
                next += 1
                return copy
            }
            if !new.isEmpty { added.append("\(new.count) \(new.count == 1 ? "preset" : "presets")") }
        }
        if let nights = contents.nights {
            let new = BackupMerge.nights(here: store.nights, from: nights)
            for night in new { store.addNight(night) }
            if !new.isEmpty { added.append("\(new.count) \(new.count == 1 ? "night" : "nights") in History") }
        }
        if let regulars = contents.regulars {
            let result = BackupMerge.regulars(players: store.regulars.knownPlayers, merges: store.merges, from: regulars.players, regulars.merges)
            store.regulars.known = result.players.map { RegularsRecord.Known(name: $0.name, lastSeen: $0.lastSeen.description) }
            store.merges = result.merges
            if result.added > 0 { added.append("\(result.added) \(result.added == 1 ? "name" : "names") in Regulars") }
        }
        return (added, {
            store.presets = before.presets
            store.nights = before.nights
            store.regulars = before.regulars
        })
    }

    // MARK: - Replace

    /// Puts what the file holds in place of what's here, section by section; what it doesn't hold stays.
    static func replace(_ contents: BackupContents, in store: AppStore, clock: ClockModel) {
        if let presets = contents.presets { store.presets = presets.sorted { $0.lastUsedMillis > $1.lastUsedMillis } }
        if let nights = contents.nights { store.nights = Season.latestFirst(nights) }
        if let regulars = contents.regulars {
            store.regulars.known = regulars.players.map { RegularsRecord.Known(name: $0.name, lastSeen: $0.lastSeen.description) }
            store.merges = regulars.merges
        }
        if let game = contents.game {
            clock.reset()
            store.setup = setup(game)
            store.bank = bank(game)
            clock.resume()
        }
        if let chipSet = contents.chipSet { store.chipSet = chipSet }
        if let sound = contents.sound { restoreSound(sound) }
        if let music = contents.music { restoreMusic(music) }
    }

    // MARK: - The game, both ways

    static func game(_ store: AppStore) -> AndroidGame {
        let setup = store.setup
        var game = AndroidGame()
        game.playerCount = setup.playerCount
        game.buyInCents = setup.buyInCents
        game.foodCents = setup.foodCents
        game.bountyCents = setup.bountyCents
        game.rebuyCents = setup.rebuyCents
        game.addOnCents = setup.addOnCents
        game.bountyMode = BountyMode(rawValue: setup.bountyMode) ?? .standard
        game.rakeBasisPoints = setup.rakeBasisPoints
        game.rebuyUntilLevel = setup.rebuyUntilLevel
        game.lateEntryUntilLevel = setup.lateEntryUntilLevel
        game.payoutWeights = setup.payoutWeights
        game.payoutPreset = setup.payoutPreset.flatMap(PayoutPreset.init(rawValue:))
        game.payoutRounding = PayoutRounding(rawValue: setup.payoutRounding) ?? .default
        game.durationMinutes = setup.gameDurationMinutes
        game.roundLengthMinutes = setup.roundLengthMinutes
        game.smallestChip = setup.smallestChip
        game.startingChips = setup.startingChips
        game.breakEveryLevels = setup.breakEveryLevels
        game.breakLengthMinutes = setup.breakLengthMinutes
        game.breakMessage = setup.breakMessage
        game.anteFromLevel = setup.anteFromLevel
        game.started = setup.clockStarted
        game.finished = setup.clockFinished
        game.elapsedMillis = setup.clockAnchor.elapsedAt(SystemTimeSource())
        game.roundLengthAtStart = setup.roundLengthAtStart
        game.smallestChipAtStart = setup.smallestChipAtStart
        game.startingChipsAtStart = setup.startingChipsAtStart
        game.colorUpDoneAfterLevels = setup.colorUpDoneAfterLevels
        game.momentMarks = setup.momentMarks
        game.momentOut = setup.momentOut
        game.players = store.bank.entries(playerCount: setup.playerCount).map { entry in
            var player = AndroidBankPlayer(id: entry.id, name: PlayerNames.isPlaceholder(entry.name) ? nil : entry.name)
            player.boughtIn = entry.boughtIn
            player.paidOut = entry.paidOut
            player.rebuyPricesCents = entry.rebuyPricesCents
            player.addOnPricesCents = entry.addOnPricesCents
            player.eliminatedBy = entry.eliminatedBy
            player.bountyDrawCents = entry.bountyDrawCents
            player.entryPrice = entry.player.entryPrice
            player.reEntryOf = entry.reEntryOf
            player.outLevel = entry.outLevel
            return player
        }
        // Android counts late entries and re-entries as players, and reads nobody past the count
        if let last = game.players.last?.id, last == game.players.count { game.playerCount = last }
        game.eliminationOrder = store.bank.eliminationOrder
        game.settlePaid = store.bank.settlePaid.map { Transfer(fromId: $0.fromId, toId: $0.toId, amountCents: $0.amountCents) }
        return game
    }

    static func setup(_ game: AndroidGame) -> TournamentSetup {
        var setup = TournamentSetup()
        setup.playerCount = game.playerCount
        setup.buyInCents = game.buyInCents
        setup.foodCents = game.foodCents
        setup.bountyCents = game.bountyCents
        setup.rebuyCents = game.rebuyCents
        setup.addOnCents = game.addOnCents
        setup.bountyMode = game.bountyMode.rawValue
        setup.rakeBasisPoints = game.rakeBasisPoints
        setup.rebuyUntilLevel = game.rebuyUntilLevel
        setup.lateEntryUntilLevel = game.lateEntryUntilLevel
        let weights = game.payoutWeights ?? PayoutPreset.default.weightsFor(PayoutPlaces.recommended(game.playerCount))
        setup.payoutWeights = weights
        setup.payoutPreset = (game.payoutWeights == nil ? PayoutPreset.default : game.payoutPreset)?.rawValue
        setup.payoutRounding = game.payoutRounding.rawValue
        setup.gameDurationMinutes = game.durationMinutes
        setup.roundLengthMinutes = game.roundLengthMinutes
        setup.smallestChip = game.smallestChip
        setup.startingChips = game.startingChips
        setup.breakEveryLevels = game.breakEveryLevels
        setup.breakLengthMinutes = game.breakLengthMinutes
        setup.breakMessage = game.breakMessage
        setup.anteFromLevel = game.anteFromLevel
        setup.clockStarted = game.started
        setup.clockFinished = game.finished
        setup.clockAnchor = .stopped(game.elapsedMillis)
        setup.roundLengthAtStart = game.roundLengthAtStart
        setup.smallestChipAtStart = game.smallestChipAtStart
        setup.startingChipsAtStart = game.startingChipsAtStart
        setup.colorUpDoneAfterLevels = game.colorUpDoneAfterLevels
        setup.momentMarks = game.momentMarks
        setup.momentOut = game.momentOut
        return setup
    }

    static func bank(_ game: AndroidGame) -> BankRecord {
        var record = BankRecord()
        record.entries = game.players.map { player in
            var entry = BankEntry(id: player.id, name: player.name ?? "", boughtIn: player.boughtIn)
            entry.paidOut = player.paidOut
            entry.rebuyPricesCents = player.rebuyPricesCents
            entry.addOnPricesCents = player.addOnPricesCents
            entry.eliminatedBy = player.eliminatedBy
            entry.bountyDrawCents = player.bountyDrawCents
            entry.entryBuyInCents = player.entryPrice?.buyInCents
            entry.entryFoodCents = player.entryPrice?.foodCents
            entry.entryBountyCents = player.entryPrice?.bountyCents
            entry.reEntryOf = player.reEntryOf
            entry.outLevel = player.outLevel
            return entry
        }
        record.eliminationOrder = game.eliminationOrder
        record.settlePaid = game.settlePaid.map(SettleTick.init)
        return record
    }

    // MARK: - Sound

    /// The cue sounds' settings under Android's keys (`audio_prefs`).
    static func sound() -> [String: PrefValue] {
        [
            "is_muted": .boolean(PhoneSettings.muted), "volume": .float(PhoneSettings.volume),
            "vibrate_cues": .boolean(PhoneSettings.vibrate), "flash_cues": .boolean(PhoneSettings.flash),
            "sound_pack": .string(PhoneSettings.soundPack.id),
        ]
    }

    /// The music's settings under Android's keys (`music_prefs`); the playlist names this phone's files and
    /// stays with it.
    static func music() -> [String: PrefValue] {
        let music = MusicPlayer.shared
        return ["volume": .float(music.volume), "auto_play": .boolean(music.autoPlay), "break_music": .string(music.breakMusic.rawValue)]
    }

    static func restoreMusic(_ values: [String: PrefValue]) {
        let music = MusicPlayer.shared
        music.volume = min(max(values["volume"]?.float ?? 0.8, 0), 1)
        music.autoPlay = values["auto_play"]?.boolean ?? false
        music.breakMusic = BreakMusic(rawValue: values["break_music"]?.string ?? "") ?? .keep
    }

    static func restoreSound(_ values: [String: PrefValue]) {
        let defaults = UserDefaults.standard
        defaults.set(values["is_muted"]?.boolean ?? false, forKey: PhoneSettings.mutedKey)
        defaults.set(Double(values["volume"]?.float ?? 1), forKey: PhoneSettings.volumeKey)
        defaults.set(values["vibrate_cues"]?.boolean ?? true, forKey: PhoneSettings.vibrateKey)
        defaults.set(values["flash_cues"]?.boolean ?? true, forKey: PhoneSettings.flashKey)
        // Android saves no pack until one is picked, and plays Classic: that host keeps what they heard
        defaults.set(SoundPack.byId(values["sound_pack"]?.string ?? SoundPack.classic.id).id, forKey: PhoneSettings.soundPackKey)
    }
}
