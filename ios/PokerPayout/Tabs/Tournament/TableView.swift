import PokerPayoutKit
import SwiftUI

/// S3, the clock for a phone propped against the chip tray (Android's TableView.kt, PP-025): black, no
/// tabs, no status bar, the screen kept on. Time left fills the left 55%; blinds and ante on the right,
/// NEXT labelled and dimmer; the numbers players ask about along the foot. Knock out, pause and exit
/// fade to 40% after 3 s and come back on any touch.
///
/// PP-135: Knock out opens a panel over the clock's right side: who is out, then who knocked them out.
/// It applies at once, and a note bottom left offers Undo. PP-111: a big moment shows over the time's
/// column, so the blinds keep their room.
struct TableViewScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(ClockModel.self) private var clock
    @Environment(BankModel.self) private var bank
    @Environment(TableViewModel.self) private var tableView
    @State private var touches = 0
    @State private var dimmed = false
    @State private var knockoutOpen = false
    @State private var showWinner = false

    var body: some View {
        let settlement = store.settlement()
        let state = ClockState(setup: store.setup, timeline: clock.timeline, elapsedSeconds: clock.elapsedSeconds, settlement: settlement)
        ZStack(alignment: .trailing) {
            // A touch anywhere brings the controls back
            PokerColors.pokerBlack.ignoresSafeArea()
            VStack(spacing: PokerDimens.spacingMedium) {
                GeometryReader { geometry in
                    // The time takes 55% of the width, the blinds the rest
                    HStack(spacing: 0) {
                        HeroColumn(state: state) { showWinner = true }
                            .frame(width: geometry.size.width * 0.55)
                        Rectangle().fill(PokerColors.feltLine).frame(width: 1).padding(.vertical, 24).padding(.horizontal, 20)
                        SideColumn(state: state).frame(maxWidth: .infinity)
                    }
                }
                Footer(state: state, controlsOpacity: dimmed ? 0.4 : 1,
                       canKnockOut: state.playersLeft > 1, wake: { touches += 1 }) { knockoutOpen = true }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, PokerDimens.spacingMedium)
            .contentShape(Rectangle())
            .onTapGesture { touches += 1 }
            .accessibilityHidden(knockoutOpen)
            if knockoutOpen {
                Color.black.opacity(0.001).ignoresSafeArea().onTapGesture { knockoutOpen = false }
                TableKnockoutPanel(onClose: { knockoutOpen = false }) { id, eliminator in
                    knockOut(id, by: eliminator)
                }
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeOut(duration: 0.25), value: knockoutOpen)
        .task(id: touches) {
            withAnimation(.easeOut(duration: 0.3)) { dimmed = false }
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { dimmed = true }
        }
        .overlay { TableFlash(flash: clock.flash?.id) }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .fullScreenCover(isPresented: $showWinner) { WinnerScreen() }
    }

    private func knockOut(_ id: Int, by eliminator: Int?) {
        knockoutOpen = false
        bank.knockOut(id, by: eliminator)
    }
}

/// A big moment, the eyebrow, the time (as big as the column allows) and the level's bar.
private struct HeroColumn: View {
    let state: ClockState
    let onResults: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            MomentSlot(state: state, onResults: onResults)
            TableEyebrow(state: state)
            GeometryReader { geometry in
                let time = state.heroTime
                // Barlow Condensed's digits are about 0.46 em wide, its line about 1.15 em tall
                let size = max(min(geometry.size.width / (CGFloat(time.count) * 0.46), geometry.size.height / 1.15, 190), 24)
                Text(time)
                    .font(PokerType.barlowFixed(size).monospacedDigit())
                    .foregroundStyle(heroColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentTransition(.numericText(countsDown: true))
                    .accessibilityLabel("\(state.eyebrow), \(time)")
            }
            TableBar(progress: state.segmentProgress, color: barColor)
        }
    }

    private var heroColor: Color {
        if state.finished { return PokerColors.cardWhite.opacity(0.5) }
        if state.onBreak { return PokerColors.cardWhite.opacity(state.paused ? 0.7 : 1) }
        if state.paused { return PokerColors.pokerGold.opacity(0.7) }
        return state.tone == .critical ? PokerColors.danger : PokerColors.pokerGold
    }

    private var barColor: Color {
        if state.onBreak { return PokerColors.pokerGold }
        switch state.tone {
        case .normal: return PokerColors.live
        case .low: return PokerColors.pokerGold
        case .critical: return PokerColors.danger
        }
    }
}

