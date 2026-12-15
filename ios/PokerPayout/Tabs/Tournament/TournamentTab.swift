import PokerPayoutKit
import SwiftUI

/// The Tournament tab. Before the start it is the setup page (S1, ported from SetupContent.kt); once
/// the clock has started, the clock (S2, S4).
struct TournamentTab: View {
    @Environment(AppStore.self) private var store
    @Environment(ClockModel.self) private var clock
    @Environment(TableViewModel.self) private var tableView
    @State private var confirmReset = false
    @State private var showSound = false
    @State private var showBackup = false

    var body: some View {
        let state = SetupState(setup: store.setup, paidPlaces: store.settlement().payoutTable.places.count, chipSet: store.chipSetChips)
        VStack(spacing: 0) {
            if store.setup.clockStarted {
                let clockState = ClockState(setup: store.setup, timeline: clock.timeline,
                                            elapsedSeconds: clock.elapsedSeconds, settlement: store.settlement())
                PokerTopBar(title: "Tournament", subtitle: clockState.subtitle) {
                    BellButton { showSound = true }
                    PokerIconButton(systemImage: "arrow.up.left.and.arrow.down.right", label: "Table view") { tableView.forced = true }
                    Menu {
                        Button("New tournament…", systemImage: "arrow.counterclockwise") { confirmReset = true }
                        Button("Sound settings", systemImage: "speaker.wave.2") { showSound = true }
                        Button("Backup and restore…", systemImage: "externaldrive") { showBackup = true }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(PokerColors.chalk)
                            .frame(width: PokerDimens.minTouch, height: PokerDimens.minTouch)
                    }
                    .accessibilityLabel("More options")
                }
                ClockScreen()
            } else {
                PokerTopBar(title: "Tournament", subtitle: "Setup · not started") {
                    Menu {
                        Button("Sound settings", systemImage: "speaker.wave.2") { showSound = true }
                        Button("Backup and restore…", systemImage: "externaldrive") { showBackup = true }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(PokerColors.chalk)
                            .frame(width: PokerDimens.minTouch, height: PokerDimens.minTouch)
                    }
                    .accessibilityLabel("More options")
                }
                SetupContent(state: state)
            }
        }
        .sheet(isPresented: $showSound) { SoundSettingsSheet() }
        .sheet(isPresented: $showBackup) { BackupScreen() }
        .confirmationDialog("Start a new tournament?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset tournament", role: .destructive) { clock.reset() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The clock goes back to setup. The setup and the Bank's records stay.")
        }
        .background(PokerColors.pokerBlack)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { hideKeyboard() }.foregroundStyle(PokerColors.pokerGold)
            }
        }
    }
}

