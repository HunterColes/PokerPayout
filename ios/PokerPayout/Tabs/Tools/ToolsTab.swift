import PokerPayoutKit
import SwiftUI

/// A page of the Tools tab.
enum ToolRoute: Hashable {
    case history, night(Int64), handRanks, sidePots, currency, seatDraw, deal, chipSet, odds, music, licences
}

/// The Tools tab (S7, Android's ToolsHomeScreen.kt): the tools in the order of a night (before the game,
/// during play, the end of the night), then sound, then the settings (currency and backup), then
/// About (the paid edition's privacy policy and licences, from app-play), then the app's promise.
struct ToolsTab: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var note: HistoryNote?
    @State private var showSound = false
    @State private var showBackup = false
    @AppStorage(PhoneSettings.mutedKey) private var muted = false
    @AppStorage(PhoneSettings.soundPackKey) private var packId = SoundPack.standard.id
    @AppStorage(PhoneSettings.vibrateKey) private var vibrate = true
    @AppStorage(PhoneSettings.flashKey) private var flash = true

    /// The page the App Store listing links too.
    private static let privacyPolicy = URL(string: "https://fatline.ca/apps/poker-payout/privacy")!

    var body: some View {
        @Bindable var store = store
        NavigationStack(path: $store.toolsPath) {
            VStack(spacing: 0) {
                PokerTopBar(title: "Tools", subtitle: "For the host, all offline")
                ScrollView {
                    VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                        heading("Before the game", first: true)
                        row("circle.dashed.inset.filled", "Chip set", "Stacks from the chips you own, plus a color-up plan") { store.toolsPath.append(.chipSet) }
                        row("chair.fill", "Seat draw", "Random seats, and who starts with the button") { store.toolsPath.append(.seatDraw) }
                        heading("During play")
                        row("suit.spade.fill", "Odds", "Who's ahead in a hand, and by how much") { store.toolsPath.append(.odds) }
                        row("chart.pie.fill", "Side pots", "Who can win what when someone is all in") { store.toolsPath.append(.sidePots) }
                        row("list.number", "Hand ranks", "What beats what, best to worst") { store.toolsPath.append(.handRanks) }
                        heading("End of the night")
                        row("divide.circle.fill", "Split the prizes", "A deal: stop early and share what's left by chips") { store.toolsPath.append(.deal) }
                        row("trophy.fill", "History", "Saved nights and the season's points") { store.toolsPath.append(.history) }
                        heading("Sound")
                        row(muted ? "bell.slash.fill" : "bell.fill", "Cue sounds", "\(muted ? "Off" : "On") · \(SoundPack.byId(packId).name)") { showSound = true }
                        musicRow
                        toggle("Vibrate", "At each level change and with 1 minute left", $vibrate)
                        toggle("Flash the clock", "A gold flash at each level change and with 1 minute left", $flash)
                        heading("Settings")
                        row("banknote.fill", "Currency", "\(currencyName(store.currency)) · \(store.currency.format(12_345_650))") {
                            store.toolsPath.append(.currency)
                        }
                        row("externaldrive.fill", "Backup", "Save everything to a file, or restore from one") { showBackup = true }
                        heading("About")
                        row("hand.raised.fill", "Privacy policy", "Opens fatline.ca/apps/poker-payout/privacy in your browser") { openURL(Self.privacyPolicy) }
                        row("doc.text.fill", "Licences", "For Poker Payout and what it is built with") { store.toolsPath.append(.licences) }
                        Text("No ads, no accounts, no tracking.\nNo internet access · v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                            .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                            .frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center)
                            .padding(.top, 8)
                    }
                    .padding(.horizontal, PokerDimens.gutter)
                    .padding(.bottom, 90)
                }
            }
            .background(PokerColors.pokerBlack)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ToolRoute.self) { route in
                switch route {
                case .history: HistoryScreen { note = $0 }
                case let .night(id):
                    if let night = store.nights.first(where: { $0.id == id }) { NightView(night: night) { delete(night) } }
                case .handRanks: HandRanksScreen()
                case .sidePots: SidePotsScreen { note = $0 }
                case .currency: CurrencyScreen()
                case .seatDraw: SeatDrawScreen { note = $0 }
                case .deal: DealScreen { note = $0 }
                case .chipSet: ChipSetScreen { note = $0 }
                case .odds: OddsScreen { note = $0 }
                case .music: MusicScreen()
                case .licences: LicencesScreen()
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let note {
                NoteBar(id: note.id, text: note.text) {
                    note.undo()
                    self.note = nil
                } onTimeUp: {
                    if self.note?.id == note.id { self.note = nil }
                }
                .padding(.horizontal, PokerDimens.gutter)
                .padding(.bottom, 70)
            }
        }
        .animation(.easeOut(duration: 0.2), value: note?.id)
        .sheet(isPresented: $showSound) { SoundSettingsSheet() }
        .sheet(isPresented: $showBackup) { BackupScreen() }
    }

    /// Applies at once and goes back to History; Undo puts the night back as it was.
    private func delete(_ night: SavedNight) {
        if !store.toolsPath.isEmpty { store.toolsPath.removeLast() }
        store.deleteNight(night.id)
        note = HistoryNote(text: "Night deleted") { [store] in store.putNight(night) }
    }

    private func heading(_ text: String, first: Bool = false) -> some View {
        PokerEyebrow(text: text).padding(.top, first ? 0 : 8).padding(.leading, 8)
    }

    private func row(_ icon: String, _ title: String, _ description: String, soon: Bool = false, action: @escaping () -> Void = {}) -> some View {
        Button(action: action) {
            HStack(spacing: PokerDimens.spacingDefault) {
                Image(systemName: icon).font(.system(size: 22, weight: .semibold)).foregroundStyle(PokerColors.pokerGold)
                    .frame(width: 48, height: 48).background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(PokerType.barlow(24, .semiBold, relativeTo: .title3)).foregroundStyle(PokerColors.cardWhite)
                    Text(soon ? "Coming to iPhone soon" : description).font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                }
                Spacer(minLength: 0)
                if !soon { Image(systemName: "chevron.right").foregroundStyle(PokerColors.chalk) }
            }
            .padding(PokerDimens.spacingDefault)
            .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
            .opacity(soon ? 0.5 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(soon)
    }

    /// Music: how many songs or what plays, a play or pause button, and the way into the songs.
    private var musicRow: some View {
        let music = MusicPlayer.shared
        let songs = music.playlist.tracks.count
        let line = songs == 0 ? "No songs yet"
            : music.playing ? "Playing: \(music.playlist.current?.title ?? "")" : "\(songs) \(songs == 1 ? "song" : "songs")"
        return HStack(spacing: PokerDimens.spacingSmall) {
            Button { store.toolsPath.append(.music) } label: {
                HStack(spacing: PokerDimens.spacingDefault) {
                    Image(systemName: "music.note").font(.system(size: 22, weight: .semibold)).foregroundStyle(PokerColors.pokerGold)
                        .frame(width: 48, height: 48).background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Music").font(PokerType.barlow(24, .semiBold, relativeTo: .title3)).foregroundStyle(PokerColors.cardWhite)
                        Text(line).font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if songs > 0 {
                Button { music.toggle() } label: {
                    Image(systemName: music.playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 18, weight: .bold)).foregroundStyle(PokerColors.feltDeep)
                        .frame(width: 44, height: 44).background(PokerColors.pokerGold, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(music.playing ? "Pause music" : "Play music")
            }
            Image(systemName: "chevron.right").foregroundStyle(PokerColors.chalk)
        }
        .padding(PokerDimens.spacingDefault)
        .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }

    private func toggle(_ title: String, _ note: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                Text(note).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            }
        }
        .tint(PokerColors.pokerGold)
        .padding(PokerDimens.spacingDefault)
        .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }
}

/// "Dollar", "Euro, sign first"… (Android's currency names).
func currencyName(_ currency: AppCurrency) -> String {
    switch currency {
    case .dollar: "Dollar"
    case .euro: "Euro"
    case .euroFirst: "Euro, sign first"
    case .pound: "Pound"
    case .rupee: "Rupee"
    case .real: "Real"
    case .krona: "Krona or krone"
    case .yen: "Yen"
    case .yuan: "Yuan"
    case .franc: "Swiss franc"
    case .zloty: "Złoty"
    case .ruble: "Ruble"
    case .none: "No symbol"
    }
}
