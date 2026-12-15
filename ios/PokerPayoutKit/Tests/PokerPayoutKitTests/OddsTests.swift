// Ports tools-feature's poker tests: HandEvaluatorTest.kt, HandRankingGoldenTest.kt, ExactEquityGoldenTest.kt,
// OddsEngineTest.kt, PreflopEquitySanityTest.kt, NextCardBreakdownTest.kt and OddsInsightsTest.kt, with
// ReferenceEvaluator.kt. Monte Carlo and run-it-out draws are the iPhone's own (SplitMix64), so their tests
// check the same properties as Android's, and the pinned run-it-out board is the iPhone's.
import Foundation
import Testing
@testable import PokerPayoutKit

private func cards(_ text: String) -> [Int] { Cards.parseAll(text)! }
private func strength(_ hand: String) -> Int { HandEvaluator.evaluate(cards(hand))! }
private func request(_ seats: String..., board: String = "", dead: String = "") -> OddsRequest {
    OddsRequest(seats: seats.map { Seat.of($0) }, board: cards(board), dead: cards(dead))
}
private func result(_ request: OddsRequest, _ settings: OddsSettings = OddsSettings()) async throws -> OddsResult {
    try await OddsEngine.finalResult(request, settings: settings)
}

/// A slow, obviously correct reference: every five-card subset ranked by the textbook rules, the best
/// kept. Keys are [category, tie-break ranks...], compared in order.
private enum ReferenceEvaluator {
    static func best(_ cards: [Int]) -> [Int] {
        var best: [Int]?
        let n = cards.count
        for a in 0..<n { for b in (a + 1)..<n { for c in (b + 1)..<n { for d in (c + 1)..<n { for e in (d + 1)..<n {
            let key = rankFive([cards[a], cards[b], cards[c], cards[d], cards[e]])
            if best == nil || compare(key, best!) > 0 { best = key }
        } } } } }
        return best!
    }

    static func compare(_ a: [Int], _ b: [Int]) -> Int {
        for i in 0..<min(a.count, b.count) where a[i] != b[i] { return a[i] < b[i] ? -1 : 1 }
        return a.count == b.count ? 0 : a.count < b.count ? -1 : 1
    }

    private static func rankFive(_ cards: [Int]) -> [Int] {
        let ranks = cards.map { $0 / 4 }.sorted(by: >)
        let flush = Set(cards.map { $0 % 4 }).count == 1
        let groups = Dictionary(grouping: ranks, by: { $0 }).map { ($0.value.count, $0.key) }.sorted { $0 > $1 }
        var seen = Set<Int>()
        let distinct = ranks.filter { seen.insert($0).inserted }
        let straightTop = distinct.count == 5 && distinct.first! - distinct.last! == 4 ? distinct.first!
            : distinct == [12, 3, 2, 1, 0] ? 3 : -1
        let byGroups = groups.map(\.1)
        if flush && straightTop >= 0 { return [8, straightTop] }
        if groups[0].0 == 4 { return [7] + byGroups }
        if groups[0].0 == 3 && groups[1].0 == 2 { return [6] + byGroups }
        if flush { return [5] + ranks }
        if straightTop >= 0 { return [4, straightTop] }
        if groups[0].0 == 3 { return [3] + byGroups }
        if groups[0].0 == 2 && groups[1].0 == 2 { return [2] + byGroups }
        if groups[0].0 == 2 { return [1] + byGroups }
        return [0] + ranks
    }
}

@Suite struct HandEvaluatorTests {
    /// Every one of the 133,784,560 seven-card hands against the published counts: hands per category and
    /// distinct values per category, 4,824 in all.
    @Test func allSevenCardHandsMatchThePublishedCategoryAndRankCounts() {
        var hands = Array(repeating: 0, count: 9)
        var seen = Array(repeating: false, count: 9 << 20)
        let bit = (0..<52).map(Cards.bit)
        for a in 0..<52 {
            let ma = bit[a]
            for b in (a + 1)..<52 {
                let mb = ma | bit[b]
                for c in (b + 1)..<52 {
                    let mc = mb | bit[c]
                    for d in (c + 1)..<52 {
                        let md = mc | bit[d]
                        for e in (d + 1)..<52 {
                            let me = md | bit[e]
                            for f in (e + 1)..<52 {
                                let mf = me | bit[f]
                                for g in (f + 1)..<52 {
                                    let s = HandEvaluator.evaluate(mf | bit[g])
                                    hands[s >> 20] += 1
                                    seen[s] = true
                                }
                            }
                        }
                    }
                }
            }
        }
        #expect(hands == [23_294_460, 58_627_800, 31_433_400, 6_461_620, 6_180_020, 4_047_644, 3_473_184, 224_848, 41_584])
        let distinct = (0..<9).map { cat in seen[(cat << 20)..<((cat + 1) << 20)].filter { $0 }.count }
        #expect(distinct == [407, 1470, 763, 575, 10, 1277, 156, 156, 10])
        #expect(distinct.reduce(0, +) == 4824)
    }

    @Test(arguments: [(7, 200_000, UInt64(7_2026)), (6, 50_000, UInt64(6_2026)), (5, 50_000, UInt64(5_2026))])
    func randomHandsAgreeWithTheBruteForceReference(cardCount: Int, handCount: Int, seed: UInt64) {
        var rng = SplitMix64(seed: seed)
        var deck = Array(0..<52)
        var previous: (Int, [Int])?
        for i in 0..<handCount {
            for j in 0..<cardCount { deck.swapAt(j, j + Int.random(in: 0..<(52 - j), using: &rng)) }
            let hand = Array(deck.prefix(cardCount))
            let s = HandEvaluator.evaluate(hand)!
            let ref = ReferenceEvaluator.best(hand)
            let decoded = [HandEvaluator.category(s).rawValue] + HandEvaluator.ranks(s)
            if decoded != ref {
                Issue.record("hand #\(i) \(Cards.format(hand)): \(decoded) vs \(ref)")
                return
            }
            if let (ps, pref) = previous {
                let expected = ReferenceEvaluator.compare(ref, pref).signum()
                #expect((s < ps ? -1 : s > ps ? 1 : 0) == expected, "order of \(Cards.format(hand)) vs previous hand")
            }
            previous = (s, ref)
        }
    }