@MainActor
func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// The whole page is setup, under the ready ticket that previews the clock it builds: presets first,
/// then people, money, blinds and payouts, in the order hosts decide them, then a sticky "Start clock".
/// Money and blinds fold to one-line summaries.
private struct SetupContent: View {
    @Environment(AppStore.self) private var store
    let state: SetupState
    @SceneStorage("setup.moneyOpen") private var moneyOpen = true
    @SceneStorage("setup.blindsOpen") private var blindsOpen = true
    @Environment(ClockModel.self) private var clock
    @State private var showPresets = false
    @AppStorage(PhoneSettings.welcomeKey) private var showWelcome = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: PokerDimens.spacingMedium) {
                    if showWelcome {
                        WelcomeCard { showPresets = true } onDismiss: {
                            withAnimation { showWelcome = false }
                        }
                    }
                    ReadyTicket(state: state)
                    NavRow(title: "Presets", subtitle: "Load, save or share a setup", systemImage: "list.number") {
                        showPresets = true
                    }
                    PlayerCountCard(count: state.setup.playerCount) { count in
                        store.setPlayerCount(count)
                    }
                    SetupSection(
                        title: "Money · per player",
                        note: "\(SetupText.money(state.money.entryCents)) to sit down",
                        summary: SetupText.moneyLine(state.setup),
                        expanded: $moneyOpen
                    ) {
                        MoneyGrid(state: state)
                        PrizePoolNote(pool: state.startingPool)
                    }
                    SetupSection(
                        title: "Blinds",
                        note: state.playable ? SetupText.levelsAndBreaks(state) : "Needs a fix",
                        noteColor: state.playable ? PokerColors.chalk : PokerColors.danger,
                        summary: SetupText.blindsLine(state.setup),
                        expanded: $blindsOpen
                    ) {
                        BlindsPanel(state: state) { change in change(&store.setup) }
                    }
                    NavRow(title: "Payouts", subtitle: SetupText.payouts(state.setup, places: state.paidPlaces)) {
                        store.tab = .payouts
                    }
                    .accessibilityHint("Opens Payouts")
                }
                .padding(.horizontal, PokerDimens.gutter)
                .padding(.top, 4)
                .padding(.bottom, PokerDimens.spacingDefault)
            }
            .scrollDismissesKeyboard(.interactively)
            VStack(spacing: 0) {
                PokerDivider()
                PokerButton(text: "Start clock", systemImage: "play.fill", fullWidth: true) { clock.toggle() }
                    .disabled(!state.playable)
                    .opacity(state.playable ? 1 : 0.4)
                    .padding(.horizontal, PokerDimens.gutter)
                    .padding(.vertical, 10)
            }
        }
        .sheet(isPresented: $showPresets) { PresetsSheet() }
    }
}

