import SwiftUI

/// The tabs, in the Android app's order (core/navigation/NavTab.kt).
enum AppTab: Hashable {
    case tournament, bank, payouts, tools
}

struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(TableViewModel.self) private var tableView
    @Environment(BankModel.self) private var bank
    @Environment(ClockModel.self) private var clock
    @State private var landscape = false

    var body: some View {
        @Bindable var store = store
        tabs(store: $store)
            .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { landscape = $0 }
            // The note saying what was just done sits over the tab bar (the table view has its own)
            .overlay(alignment: .bottom) {
                if let note = bank.note, !tableView.showsTableView(landscape: landscape) {
                    // Over the setup page's sticky Start clock too
                    UndoNoteBar(note: note).padding(.horizontal, PokerDimens.gutter)
                        .padding(.bottom, store.tab == .tournament && !store.setup.clockStarted ? 136 : 70)
                }
            }
            .animation(.easeOut(duration: 0.2), value: bank.note)
            .overlay { if tableView.showsTableView(landscape: landscape) { TableViewScreen() } }
            .sheet(item: Bindable(bank).envelope) { EnvelopeSheet(reveal: $0) }
            .onAppear { tableView.apply() }
            .onChange(of: store.tab) { _, _ in tableView.tabChanged() }
            .onChange(of: store.setup.clockStarted) { _, _ in tableView.apply() }
            // Any change to the clock (a pause, a jump, an edit, a reset) reaches the notifications and
            // the Live Activity; so do knockouts, for the players left
            .onChange(of: store.setup) { _, _ in clock.syncLive() }
            .onChange(of: store.bank.eliminationOrder) { _, _ in clock.syncLive() }
    }

    private func tabs(store: Bindable<AppStore>) -> some View {
        TabView(selection: store.tab) {
            // A new currency redraws every amount (only the look changes)
            Tab("Tournament", systemImage: "timer", value: AppTab.tournament) {
                TournamentTab().id(self.store.currency)
            }
            Tab("Bank", systemImage: "banknote", value: AppTab.bank) {
                BankTab().id(self.store.currency)
            }
            Tab("Payouts", systemImage: "trophy", value: AppTab.payouts) {
                PayoutsTab().id(self.store.currency)
            }
            Tab("Tools", systemImage: "wrench.adjustable", value: AppTab.tools) {
                ToolsTab()
            }
        }
        .tint(PokerColors.pokerGold)
    }
}

#Preview {
    let store = AppStore(folder: nil)
    let clock = ClockModel(store: store)
    return RootView().environment(store).environment(clock).environment(TableViewModel(store: store)).environment(BankModel(store: store, clock: clock)).preferredColorScheme(.dark)
}
