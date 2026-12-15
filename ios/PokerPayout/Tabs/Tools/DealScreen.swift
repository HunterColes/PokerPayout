import PokerPayoutKit
import SwiftUI

/// A player in the deal: a name (blank shows as "Player N") and their chips.
struct DealPlayer: Equatable {
    var name = ""
    var chips: Int64?
}

/// What Split the prizes has typed (Android's DealUiState): the players, where the prizes come from, the
/// prizes typed, and what's kept for the winner.
struct DealDraft: Equatable {
    var players: [DealPlayer]
    var fromBank: Bool
    var usePayouts: Bool
    var typed: [Int64?] = []
    var forWinnerCents: Int64?

    var nothingTyped: Bool {
        players.allSatisfy { $0.chips == nil } && typed.allSatisfy { $0 == nil } && forWinnerCents == nil
            && (fromBank || players == Array(repeating: DealPlayer(), count: 3))
    }
}

/// Split the prizes (S22, Android's DealScreen.kt): when the players left agree to stop, the prizes still to
/// win shared by their chips, ICM and a chip chop side by side (`DealMath`). The players and prizes start
/// from tonight's Bank and Payouts, and can be typed instead. Start over goes back to tonight, with Undo.
struct DealScreen: View {
    @Environment(AppStore.self) private var store
    let onNote: (HistoryNote) -> Void

    /// Tonight: the players still in, in the Bank's order, and the payout table, one per place.
    private var tonight: (players: [String], payouts: [Int64]) {
        let settlement = store.settlement()
        let decided = Set(settlement.standings.eliminated)
        let entries = store.bank.entries(playerCount: store.setup.playerCount)
        let left = settlement.championId == nil ? entries.filter { !decided.contains($0.id) }.map { store.bank.name($0.id) } : []
        return (left, (1...max(entries.count, 1)).map { settlement.payoutTable.amountFor($0) })
    }

    private func fresh() -> DealDraft {
        let now = tonight
        let fromBank = now.players.count >= DealMath.minPlayers
        let players = fromBank ? Array(now.players.prefix(DealMath.maxPlayers)).map { DealPlayer(name: $0) } : Array(repeating: DealPlayer(), count: 3)
        return DealDraft(players: players, fromBank: fromBank, usePayouts: now.payouts.contains { $0 > 0 })
    }

    private var draft: DealDraft { store.deal.flatMap { $0.nothingTyped ? nil : $0 } ?? fresh() }

