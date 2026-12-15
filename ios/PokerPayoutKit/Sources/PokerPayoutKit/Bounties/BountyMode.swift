// Ports core/domain/model/BountyMode.kt and ProgressiveBounty.kt.

/// How knockouts pay. A game with no mode stored plays `.standard`.
public enum BountyMode: String, CaseIterable, Sendable {
    /// The knocked-out player's whole bounty goes to whoever knocked them out. The champion keeps their
    /// own and collects the ones nobody was credited with.
    case standard
    /// Progressive knockout (PKO): a knockout pays half the bounty in cash and adds the other half to
    /// the eliminator's own bounty (`ProgressiveBounty`).
    case progressive
    /// Mystery bounty: the bounties make one pool of envelopes (`MysteryBounty`); each knockout draws one.
    case mystery

    /// What the Tournament settings store; never rename one.
    public var key: String { rawValue }

    /// The mode stored under `key`; nothing stored, or anything unknown, is `.standard`.
    public static func fromKey(_ key: String?) -> BountyMode { key.flatMap(BountyMode.init(rawValue:)) ?? .standard }
}

/// Progressive knockout: a knockout splits the knocked-out player's bounty in two. The cash half is
/// rounded down and the odd cent goes onto the eliminator's bounty, so the halves add up exactly:
/// a $7.75 bounty pays $3.87 now and puts $3.88 on the eliminator's head.
public enum ProgressiveBounty {
    /// `cashCents` paid to the eliminator now, `headCents` added to the eliminator's own bounty.
    public struct Split: Equatable, Sendable {
        public var cashCents: Int64
        public var headCents: Int64

        public init(cashCents: Int64, headCents: Int64) {
            self.cashCents = cashCents
            self.headCents = headCents
        }
    }

    /// How `bountyCents` splits on a knockout.
    public static func split(_ bountyCents: Int64) -> Split {
        let bounty = max(bountyCents, 0)
        let cash = bounty / 2
        return Split(cashCents: cash, headCents: bounty - cash)
    }
}