/// "LEVEL 6 · TIME LEFT" (or the break's pill) and Paused or Final minutes beside it.
private struct TableEyebrow: View {
    let state: ClockState

    var body: some View {
        HStack(spacing: PokerDimens.spacingSmall) {
            if state.onBreak && !state.finished {
                Label(state.eyebrow.uppercased(), systemImage: "cup.and.saucer.fill")
                    .font(PokerType.eyebrow)
                    .tracking(PokerType.eyebrowTracking)
                    .foregroundStyle(PokerColors.feltDeep)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(PokerColors.pokerGold, in: Capsule())
            } else {
                PokerEyebrow(text: state.eyebrow, color: state.finished ? PokerColors.chalk
                             : state.level?.isOvertime == true ? PokerColors.danger : PokerColors.pokerGold)
            }
            if state.paused { Pill(text: "Paused", tone: .muted) }
            if state.started && !state.onBreak && state.tone == .critical && !state.finished && !state.paused {
                Pill(text: "Final minutes", tone: .danger)
            }
        }
    }
}

private struct TableBar: View {
    let progress: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(PokerColors.feltDeep)
                Capsule().fill(color).frame(width: geometry.size.width * progress)
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// Blinds and ante, then NEXT; on a break, what to do and the level it leads into.
private struct SideColumn: View {
    let state: ClockState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let level = state.level?.level, !state.onBreak {
                    PokerEyebrow(text: "Blinds")
                    big(SetupText.blinds(level), color: PokerColors.cardWhite)
                    if level.ante > 0 {
                        Text("BB ante \(SetupText.chips(level.ante))")
                            .font(PokerType.barlowFixed(40).monospacedDigit())
                            .foregroundStyle(PokerColors.pokerGold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    }
                    PokerDivider()
                    next
                } else if let item = state.segment?.asBreak {
                    let details = ([item.colorUp.isEmpty ? nil : "Color up the \(ClockText.chipList(item.colorUp))",
                                    item.message.isEmpty ? nil : item.message] as [String?]).compactMap { $0 }
                    if !details.isEmpty {
                        Text(details.joined(separator: " · "))
                            .font(PokerType.barlow(26, relativeTo: .title2))
                            .foregroundStyle(PokerColors.pokerGold)
                    }
                    if let next = state.nextLevel {
                        PokerEyebrow(text: "Then · Level \(next.level.level)")
                        big(SetupText.blinds(next.level), color: PokerColors.cardWhite)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .accessibilityElement(children: .combine)
    }

    private func big(_ text: String, color: Color) -> some View {
        Text(text)
            .font(PokerType.barlowFixed(72).monospacedDigit())
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
    }

    @ViewBuilder private var next: some View {
        if let item = state.upcomingBreak {
            PokerEyebrow(text: "Next · Break")
            Text("\(item.durationSeconds / 60) min").font(PokerType.barlowFixed(36)).foregroundStyle(PokerColors.chalk)
        } else if let next = state.nextLevel {
            PokerEyebrow(text: next.isOvertime ? "Next · Level \(next.level.level) · overtime" : "Next · Level \(next.level.level)")
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(SetupText.blinds(next.level)).font(PokerType.barlowFixed(40).monospacedDigit())
                if next.level.ante > 0 {
                    Text("ante \(SetupText.chips(next.level.ante))").font(PokerType.barlowFixed(26).monospacedDigit())
                }
            }
            .foregroundStyle(PokerColors.chalk)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
        } else {
            PokerEyebrow(text: "Final level")
        }
    }
}

/// "7 of 9 left | Avg 9,285 · 6.2 BB | Pool $430 | Break in 52:41", with the bubble beside the players
/// left (or the knockout's note with Undo over them); Knock out, pause and exit.
private struct Footer: View {
    @Environment(AppStore.self) private var store
    @Environment(ClockModel.self) private var clock
    @Environment(BankModel.self) private var bank
    @Environment(TableViewModel.self) private var tableView
    let state: ClockState
    let controlsOpacity: Double
    let canKnockOut: Bool
    let wake: () -> Void
    let onKnockOut: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: PokerDimens.spacingMedium) {
            ZStack(alignment: .leading) {
                facts.opacity(bank.note == nil ? 1 : 0)
                if let note = bank.note { UndoNoteBar(note: note) }
            }
            .animation(.easeOut(duration: 0.2), value: bank.note)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: PokerDimens.spacingMedium) {
                if canKnockOut {
                    Button { wake(); onKnockOut() } label: {
                        Label("Knock out", systemImage: "xmark.seal.fill")
                            .font(PokerType.labelLarge)
                            .foregroundStyle(PokerColors.pokerGold)
                            .padding(.horizontal, PokerDimens.spacingDefault)
                            .frame(height: 48)
                            .background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerControl))
                            .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerControl).strokeBorder(PokerColors.feltEdge, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                Button { wake(); clock.toggle() } label: {
                    Image(systemName: state.running ? "pause.fill" : "play.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(state.finished ? PokerColors.chalkDim : PokerColors.feltDeep)
                        .frame(width: 48, height: 48)
                        .background(state.finished ? PokerColors.feltDeep : PokerColors.pokerGold, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(state.finished)
                .accessibilityLabel(state.running ? "Pause timer" : "Resume timer")
                Button { tableView.exit() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(PokerColors.cardWhite)
                        .frame(width: 48, height: 48)
                        .background(PokerColors.feltDeep, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Leave the table view")
            }
            .opacity(controlsOpacity)
        }
    }

    private var facts: some View {
        let settlement = state.settlement
        let rebuys = store.bank.entries.reduce(0) { $0 + $1.rebuyPricesCents.count }
        let addOns = store.bank.entries.reduce(0) { $0 + $1.addOnPricesCents.count }
        let average = state.averageStack(rebuys: rebuys, addOns: addOns)
        let bigBlind = state.level?.level.bigBlind ?? 0
        return FlowLayout(spacing: 14) {
            Text("\(state.playersLeft) of \(settlement.players.count) left")
            if let stage { Pill(text: stage.text, tone: stage.tone) }
            if average > 0 && bigBlind > 0 { Text("Avg \(SetupText.chips(average)) · \(bigBlinds(average, bigBlind)) BB") }
            Text("Pool \(SetupText.money(settlement.pool.prizePoolCents))")
            if let item = state.nextBreak, !state.finished { Text("Break in \(ClockText.clock(item.startSeconds - state.elapsedSeconds))") }
        }
        .font(PokerType.numberM)
        .foregroundStyle(PokerColors.chalk)
        .accessibilityElement(children: .combine)
    }

    /// On the bubble (one out from the money) or in the money, while there is more than one left.
    private var stage: (text: String, tone: Pill.Tone)? {
        let paid = state.settlement.payoutTable.places.count
        let left = state.playersLeft
        guard paid > 0, left > 1, paid < state.settlement.players.count else { return nil }
        if left == paid + 1 { return ("Bubble", .danger) }
        if left <= paid { return ("In the money", .gold) }
        return nil
    }

    private func bigBlinds(_ stack: Int, _ bigBlind: Int) -> String {
        let value = Double(stack) / Double(bigBlind)
        return value < 20 ? String(format: "%.1f", value) : "\(Int(value.rounded()))"
    }
}

/// The table view's knockout (Android's QuickKnockout, S3_knockout_who / _by): who is out, then who
/// knocked them out, or nobody; a tap applies it. Re-entry buys a player who is out back in.
private struct TableKnockoutPanel: View {
    @Environment(AppStore.self) private var store
    @Environment(BankModel.self) private var bank
    let onClose: () -> Void
    let onKnockOut: (Int, Int?) -> Void
    @State private var out: Int?
    @State private var reEntry = false

    var body: some View {
        let state = BankState(setup: store.setup, record: store.bank, settlement: store.settlement(), bank: bank)
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
            HStack(spacing: PokerDimens.spacingMedium) {
                if out != nil || reEntry {
                    PokerIconButton(systemImage: "arrow.left", label: "Back", tint: PokerColors.cardWhite) { out = nil; reEntry = false }
                }
                Text(title(state)).font(PokerType.barlow(30, .semiBold, relativeTo: .title)).foregroundStyle(PokerColors.cardWhite)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Spacer()
                PokerIconButton(systemImage: "xmark", label: "Close", tint: PokerColors.chalk, action: onClose)
            }
            if let out {
                let bounty = state.setup.bountyCents
                HStack(spacing: PokerDimens.spacingSmall) {
                    Pill(text: "\(ordinalOf(state.playing.count)) place", tone: .danger)
                    if bounty > 0 {
                        let head = state.setup.money.bountyMode == .progressive ? (state.settlement.forPlayer(out)?.headBountyCents ?? bounty) : bounty
                        Pill(text: state.setup.money.bountyMode == .mystery ? "Mystery envelope" : "\(SetupText.money(head)) bounty", tone: .gold)
                    }
                }
                ScrollView {
                    grid(state.playing.filter { $0.id != out }, subtitle: { row in
                        guard bounty > 0, state.setup.money.bountyMode == .progressive else { return nil }
                        return "bounty \(SetupText.money(state.settlement.forPlayer(row.id)?.headBountyCents ?? bounty))"
                    }) { onKnockOut(out, $0) }
                }
                wide(bounty > 0 ? (state.setup.money.bountyMode == .mystery ? "Nobody · envelope stays for the champion" : "Nobody · bounty to the champion") : "Nobody",
                     systemImage: "person.fill") { onKnockOut(out, nil) }
            } else if reEntry {
                ScrollView {
                    VStack(spacing: PokerDimens.spacingSmall) {
                        ForEach(bank.reEntryCandidates, id: \.id) { candidate in
                            wide("\(candidate.name)\(candidate.place.map { " · out \(ordinalOf($0))" } ?? "")", systemImage: "arrow.triangle.2.circlepath") {
                                bank.reEnter(candidate.id)
                                onClose()
                            }
                        }
                    }
                }
            } else {
                ScrollView {
                    grid(state.playing, subtitle: { _ in nil }) { out = $0 }
                }
                if bank.canTakeLateEntry && !bank.reEntryCandidates.isEmpty {
                    wide("Re-entry", systemImage: "arrow.triangle.2.circlepath") { reEntry = true }
                }
            }
        }
        .padding(PokerDimens.spacingDefault)
        .padding(.trailing, 8)
        .frame(maxWidth: 420, maxHeight: .infinity, alignment: .top)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 28, bottomLeadingRadius: 28).fill(PokerColors.feltGreen).ignoresSafeArea()
        }
    }

