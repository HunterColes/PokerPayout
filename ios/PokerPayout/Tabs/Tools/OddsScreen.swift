import PokerPayoutKit
import SwiftUI

/// The odds screen (S8 entering cards, S9 results; Android's OddsCalculatorContent.kt): the header with the
/// live status (Swap, New hand), the board, one row per seat, Add player, Run it out, the insight panel and
/// the table settings, with the keypad docked at the bottom while it's open. Run it out (S10) takes the
/// whole screen. On a short screen (an iPhone SE) the header drops the status while the keypad is open, so
/// the slot being filled keeps its room, as Android's BottomShort dock does. Android's side dock (a short
/// landscape window) has no iPhone case: Tools stays portrait, as on Android phones.
struct OddsScreen: View {
    @Environment(AppStore.self) private var store
    let onNote: (HistoryNote) -> Void
    @State private var model = OddsModel()
    /// The page's height under the status bar and over the tab bar.
    @State private var pageHeight: CGFloat = .infinity

    var body: some View {
        Group {
            if let runOut = model.runOut {
                RunItOutView(model: model, runOut: runOut)
            } else {
                odds
            }
        }
        .background(PokerColors.pokerBlack)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var odds: some View {
        VStack(spacing: 0) {
            // The status would cost the slot being filled its room.
            PokerTopBar(title: "Odds", subtitle: model.keypad.isOpen && pageHeight < Self.shortBelow ? nil : status, back: { store.toolsPath.removeLast() }) {
                PokerIconButton(systemImage: "arrow.left.arrow.right", label: "Swap Player 1 and Player 2", tint: PokerColors.cardWhite) { model.swap() }
                PokerIconButton(systemImage: "arrow.counterclockwise", label: "New hand", tint: PokerColors.pokerGold) { model.newHand(onNote: onNote) }
            }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                        BoardStrip(model: model)
                        ForEach(seatRows(), id: \.index) { SeatRow(model: model, ui: $0) }
                        if model.table.seats.count < OddsTable.maxSeats {
                            PokerButton(text: "Add player", systemImage: "plus", variant: .text, small: true) { model.addPlayer() }
                        }
                        if let error = model.error {
                            Text(error).font(PokerType.bodyMedium).foregroundStyle(PokerColors.danger)
                        }
                        if model.canRunItOut && model.table.boardCards.count < OddsTable.boardSlots {
                            PokerButton(text: "Run it out", systemImage: "play.fill", fullWidth: true) { model.startRunOut() }
                        }
                        InsightPanel(model: model)
                        footer
                    }
                    .padding(.horizontal, PokerDimens.gutter)
                    .padding(.top, 4)
                    .padding(.bottom, model.keypad.isOpen ? PokerDimens.spacingDefault : 90)
                }
                .onChange(of: model.keypad.target) { _, target in
                    if let target { withAnimation { scroll.scrollTo(target, anchor: .center) } }
                }
            }
            if let target = model.keypad.target {
                CardKeypad(model: model, target: target)
                    .transition(.move(edge: .bottom))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.keypad.isOpen)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageHeight = $0 }
    }

    /// A page shorter than this is short (Android's SHORT_KEYPAD_BELOW): an iPhone SE's 598 pt is under
    /// it, an iPhone 18 Pro's is well over.
    private static let shortBelow: CGFloat = 600

    /// The four-colour deck, and clearing back to two seats.
    private var footer: some View {
        HStack(spacing: PokerDimens.spacingSmall) {
            Button { model.fourColourDeck.toggle() } label: {
                Label("Four-colour deck", systemImage: model.fourColourDeck ? "checkmark" : "suit.diamond")
                    .font(PokerType.labelLarge)
                    .foregroundStyle(model.fourColourDeck ? PokerColors.pokerGold : PokerColors.cardWhite)
                    .padding(.horizontal, 12).frame(minHeight: 40)
                    .background(model.fourColourDeck ? PokerColors.feltHigh : .clear, in: Capsule())
                    .overlay(Capsule().strokeBorder(model.fourColourDeck ? PokerColors.darkGold : PokerColors.feltEdge, lineWidth: 1))
                    .frame(minHeight: PokerDimens.minTouch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(model.fourColourDeck ? [.isSelected] : [])
            PokerButton(text: "Clear table", systemImage: "xmark", variant: .text, small: true) { model.clearTable(onNote: onNote) }
        }
    }

    /// "Flop · exact · 990 runouts", "Preflop · exact", "Preflop · estimating" while a hand is being typed,
    /// "Preflop · estimate ±0.2" (a 95% margin), or what to do first.
    private var status: String {
        let table = model.table
        let street = OddsWords.street(table.boardCards.count)
        let typing = table.contestants.contains { table.seats[$0].cards.contains(.empty) }
        guard model.error == nil else { return "\(street) · check the cards" }
        guard let result = model.result else { return model.isCalculating ? "\(street) · working it out" : "Pick cards to see the odds" }
        if result.exact && table.boardCards.count == OddsTable.boardSlots { return "\(street) · showdown" }
        if result.exact { return result.deals < 10_000 ? "\(street) · exact · \(OddsWords.grouped(result.deals)) runouts" : "\(street) · exact" }
        if typing { return "\(street) · estimating" }
        return "\(street) · estimate ±\(OddsWords.oneDecimal(1.96 * result.maxStdErr))"
    }

    /// Each seat's row: who is the favourite, who is ahead now, and the labels.
    private func seatRows() -> [SeatUI] {
        let table = model.table
        let result = model.result
        let contestants = table.contestants
        let equity = result?.players.map(\.equityPct)
        // The favourite has the highest equity on its own; a tie at the top has none
        let favourite: Int? = equity.flatMap { eq in
            let best = contestants.map { eq[$0] }.max()
            let top = contestants.filter { eq[$0] == best }
            return top.count == 1 ? top[0] : nil
        }
        let aheadNow = table.toRequest().flatMap(OddsInsights.madeLeader)
        let exact = result?.exact == true
        return table.seats.enumerated().map { i, seat in
            seatUI(i, seat, table: table, result: result, favourite: favourite, aheadNow: aheadNow, exact: exact)
        }
    }

    private func seatUI(_ i: Int, _ seat: OddsSeat, table: OddsTable, result: OddsResult?, favourite: Int?, aheadNow: Int?, exact: Bool) -> SeatUI {
        var odds: PlayerOdds?
        if let result, i < result.players.count, !result.players[i].folded, !seat.folded { odds = result.players[i] }
        let status: SeatUI.Status
        if seat.folded {
            status = .folded
        } else if !seat.isKnown {
            let hint: String
            if seat.known.count == 1 {
                hint = "\(OddsWords.card(seat.known[0])) + a random card"
            } else if seat.cards.allSatisfy({ $0 == .random }) {
                hint = "Random hand"
            } else {
                hint = "No cards yet"
            }
            status = .hint(hint)
        } else if i == favourite {
            status = .favourite
        } else if i == aheadNow {
            status = .aheadNow
        } else {
            status = .none
        }
        var detail: String?
        if seat.folded {
            detail = "Folded · these cards are dead"
        } else {
            var hand: String?
            if seat.isKnown, let described = OddsInsights.describe(hole: seat.known, board: table.boardCards) { hand = OddsWords.hand(described) }
            var winTie: String?
            if let odds {
                let win = exact ? OddsWords.twoDecimals(odds.winPct) : OddsWords.oneDecimal(odds.winPct)
                let tie = exact ? OddsWords.twoDecimals(odds.equityPct - odds.winPct) : OddsWords.oneDecimal(odds.equityPct - odds.winPct)
                winTie = "win \(win) · tie \(tie)"
            }
            let parts = [hand, winTie].compactMap { $0 }
            detail = parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
        return SeatUI(index: i, seat: seat, odds: odds, exact: exact, status: status, detail: detail)
    }
}

/// One seat as the odds screen draws it.
struct SeatUI {
    enum Status: Equatable {
        case favourite, aheadNow, folded, none
        case hint(String)
    }

    let index: Int
    let seat: OddsSeat
    let odds: PlayerOdds?
    let exact: Bool
    let status: Status
    /// Under the bar: "Overpair, queens · win 43.94 · tie 0.00".
    let detail: String?
}

/// A card place you can tap: the face, or the slot, in a 48 pt target. VoiceOver reads what it is.
private struct CardTarget: View {
    let value: SlotValue
    let name: String
    let isTarget: Bool
    var fourColour = false
    var dim = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            CardOrSlot(value: value, isTarget: isTarget, fourColour: fourColour, dim: dim)
                .frame(minWidth: PokerDimens.minTouch, minHeight: PokerDimens.minTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(description)
    }

    /// "Flop card 1, empty. Next." / "Player 1, card 2, Ace of spades".
    private var description: String {
        let what = switch value {
        case let .known(card): OddsWords.spoken(card)
        case .random: "random"
        case .empty: isTarget ? "empty. Next" : "empty"
        }
        let described = "\(name), \(what)"
        return isTarget && value != .empty ? "\(described). Picking" : described
    }
}

/// The board: five card targets in flop, turn and river groups, captioned, with the street as a pill.
private struct BoardStrip: View {
    let model: OddsModel

    var body: some View {
        let table = model.table
        OddsSection {
            HStack {
                PokerEyebrow(text: "Board")
                Spacer()
                OddsPill(text: OddsWords.street(table.boardCards.count), gold: false)
            }
            HStack(alignment: .bottom, spacing: 6) {
                Spacer(minLength: 0)
                ForEach(Array([0...2, 3...3, 4...4].enumerated()), id: \.offset) { group, slots in
                    VStack(spacing: 6) {
                        HStack(spacing: 2) {
                            ForEach(Array(slots), id: \.self) { i in
                                let ref = SlotRef.board(i)
                                let name = slots.count == 1 ? ["Flop", "Turn", "River"][group] : "Flop card \(i + 1)"
                                CardTarget(value: table.board[i], name: name, isTarget: model.keypad.target == ref,
                                           fourColour: model.fourColourDeck) { model.select(ref) }
                                    .id(ref)
                            }
                        }
                        StreetCaption(text: ["Flop", "Turn", "River"][group])
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// "FLOP", "RIVER" under board cards.
struct StreetCaption: View {
    let text: String
    var color: Color = PokerColors.chalk

    var body: some View {
        Text(text.uppercased())
            .font(PokerType.barlowFixed(11, .semiBold)).tracking(1.2)
            .foregroundStyle(color)
            .lineLimit(1).fixedSize()
    }
}

/// One seat: its two cards (tap to type them), the name with its status (tap for its menu), the equity, the
/// bar, and the hand label with win and tie. The favourite gets a gold edge.
private struct SeatRow: View {
    let model: OddsModel
    let ui: SeatUI

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerCard)
        VStack(alignment: .leading, spacing: PokerDimens.spacingSmall) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PokerDimens.spacingMedium) {
                    cards
                    info
                    Spacer(minLength: 0)
                    equity
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        cards
                        Spacer(minLength: 0)
                        equity
                    }
                    info
                }
            }
            if !ui.seat.folded {
                EquityBar(win: (ui.odds?.winPct ?? 0) / 100, tie: (ui.odds.map { $0.equityPct - $0.winPct } ?? 0) / 100,
                          estimate: ui.odds != nil && !ui.exact)
            }
            if let detail = ui.detail { Text(detail).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk) }
        }
        .padding(.horizontal, 14).padding(.vertical, PokerDimens.spacingMedium)
        .background(PokerColors.feltGreen, in: shape)
        .overlay { if ui.status == .favourite { shape.strokeBorder(PokerColors.pokerGold, lineWidth: 1.5) } }
    }

    private var cards: some View {
        HStack(spacing: 2) {
            ForEach(0..<2, id: \.self) { j in
                let ref = SlotRef.hole(seat: ui.index, index: j)
                CardTarget(value: ui.seat.cards[j], name: "\(OddsWords.player(ui.index)), card \(j + 1)", isTarget: model.keypad.target == ref,
                           fourColour: model.fourColourDeck, dim: ui.seat.folded) { model.select(ref) }
                    .id(ref)
            }
        }
    }

    @ViewBuilder
    private var equity: some View {
        if !ui.seat.folded { EquityText(equityPct: ui.odds?.equityPct, estimate: ui.odds != nil && !ui.exact) }
    }

    /// The name (its menu: fold, swap, random hand, clear, remove) and the status under it.
    private var info: some View {
        let table = model.table
        let seat = ui.seat
        return Menu {
            if seat.folded || table.contestants.count > OddsTable.minSeats {
                Button(seat.folded ? "Back in the hand" : "Fold") { model.fold(ui.index, !seat.folded) }
            }
            ForEach(table.seats.indices.filter { $0 != ui.index }, id: \.self) { other in
                Button("Swap with \(OddsWords.player(other))") { model.swap(ui.index, other) }
            }
            if seat.cards.contains(.empty) { Button("Random hand") { model.randomHand(seat: ui.index) } }
            if !seat.known.isEmpty || seat.cards.contains(.random) { Button("Clear cards") { model.clearHand(ui.index) } }
            if table.seats.count > OddsTable.minSeats {
                Button("Remove \(OddsWords.player(ui.index))", role: .destructive) { model.removePlayer(ui.index) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 2) {
                    Text(OddsWords.player(ui.index)).font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite).fixedSize()
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(PokerColors.chalk)
                }
                switch ui.status {
                case .favourite: OddsPill(text: "Favourite")
                case .folded: OddsPill(text: "Folded", gold: false)
                case .aheadNow: Text("Ahead right now").font(PokerType.bodySmall).foregroundStyle(PokerColors.live).fixedSize()
                case let .hint(text): Text(text).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk).fixedSize()
                case .none: EmptyView()
                }
            }
            .frame(minHeight: PokerDimens.minTouch)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(OddsWords.player(ui.index)), options")
    }
}