/// The clock this setup builds, before it starts: Level 1's time and blinds, the next blinds, and the
/// night's shape. A setup that can't be built says so instead.
private struct ReadyTicket: View {
    let state: SetupState

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerCard)
        VStack(alignment: .leading, spacing: 10) {
            if state.playable, let first = state.levels.first {
                HStack(alignment: .bottom, spacing: PokerDimens.spacingMedium) {
                    VStack(alignment: .leading, spacing: 4) {
                        PokerEyebrow(text: "Level 1 · ready", color: PokerColors.pokerGold)
                        Text(SetupText.clock(minutes: state.setup.roundLengthMinutes))
                            .font(PokerType.barlowFixed(56).monospacedDigit())
                            .foregroundStyle(PokerColors.pokerGold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 4) {
                        PokerEyebrow(text: "Blinds")
                        Text(SetupText.blinds(first))
                            .font(PokerType.barlowFixed(30).monospacedDigit())
                            .foregroundStyle(PokerColors.cardWhite)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                        if state.levels.count > 1 {
                            Text("next \(SetupText.blinds(state.levels[1]))")
                                .font(PokerType.bodySmall)
                                .foregroundStyle(PokerColors.chalk)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                DashedLine()
                    .stroke(PokerColors.feltEdge, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .frame(height: 1)
                HStack {
                    Text(SetupText.levelsAndBreaks(state))
                    Spacer()
                    Text("\(SetupText.hoursMinutes(state.timeline.regularEndSeconds)) in all")
                }
                .font(PokerType.bodySmall)
                .foregroundStyle(PokerColors.cardWhite)
            } else {
                PokerEyebrow(text: "Level 1 · can't start", color: PokerColors.danger)
                Text("Fix the blinds below to start")
                    .font(PokerType.titleMedium)
                    .foregroundStyle(PokerColors.cardWhite)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PokerDimens.spacingDefault)
        .background(PokerColors.pokerBlack, in: shape)
        .overlay(shape.strokeBorder(state.playable ? PokerColors.pokerGold : PokerColors.danger, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private struct DashedLine: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return path
        }
    }
}

/// A felt row that opens something: "Presets ›", "Payouts ›".
struct NavRow: View {
    let title: String
    let subtitle: String
    var systemImage: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: PokerDimens.spacingMedium) {
                if let systemImage {
                    Image(systemName: systemImage).font(.system(size: 20)).foregroundStyle(PokerColors.chalk)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                    Text(subtitle).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(PokerColors.chalk)
            }
            .padding(.horizontal, PokerDimens.spacingDefault)
            .padding(.vertical, 10)
            .frame(minHeight: PokerDimens.rowMinHeight)
            .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// "Players · Bank gets one row per player" with a stepper.
struct PlayerCountCard: View {
    let count: Int
    var hint = "Bank gets one row per player"
    var framed = true
    let onChange: (Int) -> Void

    var body: some View {
        HStack(spacing: PokerDimens.spacingMedium) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Players").font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                Text(hint).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PokerStepper(value: count, range: TournamentSetup.playerRange, label: "Players", onChange: onChange)
        }
        .padding(.horizontal, framed ? PokerDimens.spacingDefault : 0)
        .padding(.vertical, framed ? PokerDimens.spacingMedium : 0)
        .background(framed ? PokerColors.feltGreen : .clear, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }
}

/// A setup card that folds to its one-line `summary`; `note` sits beside the title ("$50 to sit down").
private struct SetupSection<Content: View>: View {
    let title: String
    let note: String
    var noteColor: Color = PokerColors.chalk
    let summary: String
    @Binding var expanded: Bool
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
            Button { withAnimation(.snappy) { expanded.toggle() } } label: {
                HStack(spacing: PokerDimens.spacingSmall) {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            PokerEyebrow(text: title)
                            Spacer(minLength: PokerDimens.spacingSmall)
                            Text(note).font(PokerType.bodySmall).foregroundStyle(noteColor)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            PokerEyebrow(text: title)
                            Text(note).font(PokerType.bodySmall).foregroundStyle(noteColor)
                        }
                    }
                    Image(systemName: "chevron.down")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(PokerColors.chalk)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                .frame(minHeight: PokerDimens.minTouch)
                .padding(.top, PokerDimens.spacingSmall)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(expanded ? "Hide" : "Show") \(title)")
            .accessibilityValue(note)
            if expanded {
                content()
            } else {
                Text(summary).font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PokerDimens.spacingDefault)
        .padding(.bottom, PokerDimens.spacingDefault)
        .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }
}

/// The money per player: buy-in, bounty and how bounties pay (PP-035), rebuy and its cutoff, add-on,
/// food, the late entry cutoff (PP-116) and the house rake (PP-145).
struct MoneyGrid: View {
    @Environment(AppStore.self) private var store
    @Environment(BankModel.self) private var bank
    let state: SetupState
    /// A $0 rebuy or add-on left while purchases are recorded (PP-014): asked before they are cleared.
    @State private var clearing: (kind: BankModel.Purchase, kept: Int64)?

    var body: some View {
        let setup = state.setup
        let lastLevel = max(state.levels.count, 1)
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
            HStack(alignment: .bottom, spacing: PokerDimens.spacingMedium) {
                MoneyField(label: "Buy-in", cents: setup.buyInCents) { store.setup.buyInCents = $0 }
                MoneyField(label: "Bounty", cents: setup.bountyCents, locked: store.bountyAmountLocked) { store.setup.bountyCents = $0 }
            }
            if setup.bountyCents > 0 { BountyType(state: state) }
            HStack(alignment: .bottom, spacing: PokerDimens.spacingMedium) {
                MoneyField(label: "Rebuy", cents: setup.rebuyCents, zeroAsks: bank.purchaseCount(.rebuy) > 0,
                           onZeroLeft: { ask(.rebuy, kept: $0) }) { store.setup.rebuyCents = $0 }
                CutoffField(label: "Rebuys until", level: setup.rebuyUntilLevel, last: max(lastLevel, setup.rebuyUntilLevel)) {
                    store.setup.rebuyUntilLevel = $0
                }
            }
            HStack(alignment: .bottom, spacing: PokerDimens.spacingMedium) {
                MoneyField(label: "Add-on", cents: setup.addOnCents, zeroAsks: bank.purchaseCount(.addOn) > 0,
                           onZeroLeft: { ask(.addOn, kept: $0) }) { store.setup.addOnCents = $0 }
                MoneyField(label: "Food", cents: setup.foodCents) { store.setup.foodCents = $0 }
            }
            HStack(alignment: .bottom, spacing: PokerDimens.spacingMedium) {
                CutoffField(label: "Late entry until", level: setup.lateEntryUntilLevel, last: max(lastLevel, setup.lateEntryUntilLevel)) {
                    store.setup.lateEntryUntilLevel = $0
                }
                RakeField(rake: setup.money.rake) { store.setup.rakeBasisPoints = $0.basisPoints }
            }
        }
        .alert(clearTitle, isPresented: Binding(get: { clearing != nil }, set: { if !$0 { keep() } })) {
            if let clearing {
                let count = bank.purchaseCount(clearing.kind)
                let noun = clearing.kind == .rebuy ? (count == 1 ? "rebuy" : "rebuys") : (count == 1 ? "add-on" : "add-ons")
                Button("Clear \(count) \(noun)", role: .destructive) {
                    bank.clearPurchases(clearing.kind)
                    if clearing.kind == .rebuy { store.setup.rebuyCents = 0 } else { store.setup.addOnCents = 0 }
                    self.clearing = nil
                }
                Button("Keep", role: .cancel) { keep() }
            }
        } message: {
            if let clearing {
                let count = bank.purchaseCount(clearing.kind)
                let rebuys = clearing.kind == .rebuy
                let noun = rebuys ? (count == 1 ? "rebuy" : "rebuys") : (count == 1 ? "add-on" : "add-ons")
                Text("\(rebuys ? "A rebuy" : "An add-on") amount of \(SetupText.money(0)) clears the \(count) \(noun) recorded in the Bank. Keep \(count == 1 ? "it" : "them") to leave the amount at \(SetupText.money(clearing.kept)).")
            }
        }
    }

    /// Asked once the keyboard has gone: a dialog presented while it closes is dropped
    private func ask(_ kind: BankModel.Purchase, kept: Int64) {
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            clearing = (kind, kept)
        }
    }

    private var clearTitle: String { clearing?.kind == .addOn ? "Turn add-ons off?" : "Turn rebuys off?" }

    /// "Keep": the purchases stay, and so does the amount from before the edit.
    private func keep() {
        guard let clearing else { return }
        self.clearing = nil
        if clearing.kind == .rebuy { store.setup.rebuyCents = clearing.kept } else { store.setup.addOnCents = clearing.kept }
    }
}

/// PP-113: the one welcome a new install gets, at the top of the setup page, instead of a tutorial: what
/// to do, that nothing leaves the phone, the way to the starter nights, and ✕, which hides it for good.
private struct WelcomeCard: View {
    let onSeeStarters: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerCard)
        HStack(alignment: .top, spacing: 4) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Set up tonight and press Start clock, or begin with a starter night. Everything stays on this phone.")
                    .font(PokerType.bodyMedium)
                    .foregroundStyle(PokerColors.cardWhite)
                    .fixedSize(horizontal: false, vertical: true)
                PokerButton(text: "See starters", systemImage: "list.bullet", variant: .text, small: true, action: onSeeStarters)
                    .padding(.leading, -PokerDimens.spacingMedium)
            }
            .padding(.top, 10)
            PokerIconButton(systemImage: "xmark", label: "Dismiss welcome", action: onDismiss)
        }
        .padding(.leading, PokerDimens.spacingDefault)
        .padding([.top, .trailing, .bottom], 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PokerColors.feltGreen, in: shape)
        .overlay(shape.strokeBorder(PokerColors.feltEdge, lineWidth: 1))
    }
}

