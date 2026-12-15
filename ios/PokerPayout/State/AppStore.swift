import Foundation
import Observation
import PokerPayoutKit

/// The tournament's saved setup (Android's TournamentPreferences and the setup half of TimerPreferences):
/// the players, the money, the payout structure and the blinds. Saved as JSON; `version` lets a later
/// change migrate it.
struct TournamentSetup: Codable, Equatable {
    static let currentVersion = 1

    var version = currentVersion
    var playerCount = TournamentDefaults.playerCount
    var buyInCents = TournamentDefaults.buyInCents
    var foodCents = TournamentDefaults.foodPerPlayerCents
    var bountyCents = TournamentDefaults.bountyPerPlayerCents
    var rebuyCents = TournamentDefaults.rebuyPerPlayerCents
    var addOnCents = TournamentDefaults.addOnPerPlayerCents
    /// `BountyMode`'s raw value.
    var bountyMode = BountyMode.standard.rawValue
    var rakeBasisPoints = 0
    /// The last level for rebuys and for late entries; 0 = no cutoff.
    var rebuyUntilLevel = 0
    var lateEntryUntilLevel = 0
    var payoutWeights = PayoutPreset.default.weightsFor(PayoutPlaces.recommended(TournamentDefaults.playerCount))
    /// `PayoutPreset`'s raw value; nil for hand-edited weights.
    var payoutPreset: String? = PayoutPreset.default.rawValue
    var payoutRounding = PayoutRounding.default.rawValue
    var gameDurationMinutes = TournamentDefaults.durationMinutes
    var roundLengthMinutes = TournamentDefaults.roundLengthMinutes
    var smallestChip = TournamentDefaults.smallestChip
    var startingChips = TournamentDefaults.startingChips
    var breakEveryLevels = TournamentDefaults.breakEveryLevels
    var breakLengthMinutes = TournamentDefaults.breakLengthMinutes
    var breakMessage = ""
    var anteFromLevel = 0
    /// The clock has started at least once since the last reset: the setup is locked, presets no longer
    /// load and the payout structure can't change (Android's tournamentLocked).
    var clockStarted = false
    /// The clock ran past its last level.
    var clockFinished = false
    /// Where the clock stands: play time comes from this anchor, never from counting ticks, so sleep, a
    /// killed app or a reboot can't make it drift.
    var clockAnchor = ClockAnchor()
    /// The blinds frozen at the first start, so the schedule survives until a reset.
    var roundLengthAtStart = TournamentDefaults.roundLengthMinutes
    var smallestChipAtStart = TournamentDefaults.smallestChip
    var startingChipsAtStart = TournamentDefaults.startingChips
    /// The breaks (by the level they follow) whose colour-up the host has ticked off.
    var colorUpDoneAfterLevels: [Int] = []
    /// The big moments marked so far (`MomentTracker`), and how many were out at the last look.
    var momentMarks: [String: Int]?
    var momentOut = 0

    /// The clock is running.
    var clockRunning: Bool { clockAnchor.running }

    init() {}

