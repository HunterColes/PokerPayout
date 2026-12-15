// Ports core/domain/model/Settlement.kt (BankPlayer, PlayerSettlement, Settlement). EntryPrice is in
// Payouts/Pools.swift.

/// One entry as the Bank records it: a seat in the tournament with its own stack, bounty and finishing
/// place. Who is out comes from the elimination order.
///
/// Each rebuy and add-on keeps the price it was bought at (PP-085): `rebuyPricesCents` and
/// `addOnPricesCents` list them, oldest first, and when given they are the purchases (`rebuys` and
/// `addOns` are then ignored). Without them, every purchase costs today's amount from `MoneySettings`.
///
/// **Late entries and re-entries** (PP-116). An entry made once the clock is running keeps the price it
/// was bought at (`entryPrice`), and in a mystery game its bounty is one more envelope. A re-entry is a
/// new entry for a player who was knocked out, with `reEntryOf` naming that player's first entry. The
/// earlier entry keeps its knockout and its place, so places count entries; the settle-up and History
/// add a player's entries together (`people`).
public struct BankPlayer: Equatable, Sendable {
    public var id: Int
    public var boughtIn: Bool
    public var paidOut: Bool
    public var rebuys: Int
    public var addOns: Int
    /// Who knocked this player out; nil if nobody was credited.
    public var eliminatedBy: Int?
    public var rebuyPricesCents: [Int64]?
    public var addOnPricesCents: [Int64]?
    /// Mystery bounties (PP-035): the envelope drawn when this player was knocked out, won by whoever is
    /// credited with the knockout; nil if none was drawn.
    public var bountyDrawCents: Int64?
    /// A late entry or a re-entry: what it paid to sit down, at the price then; nil: today's amounts.
    public var entryPrice: EntryPrice?
    /// A re-entry: the id of the same player's first entry; nil for a first entry.
    public var reEntryOf: Int?

    public init(
        id: Int, boughtIn: Bool = false, paidOut: Bool = false, rebuys: Int = 0, addOns: Int = 0,
        eliminatedBy: Int? = nil, rebuyPricesCents: [Int64]? = nil, addOnPricesCents: [Int64]? = nil,
        bountyDrawCents: Int64? = nil, entryPrice: EntryPrice? = nil, reEntryOf: Int? = nil
    ) {
        self.id = id
        self.boughtIn = boughtIn
        self.paidOut = paidOut
        self.rebuys = rebuys
        self.addOns = addOns
        self.eliminatedBy = eliminatedBy
        self.rebuyPricesCents = rebuyPricesCents
        self.addOnPricesCents = addOnPricesCents
        self.bountyDrawCents = bountyDrawCents
        self.entryPrice = entryPrice
        self.reEntryOf = reEntryOf
    }

    /// What this entry paid (or owes) to sit down.
    public func entry(_ money: MoneySettings) -> EntryPrice { entryPrice ?? .of(money) }

    /// What this player's rebuys cost, at the prices they were bought at.
    public func rebuyCostCents(_ money: MoneySettings) -> Int64 {
        rebuyPricesCents?.reduce(0, +) ?? Int64(rebuys) * money.rebuyCents
    }

    /// What this player's add-ons cost, at the prices they were bought at.
    public func addOnCostCents(_ money: MoneySettings) -> Int64 {
        addOnPricesCents?.reduce(0, +) ?? Int64(addOns) * money.addOnCents
    }

    /// Who each entry in `players` belongs to (PP-116): entry id to the id of that player's first entry.
    /// A re-entry of a re-entry belongs to the first entry too; one naming an entry that isn't an earlier
    /// one in `players` (stale saved data) counts as a player of its own.
    public static func people(_ players: [BankPlayer]) -> [Int: Int] {
        var person: [Int: Int] = [:]
        for player in players.sortedStable(by: { $0.id < $1.id }) {
            person[player.id] = player.reEntryOf.flatMap { $0 < player.id ? person[$0] : nil } ?? player.id
        }
        return person
    }
}

