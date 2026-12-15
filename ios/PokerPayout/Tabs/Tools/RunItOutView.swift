import Charts
import PokerPayoutKit
import SwiftUI

/// Run it out (S10; Android's RunItOutContent.kt): the board deals one street at a time; each seat's equity
/// bar swings with an arrow and the change; "The sweat" charts every street; the outs are drawn as cards;
/// then Run again or Run it twice.
struct RunItOutView: View {
    let model: OddsModel
    let runOut: RunOutState

    var body: some View {
        VStack(spacing: 0) {
            PokerTopBar(title: "Run it out", subtitle: status, back: { model.exitRunOut() }) { EmptyView() }
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    table
                    if runOut.twice == nil && !runOut.history.isEmpty { SweatCard(runOut: runOut) }
                    outsCard
                    buttons
                }
                .padding(.horizontal, PokerDimens.gutter)
                .padding(.bottom, 90)
            }
        }
    }

    /// "Turn dealt · one card to come", "River dealt · Player 1 wins", "Dealing…".
    private var status: String {
        if runOut.isDealing { return "Dealing…" }
        if runOut.twice != nil { return "Run twice · Each run is half the pot" }
        switch runOut.street {
        case .river: return "River dealt · \(resultLine)"
        case .turn: return "Turn dealt · one card to come"
        case .flop: return "Flop dealt · two cards to come"
        case .preflop: return "Preflop · the flop comes next"
        }
    }

    /// "Player 1 wins", "Player 2 holds", "Split pot".
    private var resultLine: String {
        guard runOut.winners.count == 1, let winner = runOut.winners.first else { return "Split pot" }
        return winner == runOut.leaderBeforeRiver ? "\(OddsWords.player(winner)) holds" : "\(OddsWords.player(winner)) wins"
    }

    // MARK: Board and seats

    @ViewBuilder
    private var table: some View {
        if let twice = runOut.twice {
            ForEach(Array(twice.enumerated()), id: \.offset) { i, board in twiceRow(i, board) }
        } else {
            board
        }
        // Run twice: each seat's share of the pot is the average of its two halves
        let equity = Dictionary(uniqueKeysWithValues: runOut.contestants.map { seat in
            (seat, runOut.twice.map { boards in boards.map { $0.equityPct[seat] }.reduce(0, +) / Double(boards.count) }
                ?? (seat < runOut.equity.count ? runOut.equity[seat] : 0))
        })
        let best = equity.values.max()
        let leaders = equity.filter { $0.value == best }.map(\.key)
        ForEach(runOut.contestants, id: \.self) { seat in
            seatRow(seat, equity[seat], lead: leaders.count == 1 && leaders[0] == seat)
        }
    }

    /// Dealt cards face up (the street just dealt with a gold edge), the rest face down, captioned.
    private var board: some View {
        let cards = runOut.board
        let previous = switch runOut.street {
        case .preflop, .flop: 0
        case .turn: 3
        case .river: 4
        }
        let fresh = runOut.dealt == 0 ? 0..<0 : previous..<cards.count
        return HStack(alignment: .top, spacing: 10) {
            Spacer(minLength: 0)
            ForEach(Array([0...2, 3...3, 4...4].enumerated()), id: \.offset) { group, slots in
                let street = [Street.flop, .turn, .river][group]
                let justDealt = runOut.dealt > 0 && runOut.street == street
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        ForEach(Array(slots), id: \.self) { i in
                            if i < cards.count {
                                OddsCard(card: cards[i], fourColour: model.fourColourDeck, fresh: fresh.contains(i))
                                    .transition(.scale(scale: 0.2, anchor: .center).combined(with: .opacity))
                            } else {
                                CardSlotView(state: .random)
                            }
                        }
                    }
                    StreetCaption(text: OddsWords.street(street.boardCards), color: justDealt ? PokerColors.pokerGold : PokerColors.chalk)
                    if justDealt { StreetCaption(text: "just dealt", color: PokerColors.pokerGold) }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 4)
        .animation(.easeOut(duration: 0.25), value: cards)
    }

    /// One board of "run it twice": "Run 1 · Player 1 wins" and its five cards.
    private func twiceRow(_ index: Int, _ board: TwiceBoard) -> some View {
        let winners = runOut.contestants.filter { board.equityPct[$0] > 0 }
        return OddsSection {
            HStack(spacing: PokerDimens.spacingSmall) {
                PokerEyebrow(text: "Run \(index + 1)", color: PokerColors.pokerGold)
                Text(winners.count == 1 ? "\(OddsWords.player(winners[0])) wins" : "Split pot")
                    .font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
            }
            HStack(spacing: 6) { ForEach(board.board, id: \.self) { OddsCard(card: $0, fourColour: model.fourColourDeck) } }
        }
    }

    /// One seat: cards, name with the swing ("▼ 19.7") or the result pill, the equity, and a thick bar. The
    /// leader has a gold edge; after the river the winner gets a gold glow.
    private func seatRow(_ seat: Int, _ equity: Double?, lead: Bool) -> some View {
        let delta = runOut.twice == nil && seat < runOut.delta.count ? runOut.delta[seat] : nil
        let won = runOut.twice == nil && runOut.winners.contains(seat)
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerCard)
        return VStack(alignment: .leading, spacing: PokerDimens.spacingSmall) {
            HStack(spacing: PokerDimens.spacingMedium) {
                HStack(spacing: 6) { ForEach(runOut.request.seats[seat].cards, id: \.self) { OddsCard(card: $0, fourColour: model.fourColourDeck) } }
                VStack(alignment: .leading, spacing: 5) {
                    Text(OddsWords.player(seat)).font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                    if won {
                        OddsPill(text: runOut.winners.count > 1 ? "Splits" : seat == runOut.leaderBeforeRiver ? "Holds" : "Wins")
                    } else if let delta, abs(delta) >= 0.05 {
                        HStack(spacing: 3) {
                            Image(systemName: delta > 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill").font(.system(size: 11))
                            Text(OddsWords.oneDecimal(abs(delta))).font(PokerType.barlowFixed(15, .semiBold))
                        }
                        .foregroundStyle(delta > 0 ? PokerColors.live : PokerColors.danger)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(delta > 0 ? "up" : "down") \(OddsWords.oneDecimal(abs(delta)))")
                    }
                }
                Spacer(minLength: 0)
                EquityText(equityPct: equity, estimate: false, size: 40)
            }
            EquityBar(win: (equity ?? 0) / 100, tie: 0, large: true)
                .animation(.easeInOut(duration: 0.6), value: equity)
        }
        .padding(.horizontal, 14).padding(.vertical, PokerDimens.spacingMedium)
        .background(PokerColors.feltGreen, in: shape)
        .overlay { if lead || won { shape.strokeBorder(PokerColors.pokerGold, lineWidth: won ? 2 : 1.5) } }
        .shadow(color: won ? PokerColors.pokerGold.opacity(0.35) : .clear, radius: 10)
    }

    // MARK: Outs and buttons

    /// The trailing hand's outs drawn as cards ("Player 1 needs one of 16 rivers"), or after the river who
    /// won and with what.
    @ViewBuilder
    private var outsCard: some View {
        if runOut.twice == nil {
            if runOut.isComplete {
                OddsSection {
                    OddsSectionHeader(title: "Result", note: nil)
                    let winner = runOut.winners.first
                    let hand = winner.flatMap { OddsInsights.describe(hole: runOut.request.seats[$0].cards, board: runOut.board) }
                    Text(hand.map { "\(resultLine) with \(OddsWords.phrase($0.made))" } ?? resultLine)
                        .font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
                }
            } else if let outs = runOut.outs {
                let request = boardRequest
                if let focus = OddsInsights.focusSeat(outs, request, equityPct: runOut.equity) {
                    let count = outs.leadCount(focus)
                    let name = OddsWords.player(focus)
                    let text = count == 0 ? "\(name) is drawing dead: no card puts them ahead."
                        : runOut.street == .turn ? (count == 1 ? "\(name) needs the one river that helps" : "\(name) needs one of \(count) rivers")
                        : "\(name) takes the lead on \(count) \(count == 1 ? "turn" : "turns")"
                    let flushSuit = OddsInsights.describe(hole: request.seats[focus].cards, board: request.board)?.flushDrawSuit
                    // The flush draw's suit first, then by rank
                    let ordered = outs.outs(focus).sorted {
                        ((Cards.suit($0) == flushSuit ? 0 : 1), -Cards.rank($0), -Cards.suit($0)) < ((Cards.suit($1) == flushSuit ? 0 : 1), -Cards.rank($1), -Cards.suit($1))
                    }
                    OddsSection {
                        OddsSectionHeader(title: "Outs", note: "\(count) of \(outs.cards.count)")
                        Text(text).font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 28, maximum: 30), spacing: 3)], alignment: .leading, spacing: 3) {
                            ForEach(ordered, id: \.self) { OddsCard(card: $0, size: .small, fourColour: model.fourColourDeck) }
                        }
                    }
                }
            }
        }
    }

    /// The hand on the board face up now.
    private var boardRequest: OddsRequest {
        var request = runOut.request
        request.board = runOut.board
        return request
    }

    /// The big button deals the next street; then Run again and Run it twice. Once the river is out, running
    /// again is the big button.
    @ViewBuilder
    private var buttons: some View {
        let ready = !runOut.isDealing
        let again = switch runOut.startStreet {
        case .preflop: "Run again from preflop"
        case .flop: "Run again from the flop"
        default: "Run again from the turn"
        }
        if let next = runOut.nextStreet {
            PokerButton(text: next == .flop ? "Deal the flop" : next == .turn ? "Deal the turn" : "Deal the river", fullWidth: true) { model.dealNext() }
                .disabled(!ready).opacity(ready ? 1 : 0.5)
            HStack(spacing: PokerDimens.spacingSmall) {
                PokerButton(text: again, variant: .text, small: true) { model.runAgain() }
                Spacer(minLength: 0)
                PokerButton(text: "Run it twice", variant: .text, small: true) { model.runTwice() }
            }
            .disabled(!ready).opacity(ready ? 1 : 0.5)
        } else {
            PokerButton(text: again, fullWidth: true) { model.runAgain() }
                .disabled(!ready).opacity(ready ? 1 : 0.5)
            PokerButton(text: "Run it twice", variant: .text, small: true, fullWidth: true) { model.runTwice() }
                .disabled(!ready).opacity(ready ? 1 : 0.5)
        }
    }
}