    /// Reads a saved setup, keeping the default of any field an older file doesn't have, so adding a
    /// field never loses a saved setup.
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? saved.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        let fresh = TournamentSetup()
        version = read(.version, fresh.version)
        playerCount = read(.playerCount, fresh.playerCount)
        buyInCents = read(.buyInCents, fresh.buyInCents)
        foodCents = read(.foodCents, fresh.foodCents)
        bountyCents = read(.bountyCents, fresh.bountyCents)
        rebuyCents = read(.rebuyCents, fresh.rebuyCents)
        addOnCents = read(.addOnCents, fresh.addOnCents)
        bountyMode = read(.bountyMode, fresh.bountyMode)
        rakeBasisPoints = read(.rakeBasisPoints, fresh.rakeBasisPoints)
        rebuyUntilLevel = read(.rebuyUntilLevel, fresh.rebuyUntilLevel)
        lateEntryUntilLevel = read(.lateEntryUntilLevel, fresh.lateEntryUntilLevel)
        payoutWeights = read(.payoutWeights, fresh.payoutWeights)
        payoutPreset = (try? saved.decodeIfPresent(String.self, forKey: .payoutPreset)) ?? nil
        if !saved.contains(.payoutPreset) { payoutPreset = fresh.payoutPreset }
        payoutRounding = read(.payoutRounding, fresh.payoutRounding)
        gameDurationMinutes = read(.gameDurationMinutes, fresh.gameDurationMinutes)
        roundLengthMinutes = read(.roundLengthMinutes, fresh.roundLengthMinutes)
        smallestChip = read(.smallestChip, fresh.smallestChip)
        startingChips = read(.startingChips, fresh.startingChips)
        breakEveryLevels = read(.breakEveryLevels, fresh.breakEveryLevels)
        breakLengthMinutes = read(.breakLengthMinutes, fresh.breakLengthMinutes)
        breakMessage = read(.breakMessage, fresh.breakMessage)
        anteFromLevel = read(.anteFromLevel, fresh.anteFromLevel)
        clockStarted = read(.clockStarted, fresh.clockStarted)
        clockFinished = read(.clockFinished, fresh.clockFinished)
        clockAnchor = read(.clockAnchor, fresh.clockAnchor)
        roundLengthAtStart = read(.roundLengthAtStart, roundLengthMinutes)
        smallestChipAtStart = read(.smallestChipAtStart, smallestChip)
        startingChipsAtStart = read(.startingChipsAtStart, startingChips)
        colorUpDoneAfterLevels = read(.colorUpDoneAfterLevels, fresh.colorUpDoneAfterLevels)
        momentMarks = (try? saved.decodeIfPresent([String: Int].self, forKey: .momentMarks)) ?? nil
        momentOut = read(.momentOut, fresh.momentOut)
    }

    /// The blind setup the clock plays: the one frozen at the first start, or the setup's own before it.
    var clockInput: BlindStructureInput {
        BlindStructureInput(
            players: max(playerCount, 1), targetDurationMinutes: gameDurationMinutes,
            smallestChip: clockStarted ? smallestChipAtStart : smallestChip,
            startingStack: clockStarted ? startingChipsAtStart : startingChips,
            roundLengthMinutes: clockStarted ? roundLengthAtStart : roundLengthMinutes,
            bigBlindAnteFromLevel: anteFromLevel
        )
    }

    var breaks: BreakSettings {
        BreakSettings(everyLevels: breakEveryLevels, lengthMinutes: breakLengthMinutes, message: breakMessage)
    }

    var money: MoneySettings {
        get {
            MoneySettings(
                buyInCents: buyInCents, foodCents: foodCents, bountyCents: bountyCents, rebuyCents: rebuyCents,
                addOnCents: addOnCents, bountyMode: BountyMode(rawValue: bountyMode) ?? .standard, rake: .of(rakeBasisPoints)
            )
        }
        set {
            buyInCents = newValue.buyInCents
            foodCents = newValue.foodCents
            bountyCents = newValue.bountyCents
            rebuyCents = newValue.rebuyCents
            addOnCents = newValue.addOnCents
            bountyMode = newValue.bountyMode.rawValue
            rakeBasisPoints = newValue.rake.basisPoints
        }
    }

    var payoutSettings: PayoutSettings {
        get {
            PayoutSettings(
                weights: payoutWeights, preset: payoutPreset.flatMap(PayoutPreset.init(rawValue:)),
                rounding: PayoutRounding(rawValue: payoutRounding) ?? .default
            )
        }
        set {
            payoutWeights = newValue.weights
            payoutPreset = newValue.preset?.rawValue
            payoutRounding = newValue.rounding.rawValue
        }
    }
}

/// One entry as the Bank records it (Android's BankPreferences per player): its name and the Kit's
/// `BankPlayer` fields.
struct BankEntry: Codable, Equatable, Identifiable {
    var id: Int
    var name = ""
    var boughtIn = false
    var paidOut = false
    var rebuyPricesCents: [Int64] = []
    var addOnPricesCents: [Int64] = []
    var eliminatedBy: Int?
    var bountyDrawCents: Int64?
    /// A late entry or re-entry: what it paid to sit down then.
    var entryBuyInCents: Int64?
    var entryFoodCents: Int64?
    var entryBountyCents: Int64?
    var reEntryOf: Int?
    /// The level the player went out in, once the clock had started.
    var outLevel: Int?

