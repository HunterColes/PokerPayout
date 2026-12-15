// Ports core/domain/model/MysteryBounty.kt.

/// Mystery bounties. Every player's bounty goes into one pool of envelopes, one per player, together
/// worth players × bounty to the cent. Each knockout draws one envelope at random from those left. The
/// champion takes every envelope still in the pool.
public enum MysteryBounty {
    /// `count` envelopes of `cents` each.
    public struct EnvelopeGroup: Equatable, Sendable {
        public var cents: Int64
        public var count: Int

        public init(cents: Int64, count: Int) {
            self.cents = cents
            self.count = count
        }
    }

    /// The default envelopes for `players` at `bountyCents` each, biggest first: about one in ten big,
    /// two in ten middling (two small ones each), the rest small; the big ones hold what is left. Amounts
    /// are whole "nice" units of at most a quarter of the bounty, so nine players at $5 get 1 × $15,
    /// 2 × $6 and 6 × $3. A bounty too small to split that way gives every envelope the bounty itself.
    public static func envelopes(players: Int, bountyCents: Int64) -> [Int64] {
        if players <= 0 || bountyCents <= 0 { return [] }
        return deal(players, Int64(players) * bountyCents, unitFor(bountyCents))
    }

    /// `envelopes` without the ones already `drawn` (each drawn amount takes one envelope out).
    public static func remaining(_ envelopes: [Int64], drawn: [Int64]) -> [Int64] {
        var left = envelopes
        for cents in drawn {
            if let index = left.firstIndex(of: cents) { left.remove(at: index) }
        }
        return left
    }

    /// Late entries and re-entries: one envelope each holding that entry's own bounty, biggest first;
    /// an entry without a bounty adds none.
    public static func lateEnvelopes(_ bountiesCents: [Int64]) -> [Int64] {
        bountiesCents.filter { $0 > 0 }.sorted(by: >)
    }

    /// The envelopes still in the pool for `players` at `bountyCents`, plus one per late entry, once
    /// `drawn` have been drawn. If the player count changed after a draw so a drawn envelope isn't in the
    /// new deal, the money left is dealt again into one envelope for each one not yet drawn.
    public static func left(players: Int, bountyCents: Int64, drawn: [Int64], late: [Int64] = []) -> [Int64] {
        let dealt = (envelopes(players: players, bountyCents: bountyCents) + lateEnvelopes(late)).sorted(by: >)
        let rest = remaining(dealt, drawn: drawn)
        let everyDrawFromThisDeal = rest.count + drawn.count == dealt.count
        let count = dealt.count - drawn.count
        if everyDrawFromThisDeal { return rest }
        if count <= 0 { return [] }
        let unit = unitFor(bountyCents > 0 ? bountyCents : dealt[0])
        return deal(count, max(dealt.reduce(0, +) - drawn.reduce(0, +), 0), unit)
    }

    /// One of `envelopesLeft`, each as likely as the next; nil when there are none.
    public static func draw<R: RandomNumberGenerator>(_ envelopesLeft: [Int64], using random: inout R) -> Int64? {
        envelopesLeft.isEmpty ? nil : envelopesLeft[Int.random(in: 0..<envelopesLeft.count, using: &random)]
    }

    /// The envelopes as "1 × $15, 2 × $6, 6 × $3": each amount with how many hold it, biggest first.
    public static func groups(_ envelopes: [Int64]) -> [EnvelopeGroup] {
        Dictionary(grouping: envelopes, by: { $0 })
            .map { EnvelopeGroup(cents: $0.key, count: $0.value.count) }
            .sorted { $0.cents > $1.cents }
    }

    /// `count` envelopes (at least one) holding `totalCents` in whole `unit`s: a few big, some middling,
    /// many small, biggest first. Too little to split that way, it is split evenly. Leftover units go to
    /// the first envelopes, one each; cents short of a unit go to the first.
    private static func deal(_ count: Int, _ totalCents: Int64, _ unit: Int64) -> [Int64] {
        let totalUnits = totalCents / unit
        let big = ((count + bigEvery / 2) / bigEvery).clamped(1, count)
        let middle = min((count + middleEvery / 2) / middleEvery, count - big)
        let small = count - big - middle
        let smallUnits = totalUnits / Int64(big * bigWeight + middle * middleWeight + small)
        let units: [Int64]
        if smallUnits < 1 {
            units = spread(totalUnits, count)
        } else {
            let middleUnits = smallUnits * Int64(middleWeight)
            let bigUnits = totalUnits - Int64(middle) * middleUnits - Int64(small) * smallUnits
            units = spread(bigUnits, big) + Array(repeating: middleUnits, count: middle) + Array(repeating: smallUnits, count: small)
        }
        let oddCents = totalCents % unit
        return units.enumerated().map { index, share in share * unit + (index == 0 ? oddCents : 0) }
    }

    /// `total` split into `count` parts as evenly as can be, the bigger ones first.
    private static func spread(_ total: Int64, _ count: Int) -> [Int64] {
        (0..<count).map { index in total / Int64(count) + (Int64(index) < total % Int64(count) ? 1 : 0) }
    }

    /// The biggest nice unit that divides the bounty and fits in it at least four times; else a cent.
    private static func unitFor(_ bountyCents: Int64) -> Int64 {
        niceUnits.first { $0 * minUnitsPerBounty <= bountyCents && bountyCents % $0 == 0 } ?? 1
    }

    private static let bigEvery = 10
    private static let middleEvery = 5
    private static let bigWeight = 5
    private static let middleWeight = 2
    private static let minUnitsPerBounty: Int64 = 4
    private static let niceUnits: [Int64] = [10_000, 5_000, 2_500, 1_000, 500, 250, 100, 50, 25, 10, 5, 1]
}