// MARK: - Insight (S9, PP-028)

/// Under the seats: the next-card grid and a plain-English "Why" (flop or turn, every hand known), and "By the
/// river" (before the river).
private struct InsightPanel: View {
    let model: OddsModel

    var body: some View {
        if let result = model.result, let request = model.table.toRequest() {
            let equity = result.players.map(\.equityPct)
            VStack(spacing: 10) {
                if let breakdown = model.breakdown, let focus = OddsInsights.focusSeat(breakdown, request, equityPct: equity) {
                    OddsSection { NextCardGrid(breakdown: breakdown, focus: focus, request: request) }
                    OddsSection {
                        PokerEyebrow(text: "Why", color: PokerColors.pokerGold)
                        Text(Self.why(request: request, equity: equity, breakdown: breakdown, focus: focus))
                            .font(.system(size: 13)).lineSpacing(4).foregroundStyle(PokerColors.cardWhite)
                    }
                }
                if request.board.count < OddsTable.boardSlots {
                    OddsSection { RiverOutlook(request: request, result: result) }
                }
            }
        }
    }

    /// Who is ahead now and with what, how many outs the focus seat has (named the way people count them),
    /// and what that makes the hand. The state words and the outs are bold.
    static func why(request: OddsRequest, equity: [Double], breakdown: NextCardBreakdown, focus: Int) -> AttributedString {
        guard let leader = breakdown.currentLeader, leader != focus,
              let focusHand = OddsInsights.describe(hole: request.seats[focus].cards, board: request.board),
              let leaderHand = OddsInsights.describe(hole: request.seats[leader].cards, board: request.board) else {
            return AttributedString("Nobody is ahead right now: the best hands are level.")
        }
        let outs = breakdown.leadCount(focus)
        // On the flop two cards are to come, so the outs come twice
        let outsText = "\(outs) \(outs == 1 ? "out" : "outs")\(request.board.count == Street.flop.boardCards ? " twice" : "")"
        let groups = OddsWords.outs(OddsInsights.groupOuts(breakdown.outs(focus), flushSuit: focusHand.flushDrawSuit))
        let others = request.seats.indices.filter { $0 != focus && !request.seats[$0].folded }
        let favourite = others.allSatisfy { equity[focus] > equity[$0] }
        let f = OddsWords.player(focus), l = OddsWords.player(leader)
        let focusPhrase = OddsWords.phrase(focusHand.made), leaderPhrase = OddsWords.phrase(leaderHand.made)
        let (plain, state): (String, String) = if outs == 0 {
            ("\(l) is ahead now (\(leaderPhrase) against \(focusPhrase)), and no single card puts \(f) in front.", "ahead now")
        } else if favourite {
            ("\(f) is behind now (\(focusPhrase) against \(leaderPhrase)) but has \(outsText): \(groups). That makes \(f) the favourite by the river.", "behind now")
        } else {
            ("\(l) is ahead now (\(leaderPhrase) against \(focusPhrase)). \(f) has \(outsText): \(groups), which leaves \(f) \(OddsWords.oneDecimal(equity[focus]))% to win.", "ahead now")
        }
        var text = AttributedString(plain)
        for part in [state] + (outs > 0 ? [outsText] : []) {
            if let range = text.range(of: part) { text[range].font = .system(size: 13, weight: .semibold) }
        }
        return text
    }
}

