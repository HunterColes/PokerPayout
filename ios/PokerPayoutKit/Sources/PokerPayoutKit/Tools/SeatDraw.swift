// Ports tools-feature's seats/SeatDraw.kt and SeatDrawStore.kt's SeatDrawCodec. The cards are Cards.swift's.
import Foundation

/// A seat draw (PP-036): every player at a table and a seat, and, once dealt, the cards each table drew
/// for the button. Seat 1 is the first; the numbers go round the table clockwise.
public struct SeatDraw: Equatable, Sendable {
    public var tables: [DrawnTable]

    public init(tables: [DrawnTable]) { self.tables = tables }

    /// Everyone seated, table by table, seat by seat.
    public var players: [String] { tables.flatMap(\.seats) }

    /// Whether every table has drawn for the button.
    public var buttonDealt: Bool { !tables.isEmpty && tables.allSatisfy { $0.buttonCards != nil } }
}

/// One table: who sits in seat 1, 2…, and the card dealt face up to each seat for the button, once dealt.
public struct DrawnTable: Equatable, Sendable {
    public var number: Int
    public var seats: [String]
    public var buttonCards: [Int]?

    public init(number: Int, seats: [String], buttonCards: [Int]? = nil) {
        precondition(seats.count >= SeatDrawer.minPlayers, "a table needs at least \(SeatDrawer.minPlayers) players")
        precondition(buttonCards == nil || buttonCards!.count == seats.count, "one button card per seat")
        self.number = number
        self.seats = seats
        self.buttonCards = buttonCards
    }

    /// Who has the button and the blinds, once the cards are dealt.
    public var button: ButtonResult? { buttonCards.map(ButtonDraw.result) }
}

/// The high-card draw at one table. Seats are numbered from 1.
public struct ButtonResult: Equatable, Sendable {
    public var buttonSeat: Int
    public var smallBlindSeat: Int
    public var bigBlindSeat: Int
    public var winningCard: Int
    /// Another seat drew the same rank, so the suit decided.
    public var tiedOnRank: Bool
}

/// Random seats across as many tables as the players need, with the tables balanced.
public enum SeatDrawer {
    public static let minPlayers = 2
    public static let maxPlayers = 60
    /// Three at least (with two, an odd count would leave someone alone); ten at most.
    public static let minSeatsPerTable = 3
    public static let maxSeatsPerTable = 10
    /// Nine-handed, the usual full table for a tournament.
    public static let defaultSeatsPerTable = 9

    /// As few tables as hold `players` at `seatsPerTable` a table.
    public static func tableCount(_ players: Int, _ seatsPerTable: Int) -> Int {
        (max(players, 0) + seatsPerTable - 1) / seatsPerTable
    }

    /// How many sit at each table, largest first, no two differing by more than one: 14 at nine a table
    /// make 7 and 7, 19 make 7, 6 and 6.
    public static func tableSizes(_ players: Int, _ seatsPerTable: Int) -> [Int] {
        let tables = tableCount(players, seatsPerTable)
        guard tables > 0 else { return [] }
        return (0..<tables).map { $0 < players % tables ? players / tables + 1 : players / tables }
    }

    /// Seats `players` at random: a fair shuffle, dealt into balanced tables in order. The same generator
    /// state always gives the same draw. Duplicate names are fine: each entry is one player.
    public static func drawSeats<R: RandomNumberGenerator>(_ players: [String], seatsPerTable: Int, using random: inout R) -> SeatDraw {
        precondition((minPlayers...maxPlayers).contains(players.count), "players must be \(minPlayers)...\(maxPlayers)")
        precondition((minSeatsPerTable...maxSeatsPerTable).contains(seatsPerTable), "seatsPerTable was \(seatsPerTable)")
        let shuffled = players.shuffled(using: &random)
        var next = 0
        let tables = tableSizes(players.count, seatsPerTable).enumerated().map { index, size in
            defer { next += size }
            return DrawnTable(number: index + 1, seats: Array(shuffled[next..<next + size]))
        }
        return SeatDraw(tables: tables)
    }

    /// Every table deals for the button again, each from its own fresh deck.
    public static func dealButtons<R: RandomNumberGenerator>(_ draw: SeatDraw, using random: inout R) -> SeatDraw {
        SeatDraw(tables: draw.tables.map { table in
            var dealt = table
            dealt.buttonCards = ButtonDraw.deal(table.seats.count, using: &random)
            return dealt
        })
    }
}

