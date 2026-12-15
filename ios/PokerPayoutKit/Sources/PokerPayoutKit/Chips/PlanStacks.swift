// Ports core/utils/PlanStacksUseCase.kt.

/// What to plan: `players` starting stacks of `startingStack` from `inventory`, keeping `reserveStacks`
/// more stacks' worth back for rebuys and add-ons. `smallBlind` is the first small blind: the stack's
/// smallest chip is the largest chip you own that pays it. `maxColours` is at most how many chip values
/// a stack uses, `curve` the shape its counts follow, `schedule` the clock's, for the color-up plan.
public struct StackPlanRequest: Equatable, Sendable {
    public static let defaultMaxColours = 5

    public var inventory: ChipInventory
    public var startingStack: Int
    public var players: Int
    public var smallBlind: Int
    public var reserveStacks: Int
    public var maxColours: Int
    public var curve: ChipDistributionCurve
    public var schedule: BlindSchedule?

    public init(
        inventory: ChipInventory, startingStack: Int, players: Int, smallBlind: Int, reserveStacks: Int = 0,
        maxColours: Int = defaultMaxColours, curve: ChipDistributionCurve = .linearSteep, schedule: BlindSchedule? = nil
    ) {
        self.inventory = inventory
        self.startingStack = startingStack
        self.players = players
        self.smallBlind = smallBlind
        self.reserveStacks = reserveStacks
        self.maxColours = maxColours
        self.curve = curve
        self.schedule = schedule
    }
}

/// `count` chips of one colour in a stack.
public struct StackChip: Equatable, Hashable, Sendable {
    public var colour: ChipColour
    public var value: Int
    public var count: Int

    public init(colour: ChipColour, value: Int, count: Int) {
        self.colour = colour
        self.value = value
        self.count = count
    }

    public var worth: Int64 { Int64(value) * Int64(count) }
}

/// One player's starting stack, smallest chip first; it always adds up to the starting stack.
/// `shapeRelaxed`: your chips couldn't keep the chosen shape's never-rising counts.
/// `moreColoursThanAsked`: no stack of at most the chosen number of colours fitted.
public struct PlayerStack: Equatable, Sendable {
    public var chips: [StackChip]
    public var shapeRelaxed: Bool
    public var moreColoursThanAsked: Bool

    public init(chips: [StackChip], shapeRelaxed: Bool = false, moreColoursThanAsked: Bool = false) {
        self.chips = chips
        self.shapeRelaxed = shapeRelaxed
        self.moreColoursThanAsked = moreColoursThanAsked
    }

    public var totalChips: Int { chips.reduce(0) { $0 + $1.count } }
    public var totalValue: Int64 { chips.reduce(0) { $0 + $1.worth } }
    public func countOf(_ value: Int) -> Int { chips.first { $0.value == value }?.count ?? 0 }
}

/// You need `more` more chips of `colour` (worth `value`) to make `stacks` stacks.
public struct ChipShortfall: Equatable, Sendable {
    public var colour: ChipColour
    public var value: Int
    public var more: Int
    public var stacks: Int

    public init(colour: ChipColour, value: Int, more: Int, stacks: Int) {
        self.colour = colour
        self.value = value
        self.more = more
        self.stacks = stacks
    }
}

/// What is left for rebuys and add-ons once every player has a stack: `extraStacks` more stacks like
/// the players', limited by the colours in `runsOutFirst`; `shortfall` (when that is under `requested`)
/// the fewest chips of one colour that would make the players' stacks and the reserve together.
public struct ReserveCheck: Equatable, Sendable {
    public var requested: Int
    public var extraStacks: Int
    public var runsOutFirst: [ChipColour]
    public var shortfall: ChipShortfall?

    public init(requested: Int, extraStacks: Int, runsOutFirst: [ChipColour], shortfall: ChipShortfall? = nil) {
        self.requested = requested
        self.extraStacks = extraStacks
        self.runsOutFirst = runsOutFirst
        self.shortfall = shortfall
    }

    public var enough: Bool { extraStacks >= requested }
}

