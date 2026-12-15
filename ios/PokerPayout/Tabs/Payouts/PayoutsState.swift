import Foundation
import PokerPayoutKit

/// The Payouts tab (S6), ported from PayoutsUiState.kt and PayoutsViewModel.kt: the pool, the structure,
/// the table, the bubble and the bounties, worked out from one settlement of what the Bank recorded (the
/// same one the Bank shows), so they agree with it to the cent. Saving the night to History comes with
/// the History screen.
struct PayoutsState {
    var playerCount: Int
    var pool: PoolBreakdown
    var rebuyCount: Int
    var addOnCount: Int
    var settings: PayoutSettings
    var table: PayoutTable
    /// What 1st would get under each preset, at today's places and rounding.
    var firstPlaceByPreset: [PayoutPreset: Int64]
    var recommendedPlaces: Int
    var maxPlaces: Int
    var rows: [PayoutRowModel]
    var bubble: BubbleModel
    var bounties: BountiesModel
    /// The structure can't change while the clock runs.
    var isLocked: Bool

    var places: Int { table.places.count }

    /// The table's rows add up to the prize pool, to the cent (always, by construction; shown as a check).
    var addsUp: Bool { !table.places.isEmpty && table.totalCents == table.prizePoolCents }

    /// #50, #65: the rounding step leaves only 1st paid, so 1st takes it all.
    var stepPaysFirstAll: Bool { playerCount > 1 && pool.prizePoolCents > 0 && maxPlaces == 1 }

    /// The smallest step is already picked, so a smaller one is no fix (#65).
    var onSmallestStep: Bool { settings.rounding == PayoutRounding.allCases.first }

    init(setup: TournamentSetup, bank: BankRecord, settlement: Settlement) {
        let calculate = CalculatePayouts()
        let entries = bank.entries(playerCount: setup.playerCount)
        // Every entry counts, late entries and re-entries too (PP-116), as the Bank settles them
        let field = entries.count
        let names = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, bank.name($0.id)) })
        let settings = setup.payoutSettings
        let places = max(settlement.payoutTable.places.count, 1)
        // The stepper stops at the most places that each pay something
        let payable = calculate.payablePlaces(prizePoolCents: settlement.pool.prizePoolCents, settings: settings, playerCount: field)

        playerCount = field
        pool = settlement.pool
        rebuyCount = entries.reduce(0) { $0 + $1.rebuyPricesCents.count }
        addOnCount = entries.reduce(0) { $0 + $1.addOnPricesCents.count }
        self.settings = settings
        table = settlement.payoutTable
        firstPlaceByPreset = Dictionary(uniqueKeysWithValues: PayoutPreset.allCases.map { preset in
            (preset, calculate(pool: settlement.pool, weights: preset.weightsFor(places), playerCount: field, rounding: settings.rounding).amountFor(1))
        })
        recommendedPlaces = min(PayoutPlaces.recommended(field), payable)
        maxPlaces = payable
        rows = Self.rows(settlement, names)
        bubble = Self.bubble(settlement, field)
        bounties = Self.bounties(settlement, entries, names, perHead: setup.bountyCents)
        isLocked = setup.clockRunning
    }

    private static func rows(_ settlement: Settlement, _ names: [Int: String]) -> [PayoutRowModel] {
        let pool = settlement.payoutTable.prizePoolCents
        return settlement.payoutTable.places.map { row in
            PayoutRowModel(
                place: row.place,
                amountCents: row.amountCents,
                // The rounded amount's share, not the weight's: $130 of $450 is 28.9%, whatever 20/70 says.
                sharePercent: pool > 0 ? Double(row.amountCents) * 100 / Double(pool) : row.sharePercent,
                holderName: settlement.standings.playerAt(row.place).flatMap { names[$0] }
            )
        }
    }

    private static func bubble(_ settlement: Settlement, _ playerCount: Int) -> BubbleModel {
        let paid = settlement.payoutTable.places.count
        let decided = Set(settlement.standings.placeByPlayer.values)
        let seats = stride(from: playerCount, through: 1, by: -1).map { place in
            let state: SeatState = switch (decided.contains(place), place <= paid) {
            case (true, true): .cashed
            case (true, false): .out
            case (false, true): .money
            case (false, false): .bubble
            }
            return SeatModel(place: place, state: state)
        }
        let stillIn = playerCount - settlement.standings.eliminated.count
        return BubbleModel(
            seats: seats,
            moreOutToMoney: max(stillIn - paid, 0),
            nextOutPlace: settlement.championId == nil && stillIn > 1 ? stillIn : nil
        )
    }

    /// Who claimed which bounties, and for how much: in every bounty mode a claim is what the settlement
    /// pays its eliminator for knockouts, so the card agrees with the Bank to the cent.
    private static func bounties(_ settlement: Settlement, _ entries: [BankEntry], _ names: [Int: String], perHead: Int64) -> BountiesModel {
        let champion = settlement.championId
        let creditedTo = Dictionary(entries.map { ($0.id, $0.eliminatedBy) }, uniquingKeysWith: { _, last in last })
        var order: [Int] = []
        var victimsBy: [Int: [Int]] = [:]
        for victim in settlement.standings.eliminated where victim != champion {
            guard let eliminator = creditedTo[victim] ?? nil, eliminator != victim, names[eliminator] != nil,
                  settlement.forPlayer(eliminator) != nil else { continue }
            if victimsBy[eliminator] == nil { order.append(eliminator) }
            victimsBy[eliminator, default: []].append(victim)
        }
        let claims = order.map { eliminator in
            BountyClaim(
                name: names[eliminator] ?? "",
                victims: victimsBy[eliminator]!.map { names[$0] ?? "" },
                cents: settlement.forPlayer(eliminator)?.knockoutBountyCents ?? 0
            )
        }
        let championOwed = champion.flatMap { settlement.forPlayer($0) }
        let championCents = (championOwed?.kingsBountyCents ?? 0) + (championOwed?.unclaimedBountyCents ?? 0)
        return BountiesModel(
            perHeadCents: perHead,
            claims: claims,
            stillOutCents: max(settlement.pool.bountyPoolCents - claims.reduce(0) { $0 + $1.cents } - championCents, 0),
            championName: champion.flatMap { names[$0] },
            championCents: championCents,
            foodCents: settlement.pool.foodCents,
            mode: settlement.bountyMode,
            envelopes: perHead > 0 ? names.count : 0
        )
    }
}

