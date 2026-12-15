// Ports core/domain/usecase/BountyLedger.kt and SettleTournamentUseCase.kt.

/// What every player's knockouts are worth under the game's `BountyMode` (PP-035), worked out from what
/// the Bank recorded: who went out in what order, and who is credited with each knockout.
///
/// Every bounty in the pool ends with exactly one player: once the champion is known, the knockout
/// winnings, the champion's own bounty and the unclaimed bounties add up to the bounty pool to the
/// cent, in every mode.
struct BountyLedger {
    /// Knockouts credited to each player.
    var knockouts: [Int: Int]
    /// What those knockouts pay each player.
    var knockoutCents: [Int: Int64]
    /// The bounty on each player's head now, or when they went out.
    var heads: [Int: Int64]
    /// The champion's own bounty (mystery: the envelopes left); 0 until there is a champion.
    var championCents: Int64
    /// Bounties of knockouts nobody was credited with, for the champion; 0 until there is one.
    var unclaimedCents: Int64
    /// Mystery: the envelopes not drawn yet.
    var envelopesLeft: [Int64]

    /// `victim` went out; `eliminator` is credited with it, if anyone still at the table is.
    private struct Knockout {
        let victim: Int
        let eliminator: Int?
    }

    static func of(_ players: [BankPlayer], _ standings: Standings, _ money: MoneySettings) -> BountyLedger {
        var byId: [Int: BankPlayer] = [:]
        for player in players { byId[player.id] = player } // like Kotlin's associateBy: the last one wins
        let champion = standings.championId
        // In the order they went out. The champion was never knocked out, whatever a stale record says.
        let knockouts = standings.eliminated.filter { $0 != champion }.map { victim in
            Knockout(victim: victim, eliminator: byId[victim]?.eliminatedBy.flatMap { $0 != victim && byId[$0] != nil ? $0 : nil })
        }
        let bounty = max(money.bountyCents, 0)
        // Each entry's own bounty: today's amount, or what a late entry or re-entry paid (PP-116)
        let bounties = byId.mapValues { max($0.entryPrice?.bountyCents ?? bounty, 0) }
        switch money.bountyMode {
        case .standard: return standard(bounties, knockouts, champion)
        case .progressive: return progressive(bounties, knockouts, champion)
        case .mystery: return mystery(byId, knockouts, champion, bounty)
        }
    }

    /// Each knockout wins the whole bounty; the champion keeps theirs and takes the unclaimed ones.
    private static func standard(_ bounties: [Int: Int64], _ knockouts: [Knockout], _ champion: Int?) -> BountyLedger {
        var count: [Int: Int] = [:]
        var cents: [Int: Int64] = [:]
        var unclaimed: Int64 = 0
        for knockout in knockouts {
            let onHead = bounties[knockout.victim] ?? 0
            if let eliminator = knockout.eliminator {
                count[eliminator, default: 0] += 1
                cents[eliminator, default: 0] += onHead
            } else {
                unclaimed += onHead
            }
        }
        return BountyLedger(
            knockouts: count, knockoutCents: cents, heads: bounties,
            championCents: champion.map { bounties[$0] ?? 0 } ?? 0,
            unclaimedCents: champion != nil ? unclaimed : 0,
            envelopesLeft: []
        )
    }

    /// Replays the knockouts in order. Each pays half the knocked-out player's bounty to the eliminator
    /// and puts the other half on the eliminator's head (`ProgressiveBounty.split`). An eliminator already
    /// out by then (a knockout recorded late) has no head left to grow, so takes the whole bounty in cash.
    /// Bounties nobody was credited with wait for the champion, who also takes their own final bounty.
    private static func progressive(_ bounties: [Int: Int64], _ knockouts: [Knockout], _ champion: Int?) -> BountyLedger {
        var heads = bounties
        var cash: [Int: Int64] = [:]
        var count: [Int: Int] = [:]
        var out = Set<Int>()
        var unclaimed: Int64 = 0
        for knockout in knockouts {
            let onHead = heads[knockout.victim] ?? 0
            if let eliminator = knockout.eliminator {
                count[eliminator, default: 0] += 1
                if out.contains(eliminator) {
                    cash[eliminator, default: 0] += onHead
                } else {
                    let split = ProgressiveBounty.split(onHead)
                    cash[eliminator, default: 0] += split.cashCents
                    heads[eliminator] = (heads[eliminator] ?? 0) + split.headCents
                }
            } else {
                unclaimed += onHead
            }
            out.insert(knockout.victim)
        }
        return BountyLedger(
            knockouts: count, knockoutCents: cash, heads: heads,
            championCents: champion.map { heads[$0] ?? 0 } ?? 0,
            unclaimedCents: champion != nil ? unclaimed : 0,
            envelopesLeft: []
        )
    }