/// One color-up: `chips` stop being needed from level `fromLevel` (1-based) and are colored up into `into`
/// at break `breakNumber`, which follows level `afterLevel`; with no break before `fromLevel` both are nil
/// and it happens as that level starts. `needed`: about how many `into` chips replace them (odd chips are
/// raced off). `spare`: `into` chips still in the box afterwards, negative when you are short.
public struct ColorUpStep: Equatable, Sendable {
    public var chips: [ChipRef]
    public var into: ChipRef
    public var fromLevel: Int
    public var breakNumber: Int?
    public var afterLevel: Int?
    public var needed: Int
    public var spare: Int

    public init(chips: [ChipRef], into: ChipRef, fromLevel: Int, breakNumber: Int?, afterLevel: Int?, needed: Int, spare: Int) {
        self.chips = chips
        self.into = into
        self.fromLevel = fromLevel
        self.breakNumber = breakNumber
        self.afterLevel = afterLevel
        self.needed = needed
        self.spare = spare
    }
}

/// The color-ups for `stacksInPlay` stacks, in the order they happen.
public struct ColorUpPlan: Equatable, Sendable {
    public var steps: [ColorUpStep]
    public var stacksInPlay: Int

    public init(steps: [ColorUpStep], stacksInPlay: Int) {
        self.steps = steps
        self.stacksInPlay = stacksInPlay
    }
}

/// The answer to a `StackPlanRequest`.
public enum StackPlan: Equatable, Sendable {
    public enum Field: Sendable { case startingStack, players, reserve, smallBlind }

    /// Every player gets `stack`; `colorUp` is nil without a schedule.
    case ready(stack: PlayerStack, reserve: ReserveCheck, colorUp: ColorUpPlan?)
    /// Your chips can't make a stack for every player. `shortfall` is the fewest chips of one colour that
    /// would (nil when no single colour does), `stacksYouCanMake` how many full stacks they make now, and
    /// `stackIfAdded` the players' stack once the shortfall is added, with its `colorUp` plan.
    case short(shortfall: ChipShortfall?, stacksYouCanMake: Int, stackIfAdded: PlayerStack?, colorUp: ColorUpPlan?)
    /// No chips in the set.
    case noChips
    /// None of your chips pays the first small blind (none divides it).
    case noChipForSmallBlind(smallBlind: Int)
    /// The starting stack is smaller than the smallest chip that pays the small blind.
    case stackSmallerThanSmallestChip(stack: Int, smallestChip: Int)
    /// Every usable chip is a multiple of `unit` and the stack isn't.
    case stackNotReachable(stack: Int, unit: Int)
    /// The stack is worth more than `ChipDistributionOptimizer.maxCappedUnits` of its smallest unit.
    case stackTooBig(stack: Int, unit: Int)
    /// A number below its least: stack and players at least 1, reserve at least 0.
    case invalidInput(Field, value: Int)

    /// Problems no number of chips fixes.
    public var isUnplannable: Bool {
        switch self {
        case .ready, .short: false
        default: true
        }
    }
}

/// Plans starting stacks from the chips you own (PP-033, S11).
///
/// 1. The stack's smallest chip is the largest chip you own that pays the first small blind. Candidates
///    are it plus every chip you own above it worth at most a third of the stack.
/// 2. Each chip is capped at what you own divided by the stacks needed; the stack comes from
///    `ChipDistributionOptimizer.optimizeWithinCaps`.
/// 3. It plans for the players plus the reserve first; if that can't be done, for the players alone, and
///    the reserve check says what is missing; if even that can't, the answer is `.short`, with the fewest
///    chips of one colour that would fix it.
/// 4. The color-up plan follows the clock's schedule (`ColorUpPlanner`, placed on breaks the way the
///    clock places them) and counts the chips each color-up needs from the box.
public enum PlanStacks {
    /// The largest chip in a stack is worth at most a third of it (the smallest chip excepted).
    private static let third = 3

    public static func plan(_ request: StackPlanRequest) -> StackPlan {
        switch candidates(request) {
        case let .failure(why): why
        case let .success(chips):
            plan(request, Planner(candidates: chips, stack: request.startingStack, maxColours: request.maxColours, curve: request.curve))
        }
    }

    private enum Candidates {
        case success([InventoryChip])
        case failure(StackPlan)
    }

