// Ports core/src/test/.../domain/history/NightCodecTest.kt.
import Foundation
import Testing
@testable import PokerPayoutKit

/// A saved night as text (PP-037): every field comes back exactly, and anything that isn't a readable
/// format-1 night (corrupt, another format, a field missing or out of range) is skipped, never thrown.
@Suite struct NightCodecTests {
    /// Every field off its default, with text that needs escaping.
    static let everyField = SavedNight(
        id: 12, date: CalendarDay("2026-10-05")!, structureName: "Friday \"deep\" stack, slow", prizePoolCents: 45_050,
        players: [
            NightPlayer(name: "Dana ♠", place: 1, entryCents: 5_000, rebuys: 2, rebuyCents: 8_050, addOns: 1, addOnCents: 1_000, prizeCents: 22_500, knockouts: 3, bountyCents: 1_500),
            NightPlayer(name: "Marcus, Jr", place: 2, entryCents: 5_000, rebuys: 0, rebuyCents: 0, addOns: 1, addOnCents: 1_000, prizeCents: 13_050, knockouts: 1, bountyCents: 500),
            NightPlayer(name: "Line\nbreak", place: 3, entryCents: 5_000, rebuys: 1, rebuyCents: 4_000, addOns: 0, addOnCents: 0, prizeCents: 9_500, knockouts: 0, bountyCents: 0),
        ]
    )

    /// A night on `date` where `names` finish in that order, each paying $50.
    private func night(_ date: String, _ names: [String], id: Int64, prizes: [Int64] = []) -> SavedNight {
        SavedNight(
            id: id, date: CalendarDay(date)!, structureName: nil, prizePoolCents: prizes.reduce(0, +),
            players: names.enumerated().map { index, name in
                NightPlayer(name: name, place: index + 1, entryCents: 5_000, rebuys: 0, rebuyCents: 0, addOns: 0, addOnCents: 0,
                            prizeCents: index < prizes.count ? prizes[index] : 0, knockouts: 0, bountyCents: 0)
            }
        )
    }

    private func json(_ night: SavedNight = everyField) -> [String: Any] {
        try! JSONSerialization.jsonObject(with: Data(NightCodec.encode(night).utf8)) as! [String: Any]
    }

    private func text(_ json: [String: Any]) -> String {
        String(decoding: try! JSONSerialization.data(withJSONObject: json), as: UTF8.self)
    }

    /// `everyField` saved, with `change` made to it.
    private func mutated(_ change: (inout [String: Any]) -> Void) -> String {
        var saved = json()
        change(&saved)
        return text(saved)
    }

    /// `everyField` saved, with `change` made to player `index`.
    private func player(_ index: Int, _ change: @escaping (inout [String: Any]) -> Void) -> String {
        mutated { json in
            var players = json["players"] as! [[String: Any]]
            change(&players[index])
            json["players"] = players
        }
    }

    @Test func everyFieldComesBackExactly() {
        #expect(NightCodec.decode(NightCodec.encode(Self.everyField)) == Self.everyField)
        let unnamed = night("2025-12-31", ["Priya", "Theo"], id: 3, prizes: [10_000])
        #expect(NightCodec.decode(NightCodec.encode(unnamed)) == unnamed)
    }

    /// PP-145: a night with a house rake keeps it; one without is written as before (no "rake" key), and a
    /// night saved before the rake reads as none.
    @Test func theHouseRakeComesBackAndANightWithoutOneIsWrittenAsBefore() {
        var raked = Self.everyField
        raked.rakeCents = 2_375
        #expect(NightCodec.decode(NightCodec.encode(raked)) == raked)
        #expect((json(raked)["rake"] as? NSNumber)?.int64Value == 2_375)
        #expect(json()["rake"] == nil)
        #expect(NightCodec.decode(text(json()))?.rakeCents == 0)
        var negative = json(raked)
        negative["rake"] = -1
        #expect(NightCodec.decode(text(negative)) == nil)
    }

    @Test func playersComeBackInFinishingOrderWhateverOrderTheyWereWrittenIn() {
        let shuffled = mutated { json in
            let players = json["players"] as! [Any]
            json["players"] = [players[2], players[0], players[1]]
        }
        #expect(NightCodec.decode(shuffled) == Self.everyField)
    }

    @Test func unknownFieldsAreIgnoredSoALaterVersionCanAddSome() {
        let extra = mutated { json in
            json["venue"] = "Dana's"
            var players = json["players"] as! [[String: Any]]
            players[0]["seat"] = 4
            json["players"] = players
        }
        #expect(NightCodec.decode(extra) == Self.everyField)
    }

    @Test func anythingElseIsSkippedNeverThrown() {
        let broken: [String?] = [
            nil, "", "   ", "{not json", "[1, 2]",
            mutated { $0["format"] = 2 },
            mutated { $0.removeValue(forKey: "format") },
            mutated { $0.removeValue(forKey: "date") },
            mutated { $0["date"] = "2026-02-30" },
            mutated { $0["date"] = "last friday" },
            mutated { $0["id"] = 0 },
            mutated { $0["prizePool"] = -1 },
            mutated { $0["players"] = [Any]() },
            mutated { $0["players"] = "Dana" },
            player(1) { $0["place"] = 1 },
            player(2) { $0["place"] = 4 },
            player(0) { $0["name"] = "  " },
            player(0) { $0.removeValue(forKey: "prize") },
            player(1) { $0["rebuyCents"] = -100 },
            player(1) { $0["knockouts"] = "two" },
        ]
        for text in broken { #expect(NightCodec.decode(text) == nil, "read: \(text ?? "nil")") }
    }

    /// The saved format: renaming a key would lose every saved night.
    @Test func theSavedKeys() {
        let saved = json()
        #expect(Set(saved.keys) == ["format", "id", "date", "structure", "prizePool", "players"])
        #expect((saved["format"] as? NSNumber)?.intValue == 1)
        #expect(saved["date"] as? String == "2026-10-05")
        let first = (saved["players"] as! [[String: Any]])[0]
        #expect(Set(first.keys) == ["name", "place", "entry", "rebuys", "rebuyCents", "addOns", "addOnCents", "prize", "knockouts", "bounties"])
        // A night played with no preset has no structure key
        #expect(json(night("2026-01-01", ["Dana"], id: 1))["structure"] == nil)
    }
}