    @Test func describeNamesTheMadeHand() {
        func d(_ hand: String) -> String { HandEvaluator.describe(strength(hand)) }
        #expect(d("Ah Kh Qh Jh Th 2c 3d") == "Royal flush")
        #expect(d("Ad 2d 3d 4d 5d Kc Kh") == "Straight flush, five high")
        #expect(d("9s 9h 9d 9c 3h") == "Four nines")
        #expect(d("Ks Kh Kd Qc Qh Qs 2d") == "Full house, kings full of queens")
        #expect(d("Ah 9h 7h 5h 3h") == "Flush, ace high")
        #expect(d("Ah 2c 3d 4s 5h 6c Kd") == "Straight, six high")
        #expect(d("7s 7h 7d Ac 2h") == "Three sevens")
        #expect(d("As Ah Ks Kh Qs Qh 2d") == "Two pair, aces and kings")
        #expect(d("2s 2h Ad Kc Qh") == "Pair of deuces")
        #expect(d("As Kd 9c 5h 3s") == "Ace high")
    }

    @Test func evaluateRejectsDuplicatesAndWrongHandSizes() {
        #expect(HandEvaluator.evaluate(cards("As As Kd Qc Jh")) == nil)
        #expect(HandEvaluator.evaluate(cards("As Kd Qc Jh")) == nil)
        #expect(HandEvaluator.evaluate(cards("As Kd Qc Jh Th 9h 8h 7h")) == nil)
    }

    @Test func cardsParseAndFormat() {
        #expect(Cards.parse("2c") == 0)
        #expect(Cards.parse("As") == 51)
        #expect(Cards.parse("Th") == Cards.of(rank: 8, suit: 2))
        #expect(Cards.parse("10h") == Cards.parse("Th"))
        #expect(Cards.parse("qD") == Cards.parse("Qd"))
        #expect(cards("As Kd,Th").map { Cards.format($0) } == ["As", "Kd", "Th"])
        #expect(cards("AsKdTh").map { Cards.format($0) } == ["As", "Kd", "Th"])
        #expect(cards("  ") == [])
        #expect((0..<52).map { Cards.parse(Cards.format($0)) } == (0..<52).map { $0 })
        #expect(Cards.count(Cards.mask(0..<52)) == 52)
        #expect(Cards.parse("1s") == nil)
        #expect(Cards.parse("Ax") == nil)
        #expect(Cards.parse("") == nil)
    }
}

@Suite struct HandRankingGoldenTests {
    private let fiveCardBeats: [(String, String, String)] = [
        ("Ah Jd 9c 7s 5h", "Kc Qd Js 9h 8c", "high card: 1st card A > K"),
        ("Ah Qd 4c 3s 2h", "Ac Jd Ts 9h 7c", "high card: 2nd card Q > J"),
        ("Ah Kd 9c 3s 2h", "Ac Kc 8d 7h 6s", "high card: 3rd card 9 > 8"),
        ("Ah Kd 9c 6s 2h", "Ac Ks 9d 5h 4c", "high card: 4th card 6 > 5"),
        ("Ah Kd 9c 6s 3h", "Ac Ks 9d 6h 2c", "high card: 5th card 3 > 2"),
        ("Ac Ah 4d 3c 2h", "2s 2h Ad Kc Qh", "pair: AA-432 > 22-AKQ"),
        ("Ks Kh Ad 3c 2h", "Kc Kd Qh Js Th", "pair: 1st kicker A > Q"),
        ("9s 9h Ad Qc 2h", "9c 9d Ah Js Th", "pair: 2nd kicker Q > J"),
        ("5s 5h Ad Kc 4h", "5c 5d Ah Ks 3h", "pair: 3rd kicker 4 > 3"),
        ("Ks Kh 3d 3c 2h", "Qc Qd Jh Js Ah", "two pair: KK33 > QQJJ"),
        ("Ac Ad Kh Ks 4c", "3c 3d 2h 2s Ah", "two pair: AAKK > 3322"),
        ("As Ah 4d 4c 2h", "Ac Ad 3h 3s Kh", "two pair: low pair 44 > 33"),
        ("Js Jh 8d 8c 5h", "Jc Jd 8h 8s 4c", "two pair: kicker 5 > 4"),
        ("3s 3h 3d 4c 2h", "2c 2d 2s Ah Kh", "trips: 333 > 222-AK"),
        ("7s 7h 7d Ac 2h", "7c 7h 7d Kc Qs", "trips: 1st kicker A > K"),
        ("7s 7h 7d Ac 4h", "7c 7h 7d Ah 3s", "trips: 2nd kicker 4 > 3"),
        ("6s 5h 4d 3c 2h", "5s 4h 3d 2c Ah", "straight: 6-high > wheel"),
        ("Ts 9h 8d 7c 6h", "9s 8h 7d 6c 5h", "straight: T-high > 9-high"),
        ("As Kh Qd Jc Th", "Ks Qh Jd Tc 9h", "straight: broadway > K-high"),
        ("Ah 9h 7h 5h 3h", "Kd Qd Jd 9d 8d", "flush: 1st card A > K"),
        ("As Ks 4s 3s 2s", "Ad Qd Jd Td 8d", "flush: 2nd card K > Q"),
        ("Ac Kc Qc 4c 2c", "Ah Kh Jh Th 9h", "flush: 3rd card Q > J"),
        ("Ac Kc Qc 7c 2c", "Ah Kh Qh 6h 5h", "flush: 4th card 7 > 6"),
        ("Ac Kc Qc 7c 4c", "Ah Kh Qh 7h 3h", "flush: 5th card 4 > 3"),
        ("Ad Kd Qd 7d 4d", "As Ks 7s 6s 5s", "flush: AKQ74 > AK765"),
        ("3s 3h 3d 2c 2h", "2c 2d 2s Ah Ad", "full house: 33322 > 222AA"),
        ("As Ah Ad Kc Kh", "2s 2h 2d Ac Ah", "full house: AAAKK > 222AA"),
        ("Qs Qh Qd 2c 2h", "Js Jh Jd Ac Ah", "full house: QQQ22 > JJJAA"),
        ("Ks Kh Kd 4c 4h", "Kc Ks Kh 3d 3s", "full house: pair 44 > 33"),
        ("3s 3h 3d 3c 2h", "2s 2h 2d 2c Ah", "quads: 3333 > 2222-A"),
        ("Ks Kh Kd Kc 3h", "2s 2h 2d 2c Ah", "quads: KKKK-3 > 2222-A"),
        ("9s 9h 9d 9c 3h", "9s 9h 9d 9c 2h", "quads: kicker 3 > 2"),
        ("6h 5h 4h 3h 2h", "5d 4d 3d 2d Ad", "straight flush: 6-high > steel wheel"),
        ("Ah Kh Qh Jh Th", "Kc Qc Jc Tc 9c", "straight flush: royal > K-high"),
        ("5d 4d 3d 2d Ad", "As Ah Ad Ac Kh", "steel wheel > best quads"),
        ("2s 2h 2d 2c 3h", "As Ah Ad Kc Kh", "worst quads > best full house"),
        ("2s 2h 2d 3c 3h", "Ah Kh Qh Jh 9h", "worst full house > best flush"),
        ("7c 5c 4c 3c 2c", "As Kh Qd Jc Th", "worst flush > best straight"),
        ("5s 4h 3d 2c Ah", "As Ah Ad Kc Qh", "wheel > best trips"),
        ("2s 2h 2d 4c 3h", "As Ah Kd Kc Qh", "worst trips > best two pair"),
        ("3s 3h 2d 2c 4h", "As Ah Kd Qc Jh", "worst two pair > best pair"),
        ("2s 2h 5d 4c 3h", "As Kh Qd Jc 9h", "worst pair > best high card"),
    ]