    private static func candidates(_ request: StackPlanRequest) -> Candidates {
        if let invalid = invalid(request) { return .failure(invalid) }
        let owned = request.inventory.owned
        if owned.isEmpty { return .failure(.noChips) }
        let smallBlind = request.smallBlind
        guard let smallest = owned.filter({ smallBlind % $0.value == 0 }).max(by: { $0.value < $1.value }) else {
            return .failure(.noChipForSmallBlind(smallBlind: smallBlind))
        }
        let stack = request.startingStack
        if stack < smallest.value { return .failure(.stackSmallerThanSmallestChip(stack: stack, smallestChip: smallest.value)) }
        let chips = owned.filter { $0.value == smallest.value || ($0.value > smallest.value && $0.value <= stack / third) }
        let unit = chips.reduce(0) { ChipDistributionOptimizer.gcd($0, $1.value) }
        if stack % unit != 0 { return .failure(.stackNotReachable(stack: stack, unit: unit)) }
        if stack / unit > ChipDistributionOptimizer.maxCappedUnits { return .failure(.stackTooBig(stack: stack, unit: unit)) }
        return .success(chips)
    }

    /// Players and reserve; else players alone, with the reserve's shortfall; else what is short.
    private static func plan(_ request: StackPlanRequest, _ planner: Planner) -> StackPlan {
        let players = request.players
        let wanted = players + request.reserveStacks
        if let full = planner.plan(wanted) {
            let reserve = reserveCheck(full, request, shortfall: nil)
            return .ready(stack: full, reserve: reserve, colorUp: colorUpPlan(full, request.inventory, wanted, request.schedule))
        }
        if wanted != players, let forPlayers = planner.plan(players) {
            let reserve = reserveCheck(forPlayers, request, shortfall: planner.cheapestFix(wanted))
            let inPlay = players + min(reserve.extraStacks, request.reserveStacks)
            return .ready(stack: forPlayers, reserve: reserve, colorUp: colorUpPlan(forPlayers, request.inventory, inPlay, request.schedule))
        }
        let fix = planner.cheapestFix(players)
        let stackIfAdded = fix.flatMap { planner.withMore($0).plan(players) }
        var colorUp: ColorUpPlan?
        if let fix, let stackIfAdded {
            let withFix = request.inventory.withCount(fix.colour, (request.inventory[fix.colour]?.count ?? 0) + fix.more)
            colorUp = colorUpPlan(stackIfAdded, withFix, players, request.schedule)
        }
        return .short(shortfall: fix, stacksYouCanMake: planner.maxStacks(players - 1), stackIfAdded: stackIfAdded, colorUp: colorUp)
    }

    private static func invalid(_ request: StackPlanRequest) -> StackPlan? {
        if request.startingStack < 1 { return .invalidInput(.startingStack, value: request.startingStack) }
        if request.players < 1 { return .invalidInput(.players, value: request.players) }
        if request.reserveStacks < 0 { return .invalidInput(.reserve, value: request.reserveStacks) }
        if request.smallBlind < 1 { return .invalidInput(.smallBlind, value: request.smallBlind) }
        return nil
    }

    /// How many more stacks like `stack` are left once each player has one.
    private static func reserveCheck(_ stack: PlayerStack, _ request: StackPlanRequest, shortfall: ChipShortfall?) -> ReserveCheck {
        let left = stack.chips.map { chip -> (ChipColour, Int) in
            let owned = request.inventory.chipWorth(chip.value)?.count ?? 0
            return (chip.colour, (owned - request.players * chip.count) / chip.count)
        }
        let extra = max(left.map(\.1).min() ?? 0, 0)
        return ReserveCheck(
            requested: request.reserveStacks, extraStacks: extra,
            runsOutFirst: left.filter { $0.1 <= extra }.map(\.0),
            shortfall: extra < request.reserveStacks ? shortfall : nil
        )
    }

    /// Chips that drop out together: at break `breakIndex` (0-based), or on level `levelIndex` when it is -1.
    private struct DropGroup {
        let levelIndex: Int
        let breakIndex: Int
        var chips: [Int]
    }

