// Ports core/design/ChipDenominations.kt (values only; colours belong to the app's design system),
// core/utils/ChipInventory.kt, ChipSetChips from core/utils/ChipSetProvider.kt and ChipSetSettings
// from core/preferences/ChipCalculatorPreferences.kt.

/// The colours poker chips come in. A colour is only a look: what it is worth is whatever your set says.
/// `standardValue` is what most sets make it. `key` is how the colour is saved; it never changes.
public enum ChipColour: String, CaseIterable, Sendable {
    case white, red, blue, grey, green, orange, black, pink, purple, yellow
    case lightBlue = "light_blue"
    case brown

    public var key: String { rawValue }

    public var standardValue: Int {
        switch self {
        case .white: 1
        case .red: 5
        case .blue: 10
        case .grey: 20
        case .green: 25
        case .orange: 50
        case .black: 100
        case .pink: 250
        case .purple: 500
        case .yellow: 1_000
        case .lightBlue: 2_000
        case .brown: 5_000
        }
    }

    public static func fromKey(_ key: String) -> ChipColour? { ChipColour(rawValue: key) }

    /// The colour a standard set gives `value`, or nil when no standard chip is worth that.
    public static func forStandardValue(_ value: Int) -> ChipColour? { allCases.first { $0.standardValue == value } }
}

/// The standard chip values, as Android's `ChipDenominations.ALL_CHIPS`.
public enum ChipDenominations {
    public static let allValues: [Int] = ChipColour.allCases.map(\.standardValue)
}

/// The chip values Tournament -> Blinds offers as the smallest chip.
public enum SmallestChipChoices {
    public static let values: [Int] = ChipDenominations.allValues.sorted()

    /// A stored free-entry value mapped onto a real chip: the largest chip value that divides it
    /// (15 -> 5, 30 -> 10, 75 -> 25, 7 -> 1). Values already on the list are kept.
    public static func normalize(_ value: Int) -> Int {
        values.last { $0 <= value && value % $0 == 0 } ?? values[0]
    }
}

/// A chip by its colour and value.
public struct ChipRef: Equatable, Hashable, Sendable {
    public var colour: ChipColour
    public var value: Int

    public init(colour: ChipColour, value: Int) {
        self.colour = colour
        self.value = value
    }
}

/// One colour of a chip set: what each chip is worth and how many you own.
public struct InventoryChip: Equatable, Hashable, Sendable {
    public var colour: ChipColour
    public var value: Int
    public var count: Int

    public init(colour: ChipColour, value: Int, count: Int) {
        self.colour = colour
        self.value = value
        self.count = count
    }
}

/// The chips you own: one entry per colour, each with its value and count. Colours are unique and so are
/// values; `chips` is sorted by value, smallest first. Build one with `of`, which sorts, clamps counts to
/// 0...`maxCount` and values to 1...`maxValue`, and keeps the first entry when two share a colour or value.
public struct ChipInventory: Equatable, Hashable, Sendable, CustomStringConvertible {
    public let chips: [InventoryChip]

    private init(_ chips: [InventoryChip]) { self.chips = chips }

    /// Chips you own, of every colour.
    public var totalChips: Int { chips.reduce(0) { $0 + $1.count } }
    /// What all your chips are worth together.
    public var totalValue: Int64 { chips.reduce(0) { $0 + Int64($1.value) * Int64($1.count) } }
    /// Colours with at least one chip.
    public var owned: [InventoryChip] { chips.filter { $0.count > 0 } }
    /// Colours not in the set yet, in the usual order.
    public var missingColours: [ChipColour] { ChipColour.allCases.filter { colour in !chips.contains { $0.colour == colour } } }

    public subscript(colour: ChipColour) -> InventoryChip? { chips.first { $0.colour == colour } }

    public func chipWorth(_ value: Int) -> InventoryChip? { chips.first { $0.value == value } }

    public var isEmpty: Bool { chips.isEmpty }

    /// This set with `colour`'s count set to `count` (clamped); unchanged if the colour isn't in it.
    public func withCount(_ colour: ChipColour, _ count: Int) -> ChipInventory {
        Self.of(chips.map { $0.colour == colour ? InventoryChip(colour: $0.colour, value: $0.value, count: count) : $0 })
    }

    /// This set with `chip` in place of `replacing` (or added). Nil when another colour already has
    /// `chip`'s colour or value.
    public func withChip(_ chip: InventoryChip, replacing: ChipColour? = nil) -> ChipInventory? {
        let others = chips.filter { $0.colour != replacing }
        if others.contains(where: { $0.colour == chip.colour || $0.value == chip.value }) { return nil }
        return Self.of(others + [chip])
    }

    public func without(_ colour: ChipColour) -> ChipInventory { Self.of(chips.filter { $0.colour != colour }) }

    /// "green:25:150;black:100:150": how the chip set's settings save it.
    public func encode() -> String { chips.map { "\($0.colour.key):\($0.value):\($0.count)" }.joined(separator: ";") }

    public var description: String { "ChipInventory(\(encode()))" }

    /// Most chips of one colour; more than any home set.
    public static let maxCount = 9_999
    /// Most a chip can be worth.
    public static let maxValue = 1_000_000
    /// Chips come in rolls (sleeves) of this many.
    public static let roll = 25
    private static let migrationHeadroom = 2

    public static let empty = ChipInventory([])