    private let sevenCardBeats: [(String, String, String)] = [
        ("As Ah Kd Qc Jh 3s 2d", "Ac Ad Kh Qs Td 9c 8h", "7 cards: pair, 3rd kicker J > T; 9-8 vs 3-2 do not play"),
        ("Ks Kh 8d 8c 6h 6s 2d", "Kc Kd 8h 8s 5c 4d 3h", "7 cards: three pairs, the third pair is the kicker (6 > 5)"),
        ("Ah Kh 9h 7h 5h 3h 2c", "Ad Kd 9d 7d 4d 3d 2d", "6-card flush AK975 > 7-card flush AK974"),
        ("Kc 3d 9s 9h 9d 9c 2c", "Qc Jd 9s 9h 9d 9c 2c", "quads on board: hole kicker K > Q"),
        ("Ks Kh Kd 2c 2h 2s 3d", "Qs Qh Qd Ac Ah 4c 5d", "two trips: KKK22 > QQQAA"),
        ("9h 8h 7h 6h 5h Ts Jd", "As Ad Ah Ac Kd Qd Jc", "7 cards: 9-high straight flush > quads"),
    ]

    @Test func handsRankInTheRightOrder() {
        for (winner, loser, why) in fiveCardBeats + sevenCardBeats {
            #expect(strength(winner) > strength(loser), "\(winner) should beat \(loser) (\(why))")
        }
    }

    @Test func equalHandsSplit() {
        for (a, b, why) in [
            ("As Kd 9c 5h 3s", "Ah Kc 9d 5s 3h", "same high-card ranks, different suits"),
            ("Ah 9h 7h 5h 3h", "As 9s 7s 5s 3s", "flush suit does not matter"),
            ("5s 4h 3d 2c Ah", "5h 4d 3c 2s Ad", "wheel vs wheel"),
            ("2c 3d Ah Kh Qd Js Tc", "4c 5d Ah Kh Qd Js Tc", "board plays: broadway on board"),
            ("2c 3d 9s 9h 9d 9c Ac", "Kc Qd 9s 9h 9d 9c Ac", "board plays: quads with the ace kicker on board"),
            ("As Ah Ks Kh 2s 2h Qd", "Ac Ad Kc Kd Qs 3c 4d", "both play AAKK-Q"),
        ] {
            #expect(strength(a) == strength(b), "\(a) and \(b) should split (\(why))")
        }
    }

    @Test func theBestFiveOfSevenIsTheNamedHand() {
        for (seven, five) in [
            ("Ks Kh Kd Qc Qh Qs 2d", "Ks Kh Kd Qc Qh"), ("Js Jh Jd 8c 8h 8s Ad", "Js Jh Jd 8c 8h"),
            ("9s 9h 9d 5c 5h 4s 4d", "9s 9h 9d 5c 5h"), ("As Ah Ks Kh Qs Qh 2d", "As Ah Ks Kh Qs"),
            ("As Ah Ks Kh 2s 2h Qd", "As Ah Ks Kh Qd"), ("Ah Kh 9h 7h 5h 3h 2c", "Ah Kh 9h 7h 5h"),
            ("Ac Jc 9c 7c 5c 3c 2c", "Ac Jc 9c 7c 5c"), ("9h 8h 7h 6h 5h Ts Jd", "9h 8h 7h 6h 5h"),
            ("Ah 9h 7h 5h 2h 6c 8d", "Ah 9h 7h 5h 2h"), ("Ah 2c 3d 4s 5h Kd Kc", "5h 4s 3d 2c Ah"),
            ("Ah 2c 3d 4s 5h 6c Kd", "6c 5h 4s 3d 2c"), ("Ah 2h 3h 4h 5h 6c 7d", "5h 4h 3h 2h Ah"),
            ("Ts 9h 8d 7c 6s 5h 4d", "Ts 9h 8d 7c 6s"), ("7s 7h 7d 7c 9s 9h 9d", "7s 7h 7d 7c 9s"),
            ("4s 4h 4d 4c Ks Kh Ad", "4s 4h 4d 4c Ad"), ("As Ah Kd Qc Jh 3s 2d", "As Ah Kd Qc Jh"),
        ] {
            #expect(strength(seven) == strength(five), "best five of \(seven) should be \(five)")
        }
    }