    init(id: Int, name: String = "", boughtIn: Bool = false) {
        self.id = id
        self.name = name
        self.boughtIn = boughtIn
    }

    /// Reads a saved entry, keeping the default of any field an older file doesn't have.
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        id = try saved.decode(Int.self, forKey: .id)
        name = (try? saved.decodeIfPresent(String.self, forKey: .name)) ?? ""
        boughtIn = (try? saved.decodeIfPresent(Bool.self, forKey: .boughtIn)) ?? false
        paidOut = (try? saved.decodeIfPresent(Bool.self, forKey: .paidOut)) ?? false
        rebuyPricesCents = (try? saved.decodeIfPresent([Int64].self, forKey: .rebuyPricesCents)) ?? []
        addOnPricesCents = (try? saved.decodeIfPresent([Int64].self, forKey: .addOnPricesCents)) ?? []
        eliminatedBy = try? saved.decodeIfPresent(Int.self, forKey: .eliminatedBy)
        bountyDrawCents = try? saved.decodeIfPresent(Int64.self, forKey: .bountyDrawCents)
        entryBuyInCents = try? saved.decodeIfPresent(Int64.self, forKey: .entryBuyInCents)
        entryFoodCents = try? saved.decodeIfPresent(Int64.self, forKey: .entryFoodCents)
        entryBountyCents = try? saved.decodeIfPresent(Int64.self, forKey: .entryBountyCents)
        reEntryOf = try? saved.decodeIfPresent(Int.self, forKey: .reEntryOf)
        outLevel = try? saved.decodeIfPresent(Int.self, forKey: .outLevel)
    }

    var player: BankPlayer {
        let entryPrice = entryBuyInCents.map {
            EntryPrice(buyInCents: $0, foodCents: entryFoodCents ?? 0, bountyCents: entryBountyCents ?? 0)
        }
        return BankPlayer(
            id: id, boughtIn: boughtIn, paidOut: paidOut, eliminatedBy: eliminatedBy,
            rebuyPricesCents: rebuyPricesCents, addOnPricesCents: addOnPricesCents,
            bountyDrawCents: bountyDrawCents, entryPrice: entryPrice, reEntryOf: reEntryOf
        )
    }
}

/// The names the Bank has used and the last day it did, and the spellings merged as one person
/// (Android's RegularsStore, PP-110). Saved nights join the roster once History is ported.
struct RegularsRecord: Codable, Equatable {
    struct Known: Codable, Equatable {
        var name: String
        /// "2026-11-23".
        var lastSeen: String
    }

    struct Merged: Codable, Equatable {
        var from: String
        var into: String
    }

    var version = 1
    var known: [Known] = []
    var merges: [Merged] = []

    init() {}

    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? saved.decodeIfPresent(Int.self, forKey: .version)) ?? 1
        known = (try? saved.decodeIfPresent([Known].self, forKey: .known)) ?? []
        merges = (try? saved.decodeIfPresent([Merged].self, forKey: .merges)) ?? []
    }

    var knownPlayers: [KnownPlayer] {
        known.compactMap { item in CalendarDay(item.lastSeen).map { KnownPlayer(name: item.name, lastSeen: $0) } }
    }

    var playerMerges: PlayerMerges { PlayerMerges.of(merges.map { Merge(from: $0.from, into: $0.into) }) }

    /// The Bank used `name` on `day`: one entry per person as merged, the latest day kept.
    mutating func remember(_ name: String, on day: CalendarDay) {
        let clean = PlayerNames.clean(name)
        guard !PlayerNames.isPlaceholder(clean) else { return }
        let key = playerMerges.key(clean)
        let merges = playerMerges
        known.removeAll { merges.key($0.name) == key }
        known.append(Known(name: clean, lastSeen: day.description))
    }
}