    /// The color-ups the schedule calls for (`ColorUpPlanner.planFor` over every chip you own from the
    /// stack's smallest up), placed on breaks the way the clock places them. Each dropped chip goes into the
    /// next larger chip that stays in play and is a multiple of it. Chips in play are `stacks` × the stack,
    /// and only change hands, so each value's total in play moves only at a color-up; the box holds the
    /// rest, and each color-up takes what it needs.
    private static func colorUpPlan(_ stack: PlayerStack, _ inventory: ChipInventory, _ stacks: Int, _ schedule: BlindSchedule?) -> ColorUpPlan? {
        guard let schedule, let first = stack.chips.first else { return nil }
        let chain = inventory.owned.map(\.value).filter { $0 >= first.value }
        let breaks = schedule.breaks.sortedStable { $0.afterLevel < $1.afterLevel }
        var ledger = ChipLedger(stack, inventory, stacks)
        var dropped = Set<Int>()
        var steps: [ColorUpStep] = []
        for group in dropGroups(ColorUpPlanner.planFor(schedule.levels, chips: chain), breaks) {
            dropped.formUnion(group.chips)
            // Each chip goes into the next larger chip that stays in play and is a multiple of it
            var targets: [Int?: [Int]] = [:]
            var order: [Int?] = []
            for chip in group.chips {
                let into = chain.first { $0 > chip && $0 % chip == 0 && !dropped.contains($0) }
                if targets[into] == nil { order.append(into) }
                targets[into, default: []].append(chip)
            }
            for into in order.sortedStable(by: { ($0 ?? Int.max) < ($1 ?? Int.max) }) {
                guard let into, let move = ledger.colorUp(targets[into] ?? [], into) else { continue }
                let brk = group.breakIndex >= 0 && group.breakIndex < breaks.count ? breaks[group.breakIndex] : nil
                steps.append(ColorUpStep(
                    chips: move.chips.map { ref(inventory, $0) }, into: ref(inventory, into),
                    fromLevel: group.levelIndex + 1, breakNumber: brk?.number, afterLevel: brk?.afterLevel,
                    needed: move.needed, spare: move.spare
                ))
            }
        }
        return ColorUpPlan(steps: steps, stacksInPlay: stacks)
    }

    /// `drops` (level index -> chips) grouped by when they go: chips placed on the same break go together.
    private static func dropGroups(_ drops: [Int: [Int]], _ breaks: [ScheduledBreak]) -> [DropGroup] {
        let breakIndexes = breaks.map { $0.afterLevel - 1 }
        var groups: [DropGroup] = []
        // Kotlin's map keeps the order the levels were added in: ascending
        for levelIndex in drops.keys.sorted() {
            let chips = drops[levelIndex] ?? []
            let breakIndex = ColorUpPlanner.breakFor(levelIndex, breakIndexes)
            if let last = groups.last, breakIndex >= 0, last.breakIndex == breakIndex {
                groups[groups.count - 1].chips += chips
            } else {
                groups.append(DropGroup(levelIndex: levelIndex, breakIndex: breakIndex, chips: chips))
            }
        }
        return groups
    }

    /// One color-up's chips (those anyone holds), the bigger chips it needs, and how many are left in the box.
    private struct Move {
        let chips: [Int]
        let needed: Int
        let spare: Int
    }

    /// What is in play and in the box, by chip value.
    private struct ChipLedger {
        private var inPlay: [Int: Int64] = [:]
        private var box: [Int: Int64] = [:]

        init(_ stack: PlayerStack, _ inventory: ChipInventory, _ stacks: Int) {
            for chip in inventory.owned {
                let dealt = Int64(stack.countOf(chip.value)) * Int64(stacks)
                inPlay[chip.value] = dealt * Int64(chip.value)
                box[chip.value] = Int64(chip.count) - dealt
            }
        }

        /// Colors `chips` up into `into`; nil when nobody holds any of them.
        mutating func colorUp(_ chips: [Int], _ into: Int) -> Move? {
            let held = chips.filter { (inPlay[$0] ?? 0) > 0 }
            let value = held.reduce(Int64(0)) { $0 + (inPlay[$1] ?? 0) }
            for chip in chips { inPlay[chip] = 0 }
            if value == 0 { return nil }
            let needed = (value + Int64(into) - 1) / Int64(into)
            let spare = (box[into] ?? 0) - needed
            box[into] = spare
            inPlay[into] = (inPlay[into] ?? 0) + value
            return Move(chips: held, needed: Self.clamped(needed), spare: Self.clamped(spare))
        }