    @Test func handCategories() {
        let expected: [(String, HandCategory)] = [
            ("As Kd 9c 5h 3s", .highCard), ("2s 2h Ad Kc Qh", .pair), ("Ks Kh 3d 3c 2h", .twoPair),
            ("7s 7h 7d Ac 2h", .trips), ("5s 4h 3d 2c Ah", .straight), ("Ah 9h 7h 5h 3h", .flush),
            ("Ks Kh Kd 4c 4h", .fullHouse), ("9s 9h 9d 9c 3h", .quads), ("5d 4d 3d 2d Ad", .straightFlush),
            ("Ah Kh Qh Jh Th", .straightFlush), ("As Kd Qc 9h 7s 4d 2c", .highCard), ("Ks Kh Kd Qc Qh Qs 2d", .fullHouse),
            ("As Ah Ks Kh Qs Qh 2d", .twoPair), ("Ah 9h 7h 5h 2h 6c 8d", .flush), ("Ah 2c 3d 4s 5h Kd Kc", .straight),
            ("Ah 2h 3h 4h 5h 6c 7d", .straightFlush), ("7s 7h 7d 7c 9s 9h 9d", .quads),
        ]
        for (hand, category) in expected { #expect(HandEvaluator.category(strength(hand)) == category, "\(hand)") }
    }

    /// Every 5-card hand against the published counts: 2,598,960 hands in 7,462 distinct ranks.
    @Test func allFiveCardHandsMatchThePublishedCategoryAndRankCounts() {
        var hands = Array(repeating: 0, count: 9)
        var distinct = Array(repeating: Set<Int>(), count: 9)
        for a in 0..<52 { for b in (a + 1)..<52 { for c in (b + 1)..<52 { for d in (c + 1)..<52 { for e in (d + 1)..<52 {
            let s = HandEvaluator.evaluate(Cards.mask([a, b, c, d, e]))
            let cat = HandEvaluator.category(s).rawValue
            hands[cat] += 1
            distinct[cat].insert(s)
        } } } } }
        #expect(hands == [1_302_540, 1_098_240, 123_552, 54_912, 10_200, 5_108, 3_744, 624, 40])
        #expect(distinct.map(\.count) == [1277, 2860, 858, 858, 10, 1277, 156, 156, 10])
        #expect(distinct.map(\.count).reduce(0, +) == 7462)
    }
}

@Suite struct ExactEquityGoldenTests {
    private func assertShowdown(_ holes: [String], _ board: String, deals: Int, _ expected: [(wins: Int, ties: Int, winPct: Double, tiePct: Double, equityPct: Double)]) async throws {
        let r = try await result(OddsRequest(seats: holes.map { Seat.of($0) }, board: cards(board)))
        let label = "\(holes.joined(separator: " vs ")) on [\(board)]"
        #expect(r.exact, "\(label) should be exact")
        #expect(r.deals == deals, "\(label): runouts")
        for (i, e) in expected.enumerated() {
            let p = r.players[i]
            #expect(p.wins == e.wins && p.ties == e.ties, "\(label): wins and ties for \(holes[i])")
            #expect(abs(p.winPct - e.winPct) <= 0.005 && abs(p.tiePct - e.tiePct) <= 0.005 && abs(p.equityPct - e.equityPct) <= 0.005, "\(label): \(holes[i])")
        }
        #expect(abs(r.players.map(\.equityPct).reduce(0, +) - 100) <= 1e-9)
    }

    @Test func underpairNeedsADeuceOnTheTurn() async throws {
        try await assertShowdown(["2h 2d", "9h 8c"], "9s 7d 5c 4h", deals: 44, [(2, 0, 4.55, 0, 4.55), (42, 0, 95.45, 0, 95.45)])
    }

    @Test func akVsAqIsKickerDominated() async throws {
        try await assertShowdown(["Ah Kd", "As Qc"], "Kc 7d 2s", deals: 990, [(971, 0, 98.08, 0, 98.08), (19, 0, 1.92, 0, 1.92)])
    }

    @Test func ajVsKjIsAKickerBattleWithBoardSplits() async throws {
        try await assertShowdown(["Ah Jd", "Ks Jc"], "Jh 7d 2s", deals: 990, [(858, 12, 86.67, 1.21, 87.27), (120, 12, 12.12, 1.21, 12.73)])
    }

    @Test func aksVsQqOnTwoTone() async throws {
        try await assertShowdown(["As Ks", "Qh Qd"], "Js Ts 2c", deals: 990, [(555, 0, 56.06, 0, 56.06), (435, 0, 43.94, 0, 43.94)])
    }

    @Test func straightsOnly() async throws {
        try await assertShowdown(["7h 8h", "8c 9h"], "5c 6c 7c", deals: 990, [(24, 69, 2.42, 6.97, 5.91), (897, 69, 90.61, 6.97, 94.09)])
    }

    @Test func threeWayTurnWithAThreeWayChopCountsThirds() async throws {
        try await assertShowdown(["Qc Qs", "Ah Kh", "Ad Kd"], "5c 6d 7h 8s", deals: 42,
                                 [(30, 8, 71.43, 19.05, 77.78), (0, 12, 0, 28.57, 11.11), (0, 12, 0, 28.57, 11.11)])
    }

    @Test func threeWayFlop() async throws {
        try await assertShowdown(["As Kd", "Ac Qh", "7s 6s"], "Ad 9s 4c", deals: 903,
                                 [(688, 12, 76.19, 1.33, 76.85), (107, 12, 11.85, 1.33, 12.51), (96, 0, 10.63, 0, 10.63)])
    }

    @Test func riverShowdown() async throws {
        try await assertShowdown(["Ah Ad", "Qc 2s"], "Kh 9c 7d 4s 2h", deals: 1, [(1, 0, 100, 0, 100), (0, 0, 0, 0, 0)])
    }

    /// Heads-up preflop, as the app gets it (truth from enumerating all 1,712,304 boards).
    @Test func headsUpPreflopEquities() async throws {
        for (a, b, aWin, bWin, tie, aEquity) in [
            ("As Ah", "Ks Kd", 81.71, 17.82, 0.46, 81.95), ("8c 8d", "Ah Ks", 55.42, 44.28, 0.30, 55.57),
            ("As Ks", "Qh Qd", 46.02, 53.59, 0.39, 46.21), ("Ah Ad", "Ac As", 2.17, 2.17, 95.65, 50.0),
        ] {
            let r = try await result(request(a, b))
            #expect(abs(r.players[0].winPct - aWin) <= 1 && abs(r.players[1].winPct - bWin) <= 1, "\(a) vs \(b)")
            #expect(abs(r.players[0].tiePct - tie) <= 1 && abs(r.players[0].equityPct - aEquity) <= 1, "\(a) vs \(b)")
        }
    }
}

@Suite struct OddsEngineTests {
    @Test func headsUpPreflopWithKnownHandsIsEnumeratedExactly() async throws {
        let r = try await result(request("As Ah", "Ks Kd"))
        #expect(r.exact && r.complete && r.seed == nil)
        #expect(r.deals == 1_712_304)
        #expect(r.players.map(\.wins) == [1_399_204, 305_177])
        #expect(r.players.map(\.ties) == [7_923, 7_923])
        #expect(r.players.map(\.potShares) == [3_535_977_060, 779_029_020])
        #expect(r.players.map(\.equityStdErr) == [0, 0])
    }

