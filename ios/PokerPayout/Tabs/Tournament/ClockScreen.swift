import PokerPayoutKit
import SwiftUI

/// The running clock (S2, S4), ported from ClockContent.kt, ClockParts.kt, ClockCards.kt, ClockInfo.kt,
/// BreakContent.kt and ColorUp.kt: the time left in the level or break, the blinds now and next, the
/// controls, the table's numbers and when the night ends. On a break: the colour-up, what comes next
/// and "End break now". Turned sideways, the Tournament tab shows the table view (TableView.swift).
struct ClockScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(ClockModel.self) private var clock
    @State private var showPanel = false
    @State private var showWinner = false

    var body: some View {
        let settlement = store.settlement()
        let state = ClockState(setup: store.setup, timeline: clock.timeline, elapsedSeconds: clock.elapsedSeconds, settlement: settlement)
        ScrollView {
            VStack(spacing: PokerDimens.spacingMedium) {
                SetupStrip(setup: store.setup) { showPanel = true }
                MomentSlot(state: state) { showWinner = true }
                HeroBlock(state: state)
                if let item = state.segment?.asBreak {
                    BreakBlock(state: state, item: item)
                } else {
                    BlindsCard(state: state)
                }
                Controls(state: state)
                StatsCard(state: state, rebuys: store.bank.entries.reduce(0) { $0 + $1.rebuyPricesCents.count },
                          addOns: store.bank.entries.reduce(0) { $0 + $1.addOnPricesCents.count })
                InfoCard(state: state)
            }
            .padding(.horizontal, PokerDimens.gutter)
            .padding(.bottom, PokerDimens.spacingDefault)
        }
        .overlay { FlashBorder(flash: clock.flash?.id) }
        .sheet(isPresented: $showPanel) { SetupPanelSheet() }
        .fullScreenCover(isPresented: $showWinner) { WinnerScreen() }
    }
}

/// The eyebrow (with Ready, Paused or Final minutes beside it), the big time and the level's bar.
private struct HeroBlock: View {
    let state: ClockState

    var body: some View {
        VStack(spacing: PokerDimens.spacingSmall) {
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
                    PokerEyebrow(text: state.eyebrow, color: eyebrowColor)
                }
                if state.paused { Pill(text: "Paused", tone: .muted) }
                if state.started && !state.onBreak && state.tone == .critical && !state.finished && !state.paused {
                    Pill(text: "Final minutes", tone: .danger)
                }
            }
            .frame(minHeight: 28)
            Text(state.heroTime)
                .font(PokerType.barlowFixed(132).monospacedDigit())
                .foregroundStyle(heroColor)
                .lineLimit(1)
                .minimumScaleFactor(0.3)
                .contentTransition(.numericText(countsDown: true))
                .accessibilityLabel("\(state.eyebrow), \(state.heroTime)")
            LevelBar(progress: state.segmentProgress, color: barColor)
            if !state.onBreak {
                HStack {
                    Text("\(ClockText.clock(state.segmentPlayed)) played")
                    Spacer()
                    if let segment = state.segment { Text("\(segment.durationSeconds / 60)-min level") }
                }
                .font(PokerType.bodySmall)
                .foregroundStyle(PokerColors.chalk)
            }
        }
        .padding(.top, 4)
    }

    private var heroColor: Color {
        if state.finished { return PokerColors.cardWhite.opacity(0.5) }
        if state.onBreak { return PokerColors.cardWhite.opacity(state.paused ? 0.7 : 1) }
        if state.paused { return PokerColors.pokerGold.opacity(0.7) }
        return state.tone == .critical ? PokerColors.danger : PokerColors.pokerGold
    }

    private var eyebrowColor: Color {
        if state.finished { return PokerColors.chalk }
        return state.level?.isOvertime == true ? PokerColors.danger : PokerColors.pokerGold
    }

    /// Live, gold in the last quarter (and on breaks), red in the last tenth.
    private var barColor: Color {
        if state.onBreak { return PokerColors.pokerGold }
        switch state.tone {
        case .normal: return PokerColors.live
        case .low: return PokerColors.pokerGold
        case .critical: return PokerColors.danger
        }
    }
}

private struct LevelBar: View {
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

/// A small word beside the eyebrow: Paused, Final minutes.
struct Pill: View {
    enum Tone { case muted, danger, gold }
    let text: String
    let tone: Tone