        private static func clamped(_ value: Int64) -> Int { Int(min(max(value, Int64(Int32.min)), Int64(Int32.max))) }
    }

    private static func ref(_ inventory: ChipInventory, _ value: Int) -> ChipRef {
        ChipRef(colour: inventory.chipWorth(value)?.colour ?? ChipColour.forStandardValue(value) ?? .grey, value: value)
    }

    /// Plans over one inventory's candidate chips (ascending), for any number of stacks.
    private struct Planner {
        let candidates: [InventoryChip]
        let stack: Int
        let maxColours: Int
        let curve: ChipDistributionCurve
        let counts: [Int]
        let values: [Int]

        init(candidates: [InventoryChip], stack: Int, maxColours: Int, curve: ChipDistributionCurve, counts: [Int]? = nil) {
            self.candidates = candidates
            self.stack = stack
            self.maxColours = maxColours
            self.curve = curve
            self.counts = counts ?? candidates.map(\.count)
            values = candidates.map(\.value)
        }

        private func caps(_ stacks: Int, _ owned: [Int]? = nil) -> [Int] { (owned ?? counts).map { $0 / stacks } }

        func plan(_ stacks: Int) -> PlayerStack? {
            guard let found = ChipDistributionOptimizer.optimizeWithinCaps(
                targetValue: stack, chips: values, caps: caps(stacks), denominationCount: maxColours, curve: curve
            ) else { return nil }
            let result = found.distribution
            return PlayerStack(
                chips: zip(result.denominations, result.quantities).map { value, count in
                    StackChip(colour: candidates.first { $0.value == value }?.colour ?? .grey, value: value, count: count)
                },
                shapeRelaxed: found.shapeRelaxed, moreColoursThanAsked: found.moreChipsThanAsked
            )
        }

        func canMake(_ stacks: Int, _ owned: [Int]? = nil) -> Bool {
            stacks <= 0 || ChipDistributionOptimizer.canMakeWithinCaps(targetValue: stack, chips: values, caps: caps(stacks, owned))
        }

        /// Most full stacks (0 to `upTo`) these chips make.
        func maxStacks(_ upTo: Int) -> Int {
            var low = 0
            var high = max(upTo, 0)
            while low < high {
                let mid = (low + high + 1) / 2
                if canMake(mid) { low = mid } else { high = mid - 1 }
            }
            return low
        }

        /// The fewest extra chips of one colour that make `stacks` stacks, or nil when no single colour
        /// does. Ties go to the smaller chip.
        func cheapestFix(_ stacks: Int) -> ChipShortfall? {
            candidates.indices.compactMap { i -> ChipShortfall? in
                let current = counts[i] / stacks
                let most = stack / values[i] // a stack never holds more of a chip than this
                if current >= most || !canMake(stacks, withCap(i, most, stacks)) { return nil }
                var low = current + 1
                var high = most
                while low < high {
                    let mid = (low + high) / 2
                    if canMake(stacks, withCap(i, mid, stacks)) { high = mid } else { low = mid + 1 }
                }
                return ChipShortfall(colour: candidates[i].colour, value: values[i], more: Self.count(Int64(low) * Int64(stacks) - Int64(counts[i])), stacks: stacks)
            }
            .min { ($0.more, $0.value) < ($1.more, $1.value) }
        }

        func withMore(_ fix: ChipShortfall) -> Planner {
            var more = counts
            if let i = candidates.firstIndex(where: { $0.colour == fix.colour }) { more[i] += fix.more }
            return Planner(candidates: candidates, stack: stack, maxColours: maxColours, curve: curve, counts: more)
        }

        /// These counts with chip `i` raised to exactly `cap` per stack for `stacks` stacks.
        private func withCap(_ i: Int, _ cap: Int, _ stacks: Int) -> [Int] {
            var raised = counts
            raised[i] = max(raised[i], Self.count(Int64(cap) * Int64(stacks)))
            return raised
        }

        private static func count(_ value: Int64) -> Int { Int(min(max(value, 0), Int64(Int32.max))) }
    }
}