    @Test func aRandomHandOnTheFlopIsEnumeratedExactly() async throws {
        let r = try await result(request("As Ks", "", board: "Js Ts 2c"))
        #expect(r.exact)
        #expect(r.deals == 1_070_190)
        #expect(r.players.map(\.wins) == [805_388, 254_892])
        #expect(r.players.map(\.ties) == [9_910, 9_910])
        #expect(r.players.map(\.potShares) == [2_042_064_360, 654_814_440])
        #expect(abs(r.players[0].equityPct - 75.72) <= 0.005)
    }

    @Test func threeWayTurnWithARandomHandIsEnumeratedExactly() async throws {
        let r = try await result(request("Ah Kd", "Qc Qs", "", board: "Kc 7d 2s 9h"))
        #expect(r.exact)
        #expect(r.deals == 39_732)
        #expect(r.players.map(\.wins) == [33_454, 1_772, 4_266])
        #expect(r.players.map(\.ties) == [240, 0, 240])
        #expect(r.players.map(\.potShares) == [84_606_480, 4_465_440, 11_052_720])
        #expect(abs(r.players.map(\.equityPct).reduce(0, +) - 100) <= 1e-9)
    }

    private func pct(_ total: Int, _ counts: [HandCategory: Int]) -> [Double] {
        HandCategory.allCases.map { 100 * Double(counts[$0] ?? 0) / Double(total) }
    }

    @Test func riverHandCategoriesAreReportedPerPlayer() async throws {
        let r = try await result(request("2h 2d", "9h 8c", board: "9s 7d 5c 4h"))
        #expect(r.deals == 44)
        #expect(r.players[0].handCategoryPct == pct(44, [.pair: 31, .twoPair: 11, .trips: 2]))
        #expect(r.players[1].handCategoryPct == pct(44, [.pair: 26, .twoPair: 12, .trips: 2, .straight: 4]))
    }

    @Test func deadCardsAreNeverDealt() async throws {
        let r = try await result(request("2h 2d", "9h 8c", board: "9s 7d 5c 4h", dead: "2c 2s"))
        #expect(r.exact && r.deals == 42)
        #expect(r.players.map(\.wins) == [0, 42])
        #expect(r.players[0].handCategoryPct[HandCategory.trips.rawValue] == 0)
    }

    @Test func aFoldedSeatsCardsAreDeadAndTheSeatHasNoOdds() async throws {
        let withFold = try await result(OddsRequest(seats: [.of("As Ks"), .of("Jd Jc", folded: true), .of("Qh Qd")], board: cards("Js Ts 2c")))
        let withDead = try await result(request("As Ks", "Qh Qd", board: "Js Ts 2c", dead: "Jd Jc"))
        #expect(withFold.players.count == 3)
        #expect(withFold.players[1].folded && withFold.players[1].equityPct == 0 && withFold.players[1].handCategoryPct.isEmpty)
        #expect(withFold.deals == withDead.deals)
        #expect(withFold.players[0] == withDead.players[0])
        #expect(withFold.players[2] == withDead.players[1])
    }

    @Test func aFoldedRandomHandChangesNothing() async throws {
        let base = try await result(request("As Ks", "Qh Qd", board: "Js Ts 2c"))
        let withFold = try await result(OddsRequest(seats: [.of("As Ks"), Seat(folded: true), .of("Qh Qd")], board: cards("Js Ts 2c")))
        #expect(base.players[0] == withFold.players[0])
        #expect(base.players[1] == withFold.players[2])
    }

    // MARK: Monte Carlo

    @Test func aaVsARandomHandPreflopSamplesAndLandsOnTheKnown85Point2() async throws {
        let r = try await result(request("As Ah", ""), OddsSettings(maxSamples: 200_000, seed: 11))
        #expect(!r.exact && r.complete)
        #expect(r.deals == 200_000)
        #expect(r.seed == 11)
        let aa = r.players[0]
        #expect((0.05...0.12).contains(aa.equityStdErr), "standard error \(aa.equityStdErr)")
        #expect(abs(aa.equityPct - 85.2) <= 4 * aa.equityStdErr, "\(aa.equityPct)")
        #expect(abs(r.players.map(\.equityPct).reduce(0, +) - 100) <= 1e-9)
    }

    @Test func monteCarloAgreesWithExactEnumerationWithinFourStandardErrors() async throws {
        let tenHanded = request("As Ah", "Ks Kh", "Qs Qh", "Js Jh", "Ts Th", "9s 9h", "8s 8h", "7s 7h", "6s 6h", "5s 5h")
        let exact = try await result(tenHanded)
        #expect(exact.exact && exact.deals == 201_376) // C(32, 5)
        let mc = try await result(tenHanded, OddsSettings(maxSamples: 100_000, exactBudget: 0, seed: 5))
        #expect(!mc.exact)
        for (i, (m, e)) in zip(mc.players, exact.players).enumerated() {
            #expect(abs(m.equityPct - e.equityPct) <= 4 * m.equityStdErr, "seat \(i + 1): MC \(m.equityPct) ± \(m.equityStdErr) vs exact \(e.equityPct)")
        }
    }

    @Test func theSameSeedGivesTheSameSnapshots() async throws {
        let req = request("Ah Kd", "", "", board: "Qs 7h 2c")
        let settings = OddsSettings(maxSamples: 40_000, exactBudget: 0, seed: 1234)
        var first: [OddsResult] = []
        for try await s in OddsEngine.calculate(req, settings: settings) { first.append(s) }
        var second: [OddsResult] = []
        for try await s in OddsEngine.calculate(req, settings: settings) { second.append(s) }
        #expect(first == second)
        var other = settings
        other.seed = 4321
        let different = try await result(req, other)
        #expect(different != first.last, "a different seed should give different samples")
    }

    @Test func snapshotsGrowAndOnlyTheLastIsComplete() async throws {
        var snapshots: [OddsResult] = []
        for try await s in OddsEngine.calculate(request("As Ah", ""), settings: OddsSettings(maxSamples: 100_000, seed: 3)) { snapshots.append(s) }
        #expect(snapshots.map(\.deals) == [2_048, 6_144, 14_336, 30_720, 63_488, 96_256, 100_000])
        #expect(snapshots.map(\.complete) == [false, false, false, false, false, false, true])
        #expect(snapshots.first!.maxStdErr > snapshots.last!.maxStdErr)
    }

    @Test func monteCarloStopsEarlyOnceTheTargetStandardErrorIsReached() async throws {
        let r = try await result(request("As Ah", ""), OddsSettings(maxSamples: 1_000_000, targetStdErr: 0.25, seed: 9))
        #expect(r.complete && r.maxStdErr <= 0.25)
        #expect(r.deals < 1_000_000, "stopped at \(r.deals)")
    }