/// A settle-up payment ticked as paid.
struct SettleTick: Codable, Equatable, Hashable {
    var fromId: Int
    var toId: Int
    var amountCents: Int64

    init(_ transfer: Transfer) {
        fromId = transfer.fromId
        toId = transfer.toId
        amountCents = transfer.amountCents
    }
}

/// What the Bank recorded tonight: the entries and the order players went out.
struct BankRecord: Codable, Equatable {
    static let currentVersion = 1

    var version = currentVersion
    var entries: [BankEntry] = []
    var eliminationOrder: [Int] = []
    /// The settle-up payments ticked as paid.
    var settlePaid: [SettleTick] = []

    init() {}

    /// Reads a saved record, keeping the default of any field an older file doesn't have.
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? saved.decodeIfPresent(Int.self, forKey: .version)) ?? Self.currentVersion
        entries = (try? saved.decodeIfPresent([BankEntry].self, forKey: .entries)) ?? []
        eliminationOrder = (try? saved.decodeIfPresent([Int].self, forKey: .eliminationOrder)) ?? []
        settlePaid = (try? saved.decodeIfPresent([SettleTick].self, forKey: .settlePaid)) ?? []
    }

    /// The entry `id`, recorded or new.
    func entry(_ id: Int) -> BankEntry { entries.first { $0.id == id } ?? BankEntry(id: id) }

    /// Writes `entry` over the recorded one with its id, or adds it.
    mutating func save(_ entry: BankEntry) {
        if let index = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[index] = entry
        } else {
            entries.append(entry)
            entries.sort { $0.id < $1.id }
        }
    }

    /// Seats 1 to `playerCount`, recorded or new, then the late entries and re-entries after them
    /// (Android's recordedPlayers).
    func entries(playerCount: Int) -> [BankEntry] {
        let byId = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let seats = (0..<max(playerCount, 0)).map { byId[$0 + 1] ?? BankEntry(id: $0 + 1) }
        let late = entries.filter { $0.id > playerCount && $0.entryBuyInCents != nil }.sorted { $0.id < $1.id }
        return seats + late
    }

    /// "Player 3" for a seat nobody named.
    func name(_ id: Int) -> String {
        let name = entries.first { $0.id == id }?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "Player \(id)" : name
    }
}

/// The app's saved state, one object shared by every tab (Android's preferences, as one store). Each
/// part is a JSON file in Application Support, written whenever it changes, so a killed app comes back
/// as it was.
@MainActor
@Observable
final class AppStore {
    var setup: TournamentSetup { didSet { if setup != oldValue { save(setup, to: Self.setupFile) } } }
    var bank: BankRecord { didSet { if bank != oldValue { save(bank, to: Self.bankFile) } } }
    var regulars: RegularsRecord { didSet { if regulars != oldValue { save(regulars, to: Self.regularsFile) } } }
    /// The saved nights (PP-037), the latest first, each in Android's night format (`NightCodec`). Nothing
    /// else clears them: resetting the Bank or the tournament leaves History alone.
    var nights: [SavedNight] { didSet { if nights != oldValue { save(nights.map(NightCodec.encode) + unreadNights, to: Self.nightsFile) } } }
    /// Your own presets (S15), newest use first, each saved in Android's preset format.
    var presets: [TournamentPreset] { didSet { if presets != oldValue { save(presets.map(PresetCodec.encode) + unreadPresets, to: Self.presetsFile) } } }
    /// Saved nights and presets this version can't read (corrupt, or a newer format): not shown, but written
    /// back with every save, as Android keeps them, so a later version can still read them.
    private let unreadNights: [String]
    private let unreadPresets: [String]
    /// The chip set in Tools (S11, PP-033), saved under Android's keys (`chip_calculator_prefs`).
    var chipSet: ChipSetSettings { didSet { if chipSet != oldValue { save(PrefsJson.encode(ChipSetPrefs.encode(chipSet)).compact, to: Self.chipSetFile) } } }
    /// Your chip set as the clock colors up with it, once you have set it up (nil until then).
    var chipSetChips: ChipSetChips? { ChipSetChips.of(chipSet) }

