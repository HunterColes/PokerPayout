// Ports core/src/test/.../backup/BackupJsonTest.kt, BackupFileV1Test.kt (its file, word for word, and
// what it restores), PrefsJsonTest.kt's round trip, history/NightCsvTest.kt, and the merge rules of
// PresetsBackup, HistoryBackup and RegularsBackup.
import Foundation
import Testing
@testable import PokerPayoutKit

/// Android's backup-v1.json (core/src/test/resources/backup): every later version must restore it.
let backupV1 = #"""
{
  "format": "com.huntercoles.pokerpayout.backup",
  "schema": 1,
  "appVersion": "1.4.0",
  "created": "2026-10-08T21:14:03Z",
  "sections": {
    "presets": {
      "version": 1,
      "presets": [
        {
          "format": 1,
          "id": 1,
          "name": "Friday",
          "lastUsed": 1791460800000,
          "money": { "buyIn": 4000, "food": 500, "bounty": 0, "rebuy": 2000, "addOn": 0, "rebuyUntil": 4 },
          "blinds": {
            "minutes": 180,
            "levelMinutes": 20,
            "smallestChip": 25,
            "stack": 5000,
            "breakEvery": 4,
            "breakMinutes": 10,
            "breakNote": "Last rebuy",
            "anteFrom": 0
          },
          "payouts": { "weights": [50, 30, 20], "roundingCents": 100, "followsPlayers": false }
        }
      ]
    },
    "history": {
      "version": 1,
      "nights": [
        {
          "format": 1,
          "id": 4,
          "date": "2026-10-02",
          "structure": "Friday",
          "prizePool": 12000,
          "players": [
            {
              "name": "Dana",
              "place": 1,
              "entry": 5000,
              "rebuys": 1,
              "rebuyCents": 2000,
              "addOns": 0,
              "addOnCents": 0,
              "prize": 9000,
              "knockouts": 1,
              "bounties": 0
            },
            {
              "name": "Zoë, \"Ace\"",
              "place": 2,
              "entry": 5000,
              "rebuys": 0,
              "rebuyCents": 0,
              "addOns": 0,
              "addOnCents": 0,
              "prize": 3000,
              "knockouts": 0,
              "bounties": 0
            }
          ]
        }
      ]
    },
    "chipSet": {
      "version": 1,
      "files": {
        "chip_calculator_prefs": {
          "chip_inventory": { "string": "white:25:200;red:100:150;green:500:50" },
          "chip_inventory_reviewed": { "boolean": true },
          "denomination_count": { "int": 4 },
          "stack_shape": { "string": "bell" }
        }
      }
    },
    "game": {
      "version": 1,
      "files": {
        "tournament_prefs": {
          "bounty_mode": { "string": "mystery" },
          "buy_in": { "float": 12.5 },
          "player_count": { "int": 9 },
          "rebuy_per_player": { "float": 10.0 },
          "round_length_minutes": { "int": 20 }
        },
        "timer_prefs": {
          "break_every_levels": { "int": 4 },
          "break_message": { "string": "Last rebuy" },
          "clock_elapsed_ms": { "long": 2400000 },
          "has_timer_started": { "boolean": true },
          "timer_running": { "boolean": false }
        },
        "bank_prefs": {
          "player_buyin_1": { "boolean": true },
          "player_name_1": { "string": "Dana" },
          "player_rebuys_1": { "int": 2 }
        }
      }
    },
    "sound": {
      "version": 1,
      "files": {
        "audio_prefs": {
          "is_muted": { "boolean": false },
          "vibrate_cues": { "boolean": false },
          "volume": { "float": 0.6 }
        },
        "music_prefs": {
          "auto_play": { "boolean": true },
          "break_music": { "string": "QUIET" },
          "playlist": { "string": "{\"format\":1,\"tracks\":[]}" },
          "volume": { "float": 0.5 }
        }
      }
    },
    "tools": {
      "version": 1,
      "files": {
        "odds_calculator_prefs": { "four_colour_deck": { "boolean": true } },
        "seat_draw_prefs": { "seats_per_table": { "int": 6 } }
      }
    }
  }
}
"""#

@Suite struct BackupJsonTests {
    let meta = BackupMeta(appVersion: "1.4.0", created: BackupJson.date("2026-10-08T21:14:03Z"))
    let presets = JSONValue.object([("presets", .string("x"))])

    private func problem(_ text: String) -> BackupProblem? {
        do {
            _ = try BackupJson.read(text)
            return nil
        } catch {
            return error as? BackupProblem
        }
    }

    @Test func whatItWritesReadsBackSectionsWithTheirVersions() throws {
        let text = BackupJson.write(meta, [("presets", 1, presets), ("game", 3, .object([]))])
        let back = try BackupJson.read(text)
        #expect(back.meta == meta)
        #expect(back.sections["presets"] == RawSection(version: 1, payload: presets))
        #expect(back.sections["game"] == RawSection(version: 3, payload: .object([])))
    }

    @Test func theFileOpensWithItsFormatAndSchemaIndentedForReading() {
        let text = BackupJson.write(meta, [("presets", 1, presets)])
        #expect(text.hasPrefix("{\n  \"format\": \"com.huntercoles.pokerpayout.backup\",\n  \"schema\": 1,\n"))
        #expect(text.contains("\"created\": \"2026-10-08T21:14:03Z\""))
        #expect(text.hasSuffix("}\n"))
    }

    @Test func aFileWithoutAVersionOrDateStillReads() throws {
        let back = try BackupJson.read(#"{"format": "com.huntercoles.pokerpayout.backup", "schema": 1, "created": "last week", "sections": {}}"#)
        #expect(back.meta.appVersion == nil)
        #expect(back.meta.created == nil)
    }

    @Test func fieldsAndSectionsItDoesntKnowAreIgnored() throws {
        let back = try BackupJson.read("""
        {"format": "com.huntercoles.pokerpayout.backup", "schema": 1, "device": "Pixel", "sections": {
          "presets": {"version": 1, "presets": [], "note": "later"},
          "music": {"version": 4, "playlists": []}
        }}
        """)
        #expect(Set(back.sections.keys) == ["presets", "music"])
        #expect(back.sections["presets"]?.version == 1)
    }

    @Test func aByteOrderMarkAndLeadingSpaceAreFine() throws {
        #expect(try BackupJson.read("\u{FEFF}\n  " + BackupJson.write(meta, [])).meta == meta)
    }

    @Test func aFileThatIsntABackupSaysSo() {
        for text in ["", "hello", "date,structure,prize_pool\r\n2026-10-05,,100.00\r\n", "[1, 2, 3]", #"{"name": "another app's file"}"#,
                     #"{"format": "com.example.other", "schema": 1, "sections": {}}"#, "{ not json at all", "\u{89}PNG"] {
            #expect(problem(text) == .notBackup, "\(text)")
        }
    }

    @Test func aBackupCutShortOrEditedBadlyIsDamaged() {
        let whole = BackupJson.write(meta, [("presets", 1, presets)])
        let start = #"{"format": "com.huntercoles.pokerpayout.backup", "schema": 1"#
        for text in [
            String(whole.dropLast(10)),
            whole.replacingOccurrences(of: "\"schema\": 1", with: "\"schema\": \"one\""),
            whole.replacingOccurrences(of: "\"schema\": 1,", with: ""),
            whole.replacingOccurrences(of: "\"schema\": 1", with: "\"schema\": 0"),
            start + "}",
            start + #", "sections": []}"#,
            start + #", "sections": {"presets": []}}"#,
            start + #", "sections": {"presets": {"presets": []}}}"#,
            start + #", "sections": {"presets": {"version": 0}}}"#,
            start + #", "sections": {"presets": {"version": "1"}}}"#,
        ] {
            #expect(problem(text) == .damaged, "\(text)")
        }
    }

    @Test func aFileNestedAbsurdlyDeepIsDamagedNotRead() {
        let deep = #"{"format": "com.huntercoles.pokerpayout.backup", "schema": 1, "sections": {"x": "# +
            String(repeating: "[", count: 100_000) + String(repeating: "]", count: 100_000) + "}}"
        #expect(problem(deep) == .damaged)
    }

    @Test func bracketsInsideTextDontCountAsNesting() throws {
        let note = String(repeating: "[{", count: 100) + "\\\"]"
        let text = #"{"format": "com.huntercoles.pokerpayout.backup", "schema": 1, "sections": {}, "note": ""# + note + "\"}"
        #expect(try BackupJson.read(text).sections.isEmpty)
    }

    @Test func aBackupFromALaterLayoutAsksForAnUpdate() {
        #expect(problem(BackupJson.write(meta, []).replacingOccurrences(of: "\"schema\": 1", with: "\"schema\": 2")) == .newer)
    }

    @Test func aFileTooBigToBeABackupIsntRead() {
        #expect(problem("{" + String(repeating: " ", count: BackupJson.maxBytes) + "}") == .tooBig)
    }

    @Test func settingsKeepTheirTypes() throws {
        let values: [String: PrefValue] = [
            "player_count": .int(9), "buy_in_cents": .long(4_000), "volume": .float(0.8), "is_muted": .boolean(false),
            "break_message": .string("Last rebuy"), "tags": .strings(["a", "b"]),
        ]
        let json = PrefsJson.encode(values)
        #expect(try PrefsJson.decode(JSONValue.parse(json.pretty)!) == values)
        #expect(json.pretty.contains("\"float\": 0.8"))
        #expect(throws: BackupProblem.damaged) { try PrefsJson.decode(JSONValue.parse(#"{"a": {"int": 1.5}}"#)!) }
        #expect(throws: BackupProblem.damaged) { try PrefsJson.decode(JSONValue.parse(#"{"a": {"boolean": "yes"}}"#)!) }
        #expect(try PrefsJson.decode(JSONValue.parse(#"{"a": {"double": 1.5}}"#)!).isEmpty)
    }
}

@Suite struct BackupFileV1Tests {
    @Test func itsPreviewListsWhatItHolds() throws {
        let opened = try BackupContents.open(backupV1)
        #expect(opened.meta.appVersion == "1.4.0")
        #expect(opened.meta.created.map(BackupJson.iso) == "2026-10-08T21:14:03Z")
        #expect(opened.lines == ["1 preset", "1 night in History", "Chip set", "Tournament setup and tonight's game", "Sound settings"])
        // Android's tools: left out on the iPhone
        #expect(opened.unread == 1)
        #expect(opened.presets?.first?.name == "Friday")
        #expect(opened.nights?.first?.players[1].name == "Zoë, \"Ace\"")
    }

    @Test func itsChipSetReadsAsAndroidSavedIt() throws {
        let chipSet = try #require(try BackupContents.open(backupV1).chipSet)
        #expect(chipSet.inventory.encode() == "white:25:200;red:100:150;green:500:50")
        #expect(chipSet.inventoryReviewed)
        #expect(chipSet.maxColours == 4)
        #expect(chipSet.shape == .bellCurve)
        // Not in the file: the Tournament's stack and estimate
        #expect(chipSet.stackOverride == nil)
        #expect(chipSet.reserveOverride == nil)
    }

    @Test func aChipSetWrittenAndReadBackIsTheSame() throws {
        let settings = ChipSetSettings(
            inventory: .homeSet.withCount(.green, 175), inventoryReviewed: true, stackOverride: 7_500,
            shape: .exponentialDecay, maxColours: 6, reserveOverride: 3
        )
        let written = BackupContents(meta: BackupMeta(appVersion: "1.0 (iPhone)", created: nil), chipSet: settings).write()
        let read = try BackupContents.open(written)
        #expect(read.chipSet == settings)
        #expect(read.lines == ["Chip set"])
        // Android's keys and types
        #expect(written.contains("\"chip_calculator_prefs\""))
        #expect(written.contains("custom_total_chips"))
        #expect(ChipSetPrefs.encode(settings)["denomination_count"] == .int(6))
        #expect(ChipSetPrefs.encode(settings)["reserve_stacks"] == .int(3))
        #expect(ChipSetPrefs.encode(ChipSetSettings())["reserve_stacks"] == nil)
    }

    @Test func itsGameReadsAsAndroidBringsItUpToDate() throws {
        let game = try #require(try BackupContents.open(backupV1).game)
        #expect(game.playerCount == 9)
        #expect(game.buyInCents == 1_250) // v1.1.x's 12.5f
        #expect(game.rebuyCents == 1_000)
        #expect(game.bountyMode == .mystery)
        #expect(game.rakeBasisPoints == 0) // a backup from before the house rake has none
        #expect(game.roundLengthMinutes == 20)
        let dana = try #require(game.players.first { $0.id == 1 })
        #expect(dana.name == "Dana")
        #expect(dana.boughtIn)
        #expect(dana.rebuyPricesCents == [1_000, 1_000]) // priced once, as after an update
        #expect(game.players.count == 9)
        #expect(game.elapsedMillis == 2_400_000)
        #expect(game.started)
        #expect(game.breakMessage == "Last rebuy")
        #expect(game.breakEveryLevels == 4)
    }

    @Test func itsSoundReads() throws {
        let sound = try #require(try BackupContents.open(backupV1).sound)
        #expect(sound["is_muted"] == .boolean(false))
        #expect(sound["vibrate_cues"] == .boolean(false))
        #expect(sound["volume"] == .float(0.6))
        // The music's settings, without the playlist an older version kept there (it names that phone's files)
        let music = try #require(try BackupContents.open(backupV1).music)
        #expect(music == ["auto_play": .boolean(true), "break_music": .string("QUIET"), "volume": .float(0.5)])
        let written = try BackupContents.open(BackupContents(meta: BackupMeta(appVersion: nil, created: nil), music: music).write())
        #expect(written.music == music && written.lines == ["Sound settings"])
    }

    @Test func whatTheIPhoneWritesOpensAgainTheSame() throws {
        var opened = try BackupContents.open(backupV1)
        opened.unread = 0
        let again = try BackupContents.open(opened.write())
        #expect(again == opened)
    }

    @Test func aGameGoesThereAndBackExactly() {
        var game = AndroidGame()
        game.playerCount = 6
        game.buyInCents = 4_000
        game.bountyCents = 500
        game.bountyMode = .progressive
        game.rakeBasisPoints = 250
        game.payoutWeights = [50, 30, 20]
        game.payoutPreset = PayoutPreset.allCases.first { $0.weightsFor(3) == [50, 30, 20] }
        game.payoutRounding = .fiveDollars
        game.durationMinutes = 240
        game.started = true
        game.elapsedMillis = 3_723_000
        game.colorUpDoneAfterLevels = [4, 8]
        game.momentMarks = ["BUBBLE": 4, "HEADS_UP": 1]
        game.momentOut = 4
        var dana = AndroidBankPlayer(id: 1, name: "Dana")
        dana.boughtIn = true
        dana.rebuyPricesCents = [4_000, 3_500]
        var late = AndroidBankPlayer(id: 7, name: "Sam")
        late.boughtIn = true
        late.entryPrice = EntryPrice(buyInCents: 4_000, foodCents: 0, bountyCents: 500)
        late.reEntryOf = 3
        late.eliminatedBy = 1
        late.bountyDrawCents = 1_500
        late.outLevel = 5
        game.players = [dana] + (2...6).map { AndroidBankPlayer(id: $0) } + [late]
        game.eliminationOrder = [7]
        game.settlePaid = [Transfer(fromId: 0, toId: 1, amountCents: 4_500)]
        #expect(AndroidGame.read(game.files()) == game)
    }
}

@Suite struct NightCsvTests {
    private let header = "date,structure,prize_pool,players,place,player,points,buy_in,rebuys,rebuy_total,"
        + "add_ons,add_on_total,paid_in,prize,knockouts,bounties,won,net,rake,currency"

    private func night(_ date: String, _ names: [String], id: Int64, prizes: [Int64], structure: String? = nil) -> SavedNight {
        SavedNight(id: id, date: CalendarDay(date)!, structureName: structure, prizePoolCents: prizes.reduce(0, +), players: names.enumerated().map {
            NightPlayer(name: $0.element, place: $0.offset + 1, entryCents: 5_000, rebuys: 0, rebuyCents: 0, addOns: 0, addOnCents: 0,
                        prizeCents: $0.offset < prizes.count ? prizes[$0.offset] : 0, knockouts: 0, bountyCents: 0)
        })
    }

    @Test func oneRowPerPlayerPerNightTheOldestNightFirst() {
        let later = night("2026-10-05", ["Dana", "Marcus"], id: 2, prizes: [7_000, 3_000], structure: "Friday")
        let earlier = night("2026-09-12", ["Priya", "Theo", "Jo"], id: 1, prizes: [15_000])
        #expect(NightCsv.of([later, earlier], currency: .dollar).components(separatedBy: "\r\n") == [
            header,
            "2026-09-12,,150.00,3,1,Priya,3,50.00,0,0.00,0,0.00,50.00,150.00,0,0.00,150.00,100.00,0.00,$",
            "2026-09-12,,150.00,3,2,Theo,2,50.00,0,0.00,0,0.00,50.00,0.00,0,0.00,0.00,-50.00,0.00,$",
            "2026-09-12,,150.00,3,3,Jo,1,50.00,0,0.00,0,0.00,50.00,0.00,0,0.00,0.00,-50.00,0.00,$",
            "2026-10-05,Friday,100.00,2,1,Dana,2,50.00,0,0.00,0,0.00,50.00,70.00,0,0.00,70.00,20.00,0.00,$",
            "2026-10-05,Friday,100.00,2,2,Marcus,1,50.00,0,0.00,0,0.00,50.00,30.00,0,0.00,30.00,-20.00,0.00,$",
            "",
        ])
    }

    @Test func fieldsAreQuotedAndFormulasDefused() {
        #expect(NightCsv.field("a\"") == "\"a\"\"\"")
        #expect(NightCsv.field("\r") == "\"'\r\"")
        #expect(NightCsv.field("") == "")
        #expect(NightCsv.field("Smith, \"Ace\" Jr") == "\"Smith, \"\"Ace\"\" Jr\"")
        #expect(NightCsv.field("=1+1") == "'=1+1")
        #expect(NightCsv.amount(1_250) == "12.50")
        #expect(NightCsv.amount(-50) == "-0.50")
    }
}

@Suite struct BackupMergeTests {
    private func preset(_ id: Int64, _ name: String, buyIn: Int64 = 4_000) -> TournamentPreset {
        var setup = PresetSetup.defaults(players: 9, chipSet: nil)
        setup.money.buyInCents = buyIn
        return TournamentPreset(id: id, name: name, lastUsedMillis: 0, setup: setup)
    }

    @Test func presetsAddWhatsNewAndNameAClashFriday2() {
        let here = [preset(1, "Friday"), preset(2, "Deep")]
        let file = [preset(5, "Friday"), preset(6, "friday", buyIn: 6_000), preset(7, "Turbo")]
        let new = BackupMerge.presets(here: here, from: file)
        // The file's own spelling, numbered
        #expect(new.map(\.name) == ["friday 2", "Turbo"])
        // Merged again: nothing more
        #expect(BackupMerge.presets(here: here + new, from: file).isEmpty)
    }

    @Test func aNightIsTheSameNightWhateverItsNumber() {
        let player = NightPlayer(name: "Dana", place: 1, entryCents: 5_000, rebuys: 0, rebuyCents: 0, addOns: 0, addOnCents: 0, prizeCents: 5_000, knockouts: 0, bountyCents: 0)
        let night = SavedNight(id: 1, date: CalendarDay("2026-10-02")!, structureName: nil, prizePoolCents: 5_000, players: [player])
        var copy = night
        copy.id = 9
        var other = night
        other.id = 10
        other.date = CalendarDay("2026-10-09")!
        #expect(BackupMerge.nights(here: [night], from: [copy, other, other]).map(\.id) == [10])
    }

    @Test func regularsAddNewNamesAndMerges() {
        let day = CalendarDay("2026-10-01")!
        let result = BackupMerge.regulars(
            players: [KnownPlayer(name: "Dana", lastSeen: day)], merges: .none,
            from: [KnownPlayer(name: "dana", lastSeen: day), KnownPlayer(name: "Zed", lastSeen: day)],
            PlayerMerges.none.merge("Mike R.", into: "Mike")
        )
        #expect(result.players.map(\.name) == ["Dana", "Zed"])
        #expect(result.merges.resolve("Mike R.") == "Mike")
        #expect(result.added == 2)
    }
}