    /// Both runs would take minutes or hours; each must stop once cancelled. The bound only catches a run
    /// that never stops.
    @Test func cancellingStopsALongMonteCarloRun() async throws {
        let task = Task {
            var count = 0
            for try await _ in OddsEngine.calculate(request("As Ah", "", "", ""), settings: OddsSettings(maxSamples: Int.max, seed: 1)) {
                count += 1
            }
            return count
        }
        try await Task.sleep(for: .milliseconds(300))
        task.cancel()
        let start = Date()
        _ = try? await task.value
        #expect(Date().timeIntervalSince(start) < 60)
    }

    @Test func cancellingStopsALongExactEnumeration() async throws {
        // Preflop vs a random hand, forced exact: about 2 billion deals
        let task = Task { try await result(request("As Ah", ""), OddsSettings(exactBudget: Int.max)) }
        try await Task.sleep(for: .milliseconds(200))
        task.cancel()
        let start = Date()
        let outcome = await task.result
        #expect(Date().timeIntervalSince(start) < 60)
        if case .success = outcome { Issue.record("the enumeration should have been cancelled") }
    }

    @Test func invalidRequestsAreReportedAsInputErrors() async {
        func error(_ req: OddsRequest) async -> String? {
            do {
                _ = try await result(req)
                return nil
            } catch {
                return (error as? OddsInputError)?.message
            }
        }
        #expect(await error(request("As Kd", "As Qc")) == "As is used twice.")
        #expect(await error(request("As Kd", "Qh Qc", board: "Kc 7d Kc")) == "Kc is used twice.")
        #expect(await error(request("As Kd")) == "Add at least two players.")
        #expect(await error(OddsRequest(seats: [.of("As Kd"), .of("Qh Qc", folded: true)])) == "At least two players must stay in the hand.")
        #expect(await error(OddsRequest(seats: [.of("As Kd"), .of("Qh Qc Jd")])) == "Player 2 has more than two hole cards.")
        #expect(await error(request("As Kd", "Qh Qc", board: "2c 3c 4c 5c 6c 7c")) == "The board has at most five cards.")
        #expect(await error(OddsRequest(seats: Array(repeating: .random, count: 11))) == "At most 10 players.")
        #expect(await error(OddsRequest(seats: [Seat(cards: [52]), .random])) == "Unknown card index 52.")
    }
}

@Suite struct NextCardBreakdownTests {
    private let fixture = request("As Ks", "Qh Qd", board: "Js Ts 2c")
    /// Player 1's outs on the flop: nine spades (one the royal), three aces, three kings and the Q♣.
    private let flopOuts = Set(cards("Qs 9s 8s 7s 6s 5s 4s 3s 2s Ah Ad Ac Kh Kd Kc Qc"))

    @Test func onTheFlop16OfThe45LiveCardsPutPlayer1Ahead() async throws {
        let b = try await OddsEngine.nextCardBreakdown(fixture)
        #expect(b.cards.count == 45)
        #expect(b.currentLeader == 1)
        #expect(b.leadCount(0) == 16 && b.leadCount(1) == 29)
        #expect(Set(b.outs(0)) == flopOuts)
        #expect(b.cards.allSatisfy { $0.leader != nil })
    }

    @Test func the7OfHeartsOnTheTurnLeavesPlayer1Exactly16Of44Rivers() async throws {
        let turn = try await OddsEngine.nextCardBreakdown(request("As Ks", "Qh Qd", board: "Js Ts 2c 7h"))
        #expect(turn.cards.count == 44 && turn.leadCount(0) == 16)
        #expect(Set(turn.outs(0)) == flopOuts)
        #expect(turn.cards.allSatisfy { Set($0.equityPct) == [0, 100] })
        let seven = try #require(try await OddsEngine.nextCardBreakdown(fixture).of(Cards.parse("7h")!))
        #expect(abs(seven.equityPct[0] - 100 * 16 / 44.0) <= 1e-9)
        #expect(abs(seven.equityPct[1] - 100 * 28 / 44.0) <= 1e-9)
        #expect(seven.leader == 1)
        let r = try await result(request("As Ks", "Qh Qd", board: "Js Ts 2c 7h"))
        #expect(abs(r.players[0].equityPct - 36.36) <= 0.005)
    }

    @Test func nextCardEquitiesMatchABruteForceReferenceAndAverageToTheFlopEquity() async throws {
        let b = try await OddsEngine.nextCardBreakdown(fixture)
        let hole = [cards("As Ks"), cards("Qh Qd")]
        let flop = cards("Js Ts 2c")
        for next in b.cards {
            let gone = Set(hole.flatMap { $0 } + flop + [next.card])
            let rivers = (0..<52).filter { !gone.contains($0) }
            let p1 = rivers.reduce(0.0) { sum, river in
                let board = flop + [next.card, river]
                let cmp = ReferenceEvaluator.compare(ReferenceEvaluator.best(hole[0] + board), ReferenceEvaluator.best(hole[1] + board))
                return sum + (cmp > 0 ? 1 : cmp == 0 ? 0.5 : 0)
            }
            #expect(abs(100 * p1 / Double(rivers.count) - next.equityPct[0]) <= 1e-9, "after \(Cards.format(next.card))")
            #expect(abs(next.equityPct.reduce(0, +) - 100) <= 1e-9)
        }
        #expect(abs(b.cards.map { $0.equityPct[0] }.reduce(0, +) / Double(b.cards.count) - 100 * 555 / 990.0) <= 1e-9)
    }

    @Test func outsIsTheSameListTheBreakdownGives() async throws {
        let outs = try await OddsEngine.outs(fixture, seat: 0)
        #expect(Set(outs) == flopOuts && outs.count == 16)
    }

    @Test func aFoldedSeatIsNeverTheLeaderAndItsCardsCantCome() async throws {
        let b = try await OddsEngine.nextCardBreakdown(OddsRequest(seats: [.of("As Ks"), .of("Ah Kh", folded: true), .of("Qh Qd")], board: cards("Js Ts 2c")))
        #expect(b.cards.count == 43)
        #expect(!b.cards.contains { $0.leader == 1 })
        #expect(b.cards.allSatisfy { $0.equityPct[1] == 0 })
        #expect(b.currentLeader == 2)
        #expect(!b.cards.map(\.card).contains(Cards.parse("Ah")!))
    }