/// "No cutoff", or the end of a level: for rebuys, and for late entries and re-entries.
struct CutoffField: View {
    let label: String
    let level: Int
    let last: Int
    let onPick: (Int) -> Void

    var body: some View {
        SelectField(label: label, options: [0] + Array(1...last), selected: level,
                    text: { $0 == 0 ? "No cutoff" : "End of L\($0)" }, onPick: onPick)
    }
}

/// How knockouts pay: Standard, Progressive or Mystery, then a line saying what the choice means.
private struct BountyType: View {
    @Environment(AppStore.self) private var store
    let state: SetupState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Bounty type").font(SetupFieldStyle.label).foregroundStyle(PokerColors.chalk)
            FlowLayout(spacing: PokerDimens.spacingSmall) {
                ForEach(BountyMode.allCases, id: \.self) { mode in
                    RadioChip(label: label(mode), selected: mode == state.money.bountyMode, enabled: !store.bountyTypeLocked) {
                        guard !store.bountyTypeLocked else { return }
                        store.setup.bountyMode = mode.rawValue
                    }
                }
            }
            // After the first knockout, knockouts have been paid under this type
            Text(SetupText.bountyNote(state) + (store.bountyTypeLocked ? " Fixed now that someone is out." : ""))
                .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
        }
    }

    private func label(_ mode: BountyMode) -> String {
        switch mode {
        case .standard: "Standard"
        case .progressive: "Progressive"
        case .mystery: "Mystery"
        }
    }
}

