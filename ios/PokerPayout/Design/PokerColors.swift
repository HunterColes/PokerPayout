import SwiftUI

/// The colour tokens, ported from core/design/PokerColors.kt. Screens use these, never raw colours.
enum PokerColors {
    static let pokerBlack = Color(hex: 0x0B0B0B)
    static let feltDeep = Color(hex: 0x072A20)
    static let feltGreen = Color(hex: 0x0A3D2E)
    static let darkGreen = Color(hex: 0x0D4F3C)
    static let feltHigh = Color(hex: 0x146349)
    static let feltLine = Color(hex: 0x1D6E54)
    static let feltEdge = Color(hex: 0x5AA88C)
    static let pokerGold = Color(hex: 0xFFD700)
    static let darkGold = Color(hex: 0xB8860B)
    static let goldWash = Color(hex: 0x2C5328)
    static let cardWhite = Color(hex: 0xF5F5F5)
    static let chalk = Color(hex: 0xB9C8C2)
    static let chalkDim = Color(hex: 0x6F8B82)
    static let live = Color(hex: 0x5FD38A)
    static let danger = Color(hex: 0xFF8A80)
    static let dangerFill = Color(hex: 0x8E1B2B)
    static let dangerWash = Color(hex: 0x3A1A1E)
    static let suitRed = Color(hex: 0xC8102E)
    static let suitBlack = Color(hex: 0x111111)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