/// "The sweat": each hand's equity after every street, one line per seat (gold for the first, chalk for the
/// second, then dashes of their own), the numbers at each point heads-up, and a dashed 50% line.
private struct SweatCard: View {
    let runOut: RunOutState

    private static let streets = ["Pre", "Flop", "Turn", "River"]

    /// Heads-up, the higher number at a street sits above its point and the lower one below, so they
    /// never overlap where the lines cross (the first seat wins a tie).
    private static func isHigher(_ point: StreetEquity, _ seat: Int, _ contestants: [Int]) -> Bool {
        let others = contestants.filter { $0 != seat }.map { point.equityPct[$0] }
        let mine = point.equityPct[seat]
        return others.allSatisfy { mine > $0 || (mine == $0 && seat == contestants.first) }
    }
    private static let patterns: [[CGFloat]] = [[], [8, 5], [3, 4], [10, 4, 2, 4]]
    private static let colours = [PokerColors.pokerGold, PokerColors.chalk, PokerColors.live, PokerColors.danger]

    var body: some View {
        OddsSection {
            HStack(spacing: 14) {
                PokerEyebrow(text: "The sweat", color: PokerColors.pokerGold)
                ForEach(Array(runOut.contestants.enumerated()), id: \.offset) { i, seat in
                    HStack(spacing: 6) {
                        Path { p in
                            p.move(to: CGPoint(x: 0, y: 1.5))
                            p.addLine(to: CGPoint(x: 18, y: 1.5))
                        }
                        .stroke(Self.colours[i % 4], style: StrokeStyle(lineWidth: 3, dash: Self.patterns[i % 4]))
                        .frame(width: 18, height: 3)
                        Text(runOut.request.seats[seat].cards.map(OddsWords.card).joined()).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                    }
                }
            }
            let headsUp = runOut.contestants.count == 2
            Chart {
                RuleMark(y: .value("Half", 50))
                    .foregroundStyle(PokerColors.chalkDim)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                ForEach(Array(runOut.contestants.enumerated()), id: \.offset) { i, seat in
                    ForEach(runOut.history, id: \.street) { point in
                        LineMark(x: .value("Street", Self.streets[Street.allCases.firstIndex(of: point.street)!]),
                                 y: .value("Equity", point.equityPct[seat]), series: .value("Seat", seat))
                            .foregroundStyle(Self.colours[i % 4])
                            .lineStyle(StrokeStyle(lineWidth: i == 0 ? 3 : 2, lineJoin: .round, dash: Self.patterns[i % 4]))
                        PointMark(x: .value("Street", Self.streets[Street.allCases.firstIndex(of: point.street)!]),
                                  y: .value("Equity", point.equityPct[seat]))
                            .foregroundStyle(Self.colours[i % 4])
                            .symbolSize(30)
                            .annotation(position: Self.isHigher(point, seat, runOut.contestants) ? .top : .bottom) {
                                if headsUp {
                                    Text("\(Int(point.equityPct[seat].rounded()))").font(PokerType.barlowFixed(11, .semiBold)).foregroundStyle(Self.colours[i % 4])
                                }
                            }
                    }
                }
            }
            .chartXScale(domain: Self.streets)
            .chartYScale(domain: 0...100)
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks { _ in AxisValueLabel().font(PokerType.barlowFixed(11, .semiBold)).foregroundStyle(PokerColors.chalk) }
            }
            .frame(height: 150)
            .accessibilityLabel(runOut.contestants.map { seat in
                "\(OddsWords.player(seat)): " + runOut.history.map { "\(Int($0.equityPct[seat].rounded()))% \(Self.streets[Street.allCases.firstIndex(of: $0.street)!].lowercased())" }.joined(separator: ", ")
            }.joined(separator: ". "))
        }
    }
}