    @Test func threeWayEquitiesAddUpForEveryNextCard() async throws {
        let b = try await OddsEngine.nextCardBreakdown(request("As Ks", "Qh Qd", "8c 9c", board: "Js Ts 2c"))
        #expect(b.cards.count == 43)
        #expect(b.cards.allSatisfy { abs($0.equityPct.reduce(0, +) - 100) <= 1e-9 })
        #expect(Set(cards("7d 7h")).isSubset(of: Set(b.outs(2))))
        #expect(b.outs(0).contains(Cards.parse("7s")!))
    }

    @Test func aRandomHandWorksWithinTheBudget() async throws {
        let b = try await OddsEngine.nextCardBreakdown(request("As Ks", "", board: "Js Ts 2c 7h"))
        #expect(b.cards.count == 46)
        #expect(b.currentLeader == nil)
        #expect(b.cards.allSatisfy { abs($0.equityPct.reduce(0, +) - 100) <= 1e-9 })
    }

    @Test func tiesAtTheTopHaveNoLeader() async throws {
        let b = try await OddsEngine.nextCardBreakdown(request("2c 3d", "2h 3s", board: "As Ks Qd Jc"))
        #expect(b.currentLeader == nil)
        let ten = try #require(b.of(Cards.parse("Td")!))
        #expect(ten.leader == nil)
        #expect(ten.equityPct == [50, 50])
    }

    @Test func nextCardOddsNeedAFlopOrATurnAndABudget() async {
        func error(_ req: OddsRequest, budget: Int = OddsSettings.defaultExactBudget) async -> String? {
            do {
                _ = try await OddsEngine.nextCardBreakdown(req, budget: budget)
                return nil
            } catch {
                return (error as? OddsInputError)?.message
            }
        }
        #expect(await error(request("As Ks", "Qh Qd")) == "Next-card odds need a flop or a turn.")
        #expect(await error(request("As Ks", "Qh Qd", board: "Js Ts 2c 7h 3d")) == "Next-card odds need a flop or a turn.")
        #expect(await error(request("As Ks", "", board: "Js Ts 2c"), budget: 1_000) == "Too many unknown cards to work out every next card.")
        #expect(await error(request("As Ks", "As Qd", board: "Js Ts 2c")) == "As is used twice.")
    }
}

@Suite struct OddsInsightsTests {
    /// "KIND ranks [suited] + DRAW + DRAW", ranks as letters.
    private func describe(_ hole: String, _ board: String) -> String {
        let d = OddsInsights.describe(hole: cards(hole), board: cards(board))!
        let ranks = String(d.made.ranks.map { Cards.rankChars[$0] })
        let made = [d.made.kind.rawValue, ranks.isEmpty ? nil : ranks, d.made.suited ? "suited" : nil].compactMap { $0 }.joined(separator: " ")
        return ([made] + d.draws.map(\.rawValue)).joined(separator: " + ")
    }

    @Test func describeGoldenTable() {
        for (hole, board, expected) in [
            ("As Ks", "Js Ts 2c", "HIGH_CARD A + NUT_FLUSH_DRAW + GUTSHOT"), ("Qh Qd", "Js Ts 2c", "OVERPAIR Q"),
            ("As Ks", "", "UNPAIRED AK suited"), ("Ah Kd", "", "UNPAIRED AK"), ("7c 7d", "", "POCKET_PAIR 7"), ("Qh 4c", "Qd 2s", "UNPAIRED Q4"),
            ("6c 6d", "Js Ts 2c", "POCKET_PAIR 6"), ("Ah Jd", "Jc 7d 2s", "TOP_PAIR J"), ("Kh 7c", "Jc 7d 2s", "SECOND_PAIR 7"),
            ("Ah 2c", "Jc 7d 2s", "BOTTOM_PAIR 2"), ("Ah 5c", "Jc 7d 5s 2h", "MIDDLE_PAIR 5"), ("Ah Kc", "Jc Jd 2s", "BOARD_PAIR J"),
            ("Kh Jc", "Kc Jd 2s", "TWO_PAIR KJ"), ("Qh Qd", "Qc 7d 2s", "SET Q"), ("Ah Qd", "Qc Qs 2s", "TRIPS Q"), ("Ah Kd", "Qc Qs Qd", "BOARD_TRIPS Q"),
            ("9h 8d", "7c 6s 5d", "STRAIGHT 9"), ("Ah 2h", "3c 4s 5d", "STRAIGHT 5"), ("Ah 3h", "Kh 9h 2h", "FLUSH A"),
            ("Qh Qd", "Qc 7d 7s", "FULL_HOUSE Q7"), ("7h 7c", "7d 7s 2s", "QUADS 7"), ("9h 8h", "7h 6h 5h", "STRAIGHT_FLUSH 9"),
            ("Ah Kh", "Qh Jh Th", "ROYAL_FLUSH"),
            ("9h 8d", "7c 6s 2d", "HIGH_CARD 9 + OPEN_ENDED"), ("2h 3d", "4c 5s Kh", "HIGH_CARD K + OPEN_ENDED"),
            ("9h 7d", "6c 5s Jd", "HIGH_CARD J + GUTSHOT"), ("9h 7d", "6c 5s 3d", "HIGH_CARD 9 + DOUBLE_GUTSHOT"),
            ("Ah 2d", "3c 4s 9h", "HIGH_CARD A + GUTSHOT"), ("Ah Kh", "Qh 7h 2c", "HIGH_CARD A + NUT_FLUSH_DRAW"),
            ("Kh 9h", "Ah 7h 2c", "HIGH_CARD A + NUT_FLUSH_DRAW"), ("Jh 9h", "Ah 7h 2c", "HIGH_CARD A + FLUSH_DRAW"),
            ("Kd Jd", "Jc Td 9h", "TOP_PAIR J + GUTSHOT"), ("Ah Th", "Kh 9h 2c Qd", "HIGH_CARD A + NUT_FLUSH_DRAW + GUTSHOT"),
            ("8s 7s", "6h 5d 4s", "STRAIGHT 8"),
            ("Ah 2c", "9s 8d 7c 6h", "HIGH_CARD A"), ("As Ks", "Js Ts 2c 7h", "HIGH_CARD A + NUT_FLUSH_DRAW + GUTSHOT"),
            ("As Ks", "Js Ts 2c 7h 3d", "HIGH_CARD A"),
        ] {
            #expect(describe(hole, board) == expected, "\(hole) on [\(board)]")
        }
    }

