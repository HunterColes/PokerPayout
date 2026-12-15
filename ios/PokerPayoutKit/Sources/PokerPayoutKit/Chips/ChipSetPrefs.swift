// Ports the keys and read/restore of core/preferences/ChipCalculatorPreferences.kt: the chip set's settings
// as Android saves them (`chip_calculator_prefs`), so a backup carries them both ways.

/// The chip set's settings under Android's keys and types.
public enum ChipSetPrefs {
    /// The settings file's name in a backup.
    public static let file = "chip_calculator_prefs"

    static let inventoryKey = "chip_inventory"
    static let reviewedKey = "chip_inventory_reviewed"
    static let shapeKey = "stack_shape"
    static let reserveKey = "reserve_stacks"
    // Kept from the chip calculator, same meaning
    static let stackOverrideKey = "custom_total_chips"
    static let maxColoursKey = "denomination_count"

    /// `settings` as Android's `restore` writes them: the overrides only when set.
    public static func encode(_ settings: ChipSetSettings) -> [String: PrefValue] {
        var values: [String: PrefValue] = [
            inventoryKey: .string(settings.inventory.encode()),
            reviewedKey: .boolean(settings.inventoryReviewed),
            shapeKey: .string(settings.shape.id),
            maxColoursKey: .int(Int32(settings.maxColours)),
        ]
        if let stack = settings.stackOverride { values[stackOverrideKey] = .int(Int32(clamping: stack)) }
        if let reserve = settings.reserveOverride { values[reserveKey] = .int(Int32(clamping: reserve)) }
        return values
    }

    /// The settings `values` hold, as Android's `read`: anything missing or unreadable takes its default.
    public static func decode(_ values: [String: PrefValue]) -> ChipSetSettings {
        let stack = values[stackOverrideKey]?.integer.map { Int(clamping: $0) } ?? 0
        let colours = values[maxColoursKey]?.integer.map { Int(clamping: $0) } ?? ChipSetSettings.defaultMaxColours
        return ChipSetSettings(
            inventory: ChipInventory.decode(values[inventoryKey]?.string) ?? .homeSet,
            inventoryReviewed: values[reviewedKey]?.boolean ?? false,
            stackOverride: stack > 0 ? stack : nil,
            shape: values[shapeKey]?.string.flatMap(ChipDistributionCurve.fromId) ?? .linearSteep,
            maxColours: min(max(colours, ChipSetSettings.maxColoursRange.lowerBound), ChipSetSettings.maxColoursRange.upperBound),
            // Saved only once you set it; with nothing saved, the Tournament's estimate applies
            reserveOverride: values[reserveKey]?.integer.map {
                min(max(Int(clamping: $0), ChipSetSettings.reserveRange.lowerBound), ChipSetSettings.reserveRange.upperBound)
            }
        )
    }
}