/// The classic draw for the button: one card face up to each player; the high card takes it. On the same
/// rank the suit decides, by the common house rule spades, hearts, diamonds, clubs.
public enum ButtonDraw {
    /// Higher rank first; on the same rank ♠ > ♥ > ♦ > ♣ (suit numbers already run clubs to spades).
    public static func beats(_ a: Int, _ b: Int) -> Bool {
        (Cards.rank(a), Cards.suit(a)) > (Cards.rank(b), Cards.suit(b))
    }

    /// `seats` cards off the top of a freshly shuffled deck, seat 1 first.
    public static func deal<R: RandomNumberGenerator>(_ seats: Int, using random: inout R) -> [Int] {
        precondition((1...Cards.count).contains(seats))
        return Array(Array(0..<Cards.count).shuffled(using: &random).prefix(seats))
    }

    /// The button goes to the high card. The two seats after it clockwise post the blinds; heads-up, the
    /// button posts the small blind and the other player the big blind.
    public static func result(_ cards: [Int]) -> ButtonResult {
        precondition(cards.count >= SeatDrawer.minPlayers && Set(cards).count == cards.count)
        let winner = cards.indices.max { beats(cards[$1], cards[$0]) }!
        let seats = cards.count
        let smallBlind = seats == 2 ? winner : (winner + 1) % seats
        let bigBlind = (smallBlind + 1) % seats
        return ButtonResult(
            buttonSeat: winner + 1, smallBlindSeat: smallBlind + 1, bigBlindSeat: bigBlind + 1, winningCard: cards[winner],
            tiedOnRank: cards.filter { Cards.rank($0) == Cards.rank(cards[winner]) }.count > 1
        )
    }
}

/// How a draw is saved, as Android saves it: a version line, then one line per table, its names
/// (form-URL-encoded, as Java's URLEncoder) and, after a `|`, its button cards ("As,Kd"; empty before the
/// deal). The result is saved rather than the seed.
public enum SeatDrawCodec {
    static let version = "seats:1"

    public static func encode(_ draw: SeatDraw) -> String {
        ([version] + draw.tables.map { table in
            encodeNames(table.seats) + "|" + (table.buttonCards?.map(Cards.format).joined(separator: ",") ?? "")
        }).joined(separator: "\n")
    }

    /// The saved draw, or nil for anything this version can't read.
    public static func decode(_ text: String) -> SeatDraw? {
        let lines = text.components(separatedBy: "\n")
        guard lines.first == version, lines.count > 1 else { return nil }
        var tables: [DrawnTable] = []
        for (index, line) in lines.dropFirst().enumerated() {
            let parts = line.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            let names = decodeNames(String(parts[0]))
            var cards: [Int]?
            if parts.count == 2, !parts[1].isEmpty {
                let parsed = parts[1].split(separator: ",", omittingEmptySubsequences: false).map { Cards.parse(String($0)) }
                guard parsed.allSatisfy({ $0 != nil }) else { return nil }
                cards = parsed.map { $0! }
                guard Set(cards!).count == cards!.count, cards!.count == names.count else { return nil }
            }
            guard names.count >= SeatDrawer.minPlayers else { return nil }
            tables.append(DrawnTable(number: index + 1, seats: names, buttonCards: cards))
        }
        return SeatDraw(tables: tables)
    }

    public static func encodeNames(_ names: [String]) -> String { names.map(formEncode).joined(separator: ",") }

    public static func decodeNames(_ text: String) -> [String] {
        text.isEmpty ? [] : text.components(separatedBy: ",").map { $0.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? $0 }
    }

    /// Java's URLEncoder: letters, digits and . - * _ stay; a space is +; the rest are UTF-8 %XX.
    static func formEncode(_ text: String) -> String {
        var out = ""
        for byte in text.utf8 {
            switch byte {
            case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "0")...UInt8(ascii: "9"),
                 UInt8(ascii: "."), UInt8(ascii: "-"), UInt8(ascii: "*"), UInt8(ascii: "_"):
                out.append(Character(UnicodeScalar(byte)))
            case UInt8(ascii: " "): out.append("+")
            default: out += String(format: "%%%02X", byte)
            }
        }
        return out
    }
}