/// "Prize pool starts at $360 and grows with rebuys and add-ons.", with the amount in gold.
private struct PrizePoolNote: View {
    let pool: PoolBreakdown

    var body: some View {
        let amount = Text(SetupText.money(pool.prizePoolCents)).foregroundStyle(PokerColors.pokerGold)
        Group {
            if pool.rake.isNone {
                Text("Prize pool starts at \(amount) and grows with rebuys and add-ons.")
            } else {
                Text("Prize pool starts at \(amount) after the \(pool.rake.label) house rake, and grows with rebuys and add-ons.")
            }
        }
        .font(PokerType.bodySmall)
        .foregroundStyle(PokerColors.chalk)
    }
}

/// The blinds: game length, level length, starting stack, breaks, the smallest chip as a row of real
/// chips, break length and note, the big-blind ante, and the live verdict with one-tap fixes.
struct BlindsPanel: View {
    let state: SetupState
    /// Applies a change to the setup: directly before the start; mid-game, through the clock, which
    /// keeps the same level and time played.
    let edit: ((inout TournamentSetup) -> Void) -> Void

    private func set<Value>(_ keyPath: WritableKeyPath<TournamentSetup, Value>, _ value: Value) {
        edit { $0[keyPath: keyPath] = value }
    }

    var body: some View {
        let setup = state.setup
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: PokerDimens.spacingMedium) {
                NumberField(label: "Game length", value: setup.gameDurationMinutes / 60, suffix: "hours", range: 1...24) {
                    set(\.gameDurationMinutes, $0 * 60)
                }
                NumberField(label: "Level length", value: setup.roundLengthMinutes, suffix: "min") {
                    set(\.roundLengthMinutes, $0)
                }
            }
            HStack(alignment: .bottom, spacing: PokerDimens.spacingMedium) {
                NumberField(label: "Starting stack", value: setup.startingChips) { set(\.startingChips, $0) }
                SelectField(label: "Breaks", options: [0] + Array(2...8), selected: setup.breakEveryLevels,
                            text: { $0 == 0 ? "Off" : "Every \($0)" }) { set(\.breakEveryLevels, $0) }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Smallest chip").font(SetupFieldStyle.label).foregroundStyle(PokerColors.chalk)
                FlowLayout(spacing: 4) {
                    ForEach(SmallestChipChoices.values, id: \.self) { chip in
                        Button { set(\.smallestChip, chip) } label: {
                            PokerChipView(value: chip, size: 38, selected: chip == setup.smallestChip)
                                .frame(width: PokerDimens.minTouch + 4, height: PokerDimens.minTouch + 4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(chipName(chip))
                        .accessibilityAddTraits(chip == setup.smallestChip ? .isSelected : [])
                    }
                }
            }
            if setup.breakEveryLevels > 0 && setup.breakLengthMinutes > 0 {
                HStack(alignment: .bottom, spacing: PokerDimens.spacingMedium) {
                    NumberField(label: "Break length", value: setup.breakLengthMinutes, suffix: "min", range: 1...120) {
                        set(\.breakLengthMinutes, $0)
                    }
                    NoteField(label: "Break note", placeholder: "e.g. Last rebuy", text: setup.breakMessage) {
                        set(\.breakMessage, $0)
                    }
                }
            }
            AnteRow(fromLevel: setup.anteFromLevel, levelCount: state.levels.count) { set(\.anteFromLevel, $0) }
            Verdict(state: state) { fix in
                switch fix {
                case let .useRoundLength(minutes, _): set(\.roundLengthMinutes, minutes)
                case let .useStartingChips(chips): set(\.startingChips, chips)
                }
            }
        }
    }