    /// The tab on screen (not saved: the app opens on Tournament).
    var tab: AppTab = .tournament
    /// The pages open in the Tools tab, the top one on screen (not saved).
    var toolsPath: [ToolRoute] = []
    /// Split the prizes' deal, kept while the app runs (nil: start from tonight).
    var deal: DealDraft?
    /// Side pots' hand, kept while the app runs (Android's TableToolsMemory): three players to start.
    var sidePots: [PotPlayer] = Array(repeating: PotPlayer(), count: 3)

    /// How amounts show (PP-114, Android's CurrencyPreferences): only the look; amounts stay in cents.
    var currency: AppCurrency = .default {
        didSet {
            MoneyFormat.current = currency
            UserDefaults.standard.set(currency.key, forKey: Self.currencyKey)
        }
    }
    static let currencyKey = "currency"

    private let folder: URL?
    /// Nothing was saved before this launch: a new install (the welcome card's test).
    let startedEmpty: Bool

    /// A new player count. Removed seats are gone for good, in the Bank too (Android's
    /// removePlayersAbove); late entries and re-entries stay.
    func setPlayerCount(_ count: Int) {
        var count = min(max(count, TournamentSetup.playerRange.lowerBound), TournamentSetup.playerRange.upperBound)
        // One more player than now must be a new seat: a late entry may already sit on the next number
        if count > setup.playerCount {
            while count < TournamentSetup.playerRange.upperBound, bank.entry(count).entryBuyInCents != nil { count += 1 }
        }
        // Mystery bounties: once an envelope is drawn the count can't go lower (fewer players deal fewer
        // envelopes, and those drawn could leave the champion nothing). A late entry can still raise it.
        if count < setup.playerCount, bountyAmountLocked { return }
        setup.setPlayerCount(count)
        let removed = Set(bank.entries.filter { $0.id > count && $0.entryBuyInCents == nil }.map(\.id))
        if !removed.isEmpty {
            bank.entries.removeAll { removed.contains($0.id) }
            bank.eliminationOrder.removeAll { removed.contains($0) }
        }
    }

    // MARK: - History (PP-037)

    /// Saves `night` as a new night with an id of its own; returns what was saved.
    @discardableResult
    func addNight(_ night: SavedNight) -> SavedNight {
        var saved = night
        // Nor an id of a night this version can't read (as on Android): a later one may read it
        let unreadIds = unreadNights.compactMap { JSONValue.parse($0)?["id"]?.integerValue }
        saved.id = ((nights.map(\.id) + unreadIds).max() ?? 0) + 1
        nights = Season.latestFirst(nights + [saved])
        return saved
    }

    /// Writes `night` back as it was: Undo after a delete.
    func putNight(_ night: SavedNight) {
        nights = Season.latestFirst(nights.filter { $0.id != night.id } + [night])
    }

    func deleteNight(_ id: Int64) {
        nights.removeAll { $0.id == id }
    }

    /// The names merged as one person (PP-110), saved with the regulars.
    var merges: PlayerMerges {
        get { regulars.playerMerges }
        set { regulars.merges = newValue.all.map { RegularsRecord.Merged(from: $0.from, into: $0.into) } }
    }

    /// Tonight's results while the night is over and everyone is paid; nil before.
    func tonight() -> [NightPlayer]? {
        let entries = bank.entries(playerCount: setup.playerCount)
        return NightResults.of(settlement(), bank: entries.map(\.player), names: Dictionary(uniqueKeysWithValues: entries.map { ($0.id, bank.name($0.id)) }))
    }

    /// True when History already holds a night with exactly these results.
    func isSaved(_ players: [NightPlayer], prizePoolCents: Int64) -> Bool {
        nights.contains { $0.prizePoolCents == prizePoolCents && $0.players == players }
    }

    /// Saves tonight once (Android's NightRecorder): dated today, named after the preset the setup still
    /// matches, the last used first (none when it matches none).
    func saveTonight() {
        guard let players = tonight() else { return }
        let pool = settlement().pool
        guard !isSaved(players, prizePoolCents: pool.prizePoolCents) else { return }
        let current = CurrentSetup(store: AppSetupStore(app: self))
        addNight(SavedNight(
            id: 0, date: Regulars.today(SystemTimeSource()), structureName: presets.first { current.matches($0.setup) }?.name,
            prizePoolCents: pool.prizePoolCents, players: players, rakeCents: pool.rakeCents
        ))
    }