/// What one player has won and paid, in cents.
public struct PlayerSettlement: Equatable, Sendable {
    public var playerId: Int
    /// Finishing place, once decided.
    public var place: Int?
    /// This place's row of the payout table; 0 outside the money or while undecided.
    public var prizeCents: Int64
    public var knockouts: Int
    /// What this player's knockouts pay: a bounty each (standard), the cash halves (progressive) or the
    /// envelopes drawn (mystery).
    public var knockoutBountyCents: Int64
    /// The champion's own bounty: nobody knocked them out, so they keep it. Progressive: their final
    /// bounty, grown by their knockouts. Mystery: every envelope left in the pool.
    public var kingsBountyCents: Int64
    /// Bounties of players knocked out with nobody credited. They go to the champion.
    public var unclaimedBountyCents: Int64
    /// Buy-in, food and bounty, plus this player's rebuys and add-ons.
    public var costCents: Int64
    public var paidOut: Bool
    /// The part of `costCents` spent on rebuys, at the prices paid.
    public var rebuyCostCents: Int64
    /// The part of `costCents` spent on add-ons, at the prices paid.
    public var addOnCostCents: Int64
    /// The bounty on this player's head: what knocking them out is worth now, or was worth when they went
    /// out. Mystery: 0 (a knockout draws an envelope instead).
    public var headBountyCents: Int64

    public init(
        playerId: Int, place: Int?, prizeCents: Int64, knockouts: Int, knockoutBountyCents: Int64,
        kingsBountyCents: Int64, unclaimedBountyCents: Int64, costCents: Int64, paidOut: Bool,
        rebuyCostCents: Int64 = 0, addOnCostCents: Int64 = 0, headBountyCents: Int64 = 0
    ) {
        self.playerId = playerId
        self.place = place
        self.prizeCents = prizeCents
        self.knockouts = knockouts
        self.knockoutBountyCents = knockoutBountyCents
        self.kingsBountyCents = kingsBountyCents
        self.unclaimedBountyCents = unclaimedBountyCents
        self.costCents = costCents
        self.paidOut = paidOut
        self.rebuyCostCents = rebuyCostCents
        self.addOnCostCents = addOnCostCents
        self.headBountyCents = headBountyCents
    }

    public var winningsCents: Int64 { prizeCents + knockoutBountyCents + kingsBountyCents + unclaimedBountyCents }
    public var netCents: Int64 { winningsCents - costCents }
}

/// Who is owed what. Every place in `payoutTable` and every bounty in the pool belongs to exactly one
/// player, so the winnings of any group of players never exceed `PoolBreakdown.payableCents`, and once
/// the champion is known (`isComplete`) all winnings add up to it exactly.
public struct Settlement: Sendable {
    public var pool: PoolBreakdown
    public var payoutTable: PayoutTable
    public var standings: Standings
    public var players: [PlayerSettlement]
    /// Entry fees of players marked as bought in, plus every recorded rebuy and add-on.
    public var paidInCents: Int64
    public var bountyMode: BountyMode
    /// Mystery bounties: the envelopes not drawn yet, biggest first; empty in the other modes.
    public var envelopesLeft: [Int64]

    public init(
        pool: PoolBreakdown, payoutTable: PayoutTable, standings: Standings, players: [PlayerSettlement],
        paidInCents: Int64, bountyMode: BountyMode = .standard, envelopesLeft: [Int64] = []
    ) {
        self.pool = pool
        self.payoutTable = payoutTable
        self.standings = standings
        self.players = players
        self.paidInCents = paidInCents
        self.bountyMode = bountyMode
        self.envelopesLeft = envelopesLeft
    }

    public var championId: Int? { standings.championId }

    /// Every place is decided, so every prize and bounty has an owner.
    public var isComplete: Bool { championId != nil }

    /// Winnings of the players marked as paid.
    public var paidOutCents: Int64 { players.filter(\.paidOut).reduce(0) { $0 + $1.winningsCents } }

    /// Winnings assigned so far; equals `PoolBreakdown.payableCents` when `isComplete`.
    public var assignedCents: Int64 { players.reduce(0) { $0 + $1.winningsCents } }

    public func forPlayer(_ playerId: Int) -> PlayerSettlement? { players.first { $0.playerId == playerId } }
}