    @Test func theFlushDrawsSuitIsReportedForTheOuts() {
        #expect(OddsInsights.describe(hole: cards("As Ks"), board: cards("Js Ts 2c"))?.flushDrawSuit == 3)
        #expect(OddsInsights.describe(hole: cards("Qh Qd"), board: cards("Js Ts 2c"))?.flushDrawSuit == nil)
    }

    @Test func describeRejectsBadInput() {
        #expect(OddsInsights.describe(hole: cards("As"), board: []) == nil)
        #expect(OddsInsights.describe(hole: cards("As Ks"), board: cards("As 2c 3d")) == nil)
    }

    @Test func theMadeLeaderIsTheBestHandRightNowOrNobody() {
        func leader(_ seats: String..., board: String) -> Int? {
            OddsInsights.madeLeader(OddsRequest(seats: seats.map { Seat.of($0) }, board: cards(board)))
        }
        #expect(leader("As Ks", "Qh Qd", board: "Js Ts 2c") == 1)
        #expect(leader("As Ks", "Qh Qd", board: "Js Ts 2c Ac") == 0)
        #expect(leader("As Ks", "Qh Qd", board: "") == nil)
        #expect(leader("As Ks", "", board: "Js Ts 2c") == nil)
        #expect(leader("2c 3d", "2h 3s", board: "As Ks Qd") == nil)
    }

    @Test func outsAreGroupedTheWayPeopleSayThem() {
        var rng = SplitMix64(seed: 1)
        let outs = cards("Qs 9s 8s 7s 6s 5s 4s 3s 2s Ah Ad Ac Kh Kd Kc Qc").shuffled(using: &rng)
        #expect(OddsInsights.groupOuts(outs, flushSuit: 3) == [.suit(3, count: 9), .rank(Cards.ace, count: 3), .rank(Cards.ace - 1, count: 3), .single(Cards.parse("Qc")!)])
        #expect(OddsInsights.groupOuts(cards("9s 9h 2c"), flushSuit: nil) == [.rank(7, count: 2), .single(Cards.parse("2c")!)])
    }

    private func label(_ row: OutlookRow) -> String {
        let name = ["HIGH_CARD", "PAIR", "TWO_PAIR", "TRIPS", "STRAIGHT", "FLUSH", "FULL_HOUSE", "QUADS", "STRAIGHT_FLUSH"][row.weakest.rawValue]
        return row.isRange ? "\(name)+" : name
    }

    private func round1(_ x: Double) -> Double { (x * 10).rounded() / 10 }

    private func pct(_ values: [HandCategory: Double]) -> [Double] { HandCategory.allCases.map { values[$0] ?? 0 } }

    @Test func byTheRiverForTheMockupHand() async throws {
        let r = try await result(request("As Ks", "Qh Qd", board: "Js Ts 2c"))
        let p1 = OddsInsights.riverOutlook(r.players[0].handCategoryPct)
        #expect(p1.map(label) == ["FLUSH+", "PAIR", "HIGH_CARD", "TWO_PAIR"])
        #expect(p1.map { round1($0.pct) } == [36.4, 31.8, 19.1, 7.9])
        let p2 = OddsInsights.riverOutlook(r.players[1].handCategoryPct)
        #expect(p2.map(label) == ["PAIR", "TWO_PAIR", "TRIPS", "STRAIGHT+"])
        #expect(p2.map { round1($0.pct) } == [48.1, 38.5, 6.9, 6.6])
    }

    @Test func byTheRiverKeepsFourRowsOrFewerAndNeverDropsACommonCategory() {
        #expect(OddsInsights.riverOutlook(pct([.pair: 70, .twoPair: 30])).map(label) == ["PAIR", "TWO_PAIR"])
        let five = OddsInsights.riverOutlook(pct([.highCard: 45, .pair: 35, .twoPair: 10, .straight: 6, .flush: 4]))
        #expect(five.map(label) == ["HIGH_CARD", "PAIR", "STRAIGHT+", "TWO_PAIR"])
        #expect(abs(five[2].pct - 10) <= 1e-9)
        #expect(OddsInsights.riverOutlook(pct([.pair: 99.98, .quads: 0.02])).map(label) == ["PAIR"])
        #expect(OddsInsights.riverOutlook([]).isEmpty)
    }

    // MARK: Run it out

    private let runRequest = OddsRequest(seats: [.of("As Ks"), .of("Qh Qd")], board: cards("Js Ts 2c"))

    @Test func theSameSeedAndRunDealTheSameBoard() throws {
        let a = try RunOuts.deal(runRequest, seed: 42, run: 0)
        #expect(a == (try RunOuts.deal(runRequest, seed: 42, run: 0)))
        #expect(a.count == 1 && a[0].count == 2)
        #expect(Set(a[0]).isDisjoint(with: cards("As Ks Qh Qd Js Ts 2c")))
        let runs = try (0..<20).map { try RunOuts.deal(runRequest, seed: 42, run: $0)[0] }
        #expect(Set(runs).count >= 19, "runs should differ: \(runs)")
        #expect(try (0..<20).map { try RunOuts.deal(runRequest, seed: 7, run: $0)[0] } != runs)
    }

    /// Pins the shuffle, so a change to it (which would change every replayed run) is noticed. The iPhone's
    /// own draw: Android's is "7c 4d".
    @Test func theDealIsPinnedForSeed42() throws {
        let dealt = Cards.format(try RunOuts.deal(runRequest, seed: 42, run: 0)[0])
        #expect(dealt == "6c Ad")
    }

    @Test func runItTwiceDealsTwoBoardsFromOneDeck() throws {
        let boards = try RunOuts.deal(runRequest, seed: 3, run: 5, count: 2)
        #expect(boards[0].count == 2 && boards[1].count == 2)
        #expect(Set(boards[0]).isDisjoint(with: boards[1]))
        let preflop = try RunOuts.deal(OddsRequest(seats: [.of("As Ks"), .of("Qh Qd")]), seed: 3, run: 0, count: 2)
        #expect(preflop.map(\.count) == [5, 5])
        #expect(Set(preflop.flatMap { $0 }).count == 10)
    }

    @Test func runItOutNeedsEveryHandKnown() {
        #expect(throws: OddsInputError(message: "Every hand must be known to run it out.")) {
            try RunOuts.deal(OddsRequest(seats: [.of("As Ks"), Seat()]), seed: 1, run: 0)
        }
    }
}
