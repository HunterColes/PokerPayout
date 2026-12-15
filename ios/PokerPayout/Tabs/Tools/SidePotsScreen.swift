import PokerPayoutKit
import SwiftUI

/// A player in the hand: a name (blank shows as "Player N"), the chips they put in, and whether they folded.
struct PotPlayer: Equatable {
    var name = ""
    var chips: Int64?
    var folded = false
}

/// Side pots (S21, Android's SidePotsScreen.kt): type what each player put in this hand, and see each pot
/// and who can win it (`SidePots`, in exact whole chips). New hand clears the chips and folds and keeps the
/// players, with Undo.
struct SidePotsScreen: View {
    @Environment(AppStore.self) private var store
    let onNote: (HistoryNote) -> Void

    var body: some View {
        let players = store.sidePots
        let split = SidePots.split(players.map { Contribution($0.chips ?? 0, folded: $0.folded) })
        let total = players.reduce(0) { $0 + ($1.chips ?? 0) }
        VStack(spacing: 0) {
            PokerTopBar(title: "Side pots", subtitle: "\(SetupText.plural(players.count, "player", "players")) · \(SetupText.chips(Int(total))) in",
                        back: { store.toolsPath.removeLast() }) {
                PokerIconButton(systemImage: "arrow.clockwise", label: "New hand", tint: PokerColors.pokerGold) { newHand() }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    Text("When someone is all in: type what each player put in this hand, and see each pot and who can win it.")
                        .font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
                    VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                        HStack {
                            PokerEyebrow(text: "Who put in what")
                            Spacer()
                            Text("Chips in this hand").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                        }
                        ForEach(players.indices, id: \.self) { index in
                            PlayerCard(index: index, player: players[index], canRemove: players.count > SidePots.minPlayers)
                        }
                        if players.count < SidePots.maxPlayers {
                            PokerButton(text: "Add player", systemImage: "plus", variant: .text, fullWidth: true) {
                                store.sidePots.append(PotPlayer())
                            }
                        }
                    }
                    .padding(PokerDimens.spacingDefault)
                    .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
                    PotsCard(split: split, players: players)
                    Text("Each pot takes the same from everyone who reached it. Folded chips stay in, but folded players can't win.")
                        .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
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

    /// Same players, nothing in; Undo brings the hand back unless something changed since.
    private func newHand() {
        let before = store.sidePots
        guard before.contains(where: { $0.chips != nil || $0.folded }) else { return }
        let cleared = before.map { PotPlayer(name: $0.name) }
        store.sidePots = cleared
        onNote(HistoryNote(text: "New hand: chips cleared") { [store] in if store.sidePots == cleared { store.sidePots = before } })
    }
}

/// "Dana", or "Player 2" for a blank name.
private func shownName(_ players: [PotPlayer], _ index: Int) -> String {
    let name = players[index].name.trimmingCharacters(in: .whitespaces)
    return name.isEmpty ? "Player \(index + 1)" : name
}

/// One player: name, chips in, Folded, and ✕ to take them out.
private struct PlayerCard: View {
    @Environment(AppStore.self) private var store
    let index: Int
    let player: PotPlayer
    let canRemove: Bool
    @State private var chipsText = ""
    @FocusState private var chipsFocused: Bool

    /// Changes this player. A removed row's field can still send its last edit: that one is dropped.
    private func change(_ edit: (inout PotPlayer) -> Void) {
        if store.sidePots.indices.contains(index) { edit(&store.sidePots[index]) }
    }

    /// "Dana", or "Player 2" for a blank name.
    private var shown: String {
        let name = player.name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Player \(index + 1)" : name
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerControl)
        VStack(spacing: PokerDimens.spacingMedium) {
            HStack(spacing: PokerDimens.spacingMedium) {
                TextField("Player \(index + 1)", text: Binding(get: { player.name }, set: { typed in change { $0.name = String(typed.prefix(24)) } }))
                    .font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                    .padding(.horizontal, PokerDimens.spacingDefault).frame(height: PokerDimens.controlHeight)
                    .background(PokerColors.darkGreen, in: shape).overlay(shape.strokeBorder(PokerColors.feltEdge, lineWidth: 1))
                    .accessibilityLabel("Player \(index + 1) name")
                if canRemove {
                    PokerIconButton(systemImage: "xmark", label: "Remove \(shown)", tint: PokerColors.cardWhite) {
                        if store.sidePots.indices.contains(index) { store.sidePots.remove(at: index) }
                    }
                }
            }
            HStack(spacing: PokerDimens.spacingMedium) {
                TextField("Chips in", text: $chipsText)
                    .font(PokerType.numberAmount).foregroundStyle(PokerColors.cardWhite)
                    .keyboardType(.numberPad).focused($chipsFocused)
                    .padding(.horizontal, PokerDimens.spacingDefault).frame(height: PokerDimens.controlHeight)
                    .background(PokerColors.darkGreen, in: shape)
                    .overlay(shape.strokeBorder(chipsFocused ? PokerColors.pokerGold : PokerColors.feltEdge, lineWidth: chipsFocused ? 2 : 1))
                    .accessibilityLabel("Chips \(shown) put in")
                Button { change { $0.folded.toggle() } } label: {
                    Label("Folded", systemImage: player.folded ? "checkmark" : "rectangle.on.rectangle.angled")
                        .font(PokerType.bodyMedium)
                        .foregroundStyle(player.folded ? PokerColors.feltDeep : PokerColors.cardWhite)
                        .padding(.horizontal, 14).frame(height: 44)
                        .background(player.folded ? PokerColors.live : Color.clear, in: Capsule())
                        .overlay(Capsule().strokeBorder(PokerColors.feltEdge, lineWidth: player.folded ? 0 : 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(shown) folded")
                .accessibilityAddTraits(player.folded ? .isSelected : [])
            }
        }
        .padding(PokerDimens.spacingMedium)
        .background(PokerColors.feltDeep, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
        .onAppear { chipsText = player.chips.map { SetupText.chips(Int($0)) } ?? "" }
        .onChange(of: player.chips) { _, chips in if !chipsFocused { chipsText = chips.map { SetupText.chips(Int($0)) } ?? "" } }
        .onChange(of: chipsText) { _, typed in
            let digits = String(typed.filter(\.isNumber).prefix(10))
            change { $0.chips = digits.isEmpty ? nil : Int64(digits) }
        }
        .onChange(of: chipsFocused) { _, now in
            if !now { chipsText = player.chips.map { SetupText.chips(Int($0)) } ?? "" }
        }
    }
}

/// The pots: the main pot, then each side pot, with who can win it; a bet nobody matched goes back.
private struct PotsCard: View {
    let split: PotSplit
    let players: [PotPlayer]

    var body: some View {
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
            switch split {
            case .empty:
                PokerEyebrow(text: "Pots")
                Text("Type what each player put in, and the pots show here.").font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
            case .allFolded:
                PokerEyebrow(text: "Pots")
                Text("Everyone with chips in has folded, so nobody can win. Untick whoever is still in.")
                    .font(PokerType.bodyMedium).foregroundStyle(PokerColors.danger)
            case let .pots(pots, uncalled, total):
                HStack {
                    PokerEyebrow(text: "Pots")
                    Spacer()
                    Text(SetupText.plural(pots.count, "pot", "pots")).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                }
                ForEach(Array(pots.enumerated()), id: \.offset) { index, pot in
                    if index > 0 { PokerDivider() }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(index == 0 ? "Main pot" : "Side pot \(index)").font(PokerType.titleMedium)
                                .foregroundStyle(index == 0 ? PokerColors.pokerGold : PokerColors.cardWhite)
                            Spacer()
                            Text(SetupText.chips(Int(pot.chips))).font(PokerType.numberL)
                                .foregroundStyle(index == 0 ? PokerColors.pokerGold : PokerColors.cardWhite)
                        }
                        let names = pot.eligible.map { shownName(players, $0) }
                        Text(names.count == 1 ? "Only \(names[0]) can win it" : "\(Self.or(names)) can win it")
                            .font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
                        Text(pot.from == 0 ? "Up to \(SetupText.chips(Int(pot.upTo))) from each player"
                             : "Over \(SetupText.chips(Int(pot.from))), up to \(SetupText.chips(Int(pot.upTo))) from each player")
                            .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let uncalled {
                    PokerDivider()
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Back to \(shownName(players, uncalled.player))").font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                            Spacer()
                            Text(SetupText.chips(Int(uncalled.chips))).font(PokerType.numberL).foregroundStyle(PokerColors.cardWhite)
                        }
                        Text("Nobody matched it, so it isn't in a pot.").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("Adds up to \(SetupText.chips(Int(total))), everything put in.").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            }
        }
        .padding(PokerDimens.spacingDefault)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }

    /// "Dana, Sam or Theo".
    static func or(_ names: [String]) -> String {
        names.count <= 1 ? (names.first ?? "") : names.dropLast().joined(separator: ", ") + " or \(names.last!)"
    }
}
