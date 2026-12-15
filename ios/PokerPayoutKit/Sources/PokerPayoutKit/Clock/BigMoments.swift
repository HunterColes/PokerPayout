// Ports tournament-feature's domain/moments/BigMoments.kt. MomentTracker saved its marks in
// TimerPreferences; here it saves them through `MomentMarksStore`, which the app backs with its storage.

/// The night's milestones, which the clock marks as the knockouts bring them. Declared from the least to
/// the biggest: when one knockout reaches two at once, the clock shows the bigger one. The raw values are
/// the Android names, which are saved.
public enum BigMoment: String, CaseIterable, Comparable, Sendable {
    /// One more out, then everyone left is paid.
    case bubble = "BUBBLE"
    /// Everyone left fits one table, in a night that started on two or more.
    case finalTable = "FINAL_TABLE"
    /// The bubble has burst: everyone left is paid.
    case inTheMoney = "IN_THE_MONEY"
    /// Two left.
    case headsUp = "HEADS_UP"
    /// One left: the champion.
    case champion = "CHAMPION"

    public var cue: CueEvent { self == .champion ? .champion : .bigMoment }

    private var rank: Int { Self.allCases.firstIndex(of: self)! }

    public static func < (lhs: BigMoment, rhs: BigMoment) -> Bool { lhs.rank < rhs.rank }
}

/// Where the field stands: `players` in the night, `left` still in, `paid` places paid and
/// `seatsPerTable`.
public struct Field: Equatable, Sendable {
    public var players: Int
    public var left: Int
    public var paid: Int
    public var seatsPerTable: Int

    public init(players: Int, left: Int, paid: Int, seatsPerTable: Int) {
        self.players = players
        self.left = left
        self.paid = paid
        self.seatsPerTable = seatsPerTable
    }
}

/// Which moments a field has reached. A moment counts only once the knockouts have brought the field to
/// it: one the night started at is no moment.
public enum BigMoments {
    public static func reached(_ field: Field) -> Set<BigMoment> {
        var result = Set<BigMoment>()
        func at(_ moment: BigMoment, _ left: Int) {
            if left >= 1 && left < field.players && field.left <= left { result.insert(moment) }
        }
        if field.paid > 0 {
            at(.bubble, field.paid + 1)
            at(.inTheMoney, field.paid)
        }
        at(.finalTable, field.seatsPerTable)
        at(.headsUp, 2)
        at(.champion, 1)
        return result
    }

    /// The one to show of `moments`: the biggest.
    public static func headline(_ moments: Set<BigMoment>) -> BigMoment? { moments.max() }
}

/// Where `MomentTracker` keeps its marks: each moment marked (by its raw value) with how many entries
/// were out then, and the count at the last look.
public protocol MomentMarksStore: AnyObject {
    /// The marks, or nil before the first look.
    func bigMomentsMarked() -> [String: Int]?
    func bigMomentsOut() -> Int
    func setBigMoments(_ marked: [String: Int], out: Int)
}

/// One look at the field: the moments `fresh` since the last look, all those it `reached`, and all those
/// `marked`.
public struct MomentLook: Equatable, Sendable {
    public var fresh: Set<BigMoment>
    public var reached: Set<BigMoment>
    public var marked: Set<BigMoment>

    /// The moment to show for this look, if any.
    public var headline: BigMoment? { BigMoments.headline(fresh) }
}

/// Marks each moment once. Only a knockout (more out than at the last look) brings a moment: the ones it
/// newly reaches. Only someone coming back in (fewer out) takes moments away: those marked with more out
/// than now. A late arrival or re-entry neither brings nor takes one. A restart marks nothing again.
public final class MomentTracker {
    private let store: MomentMarksStore

    public init(store: MomentMarksStore) { self.store = store }

    /// What `field` newly brings since the last look, everything it reaches, and what stays marked;
    /// saves the marks.
    public func look(_ field: Field) -> MomentLook {
        let reached = BigMoments.reached(field)
        let out = field.players - field.left
        let saved = store.bigMomentsMarked().map(Self.parse)
        let savedOut = store.bigMomentsOut()
        let fresh: Set<BigMoment> = if let saved, out > savedOut { reached.subtracting(saved.keys) } else { [] }
        let marked: [BigMoment: Int]
        if let saved {
            if out < savedOut {
                marked = saved.filter { $0.value <= out }
            } else {
                marked = saved.merging(reached.subtracting(saved.keys).map { ($0, out) }) { old, _ in old }
            }
        } else {
            // Before the first look whatever is reached is old news
            marked = Dictionary(uniqueKeysWithValues: reached.map { ($0, out) })
        }
        // Written only when it changes, never per tick
        if marked != saved || out != savedOut {
            store.setBigMoments(Dictionary(uniqueKeysWithValues: marked.map { ($0.key.rawValue, $0.value) }), out: out)
        }
        return MomentLook(fresh: fresh, reached: reached, marked: Set(marked.keys))
    }

    private static func parse(_ saved: [String: Int]) -> [BigMoment: Int] {
        Dictionary(uniqueKeysWithValues: saved.compactMap { name, at in BigMoment(rawValue: name).map { ($0, at) } })
    }
}