    var body: some View {
        let draft = draft
        let payouts = tonight.payouts
        let prizes = draft.players.indices.map { place in
            draft.usePayouts ? (place < payouts.count ? payouts[place] : 0) : (place < draft.typed.count ? draft.typed[place] ?? 0 : 0)
        }
        let problem = DealMath.problem(stacks: draft.players.map(\.chips), prizes: prizes, forWinnerCents: draft.forWinnerCents ?? 0)
        let deal = problem == nil ? DealMath.deal(stacks: draft.players.compactMap(\.chips), prizes: prizes, forWinnerCents: draft.forWinnerCents ?? 0) : nil
        let toShare = prizes.reduce(0, +)
        VStack(spacing: 0) {
            PokerTopBar(title: "Split the prizes", subtitle: "\(SetupText.plural(draft.players.count, "player", "players")) · \(SetupText.money(toShare)) to share",
                        back: { store.toolsPath.removeLast() }) {
                PokerIconButton(systemImage: "arrow.clockwise", label: "Start over", tint: PokerColors.pokerGold) { startOver() }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    Text("A deal: when the players left agree to stop, share the prizes still to win by their chips.")
                        .font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
                    playersCard(draft)
                    resultCard(draft, deal: deal, problem: problem, prizes: prizes)
                    prizesCard(draft, prizes: prizes, payouts: payouts)
                }
                .padding(.horizontal, PokerDimens.gutter)
                .padding(.bottom, 90)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(PokerColors.pokerBlack)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { hideKeyboard() }.foregroundStyle(PokerColors.pokerGold)
            }
        }
    }

    private func change(_ edit: (inout DealDraft) -> Void) {
        var next = draft
        edit(&next)
        store.deal = next
    }

    private func name(_ draft: DealDraft, _ index: Int) -> String {
        let name = draft.players[index].name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Player \(index + 1)" : name
    }

    /// Tonight's players and payouts again, nothing typed; Undo brings the deal back.
    private func startOver() {
        let before = draft
        guard !before.nothingTyped else { return }
        store.deal = nil
        onNote(HistoryNote(text: "Deal started over from tonight") { [store] in if store.deal == nil { store.deal = before } })
    }

    // MARK: - Cards

    private func playersCard(_ draft: DealDraft) -> some View {
        card {
            HStack {
                PokerEyebrow(text: "Players left")
                Spacer()
                Text(draft.fromBank ? "Still in, from the Bank" : "Typed for this deal").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            }
            ForEach(draft.players.indices, id: \.self) { index in
                VStack(spacing: PokerDimens.spacingMedium) {
                    HStack(spacing: PokerDimens.spacingMedium) {
                        field("Player \(index + 1)", text: Binding(get: { self.draft.players.indices.contains(index) ? self.draft.players[index].name : "" }, set: { typed in
                            // A removed row's field can still send its last edit: drop it
                            change { if $0.players.indices.contains(index) { $0.players[index].name = String(typed.prefix(24)); $0.fromBank = false } }
                        }))
                        .accessibilityLabel("Player \(index + 1) name")
                        if draft.players.count > DealMath.minPlayers {
                            PokerIconButton(systemImage: "xmark", label: "Remove \(name(draft, index))", tint: PokerColors.cardWhite) {
                                change { if $0.players.indices.contains(index) { $0.players.remove(at: index); $0.fromBank = false } }
                            }
                        }
                    }
                    AmountField(placeholder: "Chips", value: draft.players[index].chips, label: "Chips \(name(draft, index)) has") { chips in
                        change { if $0.players.indices.contains(index) { $0.players[index].chips = chips } }
                    }
                }
                .padding(PokerDimens.spacingMedium)
                .background(PokerColors.feltDeep, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
            }
            if draft.players.count < DealMath.maxPlayers {
                PokerButton(text: "Add player", systemImage: "plus", variant: .text, small: true) {
                    change { $0.players.append(DealPlayer()); $0.fromBank = false }
                }
            }
        }
    }

    @ViewBuilder
    private func resultCard(_ draft: DealDraft, deal: Deal?, problem: DealProblem?, prizes: [Int64]) -> some View {
        card {
            HStack {
                PokerEyebrow(text: "Who gets what")
                Spacer()
                if let deal { Text("\(SetupText.money(deal.splitCents)) shared now").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk) }
            }
            if let deal {
                let stacks = draft.players.compactMap(\.chips)
                let total = Double(stacks.reduce(0, +))
                HStack {
                    Spacer()
                    Text("ICM").font(PokerType.eyebrow).foregroundStyle(PokerColors.pokerGold).frame(width: 90, alignment: .trailing)
                    Text("Chip chop").font(PokerType.eyebrow).foregroundStyle(PokerColors.chalk).frame(width: 90, alignment: .trailing)
                }
                ForEach(draft.players.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name(draft, index)).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                            Text("\(SetupText.chips(Int(stacks[index]))) chips · \(String(format: "%.1f", Double(stacks[index]) * 100 / total))%")
                                .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                        }
                        Spacer()
                        Text(SetupText.money(deal.icm[index])).font(PokerType.numberM).foregroundStyle(PokerColors.pokerGold).frame(width: 90, alignment: .trailing)
                        Text(SetupText.money(deal.chipChop[index])).font(PokerType.numberM).foregroundStyle(PokerColors.cardWhite).frame(width: 90, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
                if deal.forWinnerCents > 0 {
                    Text("Plus \(SetupText.money(deal.forWinnerCents)) to whoever wins.").font(PokerType.bodyMedium).foregroundStyle(PokerColors.pokerGold)
                }
                Text("Each way adds up to \(SetupText.money(deal.splitCents)).").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                if let over = deal.chipChop.indices.first(where: { deal.chipChop[$0] > prizes[0] - deal.forWinnerCents }) {
                    Text("By chip chop \(name(draft, over)) takes more than 1st pays. ICM never pays more than 1st.")
                        .font(PokerType.bodySmall).foregroundStyle(PokerColors.danger)
                }
            } else {
                Text(problemText(problem)).font(PokerType.bodyMedium).foregroundStyle(problem == .missingChips ? PokerColors.chalk : PokerColors.danger)
            }
            Text("ICM: by each stack's chances of finishing in each place.").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            Text(deal.map { "Chip chop: everyone gets the smallest prize left (\(SetupText.money($0.floorCents))), and the rest goes by chips." }
                 ?? "Chip chop: everyone gets the smallest prize left, and the rest goes by chips.")
                .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
        }
    }

    private func problemText(_ problem: DealProblem?) -> String {
        switch problem {
        case .missingChips, nil: "Type every player's chips to see the deal."
        case .noPrizes: "The prizes add up to nothing yet."
        case let .prizesGoUp(place): "\(ordinalOf(place)) pays more than \(ordinalOf(place - 1)). Each place pays no more than the one above."
        case let .tooMuchForWinner(maxCents): "At most \(SetupText.money(maxCents)), so 1st still pays as much as 2nd."
        }
    }

    private func prizesCard(_ draft: DealDraft, prizes: [Int64], payouts: [Int64]) -> some View {
        let hasPayouts = payouts.contains { $0 > 0 }
        return card {
            HStack {
                PokerEyebrow(text: "Prizes left")
                Spacer()
                Text("1st to \(ordinalOf(draft.players.count))").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            }
            PokerSegmentedControl(options: [true, false], selected: draft.usePayouts && hasPayouts,
                                  label: { $0 ? "Tonight's payouts" : "Type them" }, enabled: hasPayouts) { use in change { $0.usePayouts = use } }
            if !hasPayouts { Text("No prize pool yet, so type the prizes.").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk) }
            ForEach(draft.players.indices, id: \.self) { place in
                HStack {
                    Text(ordinalOf(place + 1)).font(PokerType.numberAmount).foregroundStyle(place == 0 ? PokerColors.pokerGold : PokerColors.cardWhite)
                        .frame(width: 52, alignment: .leading)
                    if draft.usePayouts && hasPayouts {
                        Spacer()
                        Text(SetupText.money(prizes[place])).font(PokerType.numberM).foregroundStyle(PokerColors.cardWhite)
                    } else {
                        MoneyField(label: "", cents: place < draft.typed.count ? draft.typed[place] ?? 0 : 0) { cents in
                            change { draft in
                                while draft.typed.count <= place { draft.typed.append(nil) }
                                draft.typed[place] = cents
                            }
                        }
                        .accessibilityLabel("\(ordinalOf(place + 1)) prize")
                    }
                }
            }
            PokerDivider()
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Save for the winner").font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                    Text("Kept back and played for; the rest is shared now. Up to \(SetupText.money(DealMath.maxForWinner(prizes))).")
                        .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                }
                MoneyField(label: "", cents: draft.forWinnerCents ?? 0) { cents in change { $0.forWinnerCents = cents > 0 ? cents : nil } }
                    .frame(width: 120)
                    .accessibilityLabel("Save for the winner")
            }
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium, content: content)
            .padding(PokerDimens.spacingDefault)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }

    private func field(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
            .padding(.horizontal, PokerDimens.spacingDefault).frame(height: PokerDimens.controlHeight)
            .background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerControl))
            .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerControl).strokeBorder(PokerColors.feltEdge, lineWidth: 1))
    }
}

