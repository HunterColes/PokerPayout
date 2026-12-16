// Ports tournament-feature's domain/presets/PresetCodec.kt: a preset as saved text, one JSON object in
// format 1, the same keys Android writes, so a preset moves between the two apps.
import Foundation

/// A preset as saved text: one JSON object, versioned by `formatKey`. Reading is strict and never throws:
/// text that isn't valid JSON, has another format number, lacks a field or has one out of range comes back
/// as nil. Unknown fields are ignored. Numbers must be JSON numbers (Android's org.json would also take a
/// numeric string; the app never writes one). The keys are the saved format: never rename one.
public enum PresetCodec {
    public static let formatKey = "format"
    /// The format written. A change that older readers can't read takes the next number.
    public static let format = 1

    public static func encode(_ preset: TournamentPreset) -> String {
        let data = try! JSONSerialization.data(withJSONObject: Writer.write(preset), options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }

    /// The preset in `text`, or nil when it can't be read.
    public static func decode(_ text: String?) -> TournamentPreset? {
        guard let text, !text.allSatisfy(\.isWhitespace),
              let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)),
              let json = object as? [String: Any],
              let version = json[formatKey] as? NSNumber, !version.isBool, version.intValue == format else { return nil }
        return try? Reader.read(json)
    }

    // The saved format's keys (format 1).
    static let id = "id", name = "name", lastUsed = "lastUsed", money = "money"
    static let buyIn = "buyIn", food = "food", bounty = "bounty", rebuy = "rebuy", addOn = "addOn", rebuyUntil = "rebuyUntil"
    static let lateEntryUntil = "lateEntryUntil", rake = "rakeBasisPoints"
    static let blinds = "blinds", duration = "minutes", levelLength = "levelMinutes", smallestChip = "smallestChip"
    static let stack = "stack", breakEvery = "breakEvery", breakLength = "breakMinutes", breakNote = "breakNote", anteFrom = "anteFrom"
    static let payouts = "payouts", weights = "weights", preset = "preset", rounding = "roundingCents", followsPlayers = "followsPlayers"
    static let chipSet = "chipSet", inventory = "inventory", reviewed = "reviewed", stackOverride = "stackOverride"
    static let shape = "shape", maxColours = "maxColours", reserve = "reserve"

    /// Payout presets by a saved key of their own.
    static func presetKey(_ preset: PayoutPreset) -> String {
        switch preset {
        case .topHeavy: "top_heavy"
        case .standard: "standard"
        case .flat: "flat"
        }
    }

    private enum Writer {
        static func write(_ preset: TournamentPreset) -> [String: Any] {
            let setup = preset.setup
            var json: [String: Any] = [
                formatKey: format, id: preset.id, name: preset.name, lastUsed: preset.lastUsedMillis,
                money: moneyJSON(setup), blinds: blindsJSON(setup.blinds), payouts: payoutsJSON(setup.payouts),
            ]
            if let chips = setup.chipSet { json[chipSet] = chipSetJSON(chips) }
            return json
        }

        private static func moneyJSON(_ setup: PresetSetup) -> [String: Any] {
            var json: [String: Any] = [
                buyIn: setup.money.buyInCents, food: setup.money.foodCents, bounty: setup.money.bountyCents,
                rebuy: setup.money.rebuyCents, addOn: setup.money.addOnCents,
                rebuyUntil: setup.rebuyUntilLevel, lateEntryUntil: setup.lateEntryUntilLevel,
            ]
            // Only a preset with a house rake has one, so a preset without is written as before
            if !setup.money.rake.isNone { json[rake] = setup.money.rake.basisPoints }
            return json
        }

        private static func blindsJSON(_ blinds: PresetBlinds) -> [String: Any] {
            [
                duration: blinds.durationMinutes, levelLength: blinds.roundLengthMinutes,
                smallestChip: blinds.smallestChip, stack: blinds.startingChips,
                breakEvery: blinds.breakEveryLevels, breakLength: blinds.breakLengthMinutes,
                breakNote: blinds.breakNote, anteFrom: blinds.anteFromLevel,
            ]
        }

        private static func payoutsJSON(_ payouts: PresetPayouts) -> [String: Any] {
            var json: [String: Any] = [
                weights: payouts.weights, rounding: payouts.rounding.unitCents, followsPlayers: payouts.followsPlayers,
            ]
            if let preset = payouts.preset { json[PresetCodec.preset] = presetKey(preset) }
            return json
        }

        private static func chipSetJSON(_ chips: ChipSetSettings) -> [String: Any] {
            var json: [String: Any] = [
                inventory: chips.inventory.encode(), reviewed: chips.inventoryReviewed,
                shape: chips.shape.id, maxColours: chips.maxColours,
            ]
            if let override = chips.stackOverride { json[stackOverride] = override }
            if let override = chips.reserveOverride { json[reserve] = override }
            return json
        }
    }

    /// Anything missing or out of range throws, which `decode` turns into a skip.
    private enum Reader {
        struct Unreadable: Error { let key: String }

        /// The longest game the setup offers, in minutes (24 hours).
        static let maxDurationMinutes = 24 * 60

        static func read(_ json: [String: Any]) throws -> TournamentPreset {
            let cleaned = TournamentPreset.cleanName(try string(json, name))
            try valid(!cleaned.isEmpty, name)
            let moneyJson = try object(json, money)
            return TournamentPreset(
                id: try atLeast(json, id, 1),
                name: cleaned,
                lastUsedMillis: try atLeast(json, lastUsed, 0),
                setup: PresetSetup(
                    money: try readMoney(moneyJson),
                    rebuyUntilLevel: Int(try atLeast(moneyJson, rebuyUntil, 0)),
                    blinds: try readBlinds(try object(json, blinds)),
                    payouts: try readPayouts(try object(json, payouts)),
                    chipSet: try (json[chipSet] as? [String: Any]).map(readChipSet),
                    // A preset saved before the late entry cutoff has none, so no cutoff
                    lateEntryUntilLevel: moneyJson[lateEntryUntil] != nil ? Int(try atLeast(moneyJson, lateEntryUntil, 0)) : 0
                )
            )
        }

        private static func readMoney(_ json: [String: Any]) throws -> MoneySettings {
            MoneySettings(
                buyInCents: try atLeast(json, buyIn, 0),
                foodCents: try atLeast(json, food, 0),
                bountyCents: try atLeast(json, bounty, 0),
                rebuyCents: try atLeast(json, rebuy, 0),
                addOnCents: try atLeast(json, addOn, 0),
                // A preset saved before the house rake has none; a rate off the scale goes onto it
                rake: json[rake] != nil ? .of(Int(try atLeast(json, rake, 0))) : .none
            )
        }

        private static func readBlinds(_ json: [String: Any]) throws -> PresetBlinds {
            let minutes = Int(try atLeast(json, duration, 1))
            try valid(minutes <= maxDurationMinutes, duration)
            return PresetBlinds(
                durationMinutes: minutes,
                roundLengthMinutes: Int(try atLeast(json, levelLength, 1)),
                smallestChip: Int(try atLeast(json, smallestChip, 1)),
                startingChips: Int(try atLeast(json, stack, 1)),
                breakEveryLevels: Int(try atLeast(json, breakEvery, 0)),
                breakLengthMinutes: Int(try atLeast(json, breakLength, 1)),
                breakNote: String(((json[breakNote] as? String) ?? "").prefix(BreakSettings.maxMessageLength)),
                anteFromLevel: Int(try atLeast(json, anteFrom, 0))
            )
        }

        private static func readPayouts(_ json: [String: Any]) throws -> PresetPayouts {
            guard let array = json[weights] as? [Any] else { throw Unreadable(key: weights) }
            try valid((1...PayoutPlaces.max).contains(array.count), weights)
            let values = try array.map { element -> Int in
                guard let number = element as? NSNumber, !number.isBool, let value = Int32(exactly: number.doubleValue) else {
                    throw Unreadable(key: weights)
                }
                try valid(value > 0, weights)
                return Int(value)
            }
            let unitCents = try integer(json, rounding)
            guard let rounding = PayoutRounding.allCases.first(where: { $0.unitCents == unitCents }) else { throw Unreadable(key: rounding) }
            var preset: PayoutPreset?
            if json[PresetCodec.preset] != nil {
                let key = try string(json, PresetCodec.preset)
                guard let found = PayoutPreset.allCases.first(where: { presetKey($0) == key }) else { throw Unreadable(key: PresetCodec.preset) }
                preset = found
            }
            return PresetPayouts(weights: values, preset: preset, rounding: rounding, followsPlayers: optionalBool(json, followsPlayers) ?? false)
        }

        private static func readChipSet(_ json: [String: Any]) throws -> ChipSetSettings {
            guard let shape = ChipDistributionCurve.fromId(try string(json, shape)) else { throw Unreadable(key: shape) }
            let colours = Int(try integer(json, maxColours))
            try valid(ChipSetSettings.maxColoursRange.contains(colours), maxColours)
            var reserveOverride: Int?
            if json[reserve] != nil {
                let value = Int(try integer(json, reserve))
                try valid(ChipSetSettings.reserveRange.contains(value), reserve)
                reserveOverride = value
            }
            return ChipSetSettings(
                inventory: ChipInventory.decode(try string(json, inventory)) ?? .empty,
                inventoryReviewed: try bool(json, reviewed),
                stackOverride: json[stackOverride] != nil ? Int(try atLeast(json, stackOverride, 1)) : nil,
                shape: shape,
                maxColours: colours,
                reserveOverride: reserveOverride
            )
        }

        // ---- typed reads, as org.json's getX: a missing or mistyped value throws

        private static func integer(_ json: [String: Any], _ key: String) throws -> Int64 {
            guard let number = json[key] as? NSNumber, !number.isBool, let value = Int64(exactly: number.doubleValue.rounded(.towardZero)) else {
                throw Unreadable(key: key)
            }
            return value
        }

        private static func atLeast(_ json: [String: Any], _ key: String, _ min: Int64) throws -> Int64 {
            let value = try integer(json, key)
            try valid(value >= min, key)
            return value
        }

        private static func string(_ json: [String: Any], _ key: String) throws -> String {
            guard let value = json[key] as? String else { throw Unreadable(key: key) }
            return value
        }

        private static func object(_ json: [String: Any], _ key: String) throws -> [String: Any] {
            guard let value = json[key] as? [String: Any] else { throw Unreadable(key: key) }
            return value
        }

        private static func bool(_ json: [String: Any], _ key: String) throws -> Bool {
            guard let value = optionalBool(json, key) else { throw Unreadable(key: key) }
            return value
        }

        /// A JSON boolean, or the strings "true" and "false", as org.json takes them.
        private static func optionalBool(_ json: [String: Any], _ key: String) -> Bool? {
            if let number = json[key] as? NSNumber, number.isBool { return number.boolValue }
            switch (json[key] as? String)?.lowercased() {
            case "true": return true
            case "false": return false
            default: return nil
            }
        }

        private static func valid(_ ok: Bool, _ key: String) throws {
            if !ok { throw Unreadable(key: key) }
        }
    }
}

extension NSNumber {
    /// True for a JSON `true` or `false`, which Foundation also hands over as an NSNumber.
    var isBool: Bool {
        #if canImport(Darwin)
        CFGetTypeID(self) == CFBooleanGetTypeID()
        #else
        String(cString: objCType) == "c"  // Linux, where CI runs these tests
        #endif
    }
}