    /// A common 500-chip home set: 150 green 25s, 150 black 100s, 100 purple 500s and 100 yellow 1,000s.
    public static let homeSet = of([
        InventoryChip(colour: .green, value: 25, count: 150),
        InventoryChip(colour: .black, value: 100, count: 150),
        InventoryChip(colour: .purple, value: 500, count: 100),
        InventoryChip(colour: .yellow, value: 1_000, count: 100),
    ])

    public static func of(_ chips: [InventoryChip]) -> ChipInventory {
        var seenColours = Set<ChipColour>()
        var seenValues = Set<Int>()
        let kept = chips
            .map { InventoryChip(colour: $0.colour, value: $0.value.clamped(1, maxValue), count: $0.count.clamped(0, maxCount)) }
            .filter { seenColours.insert($0.colour).inserted && seenValues.insert($0.value).inserted }
        return ChipInventory(kept.sortedStable { $0.value < $1.value })
    }

    /// Reads `encode`'s form. Entries that don't parse are skipped; nil input gives nil.
    public static func decode(_ encoded: String?) -> ChipInventory? {
        guard let encoded else { return nil }
        let entries = encoded.split(separator: ";", omittingEmptySubsequences: false)
            .filter { !$0.allSatisfy(\.isWhitespace) }
            .compactMap { entry -> InventoryChip? in
                let fields = entry.split(separator: ":", omittingEmptySubsequences: false)
                guard fields.count == 3, let colour = ChipColour.fromKey(String(fields[0])),
                      let value = Int32(fields[1]).map(Int.init), value > 0,
                      let count = Int32(fields[2]).map(Int.init), count >= 0 else { return nil }
                return InventoryChip(colour: colour, value: value, count: count)
            }
        return of(entries)
    }

    /// The set an existing user starts with when the chip calculator becomes the chip set: the colours
    /// of their last stack, enough for every player twice over, rounded up to whole rolls of 25.
    /// `stack` is (chip value, chips per player); values that aren't a standard chip are skipped.
    public static func fromLastStack(_ stack: [(value: Int, perStack: Int)], players: Int) -> ChipInventory? {
        let chips = stack.compactMap { value, perStack -> InventoryChip? in
            guard let colour = ChipColour.forStandardValue(value) else { return nil }
            let wanted = Int64(max(perStack, 1)) * Int64(max(players, 1)) * Int64(migrationHeadroom)
            return InventoryChip(colour: colour, value: value, count: roundUpToRoll(wanted))
        }
        return chips.isEmpty ? nil : of(chips)
    }

    private static func roundUpToRoll(_ count: Int64) -> Int {
        Int(min((count + Int64(roll) - 1) / Int64(roll) * Int64(roll), Int64(maxCount)))
    }
}

/// Your chip set as the tournament clock colors up with it: the chips you own, smallest first, each in
/// its colour in your set.
public struct ChipSetChips: Equatable, Sendable {
    public var chips: [ChipRef]

    public init(chips: [ChipRef]) { self.chips = chips }

    /// The colour of the chip worth `value` in your set, or nil when you have none.
    public func colourOf(_ value: Int) -> ChipColour? { chips.first { $0.value == value }?.colour }

    /// The chips a game whose first small blind is `smallBlind` colors up through: from the largest chip
    /// that pays that blind, up. Empty when none of your chips pays it.
    public func chainFor(_ smallBlind: Int) -> [Int] {
        let values = chips.map(\.value)
        guard let smallest = values.filter({ smallBlind > 0 && smallBlind % $0 == 0 }).max() else { return [] }
        return values.filter { $0 >= smallest }
    }

    /// The chips of `settings`, or nil until the chip set is set up: reviewed by you at least once, with
    /// some chips in it.
    public static func of(_ settings: ChipSetSettings) -> ChipSetChips? {
        let owned = settings.inventory.owned
        guard settings.inventoryReviewed, !owned.isEmpty else { return nil }
        return ChipSetChips(chips: owned.map { ChipRef(colour: $0.colour, value: $0.value) })
    }
}

/// The chip set's saved settings.
public struct ChipSetSettings: Equatable, Sendable {
    public var inventory: ChipInventory
    public var inventoryReviewed: Bool
    public var stackOverride: Int?
    public var shape: ChipDistributionCurve
    public var maxColours: Int
    public var reserveOverride: Int?

    public init(
        inventory: ChipInventory = .homeSet, inventoryReviewed: Bool = false, stackOverride: Int? = nil,
        shape: ChipDistributionCurve = .linearSteep, maxColours: Int = defaultMaxColours, reserveOverride: Int? = nil
    ) {
        self.inventory = inventory
        self.inventoryReviewed = inventoryReviewed
        self.stackOverride = stackOverride
        self.shape = shape
        self.maxColours = maxColours
        self.reserveOverride = reserveOverride
    }

    public static let defaultMaxColours = 5
    public static let maxColoursRange = 1...8
    public static let reserveRange = 0...50
}

extension Array {
    /// Kotlin's `sortedBy`: a stable sort.
    func sortedStable(by areInIncreasingOrder: (Element, Element) -> Bool) -> [Element] {
        enumerated().sorted { a, b in
            areInIncreasingOrder(a.element, b.element) || (!areInIncreasingOrder(b.element, a.element) && a.offset < b.offset)
        }.map(\.element)
    }
}