/// A whole-number field (chips), grouped when not being typed in; empty is nil.
struct AmountField: View {
    let placeholder: String
    let value: Int64?
    let label: String
    let onChange: (Int64?) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerControl)
        TextField(placeholder, text: $text)
            .font(PokerType.numberAmount).foregroundStyle(PokerColors.cardWhite)
            .keyboardType(.numberPad).focused($focused)
            .padding(.horizontal, PokerDimens.spacingDefault).frame(height: PokerDimens.controlHeight)
            .background(PokerColors.darkGreen, in: shape)
            .overlay(shape.strokeBorder(focused ? PokerColors.pokerGold : PokerColors.feltEdge, lineWidth: focused ? 2 : 1))
            .accessibilityLabel(label)
            .onAppear { text = value.map { SetupText.chips(Int($0)) } ?? "" }
            .onChange(of: value) { _, now in if !focused { text = now.map { SetupText.chips(Int($0)) } ?? "" } }
            .onChange(of: text) { _, typed in
                guard focused else { return }
                let digits = String(typed.filter(\.isNumber).prefix(10))
                onChange(digits.isEmpty ? nil : Int64(digits))
            }
            .onChange(of: focused) { _, now in if !now { text = value.map { SetupText.chips(Int($0)) } ?? "" } }
    }
}
