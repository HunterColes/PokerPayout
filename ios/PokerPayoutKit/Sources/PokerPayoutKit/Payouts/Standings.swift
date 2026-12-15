// Ports core/domain/model/Standings.kt.

/// Finishing places from the order players were knocked out. With n players, the first out finishes
/// n-th, the next (n-1)-th, and so on; 1st is the last player standing, known once n-1 are out. Places
/// not decided yet are absent. Unknown ids and repeats in `eliminationOrder` are ignored.
public struct Standings: Sendable {
    private let ids: [Int]
    private let order: [Int]

    /// The last player standing, or nil while more than one player is still in.
    public let championId: Int?
    /// Player id to finishing place, for every player whose place is decided.
    public let placeByPlayer: [Int: Int]

    public init(playerIds: [Int], eliminationOrder: [Int]) {
        let ids = playerIds.distinctInOrder()
        let idSet = Set(ids)
        let order = eliminationOrder.distinctInOrder().filter { idSet.contains($0) }
        let out = Set(order)
        let remaining = ids.filter { !out.contains($0) }
        let champion: Int? = switch remaining.count {
        case 1: remaining[0]
        case 0: order.last
        default: nil
        }
        var places: [Int: Int] = [:]
        for (index, playerId) in order.enumerated() { places[playerId] = ids.count - index }
        if let champion { places[champion] = 1 }
        self.ids = ids
        self.order = order
        self.championId = champion
        self.placeByPlayer = places
    }

    /// Players knocked out so far, first out first.
    public var eliminated: [Int] { order }

    public func placeOf(_ playerId: Int) -> Int? { placeByPlayer[playerId] }

    /// The player in `place`. Like Kotlin's map, which keeps insertion order, the first one recorded wins.
    public func playerAt(_ place: Int) -> Int? {
        if place == 1, let championId { return championId }
        return order.first { placeByPlayer[$0] == place }
    }
}

extension Array where Element: Hashable {
    /// Kotlin's `distinct()`: each element once, in first-seen order.
    func distinctInOrder() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