    /// The bounty type is set before the first knockout: after it, knockouts have been paid under it.
    var bountyTypeLocked: Bool { !bank.eliminationOrder.isEmpty }

    /// Mystery bounties: once envelopes are drawn, the bounty that dealt them can't change either.
    var bountyAmountLocked: Bool {
        setup.money.bountyMode == .mystery && bank.entries.contains { $0.bountyDrawCents != nil }
    }

    /// The saved state in `folder` (nil keeps everything in memory, for previews).
    init(folder: URL? = AppStore.defaultFolder) {
        self.folder = folder
        startedEmpty = [Self.setupFile, Self.bankFile, Self.regularsFile].allSatisfy { name in
            folder.map { !FileManager.default.fileExists(atPath: $0.appending(path: name).path) } ?? true
        }
        setup = Self.load(TournamentSetup.self, from: folder?.appending(path: Self.setupFile)) ?? TournamentSetup()
        bank = Self.load(BankRecord.self, from: folder?.appending(path: Self.bankFile)) ?? BankRecord()
        regulars = Self.load(RegularsRecord.self, from: folder?.appending(path: Self.regularsFile)) ?? RegularsRecord()
        // The currency picked, or the phone's region's on a first start (Android's firstChoice)
        let picked = AppCurrency.byKey(UserDefaults.standard.string(forKey: Self.currencyKey)) ?? AppCurrency.forLocale(.current)
        currency = picked
        MoneyFormat.current = picked
        // A night that can't be read (corrupt, or a newer format) is skipped, as on Android
        let savedNights = Self.load([String].self, from: folder?.appending(path: Self.nightsFile)) ?? []
        nights = Season.latestFirst(savedNights.compactMap(NightCodec.decode))
        unreadNights = savedNights.filter { NightCodec.decode($0) == nil }
        // A preset that can't be read (a newer format) is left out rather than misread
        let savedPresets = Self.load([String].self, from: folder?.appending(path: Self.presetsFile)) ?? []
        presets = savedPresets.compactMap(PresetCodec.decode)
        unreadPresets = savedPresets.filter { PresetCodec.decode($0) == nil }
        // The starting set until you change it, as on Android
        let savedChips = Self.load(String.self, from: folder?.appending(path: Self.chipSetFile))
            .flatMap(JSONValue.parse).flatMap { try? PrefsJson.decode($0) }
        chipSet = savedChips.map(ChipSetPrefs.decode) ?? ChipSetSettings()
    }

    static let setupFile = "tournament.json"
    static let bankFile = "bank.json"
    static let regularsFile = "regulars.json"
    static let presetsFile = "presets.json"
    static let nightsFile = "nights.json"
    static let chipSetFile = "chipset.json"

    static var defaultFolder: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    }

    /// Settles what the Bank recorded, as the Payouts tab and the Bank show it.
    func settlement() -> Settlement {
        let setup = setup
        return SettleTournament()(
            players: bank.entries(playerCount: setup.playerCount).map(\.player),
            eliminationOrder: bank.eliminationOrder, money: setup.money,
            weights: setup.payoutWeights, rounding: setup.payoutSettings.rounding
        )
    }

    private static func load<T: Decodable>(_ type: T.Type, from url: URL?) -> T? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        if let value = try? JSONDecoder().decode(type, from: data) { return value }
        // A file that can't be read (corrupt, or a newer format) is kept beside, since the next save writes over it
        try? data.write(to: url.appendingPathExtension("unreadable"), options: .atomic)
        return nil
    }

    private func save<T: Encodable>(_ value: T, to name: String) {
        guard let url = folder?.appending(path: name) else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try encoder.encode(value).write(to: url, options: .atomic)
        } catch {
            assertionFailure("Couldn't save \(name): \(error)")
        }
    }
}