    var body: some View {
        Text(text.uppercased())
            .font(PokerType.barlow(12, relativeTo: .caption2))
            .tracking(1)
            .foregroundStyle(tone == .gold ? PokerColors.feltDeep : PokerColors.cardWhite)
            .padding(.horizontal, 10)
            .frame(height: 22)
            .background(tone == .muted ? PokerColors.feltHigh : tone == .danger ? PokerColors.dangerFill : PokerColors.pokerGold, in: Capsule())
    }
}

/// The blinds now (with the big-blind ante) and the next level's, or the break that comes next.
private struct BlindsCard: View {
    let state: ClockState

    var body: some View {
        PokerCard(spacing: PokerDimens.spacingMedium) {
            if let level = state.level?.level {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        PokerEyebrow(text: "Blinds")
                        Text(SetupText.blinds(level))
                            .font(PokerType.barlowFixed(52).monospacedDigit())
                            .foregroundStyle(PokerColors.cardWhite)
                            .lineLimit(1)
                            .minimumScaleFactor(0.4)
                    }
                    Spacer(minLength: PokerDimens.spacingSmall)
                    if level.ante > 0 {
                        VStack(alignment: .trailing, spacing: 4) {
                            PokerEyebrow(text: "BB ante")
                            Text(SetupText.chips(level.ante))
                                .font(PokerType.barlowFixed(40).monospacedDigit())
                                .foregroundStyle(PokerColors.pokerGold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
            PokerDivider()
            NextLine(state: state).accessibilityElement(children: .combine)
        }
    }
}

/// "NEXT · LEVEL 7  1,500 / 3,000 ante 3,000", "NEXT · BREAK  10 min", or "Final level".
private struct NextLine: View {
    let state: ClockState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let item = state.upcomingBreak {
                PokerEyebrow(text: "Next · Break")
                Text("\(item.durationSeconds / 60) min")
                    .font(PokerType.numberL)
                    .foregroundStyle(PokerColors.chalk)
                if !item.colorUp.isEmpty {
                    Text("Color up the \(ClockText.chipList(item.colorUp))").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                }
            } else if let next = state.nextLevel {
                PokerEyebrow(text: next.isOvertime ? "Next · Level \(next.level.level) · overtime" : "Next · Level \(next.level.level)")
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(SetupText.blinds(next.level))
                        .font(PokerType.barlowFixed(36).monospacedDigit())
                        .foregroundStyle(PokerColors.chalk)
                    if next.level.ante > 0 {
                        Text("ante \(SetupText.chips(next.level.ante))")
                            .font(PokerType.barlowFixed(22).monospacedDigit())
                            .foregroundStyle(PokerColors.chalk)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            } else {
                PokerEyebrow(text: "Final level")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// ⏮ −1 ▶/⏸ +1 ⏭.
private struct Controls: View {
    @Environment(ClockModel.self) private var clock
    let state: ClockState

    var body: some View {
        let live = state.started && !state.finished
        HStack(spacing: 10) {
            Round(label: "Previous blind level", enabled: state.canGoBack) { clock.previous() } content: {
                Image(systemName: "backward.end.fill")
            }
            Round(label: "Remove one minute", enabled: live) { clock.nudge(minutes: -1) } content: {
                Text("−1").font(PokerType.numberL)
            }
            Button { clock.toggle() } label: {
                Image(systemName: state.running ? "pause.fill" : "play.fill")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(state.finished ? PokerColors.chalkDim : PokerColors.feltDeep)
                    .frame(width: 84, height: 84)
                    .background(state.finished ? PokerColors.feltDeep : PokerColors.pokerGold, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(state.finished)
            .accessibilityLabel(!state.started ? "Start timer" : state.running ? "Pause timer" : "Resume timer")
            Round(label: "Add one minute", enabled: live) { clock.nudge(minutes: 1) } content: {
                Text("+1").font(PokerType.numberL)
            }
            Round(label: "Next blind level", enabled: state.canGoForward) { clock.next() } content: {
                Image(systemName: "forward.end.fill")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    private struct Round<Content: View>: View {
        let label: String
        let enabled: Bool
        let action: () -> Void
        @ViewBuilder var content: () -> Content

        var body: some View {
            Button(action: action) {
                content()
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(enabled ? PokerColors.cardWhite : PokerColors.chalkDim)
                    .frame(width: 58, height: 58)
                    .background(enabled ? PokerColors.darkGreen : PokerColors.feltDeep, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
            .accessibilityLabel(label)
        }
    }
}

/// Players left, the average stack (in big blinds too) and the prize pool.
private struct StatsCard: View {
    let state: ClockState
    let rebuys: Int
    let addOns: Int

    var body: some View {
        let average = state.averageStack(rebuys: rebuys, addOns: addOns)
        let bigBlind = state.level?.level.bigBlind ?? 0
        HStack(spacing: 0) {
            stat("Players", "\(state.playersLeft)", sub: "of \(state.settlement.players.count)")
            divider
            stat("Avg stack", SetupText.chips(average), sub: bigBlind > 0 ? "\(bigBlinds(average, bigBlind)) BB" : nil)
            divider
            stat("Prize pool", SetupText.money(state.settlement.pool.prizePoolCents),
                 sub: "\(state.settlement.payoutTable.places.count) paid", color: PokerColors.pokerGold)
        }
        .padding(.vertical, PokerDimens.spacingMedium)
        .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }

    private var divider: some View { Rectangle().fill(PokerColors.feltLine).frame(width: 1, height: 52) }

    private func stat(_ label: String, _ value: String, sub: String?, color: Color = PokerColors.cardWhite) -> some View {
        VStack(spacing: 2) {
            PokerEyebrow(text: label)
            Text(value).font(PokerType.numberL).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.5)
            if let sub { Text(sub).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk) }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// "18.6" below 20, whole above.
    private func bigBlinds(_ stack: Int, _ bigBlind: Int) -> String {
        let value = Double(stack) / Double(bigBlind)
        return value < 20 ? String(format: "%.1f", value) : "\(Int(value.rounded()))"
    }
}

/// When the next break comes, when the night ends, and the rebuys.
private struct InfoCard: View {
    let state: ClockState

    var body: some View {
        TimelineView(.everyMinute) { context in
            let lines = state.infoLines(now: context.date)
            VStack(spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    if index > 0 { PokerDivider() }
                    HStack(spacing: PokerDimens.spacingMedium) {
                        Image(systemName: line.icon).foregroundStyle(PokerColors.chalk).frame(width: 22)
                        Text(line.label).font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(line.value).font(PokerType.numberM)
                            .foregroundStyle(line.danger ? PokerColors.danger : PokerColors.cardWhite)
                    }
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, PokerDimens.spacingDefault)
            .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
        }
    }
}

/// On a break: the note, the colour-up, what comes next, and "End break now".
private struct BreakBlock: View {
    @Environment(AppStore.self) private var store
    @Environment(ClockModel.self) private var clock
    let state: ClockState
    let item: BreakSegment

    var body: some View {
        VStack(spacing: PokerDimens.spacingMedium) {
            if !item.message.isEmpty {
                Text(item.message).font(.system(size: 20, weight: .medium)).foregroundStyle(PokerColors.cardWhite)
                    .multilineTextAlignment(.center)
            }
            if state.setup.addOnCents > 0, case .openUntilBreak(number: item.number, _) = PurchaseWindow.addOns(cutoffLevel: state.setup.rebuyUntilLevel, clock: state.status) {
                Text("Add-ons close when the break ends").font(PokerType.bodyMedium).foregroundStyle(PokerColors.pokerGold)
            }
            if !item.colorUpSwaps.isEmpty {
                ColorUpCard(item: item, nextLevel: state.nextLevel?.level.level ?? item.afterLevel + 1,
                            done: state.setup.colorUpDoneAfterLevels.contains(item.afterLevel), chipSet: store.chipSetChips) { done in
                    clock.markColorUpDone(afterLevel: item.afterLevel, done: done)
                }
            }
            if let next = state.nextLevel {
                PokerCard {
                    PokerEyebrow(text: "Then · Level \(next.level.level)")
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(SetupText.blinds(next.level)).font(PokerType.barlowFixed(40).monospacedDigit()).foregroundStyle(PokerColors.cardWhite)
                        if next.level.ante > 0 {
                            Text("ante \(SetupText.chips(next.level.ante))").font(PokerType.barlowFixed(22)).foregroundStyle(PokerColors.chalk)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                }
                .accessibilityElement(children: .combine)
            }
            Button { clock.endBreakNow() } label: {
                Text("End break now")
                    .font(PokerType.labelLarge)
                    .foregroundStyle(PokerColors.pokerGold)
                    .frame(maxWidth: .infinity, minHeight: PokerDimens.buttonHeight)
                    .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerButton).strokeBorder(PokerColors.pokerGold, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }
}

/// "COLOR UP THE 25S AND 100S": the chips no longer needed, each exchange drawn as chips, the steps in
/// words, and "Color-up done" (with Undo once ticked). With your chip set (PP-091 #9) the chips are drawn
/// and named in its colours.
private struct ColorUpCard: View {
    let item: BreakSegment
    let nextLevel: Int
    let done: Bool
    let chipSet: ChipSetChips?
    let onDone: (Bool) -> Void

    var body: some View {
        let chips = ClockText.chipList(item.colorUp)
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerCard)
        VStack(alignment: .leading, spacing: PokerDimens.spacingSmall) {
            if done {
                HStack(spacing: PokerDimens.spacingSmall) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(PokerColors.live)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Color-up done").font(PokerType.titleMedium).foregroundStyle(PokerColors.live)
                        Text("\(chips.prefix(1).uppercased() + chips.dropFirst()) are out of play").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                    }
                    Spacer()
                    PokerButton(text: "Undo", variant: .text, small: true) { onDone(false) }
                }
            } else {
                PokerEyebrow(text: "Color up the \(chips)", color: PokerColors.pokerGold)
                Text("\(chips.prefix(1).uppercased() + chips.dropFirst()) aren't needed from Level \(nextLevel)")
                    .font(PokerType.bodySmall)
                    .foregroundStyle(PokerColors.chalk)
                ForEach(item.colorUpSwaps, id: \.self) { swap in Exchange(swap: swap, chipSet: chipSet) }
                ForEach(Array(item.colorUpSwaps.enumerated()), id: \.offset) { index, swap in
                    step(index + 1, "Each player swaps every \(swap.into / swap.chip) **\(ClockText.chipPhrase(swap.chip, plural: true, chipSet: chipSet))** for 1 **\(ClockText.chipPhrase(swap.into, plural: false, chipSet: chipSet))**.")
                }
                step(item.colorUpSwaps.count + 1,
                     "Odd \(ClockText.chipList(item.colorUpSwaps.map(\.chip))) go to a chip race: one card per odd chip, high cards win the new \(ClockText.chipList(Array(Set(item.colorUpSwaps.map(\.into))).sorted())).")
                PokerButton(text: "Color-up done", systemImage: "checkmark", variant: .text, small: true) { onDone(true) }
            }
        }
        .padding(PokerDimens.spacingDefault)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PokerColors.feltGreen, in: shape)
        .overlay(shape.strokeBorder(done ? PokerColors.feltLine : PokerColors.darkGold, lineWidth: 1))
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)").font(PokerType.numberS).foregroundStyle(PokerColors.pokerGold).frame(minWidth: 14)
            Text(.init(text)).font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
        }
    }

    /// "25 25 25 25 › 100", or "5 × 100 › 500" when there are more than four.
    private struct Exchange: View {
        let swap: ColorUpSwap
        let chipSet: ChipSetChips?

        var body: some View {
            let ratio = swap.into / swap.chip
            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    if ratio <= 4 {
                        ForEach(0..<ratio, id: \.self) { _ in PokerChipView(value: swap.chip, size: 34, colour: chipSet?.colourOf(swap.chip)) }
                    } else {
                        Text("\(ratio) ×").font(PokerType.numberM).foregroundStyle(PokerColors.cardWhite)
                        PokerChipView(value: swap.chip, size: 34, colour: chipSet?.colourOf(swap.chip))
                    }
                }
                Image(systemName: "chevron.right").font(.system(size: 20, weight: .bold)).foregroundStyle(PokerColors.pokerGold)
                PokerChipView(value: swap.into, size: 44, colour: chipSet?.colourOf(swap.into))
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(ratio) \(ClockText.chipPhrase(swap.chip, plural: true, chipSet: chipSet)) for 1 \(ClockText.chipPhrase(swap.into, plural: false, chipSet: chipSet))")
        }
    }
}

/// The quiet cue's gold flash round the screen (PP-083).
private struct FlashBorder: View {
    let flash: Int?
    @State private var lit = false

    var body: some View {
        RoundedRectangle(cornerRadius: 24)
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