    /// Each credited knockout wins the envelope drawn for it. Knockouts nobody was credited with draw
    /// nothing, so their envelopes stay in the pool; the champion takes whatever is left. The envelopes
    /// are dealt for the entries made before the start; each late entry and re-entry (PP-116) adds one
    /// envelope holding its own bounty, and nothing is dealt again.
    private static func mystery(_ byId: [Int: BankPlayer], _ knockouts: [Knockout], _ champion: Int?, _ bounty: Int64) -> BountyLedger {
        let dealtFor = byId.values.filter { $0.entryPrice == nil }.count
        let late = byId.keys.sorted().compactMap { byId[$0]?.entryPrice?.bountyCents }
        let pool = MysteryBounty.envelopes(players: dealtFor, bountyCents: bounty).reduce(0, +)
            + MysteryBounty.lateEnvelopes(late).reduce(0, +)
        var count: [Int: Int] = [:]
        var cents: [Int: Int64] = [:]
        var drawn: [Int64] = []
        for knockout in knockouts {
            guard let eliminator = knockout.eliminator else { continue }
            let draw = byId[knockout.victim]?.bountyDrawCents.map { max($0, 0) }
            count[eliminator, default: 0] += 1
            cents[eliminator, default: 0] += draw ?? 0
            if let draw { drawn.append(draw) }
        }
        return BountyLedger(
            knockouts: count, knockoutCents: cents, heads: [:],
            // The envelopes left, as the pool holds them: everything dealt minus everything drawn
            championCents: champion != nil ? max(pool - drawn.reduce(0, +), 0) : 0,
            unclaimedCents: 0,
            envelopesLeft: MysteryBounty.left(players: dealtFor, bountyCents: bounty, drawn: drawn, late: late)
        )
    }
}

/// Works out what every player is owed, from what the Bank recorded.
///
/// - Places come from the elimination order (`Standings`) and pay their row of the one payout table
///   (`CalculatePayouts`).
/// - Each knocked-out player's bounty goes to whoever was credited with the knockout.
/// - The champion keeps their own bounty (the "King's Bounty") and also collects the bounty of every
///   player knocked out with nobody credited, so no bounty is left in the box.
/// - Progressive and mystery bounties (PP-035) follow their own rules (`BountyLedger`); every bounty
///   still ends with exactly one player.
/// - Rebuys and add-ons count at the price each was bought at (PP-085).
/// - Every `BankPlayer` is one entry (PP-116): the field, the places paid and the pools all count entries.
/// - The house rake (PP-145) comes off the prize pool before the places are paid, and stays with the
///   Bank (the host), as the food money does. Bounties are never raked.
public struct SettleTournament: Sendable {
    private let calculatePayouts: CalculatePayouts

    public init(calculatePayouts: CalculatePayouts = CalculatePayouts()) {
        self.calculatePayouts = calculatePayouts
    }

    public func callAsFunction(
        players: [BankPlayer], eliminationOrder: [Int], money: MoneySettings, weights: [Int], rounding: PayoutRounding,
        currency: AppCurrency = MoneyFormat.current
    ) -> Settlement {
        let standings = Standings(playerIds: players.map(\.id), eliminationOrder: eliminationOrder)
        let pool = PoolBreakdown.withRecordedPurchases(
            money: money, playerCount: players.count,
            rebuyCents: players.reduce(0) { $0 + $1.rebuyCostCents(money) },
            addOnCents: players.reduce(0) { $0 + $1.addOnCostCents(money) },
            recordedEntries: players.compactMap(\.entryPrice)
        )
        // The house rake (PP-145) comes off the prize money first; the places share the rest
        let table = calculatePayouts(pool: pool, weights: weights, playerCount: players.count, rounding: rounding, currency: currency)
        let champion = standings.championId
        let bounties = BountyLedger.of(players, standings, money)

        let settlements = players.map { player in
            let place = standings.placeOf(player.id)
            let isChampion = player.id == champion
            let rebuyCost = player.rebuyCostCents(money)
            let addOnCost = player.addOnCostCents(money)
            return PlayerSettlement(
                playerId: player.id,
                place: place,
                prizeCents: place.map { table.amountFor($0) } ?? 0,
                knockouts: bounties.knockouts[player.id] ?? 0,
                knockoutBountyCents: bounties.knockoutCents[player.id] ?? 0,
                kingsBountyCents: isChampion ? bounties.championCents : 0,
                unclaimedBountyCents: isChampion ? bounties.unclaimedCents : 0,
                costCents: player.entry(money).totalCents + rebuyCost + addOnCost,
                paidOut: player.paidOut,
                rebuyCostCents: rebuyCost,
                addOnCostCents: addOnCost,
                headBountyCents: bounties.heads[player.id] ?? 0
            )
        }

        let entriesPaid = players.filter(\.boughtIn).reduce(0) { $0 + $1.entry(money).totalCents }
        return Settlement(
            pool: pool, payoutTable: table, standings: standings, players: settlements,
            paidInCents: entriesPaid + pool.rebuyCents + pool.addOnCents,
            bountyMode: money.bountyMode, envelopesLeft: bounties.envelopesLeft
        )
    }
}
