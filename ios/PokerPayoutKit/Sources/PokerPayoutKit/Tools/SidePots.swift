// Ports tools-feature's table/SidePots.kt.

/// What one player put into the pot this hand, in chips, and whether they have folded.
public struct Contribution: Equatable, Sendable {
    public var chips: Int64
    public var folded: Bool

    public init(_ chips: Int64, folded: Bool = false) {
        self.chips = chips
        self.folded = folded
    }
}

/// One pot: every player's chips above `from` and up to `upTo`. `players` is everyone with chips in it,
/// folded or not; `eligible` the players still in who can win it (never empty). Both by index.
public struct Pot: Equatable, Sendable {
    public var chips: Int64
    public var from: Int64
    public var upTo: Int64
    public var players: [Int]
    public var eligible: [Int]

    public init(chips: Int64, from: Int64, upTo: Int64, players: [Int], eligible: [Int]) {
        self.chips = chips
        self.from = from
        self.upTo = upTo
        self.players = players
        self.eligible = eligible
    }
}

/// Chips one player bet that nobody matched: they go back to `player`.
public struct Uncalled: Equatable, Sendable {
    public var player: Int
    public var chips: Int64

    public init(player: Int, chips: Int64) {
        self.player = player
        self.chips = chips
    }
}

/// How the chips in a hand split into pots.
public enum PotSplit: Equatable, Sendable {
    /// Nobody has put anything in yet.
    case empty
    /// Everyone with chips in has folded, so nobody can win them.
    case allFolded
    /// The main pot first, then the side pots in order; their chips plus `uncalled` add up to `total`.
    case pots([Pot], uncalled: Uncalled?, total: Int64)
}

/// Main and side pots, in exact whole chips. Every amount a player put in is a level. Between one level
/// and the next, everyone who reached the higher one puts in the difference, and the players among them who
/// haven't folded can win it. The top layer, when only one player reached it, is a bet nobody matched: it
/// goes back. A layer nobody still in reached joins the pot below; layers the same players can win are one
/// pot. Players who put nothing in aren't in the hand.
public enum SidePots {
    public static let minPlayers = 2
    public static let maxPlayers = 10

    public static func split(_ contributions: [Contribution]) -> PotSplit {
        let inHand = contributions.indices.filter { contributions[$0].chips > 0 }
        if inHand.isEmpty { return .empty }
        if inHand.allSatisfy({ contributions[$0].folded }) { return .allFolded }
        let layers = layers(contributions, inHand)
        let top = layers.last!
        let uncalled = top.players.count == 1 ? Uncalled(player: top.players[0], chips: top.chips) : nil
        let contested = uncalled != nil ? Array(layers.dropLast()) : layers
        return .pots(merge(contested), uncalled: uncalled, total: inHand.reduce(0) { $0 + contributions[$1].chips })
    }

    /// One layer per level, lowest first; the lowest takes in everyone in the hand.
    private static func layers(_ contributions: [Contribution], _ inHand: [Int]) -> [Pot] {
        var below: Int64 = 0
        let levels = Array(Set(inHand.map { contributions[$0].chips })).sorted()
        return levels.map { level in
            let players = inHand.filter { contributions[$0].chips >= level }
            let layer = Pot(chips: (level - below) * Int64(players.count), from: below, upTo: level,
                            players: players, eligible: players.filter { !contributions[$0].folded })
            below = level
            return layer
        }
    }

    /// Layers into pots: one nobody still in reached joins the pot below; one the same players can win as
    /// the pot below extends it.
    private static func merge(_ layers: [Pot]) -> [Pot] {
        var pots: [Pot] = []
        for layer in layers {
            if var below = pots.last, layer.eligible.isEmpty || layer.eligible == below.eligible {
                below.chips += layer.chips
                below.upTo = layer.upTo
                pots[pots.count - 1] = below
            } else {
                pots.append(layer)
            }
        }
        return pots
    }
}