    /// "Green 25 chip", as VoiceOver reads a chip.
    private func chipName(_ value: Int) -> String {
        let colour = ChipColour.forStandardValue(value).map { $0 == .lightBlue ? "Light blue" : $0.rawValue.capitalized } ?? ""
        return "\(colour) \(value) chip"
    }
}

/// The big-blind ante: on or off, and from which level.
private struct AnteRow: View {
    let fromLevel: Int
    let levelCount: Int
    let onChange: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { fromLevel > 0 }, set: { onChange($0 ? 1 : 0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Big-blind ante").font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                    Text(fromLevel > 0 ? "From Level \(fromLevel) · one big blind" : "The big blind antes for the whole table")
                        .font(PokerType.bodySmall)
                        .foregroundStyle(PokerColors.chalk)
                }
            }
            .tint(PokerColors.pokerGold)
            if fromLevel > 0 {
                SelectField(label: "BB ante", options: [0] + Array(1...max(levelCount, fromLevel, 1)), selected: fromLevel,
                            text: { $0 == 0 ? "Off" : "From L\($0)" }, onPick: onChange)
            }
        }
    }
}

/// What the setup gives, or why it can't be played and the nearest setups that can, one tap each.
private struct Verdict: View {
    let state: SetupState
    let onFix: (BlindSetupFix) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerControl)
        if let problem = state.problem {
            VStack(alignment: .leading, spacing: PokerDimens.spacingSmall) {
                Label("Can't build blinds", systemImage: "info.circle")
                    .font(.system(.subheadline, weight: .medium))
                    .foregroundStyle(PokerColors.danger)
                Text(problem.explanation).font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
                FlowLayout(spacing: PokerDimens.spacingSmall) {
                    ForEach(problem.fixes, id: \.self) { fix in
                        Button { onFix(fix) } label: {
                            Text(fix.label)
                                .font(PokerType.labelLarge)
                                .foregroundStyle(PokerColors.pokerGold)
                                .padding(.horizontal, 14)
                                .frame(minHeight: PokerDimens.buttonHeightSmall)
                                .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerControl).strokeBorder(PokerColors.pokerGold, lineWidth: 1))
                                .frame(minHeight: PokerDimens.minTouch)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PokerDimens.spacingMedium)
            .background(PokerColors.dangerWash, in: shape)
            .overlay(shape.strokeBorder(PokerColors.danger, lineWidth: 1))
        } else if !state.levels.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: PokerDimens.spacingSmall) {
                Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(PokerColors.live)
                (Text("Works:").foregroundStyle(PokerColors.live).fontWeight(.medium) + Text(" " + SetupText.works(state)))
                    .font(PokerType.bodyMedium)
                    .foregroundStyle(PokerColors.cardWhite)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PokerDimens.spacingMedium)
            .background(PokerColors.feltDeep, in: shape)
        }
    }
}

/// Lays its children out in rows, wrapping onto the next row when one is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(proposal.width ?? .infinity, subviews)
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(bounds.width, subviews) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var items: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(_ maxWidth: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if !row.items.isEmpty && row.width + spacing + size.width > maxWidth {
                rows.append(row)
                row = Row()
            }
            row.width += (row.items.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.items.append(index)
        }
        if !row.items.isEmpty { rows.append(row) }
        return rows
    }
}

#Preview {
    TournamentTab()
        .environment(AppStore(folder: nil))
        .environment(ClockModel(store: AppStore(folder: nil)))
        .preferredColorScheme(.dark)
}
