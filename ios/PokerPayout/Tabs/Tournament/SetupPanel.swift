import PokerPayoutKit
import SwiftUI

/// The setup strip over the running clock: what tonight is, at a glance, opening the setup panel.
struct SetupStrip: View {
    let setup: TournamentSetup
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: PokerDimens.spacingMedium) {
                Image(systemName: "slider.horizontal.3").foregroundStyle(PokerColors.chalk)
                Text([SetupText.plural(setup.playerCount, "player", "players"), "\(SetupText.money(setup.buyInCents)) buy-in",
                      "\(setup.roundLengthAtStart)-min levels"].joined(separator: SetupText.separator))
                    .font(PokerType.bodyMedium)
                    .foregroundStyle(PokerColors.cardWhite)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Setup").font(PokerType.labelLarge).foregroundStyle(PokerColors.pokerGold)
                Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(PokerColors.pokerGold)
            }
            .padding(.horizontal, PokerDimens.spacingDefault)
            .frame(minHeight: PokerDimens.minTouch + 4)
            .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerControl))
            .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerControl).strokeBorder(PokerColors.feltEdge, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Setup: \(setup.playerCount) players, \(SetupText.money(setup.buyInCents)) buy-in. Opens setup")
    }
}

/// The setup panel while the clock runs (S1_panel_open, Android's SetupPanel.kt): what can change any
/// time (players, cutoffs, the ante, the break length and note), then what is locked, with "Unlock to
/// edit…" for the money and the blinds. A blind change keeps the clock on the same level.
struct SetupPanelSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(ClockModel.self) private var clock
    @Environment(\.dismiss) private var dismiss
    @State private var unlocked = false
    @State private var confirmUnlock = false
    @State private var showPresets = false

    var body: some View {
        let state = SetupState(setup: store.setup, paidPlaces: store.settlement().payoutTable.places.count, chipSet: store.chipSetChips)
        let setup = store.setup
        let lastLevel = max(state.levels.count, 1)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    PokerEyebrow(text: setup.clockRunning ? "Setup · clock still running" : "Setup · clock paused", color: PokerColors.pokerGold)
                    PokerEyebrow(text: "Change any time")
                    PlayerCountCard(count: setup.playerCount, hint: "Late arrival? Add them in the Bank", framed: false) { store.setPlayerCount($0) }
                    HStack(alignment: .bottom, spacing: PokerDimens.spacingMedium) {
                        CutoffField(label: "Rebuys until", level: setup.rebuyUntilLevel, last: max(lastLevel, setup.rebuyUntilLevel)) {
                            store.setup.rebuyUntilLevel = $0
                        }
                        SelectField(label: "BB ante", options: [0] + Array(1...max(lastLevel, setup.anteFromLevel)), selected: setup.anteFromLevel,
                                    text: { $0 == 0 ? "Off" : "From L\($0)" }) { value in clock.keepingLevel { $0.anteFromLevel = value } }
                    }
                    HStack(alignment: .bottom, spacing: PokerDimens.spacingMedium) {
                        CutoffField(label: "Late entry until", level: setup.lateEntryUntilLevel, last: max(lastLevel, setup.lateEntryUntilLevel)) {
                            store.setup.lateEntryUntilLevel = $0
                        }
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                    if setup.breakEveryLevels > 0 {
                        HStack(alignment: .bottom, spacing: PokerDimens.spacingMedium) {
                            NumberField(label: "Break length", value: setup.breakLengthMinutes, suffix: "min", range: 1...120) { value in
                                clock.keepingLevel { $0.breakLengthMinutes = value }
                            }
                            NoteField(label: "Break note", placeholder: "e.g. Last rebuy", text: setup.breakMessage) { store.setup.breakMessage = $0 }
                        }
                    }
                    NavRow(title: "Presets", subtitle: "Save or share this setup. Loading waits for a new tournament.", systemImage: "list.number") {
                        showPresets = true
                    }
                    PokerDivider()
                    if unlocked {
                        PokerEyebrow(text: "Unlocked · the clock keeps its level", color: PokerColors.pokerGold)
                        MoneyGrid(state: state)
                        BlindsPanel(state: state) { change in clock.keepingLevel(change) }
                    } else {
                        Label("Locked while the clock runs", systemImage: "lock.fill")
                            .font(PokerType.eyebrow).tracking(PokerType.eyebrowTracking)
                            .foregroundStyle(PokerColors.chalk)
                            .textCase(.uppercase)
                        Grid(alignment: .leading, horizontalSpacing: PokerDimens.spacingMedium, verticalSpacing: PokerDimens.spacingMedium) {
                            GridRow {
                                locked("Buy-in · rebuy · add-on", [setup.buyInCents, setup.rebuyCents, setup.addOnCents].map(SetupText.money).joined(separator: " · "))
                                locked("Bounty · food", [setup.bountyCents, setup.foodCents].map(SetupText.money).joined(separator: " · "))
                            }
                            GridRow {
                                locked("Game length · levels", "\(setup.gameDurationMinutes / 60) h · \(setup.roundLengthAtStart) min")
                                locked("Stack · smallest chip", "\(SetupText.chips(setup.startingChipsAtStart)) · \(SetupText.chips(setup.smallestChipAtStart))")
                            }
                        }
                        Button { confirmUnlock = true } label: {
                            Text("Unlock to edit…")
                                .font(PokerType.labelLarge)
                                .foregroundStyle(PokerColors.pokerGold)
                                .frame(maxWidth: .infinity, minHeight: PokerDimens.buttonHeight)
                                .background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerButton))
                                .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerButton).strokeBorder(PokerColors.feltEdge, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(PokerDimens.gutter)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(PokerColors.feltGreen)
            .navigationTitle("Setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { hideKeyboard() }.foregroundStyle(PokerColors.pokerGold)
                }
            }
            .alert("Change the setup mid-game?", isPresented: $confirmUnlock) {
                Button("Unlock") { unlocked = true }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The money and the blinds become editable. A blind change rebuilds the schedule and keeps the clock on the same level.")
            }
        }
        .presentationBackground(PokerColors.feltGreen)
        .presentationDetents([.large])
        .sheet(isPresented: $showPresets) { PresetsSheet() }
    }

    private func locked(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            Text(value).font(PokerType.numberM).foregroundStyle(PokerColors.cardWhite).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
