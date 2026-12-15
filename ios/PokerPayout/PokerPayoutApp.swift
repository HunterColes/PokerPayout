import SwiftUI
import UserNotifications

@main
struct PokerPayoutApp: App {
    @State private var store: AppStore
    @State private var clock: ClockModel
    @State private var bank: BankModel
    @State private var tableView: TableViewModel
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    init() {
        PokerType.registerFonts()
        let store = AppStore()
        PhoneSettings.settleWelcome(newInstall: store.startedEmpty)
        UNUserNotificationCenter.current().delegate = ClockNotificationDelegate.shared
        #if DEBUG
        DemoNight.seedIfAsked(store)
        #endif
        _store = State(initialValue: store)
        let clock = ClockModel(store: store)
        _clock = State(initialValue: clock)
        _bank = State(initialValue: BankModel(store: store, clock: clock))
        _tableView = State(initialValue: TableViewModel(store: store))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(clock)
                .environment(bank)
                .environment(tableView)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, phase in
            // Back from the background: the time comes from the anchor, so it is right at once
            if phase == .active { clock.resume() }
        }
    }
}