    private func title(_ state: BankState) -> String {
        if let out { return "Who knocked \(state.record.name(out)) out?" }
        return reEntry ? "Who's buying back in?" : "Who's out?"
    }

    private func grid(_ rows: [BankState.Row], subtitle: @escaping (BankState.Row) -> String?, pick: @escaping (Int) -> Void) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: PokerDimens.spacingMedium), GridItem(.flexible())], spacing: PokerDimens.spacingMedium) {
            ForEach(rows) { row in
                let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerControl)
                Button { pick(row.id) } label: {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(row.name).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite).lineLimit(1)
                            if let line = subtitle(row) { Text(line).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk) }
                        }
                        Spacer(minLength: 0)
                        if row.knockouts > 0 {
                            Label("\(row.knockouts)", systemImage: "xmark.seal.fill")
                                .font(PokerType.numberS)
                                .foregroundStyle(PokerColors.pokerGold)
                                .padding(.horizontal, 8)
                                .frame(height: 28)
                                .background(PokerColors.feltDeep, in: Capsule())
                        }
                    }
                    .padding(.horizontal, PokerDimens.spacingDefault)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .background(PokerColors.darkGreen, in: shape)
                    .overlay(shape.strokeBorder(PokerColors.feltEdge, lineWidth: 1))
                    .contentShape(shape)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func wide(_ label: String, systemImage: String, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerControl)
        return Button(action: action) {
            Label(label, systemImage: systemImage)
                .font(PokerType.bodyLarge)
                .foregroundStyle(PokerColors.chalk)
                .padding(.horizontal, PokerDimens.spacingDefault)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .background(PokerColors.feltDeep, in: shape)
                .overlay(shape.strokeBorder(PokerColors.feltEdge, lineWidth: 1))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
    }
}

/// The quiet cue's gold flash round the screen.
private struct TableFlash: View {
    let flash: Int?
    @State private var lit = false

    var body: some View {
        Rectangle()
            .strokeBorder(PokerColors.pokerGold, lineWidth: 8)
            .opacity(lit ? 1 : 0)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .onChange(of: flash) { _, _ in
                lit = true
                withAnimation(.easeOut(duration: 0.9)) { lit = false }
            }
            .accessibilityHidden(true)
    }
}
