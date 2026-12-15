// Ports tools-feature's poker/Cards.kt.
import Foundation

/// Cards are `Int`s in 0...51: `rank * 4 + suit`, rank 0 a deuce and 12 an ace, suit 0...3 clubs,
/// diamonds, hearts, spades (Android's Cards).
///
/// A set of cards is a `UInt64` bitmask with one bit per card at `suit * 16 + rank`: a hand is the OR of
/// its cards' bits, and the four 13-bit per-suit rank masks come out with shifts, which is what
/// `HandEvaluator` works on. Bits 13...15 of each 16-bit lane are always zero.
public enum Cards {
    public static let count = 52
    public static let rankChars = Array("23456789TJQKA")
    public static let suitChars = Array("cdhs")
    public static let ranks = 13
    public static let suits = 4
    public static let deuce = 0
    public static let ace = 12

    private static let bits: [UInt64] = (0..<52).map { UInt64(1) << UInt64(($0 & 3) * 16 + ($0 >> 2)) }

    public static func rank(_ card: Int) -> Int { card / 4 }
    public static func suit(_ card: Int) -> Int { card % 4 }

    public static func of(rank: Int, suit: Int) -> Int {
        precondition((deuce...ace).contains(rank) && (0..<suits).contains(suit), "Not a card: rank \(rank), suit \(suit)")
        return rank * suits + suit
    }

    /// The bitmask bit of `card`.
    public static func bit(_ card: Int) -> UInt64 { bits[card] }

    public static func mask<S: Sequence>(_ cards: S) -> UInt64 where S.Element == Int {
        var m: UInt64 = 0
        for c in cards { m |= bits[c] }
        return m
    }

    /// The number of cards in a card-set mask.
    public static func count(_ mask: UInt64) -> Int { mask.nonzeroBitCount }

    /// "As", "Td".
    public static func format(_ card: Int) -> String { "\(rankChars[rank(card)])\(suitChars[suit(card)])" }

    /// "As Kd Th".
    public static func format<S: Sequence>(_ cards: S) -> String where S.Element == Int { cards.map { format($0) }.joined(separator: " ") }

    /// "As", "td", "10h", "Qc": rank first, then suit (c, d, h, s; any case); nil for anything else.
    public static func parse(_ text: String) -> Int? {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard let suitChar = t.last?.lowercased().first, let suit = suitChars.firstIndex(of: suitChar) else { return nil }
        let rankText = t.dropLast().uppercased()
        let rank: Int? = rankText == "10" ? 8 : rankText.count == 1 ? rankChars.firstIndex(of: rankText.first!) : nil
        return rank.map { $0 * 4 + suit }
    }

    /// Cards separated by spaces or commas ("As Kd", "As,Kd") or run together ("AsKd"); empty or blank
    /// is no cards. Nil when any card doesn't parse.
    public static func parseAll(_ text: String) -> [Int]? {
        let tokens = text.split(whereSeparator: { " ,\t\n".contains($0) }).map(String.init)
        var cards: [Int] = []
        for token in tokens {
            if token.count > 3 || (token.count == 3 && !token.hasPrefix("10")) {
                let chars = Array(token)
                for start in stride(from: 0, to: chars.count, by: 2) {
                    guard let card = parse(String(chars[start..<min(start + 2, chars.count)])) else { return nil }
                    cards.append(card)
                }
            } else {
                guard let card = parse(token) else { return nil }
                cards.append(card)
            }
        }
        return cards
    }
}