/// Every card that can come next, by suit and rank: gold when it puts the focus seat in the lead, outlined
/// when it doesn't, struck through when it's on the table.
private struct NextCardGrid: View {
    let breakdown: NextCardBreakdown
    let focus: Int
    let request: OddsRequest

    private enum Kind { case takesLead, stays, onTable }

    var body: some View {
        let name = OddsWords.player(focus)
        let leads = breakdown.leadCount(focus)
        OddsSectionHeader(title: "Next card", note: leads == 0 ? "No single card puts \(name) ahead"
                          : "\(leads) of \(breakdown.cards.count) \(leads == 1 ? "puts" : "put") \(name) ahead")
        let known = Set(request.seats.flatMap(\.cards) + request.board + request.dead)
        let ranks = Array((0...12).reversed())
        VStack(spacing: 2) {
            HStack(spacing: 2) {
                Color.clear.frame(width: 16, height: 16)
                ForEach(ranks, id: \.self) { rank in
                    Text(OddsWords.rank(rank)).font(PokerType.barlowFixed(12, .semiBold)).foregroundStyle(PokerColors.chalk)
                        .frame(maxWidth: .infinity, minHeight: 16)
                }
            }
            .accessibilityHidden(true)
            ForEach([3, 2, 1, 0], id: \.self) { suit in
                HStack(spacing: 2) {
                    Image(systemName: OddsCard.symbol(suit)).font(.system(size: 11))
                        .foregroundStyle(suit == 1 || suit == 2 ? PokerColors.danger : PokerColors.chalk)
                        .frame(width: 16, height: 24)
                    ForEach(ranks, id: \.self) { rank in
                        let card = Cards.of(rank: rank, suit: suit)
                        let kind: Kind = known.contains(card) ? .onTable : breakdown.of(card)?.leader == focus ? .takesLead : .stays
                        cell(OddsWords.rank(rank), kind)
                            .accessibilityLabel(kind == .onTable ? "\(OddsWords.spoken(card)): on the table"
                                                : kind == .takesLead ? "\(OddsWords.spoken(card)): \(name) takes the lead"
                                                : "\(OddsWords.spoken(card)): \(name) stays behind")
                    }
                }
            }
        }
        let others = request.seats.indices.filter { $0 != focus && !request.seats[$0].folded }
        let stays = others.count == 1 && others[0] == breakdown.currentLeader ? "\(OddsWords.player(others[0])) stays ahead" : "\(name) stays behind"
        HStack(spacing: 14) {
            legend(.takesLead, "\(name) takes the lead")
            legend(.stays, stays)
            legend(.onTable, "On the table")
        }
        .font(PokerType.bodySmall)
    }