/// One paid place. `sharePercent` is the rounded amount's share of the pool, not the raw weight.
struct PayoutRowModel: Identifiable {
    var place: Int
    var amountCents: Int64
    var sharePercent: Double
    /// Who finished there, once decided.
    var holderName: String?

    var id: Int { place }
}

/// One finishing place on the bubble strip, worst to best.
enum SeatState {
    /// Decided, outside the money.
    case out
    /// Decided, in the money.
    case cashed
    /// Still to be decided, outside the money.
    case bubble
    /// Still to be decided, in the money.
    case money
}

struct SeatModel: Identifiable {
    var place: Int
    var state: SeatState
    var id: Int { place }
}

/// How far the money is: `moreOutToMoney` players still to go out before everyone left is paid.
struct BubbleModel {
    var seats: [SeatModel] = []
    var moreOutToMoney = 0
    /// The place the next player out finishes in; nil once there is a champion.
    var nextOutPlace: Int?
}

/// Bounties claimed so far: who knocked out whom.
struct BountyClaim: Identifiable {
    var name: String
    var victims: [String]
    var cents: Int64
    var id: String { name }
}

struct BountiesModel {
    var perHeadCents: Int64 = 0
    var claims: [BountyClaim] = []
    /// Bounties not claimed yet.
    var stillOutCents: Int64 = 0
    /// Once there is a champion: their own bounty plus the unclaimed ones; progressive, their grown
    /// bounty; mystery, the envelopes left.
    var championName: String?
    var championCents: Int64 = 0
    var foodCents: Int64 = 0
    var mode: BountyMode = .standard
    /// Mystery bounties: how many envelopes the pool started with (one per player).
    var envelopes = 0
}

/// The Payouts tab's words, from strings_payouts.xml.
enum PayoutsText {
    static func money(_ cents: Int64) -> String { FormatUtils.formatMoney(cents) }

    static func subtitle(places: Int, pool: Int64) -> String {
        "\(money(pool)) prize pool · \(places) \(places == 1 ? "place" : "places") paid"
    }

    /// "9 buy-ins $360 · 1 rebuy $40 · 5 add-ons $50"; the house rake has a line of its own (`rakeLine`).
    static func poolSources(_ state: PayoutsState) -> String {
        func part(_ count: Int, _ one: String, _ many: String, _ cents: Int64) -> String {
            "\(count) \(count == 1 ? one : many) \(money(cents))"
        }
        var parts = [part(state.playerCount, "buy-in", "buy-ins", state.pool.buyInCents)]
        if state.rebuyCount > 0 { parts.append(part(state.rebuyCount, "rebuy", "rebuys", state.pool.rebuyCents)) }
        if state.addOnCount > 0 { parts.append(part(state.addOnCount, "add-on", "add-ons", state.pool.addOnCents)) }
        return parts.joined(separator: " · ")
    }

    /// "5% house rake −$20" (a minus sign, not a hyphen); nil without a rake.
    static func rakeLine(_ pool: PoolBreakdown) -> String? {
        pool.rake.isNone ? nil : "\(pool.rake.label) house rake −\(money(pool.rakeCents))"
    }

    /// "29%"; one decimal for a share under 10% ("4.5%").
    static func share(_ percent: Double) -> String {
        if percent < 10 {
            let text = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), percent)
            return (text.hasSuffix(".0") ? String(text.dropLast(2)) : text) + "%"
        }
        return "\(Int(percent.rounded()))%"
    }

    /// The text Share sends (PayoutsShareText.kt's main lines).
    static func shareText(_ state: PayoutsState) -> String {
        var lines = ["Poker night payouts", "Prize pool \(money(state.pool.prizePoolCents)) (\(poolSources(state)))"]
        if let rake = rakeLine(state.pool) { lines.append(rake) }
        for row in state.rows {
            let line = "\(ordinalOf(row.place)): \(money(row.amountCents))"
            lines.append(row.holderName.map { "\(line) · \($0)" } ?? line)
        }
        let structure = state.settings.preset?.label ?? "Custom"
        lines.append("\(structure), rounded to \(state.settings.rounding.label)")
        return lines.joined(separator: "\n")
    }
}