    private func look(_ kind: Kind) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4)
        return ZStack {
            switch kind {
            case .takesLead: shape.fill(PokerColors.pokerGold)
            case .stays: shape.strokeBorder(PokerColors.feltEdge, lineWidth: 1)
            case .onTable: shape.fill(PokerColors.feltDeep)
            }
        }
    }

    private func cell(_ text: String, _ kind: Kind) -> some View {
        Text(text)
            .font(PokerType.barlowFixed(12, .semiBold))
            .strikethrough(kind == .onTable)
            .foregroundStyle(kind == .takesLead ? PokerColors.feltDeep : PokerColors.chalk)
            .frame(maxWidth: .infinity, minHeight: 24)
            .background { look(kind) }
    }

    private func legend(_ kind: Kind, _ text: String) -> some View {
        HStack(spacing: 6) {
            look(kind).frame(width: 14, height: 14)
            Text(text).foregroundStyle(PokerColors.chalk).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// "By the river": for each seat in the hand, the hands it most often ends with, as bars.
private struct RiverOutlook: View {
    let request: OddsRequest
    let result: OddsResult

    var body: some View {
        OddsSectionHeader(title: "By the river", note: "how often each makes")
        ForEach(request.seats.indices.filter { !request.seats[$0].folded }, id: \.self) { seat in
            let cards = request.seats[seat].cards
            Text("\(OddsWords.player(seat)) · \(cards.isEmpty ? "Random hand" : cards.map(OddsWords.card).joined())")
                .font(PokerType.bodySmall).foregroundStyle(PokerColors.cardWhite)
            VStack(spacing: 6) {
                ForEach(Array(OddsInsights.riverOutlook(result.players[seat].handCategoryPct).enumerated()), id: \.offset) { _, row in
                    let name = OddsWords.categories[row.weakest.rawValue]
                    HStack(spacing: PokerDimens.spacingSmall) {
                        Text(row.isRange ? "\(name)+" : name).font(.system(size: 12.5)).foregroundStyle(PokerColors.chalk)
                            .frame(width: 96, alignment: .leading)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 3).fill(PokerColors.feltDeep)
                                RoundedRectangle(cornerRadius: 3).fill(PokerColors.pokerGold).frame(width: geo.size.width * min(max(row.pct / 100, 0), 1))
                            }
                        }
                        .frame(height: 6)
                        Text("\(Int(row.pct.rounded()))%").font(PokerType.bodySmall).foregroundStyle(PokerColors.cardWhite)
                            .frame(width: 40, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
