import PokerPayoutKit
import SwiftUI

/// The chip set (S11, PP-033; Android's ChipSetScreen.kt and ChipSetViewModel.kt): the chips you own
/// with a stepper each, one player's stack as piles of chips with the reserve check, the color-up plan
/// from the blind schedule, and the stack settings. The plan is live, with no Generate button: every
/// change is saved and planned again at once. Players and the starting stack follow the Tournament
/// setup (the stack the clock runs, once it has started), and so do the stacks kept back until you set
/// them (`KeptBackEstimate`).
struct ChipSetScreen: View {
    @Environment(AppStore.self) private var store
    let onNote: (HistoryNote) -> Void
    @State private var plan: StackPlan?
    @State private var showSettings = false
    @State private var editor: ColourEditor?

    // MARK: - Inputs

    private var settings: ChipSetSettings { store.chipSet }
    private var inventory: ChipInventory { settings.inventory }
    private var players: Int { store.setup.playerCount }

    /// What the plan is worked out from, read once per drawing.
    private struct Inputs {
        /// The clock's schedule as it would lay it out (the values frozen at the first start, else the
        /// setup), for the color-up plan; nil when the blinds can't be built.
        let schedule: BlindSchedule?
        let tournamentStack: Int
        let startingStack: Int
        let estimate: KeptBackEstimate
        /// Stacks kept back for rebuys and add-ons: yours once you set it, else the Tournament's estimate.
        let reserveStacks: Int
        let request: StackPlanRequest
    }

    private var inputs: Inputs {
        let input = store.setup.clockInput
        let state = SetupState(setup: store.setup, paidPlaces: 0, chipSet: nil)
        let schedule = state.playable ? BlindSchedule(
            levels: state.timeline.segments.compactMap(\.asLevel).map(\.level), regularLevelCount: state.levels.count,
            breaks: state.timeline.segments.compactMap(\.asBreak).map { ScheduledBreak(number: $0.number, afterLevel: $0.afterLevel) },
            smallestChip: SmallestChipChoices.normalize(input.smallestChip), startingChips: input.startingStack
        ) : nil
        let tournamentStack = schedule?.startingChips ?? input.startingStack
        let smallBlind = schedule?.smallestChip ?? SmallestChipChoices.normalize(input.smallestChip)
        let startingStack = settings.stackOverride ?? tournamentStack
        let estimate = KeptBackEstimate.of(players: players, rebuyCents: store.setup.rebuyCents, addOnCents: store.setup.addOnCents,
                                           rebuyUntilLevel: store.setup.rebuyUntilLevel)
        let reserveStacks = settings.reserveOverride ?? estimate.stacks
        return Inputs(
            schedule: schedule, tournamentStack: tournamentStack, startingStack: startingStack, estimate: estimate,
            reserveStacks: reserveStacks,
            request: StackPlanRequest(
                inventory: inventory, startingStack: startingStack, players: players, smallBlind: smallBlind,
                reserveStacks: reserveStacks, maxColours: settings.maxColours, curve: settings.shape, schedule: schedule
            )
        )
    }

    var body: some View {
        let inputs = inputs
        let request = inputs.request
        VStack(spacing: 0) {
            PokerTopBar(
                title: "Chip set",
                subtitle: players == 1
                    ? "\(SetupText.chips(inventory.totalChips)) chips · a stack for 1 player"
                    : "\(SetupText.chips(inventory.totalChips)) chips · stacks for \(players) players",
                back: { store.toolsPath.removeLast() }
            ) {
                PokerIconButton(systemImage: "arrow.counterclockwise", label: "Reset chip set", tint: PokerColors.pokerGold) { reset() }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    ownedCard
                    stackCard(inputs)
                    colorUpCard(inputs)
                    settingsCard(inputs)
                }
                .padding(.horizontal, PokerDimens.gutter)
                .padding(.top, 4)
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
        // A newer change replaces the plan being worked out; the last plan stays up meanwhile
        .task(id: request) {
            let planned = await Task.detached(priority: .userInitiated) { PlanStacks.plan(request) }.value
            if !Task.isCancelled { plan = planned }
        }
        .sheet(item: $editor) { editor in
            ColourSheet(inventory: inventory, editing: editor.editing.flatMap { inventory[$0] }) { chip, replacing in
                if let saved = inventory.withChip(chip, replacing: replacing) { setInventory(saved) }
                self.editor = nil
            } onRemove: { colour in
                self.editor = nil
                remove(colour)
            }
        }
    }

    // MARK: - Changes

    /// Saves `inventory` as the set you own, and marks it as checked by you.
    private func setInventory(_ inventory: ChipInventory) {
        store.chipSet.inventory = inventory
        store.chipSet.inventoryReviewed = true
    }

    private func remove(_ colour: ChipColour) {
        guard let removed = inventory[colour] else { return }
        setInventory(inventory.without(colour))
        onNote(HistoryNote(text: "\(ChipWords.name(removed.colour)) \(SetupText.chips(removed.value)) removed") { [store] in
            if let back = store.chipSet.inventory.withChip(removed) {
                store.chipSet.inventory = back
                store.chipSet.inventoryReviewed = true
            }
        })
    }

    /// Back to the starting set and default settings, at once, with Undo.
    private func reset() {
        let before = settings
        guard before != ChipSetSettings() else { return }
        editor = nil
        store.chipSet = ChipSetSettings()
        onNote(HistoryNote(text: "Chip set back to the 500-chip starting set") { [store] in store.chipSet = before })
    }

    // MARK: - Chips you own

    private var ownedCard: some View {
        ChipCard {
            SectionHeader(title: "Chips you own", note: "\(SetupText.chips(inventory.totalChips)) total")
            if !settings.inventoryReviewed {
                Text("Set each colour to the chips you own. Tap a colour to change its value.")
                    .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            }
            VStack(spacing: 0) {
                ForEach(Array(inventory.chips.enumerated()), id: \.element.colour) { index, chip in
                    if index > 0 { PokerDivider() }
                    inventoryRow(chip)
                }
                if !inventory.missingColours.isEmpty {
                    if !inventory.chips.isEmpty { PokerDivider() }
                    Button { editor = ColourEditor(editing: nil) } label: {
                        HStack(spacing: PokerDimens.spacingMedium) {
                            Image(systemName: "plus")
                                .font(.system(size: 18, weight: .semibold)).foregroundStyle(PokerColors.pokerGold)
                                .frame(width: 38, height: 38)
                                .overlay(Circle().strokeBorder(PokerColors.feltEdge, lineWidth: 1.5))
                            Text("Add a colour").font(PokerType.titleMedium).foregroundStyle(PokerColors.pokerGold)
                            Spacer()
                        }
                        .frame(minHeight: 56)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// One colour: tap the chip and name to edit it; the stepper sets how many you own, in fives.
    private func inventoryRow(_ chip: InventoryChip) -> some View {
        let name = "\(ChipWords.name(chip.colour)) \(SetupText.chips(chip.value))"
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: PokerDimens.spacingSmall) {
                chipButton(chip, name)
                Spacer(minLength: 0)
                countStepper(chip, name)
            }
            VStack(alignment: .trailing, spacing: PokerDimens.spacingSmall) {
                chipButton(chip, name).frame(maxWidth: .infinity, alignment: .leading)
                countStepper(chip, name)
            }
        }
        .frame(minHeight: 56)
        .padding(.vertical, 4)
    }

    private func chipButton(_ chip: InventoryChip, _ name: String) -> some View {
        Button { editor = ColourEditor(editing: chip.colour) } label: {
            HStack(spacing: PokerDimens.spacingMedium) {
                PokerChipView(value: chip.value, size: 38, colour: chip.colour).accessibilityHidden(true)
                Text(name).font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite).fixedSize()
            }
            .frame(minHeight: PokerDimens.minTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityHint("Edit")
    }

    private func countStepper(_ chip: InventoryChip, _ name: String) -> some View {
        PokerStepper(value: chip.count, range: 0...ChipInventory.maxCount, label: "\(name) chips, by 5") { next in
            setInventory(inventory.withCount(chip.colour, ChipWords.steppedCount(chip.count, next)))
        }
    }

    // MARK: - Each player gets

    private func stackCard(_ inputs: Inputs) -> some View {
        let stackText = SetupText.chips(inputs.startingStack)
        return ChipCard {
            SectionHeader(title: "Each player gets",
                          note: settings.stackOverride == nil ? "\(stackText) from Tournament setup" : "\(stackText) · your own stack")
            switch plan {
            case nil:
                SmallNote("Working it out…")
            case let .ready(stack, reserve, _):
                StackPicture(stack: stack)
                totals(stack)
                reserveNote(reserve)
            case let .short(fix, canMake, stackIfAdded, _):
                NoteBox(ok: false) {
                    Text(fix.map { ChipWords.shortfall($0, players: players) } ?? "No one colour fixes it: add more chips, or plan fewer players.")
                        .font(PokerType.titleMedium).foregroundStyle(PokerColors.danger)
                    Text(canMake > 0
                         ? "Your chips make \(canMake) full \(canMake == 1 ? "stack" : "stacks") of \(stackText) now."
                         : "Your chips don't make a full stack of \(stackText) yet.")
                        .font(PokerType.bodySmall).foregroundStyle(PokerColors.cardWhite)
                }
                if let fix, let stackIfAdded {
                    SmallNote("With \(fix.more) more, each player gets:")
                    StackPicture(stack: stackIfAdded, short: fix)
                    totals(stackIfAdded)
                }
            case let problem?:
                NoteBox(ok: false) {
                    Text(ChipWords.problem(problem)).font(PokerType.bodyMedium).foregroundStyle(PokerColors.danger)
                }
            }
        }
    }

    /// "22 chips a stack · 4 colours · 5,000", and why the stack bends the settings, if it does.
    @ViewBuilder
    private func totals(_ stack: PlayerStack) -> some View {
        let chips = stack.totalChips, colours = stack.chips.count
        SmallNote("\(chips) \(chips == 1 ? "chip" : "chips") a stack · \(colours) \(colours == 1 ? "colour" : "colours") · \(SetupText.chips(Int(stack.totalValue)))")
        if stack.moreColoursThanAsked {
            SmallNote("Uses \(colours) colours: no stack of \(settings.maxColours) \(settings.maxColours == 1 ? "colour" : "colours") fits your chips.")
        }
        if stack.shapeRelaxed {
            SmallNote("Your chips can't follow the chosen stack shape exactly, so this stack bends it to add up.")
        }
    }

    /// How many more stacks the box makes after every player has one, and which colours run out.
    private func reserveNote(_ reserve: ReserveCheck) -> some View {
        let left = reserve.extraStacks > 0
            ? "After \(players) players, enough left for \(reserve.extraStacks) more \(reserve.extraStacks == 1 ? "stack" : "stacks") (rebuys and add-ons)."
            : "After \(players) players, no full stack is left for rebuys or add-ons."
        let kept: String? = reserve.requested == 0 ? nil
            : reserve.enough ? "You keep \(reserve.requested) back." : "You wanted \(reserve.requested) kept back."
        let first = reserve.runsOutFirst.map(ChipWords.adjective)
        let firstText = ChipWords.joinWithAnd(first)
        let runsOut = first.isEmpty ? nil
            : "\(firstText.prefix(1).uppercased() + firstText.dropFirst()) \(first.count == 1 ? "runs" : "run") out first."
        return NoteBox(ok: reserve.enough) {
            Text([left, kept, runsOut].compactMap { $0 }.joined(separator: " "))
                .font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
            if let fix = reserve.shortfall {
                Text(ChipWords.shortfall(fix, players: players)).font(PokerType.bodyMedium).foregroundStyle(PokerColors.danger)
            }
        }
    }

    // MARK: - Color-up plan

    /// From the clock's blind schedule: which chips leave at which break (or level), what they go into,
    /// and whether the box holds enough of the bigger chip. Not shown while there is no stack to plan from.
    @ViewBuilder
    private func colorUpCard(_ inputs: Inputs) -> some View {
        let colorUp: ColorUpPlan? = switch plan {
        case let .ready(_, _, colorUp): colorUp
        case let .short(_, _, _, colorUp): colorUp
        default: nil
        }
        if inputs.schedule == nil || colorUp != nil {
            ChipCard {
                SectionHeader(title: "Color-up plan", note: "From the blind schedule")
                if let colorUp {
                    if colorUp.steps.isEmpty {
                        SmallNote("No color-up needed: every level still uses your smallest chip.")
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(colorUp.steps.enumerated()), id: \.offset) { index, step in
                                if index > 0 { PokerDivider() }
                                ColorUpRow(step: step)
                            }
                        }
                        let stacks = colorUp.stacksInPlay
                        SmallNote(stacks > players
                                  ? "Counted for \(stacks) stacks in play (\(players) players and \(stacks - players) kept back)."
                                  : "Counted for \(stacks) \(stacks == 1 ? "stack" : "stacks") in play.")
                    }
                } else {
                    SmallNote("Set up the blinds in Tournament to see when to color up.")
                }
            }
        }
    }

    // MARK: - Stack settings

    /// The old calculator's advanced settings, folded away: a starting stack of your own, stacks to keep
    /// back for rebuys and add-ons, the most colours in a stack, and the stack shape.
    private func settingsCard(_ inputs: Inputs) -> some View {
        ChipCard {
            Button { withAnimation(.easeInOut(duration: 0.2)) { showSettings.toggle() } } label: {
                HStack(spacing: PokerDimens.spacingSmall) {
                    VStack(alignment: .leading, spacing: 4) {
                        PokerEyebrow(text: "Stack settings")
                        Text("Keep back \(inputs.reserveStacks) · up to \(settings.maxColours) colours · \(ChipWords.shapeName(settings.shape).lowercased())")
                            .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 16, weight: .semibold)).foregroundStyle(PokerColors.pokerGold)
                        .rotationEffect(.degrees(showSettings ? 180 : 0))
                }
                .frame(minHeight: PokerDimens.minTouch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(showSettings ? "Hide stack settings" : "Show stack settings")
            if showSettings {
                StackField(stack: inputs.startingStack, tournamentStack: inputs.tournamentStack, own: settings.stackOverride != nil) { stack in
                    store.chipSet.stackOverride = stack.flatMap { $0 > 0 && $0 != inputs.tournamentStack ? $0 : nil }
                }
                VStack(alignment: .leading, spacing: 4) {
                    StepperSetting(label: "Keep back for rebuys and add-ons", value: inputs.reserveStacks, range: ChipSetSettings.reserveRange) {
                        store.chipSet.reserveOverride = $0
                    }
                    SmallNote(settings.reserveOverride == nil
                              ? ChipWords.estimate(inputs.estimate)
                              : "Your own · Tournament setup suggests \(inputs.estimate.stacks)")
                    if settings.reserveOverride != nil {
                        PokerButton(text: "Use Tournament's estimate", variant: .text, small: true) { store.chipSet.reserveOverride = nil }
                    }
                }
                StepperSetting(label: "Most colours in a stack", value: settings.maxColours, range: ChipSetSettings.maxColoursRange) {
                    store.chipSet.maxColours = $0
                }
                shapeOptions
            }
        }
    }

    /// The stack shape, one radio row each, in words rather than curve names.
    private var shapeOptions: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Stack shape").font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
            ForEach(ChipDistributionCurve.allCases, id: \.self) { curve in
                let selected = curve == settings.shape
                Button { store.chipSet.shape = curve } label: {
                    HStack(spacing: PokerDimens.spacingMedium) {
                        Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                            .font(.system(size: 22)).foregroundStyle(selected ? PokerColors.pokerGold : PokerColors.chalk)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ChipWords.shapeName(curve)).font(PokerType.bodyLarge)
                                .foregroundStyle(selected ? PokerColors.pokerGold : PokerColors.cardWhite)
                            Text(ChipWords.shapeDescription(curve)).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, PokerDimens.spacingSmall)
                    .frame(minHeight: PokerDimens.minTouch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
    }
}

// MARK: - Pieces

/// The colour sheet: edits `editing`, or adds a colour when it is nil.
struct ColourEditor: Identifiable {
    let editing: ChipColour?
    var id: String { editing?.rawValue ?? "add" }
}

/// A felt card: one part of the screen.
private struct ChipCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(.horizontal, 14)
            .padding(.vertical, PokerDimens.spacingMedium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }
}

/// An eyebrow on the left and a short note on the right, wrapping under it if it must.
private struct SectionHeader: View {
    let title: String
    let note: String?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: PokerDimens.spacingMedium) {
                PokerEyebrow(text: title).fixedSize()
                Spacer(minLength: 0)
                if let note { Text(note).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk).fixedSize() }
            }
            VStack(alignment: .leading, spacing: 2) {
                PokerEyebrow(text: title)
                if let note { Text(note).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk) }
            }
        }
    }
}

private struct SmallNote: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk).fixedSize(horizontal: false, vertical: true)
    }
}

/// A dark well with a check (all good) or an alert, holding a few lines of text.
private struct NoteBox<Content: View>: View {
    let ok: Bool
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: ok ? "checkmark" : "exclamationmark.circle")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(ok ? PokerColors.live : PokerColors.danger)
                .frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 6) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(PokerDimens.spacingMedium)
        .background(PokerColors.feltDeep, in: RoundedRectangle(cornerRadius: PokerDimens.cornerControl))
    }
}

/// A labelled stepper; the stepper moves under the label when they don't fit side by side.
private struct StepperSetting: View {
    let label: String
    let value: Int
    let range: ClosedRange<Int>
    let onChange: (Int) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PokerDimens.spacingSmall) {
                Text(label).font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite).fixedSize()
                Spacer(minLength: 0)
                PokerStepper(value: value, range: range, label: label, onChange: onChange)
            }
            VStack(alignment: .trailing, spacing: PokerDimens.spacingSmall) {
                Text(label).font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                    .frame(maxWidth: .infinity, alignment: .leading)
                PokerStepper(value: value, range: range, label: label, onChange: onChange)
            }
        }
    }
}

/// The starting stack to plan: the Tournament's, or one you type. A typed stack counts once you stop
/// typing for a moment, or when the field loses focus.
private struct StackField: View {
    let stack: Int
    let tournamentStack: Int
    let own: Bool
    let onCommit: (Int?) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerControl)
        VStack(alignment: .leading, spacing: 4) {
            Text("Starting stack").font(SetupFieldStyle.label).foregroundStyle(PokerColors.chalk)
            TextField("Starting stack", text: $text)
                .font(PokerType.numberAmount).foregroundStyle(PokerColors.cardWhite)
                .keyboardType(.numberPad).focused($focused)
                .padding(.horizontal, PokerDimens.spacingDefault).frame(height: PokerDimens.controlHeight)
                .background(PokerColors.darkGreen, in: shape)
                .overlay(shape.strokeBorder(focused ? PokerColors.pokerGold : PokerColors.feltEdge, lineWidth: focused ? 2 : 1))
                .accessibilityLabel("Starting stack")
            Text(own ? "Your own · Tournament has \(SetupText.chips(tournamentStack))" : "From Tournament setup")
                .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            if own {
                PokerButton(text: "Use Tournament's stack", variant: .text, small: true) { onCommit(nil) }
            }
        }
        .onAppear { text = "\(stack)" }
        .onChange(of: stack) { _, now in if !focused { text = "\(now)" } }
        .onChange(of: text) { _, typed in
            let digits = String(typed.filter(\.isNumber).prefix(9))
            if digits != typed { text = digits }
        }
        .task(id: text) {
            guard focused else { return }
            try? await Task.sleep(for: .milliseconds(800))
            if !Task.isCancelled { commit() }
        }
        .onChange(of: focused) { _, now in
            if !now {
                commit()
                text = "\(stack)"
            }
        }
    }

    private func commit() {
        if let typed = Int(text), typed > 0, typed != stack { onCommit(typed) }
    }
}

/// One player's stack, smallest chip first, as side-on piles: "8 × 25" and "200" under each. With
/// `short`, that colour's column says how many more it needs.
private struct StackPicture: View {
    let stack: PlayerStack
    var short: ChipShortfall?

    /// At most this many discs are drawn; the caption under the pile has the real count.
    private static let maxDiscs = 10
    private static let discHeight: CGFloat = 7
    private static let discStep: CGFloat = 6

    var body: some View {
        let discs = stack.chips.map { min(max($0.count, 1), Self.maxDiscs) }.max() ?? 1
        let pileHeight = Self.discHeight + Self.discStep * CGFloat(discs - 1)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: max(min(stack.chips.count, 5), 1))
        LazyVGrid(columns: columns, spacing: PokerDimens.spacingMedium) {
            ForEach(stack.chips, id: \.colour) { chip in
                let needed = short?.colour == chip.colour ? short?.more : nil
                VStack(spacing: 6) {
                    ChipPile(colour: chip.colour, count: chip.count)
                        .frame(width: 46, height: pileHeight)
                    Text("\(chip.count) × \(ChipWords.short(chip.value))")
                        .font(PokerType.numberM).foregroundStyle(needed != nil ? PokerColors.danger : PokerColors.cardWhite)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(needed.map { "+\($0) more" } ?? SetupText.chips(Int(chip.worth)))
                        .font(PokerType.bodySmall).foregroundStyle(needed != nil ? PokerColors.danger : PokerColors.chalk)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(ChipWords.name(chip.colour)): \(chip.count) × \(SetupText.chips(chip.value))\(needed.map { ", \($0) more needed" } ?? "")")
            }
        }
    }
}

/// A pile of `count` chips seen from the side: striped discs, the bottom one on the felt.
private struct ChipPile: View {
    let colour: ChipColour
    let count: Int

    var body: some View {
        Canvas { context, size in
            let base = PokerChipView.face(colour)
            let stripe = colour == .white ? Color(hex: 0x2E7D9A) : Color(hex: 0xE9E9E9)
            let height: CGFloat = 7, step: CGFloat = 6
            for i in 0..<min(max(count, 0), 10) {
                let top = size.height - height - CGFloat(i) * step
                let disc = CGRect(x: 0, y: top, width: size.width, height: height)
                context.fill(Path(roundedRect: disc.offsetBy(dx: 0, dy: 1), cornerRadius: 3), with: .color(.black.opacity(0.65)))
                context.fill(Path(roundedRect: disc, cornerRadius: 3), with: .color(base))
                // Edge spots: 7 pt of colour, 3 pt of stripe, offset on every other disc
                var spots = context
                spots.clip(to: Path(CGRect(x: 2, y: top, width: size.width - 4, height: height)))
                var x: CGFloat = 7 - (i % 2 == 1 ? 5 : 0)
                while x < size.width {
                    spots.fill(Path(CGRect(x: x, y: top, width: 3, height: height)), with: .color(stripe))
                    x += 10
                }
                context.fill(Path(CGRect(x: 2, y: top, width: size.width - 4, height: 1)), with: .color(.white.opacity(0.25)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Chips → bigger chip, then when, how many are needed, and a check or an alert.
private struct ColorUpRow: View {
    let step: ColorUpStep

    var body: some View {
        let title = if let number = step.breakNumber, let after = step.afterLevel {
            "Break \(number), after Level \(after)"
        } else {
            "Start of Level \(step.fromLevel)"
        }
        let noun = ChipWords.noun(step.into.colour, step.needed)
        let detail = step.spare >= 0
            ? "About \(step.needed) \(noun) needed · \(step.spare)\u{00A0}spare"
            : "About \(step.needed) \(noun) needed · short\u{00A0}\(abs(step.spare))"
        let ok = step.spare >= 0
        HStack(spacing: 10) {
            ZStack(alignment: .leading) {
                ForEach(Array(step.chips.enumerated().reversed()), id: \.offset) { index, chip in
                    PokerChipView(value: chip.value, size: 32, colour: chip.colour).offset(x: CGFloat(index) * 20)
                }
            }
            .frame(width: 32 + 20 * CGFloat(max(step.chips.count - 1, 0)), alignment: .leading)
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(PokerColors.chalk)
            PokerChipView(value: step.into.value, size: 32, colour: step.into.colour)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
                Text(detail).font(PokerType.bodySmall).foregroundStyle(ok ? PokerColors.chalk : PokerColors.danger)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: ok ? "checkmark" : "exclamationmark.circle")
                .font(.system(size: 17, weight: .semibold)).foregroundStyle(ok ? PokerColors.live : PokerColors.danger)
        }
        .frame(minHeight: PokerDimens.minTouch)
        .padding(.vertical, PokerDimens.spacingSmall)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(ChipWords.joinWithAnd(step.chips.map(ChipWords.spoken))) into \(ChipWords.spoken(step.into)). \(detail)")
    }
}

/// The colour sheet: pick the colour, what each chip is worth (a standard set's value to start with) and
/// how many you own. Two colours can't share a value. Editing also offers Remove (with Undo).
private struct ColourSheet: View {
    let inventory: ChipInventory
    let editing: InventoryChip?
    let onSave: (InventoryChip, ChipColour?) -> Void
    let onRemove: (ChipColour) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var colour: ChipColour = .white
    @State private var valueText = ""
    @State private var valueTyped = false
    @State private var countText = ""
    /// The field being typed in: 0 the value, 1 the count.
    @FocusState private var typing: Int?

    var body: some View {
        let choices = ChipColour.allCases.filter { $0 == editing?.colour || inventory[$0] == nil }
        let value = Int(valueText).flatMap { (1...ChipInventory.maxValue).contains($0) ? $0 : nil }
        let count = Int(countText).flatMap { (0...ChipInventory.maxCount).contains($0) ? $0 : nil }
        let taken = inventory.chips.first { $0.colour != editing?.colour && $0.value == value }
        let valueError: String? = value == nil ? "Enter a value from 1 to 1,000,000."
            : taken.map { "\(ChipWords.name($0.colour)) is already worth \(SetupText.chips($0.value))." }
        let countError: String? = count == nil && !countText.isEmpty ? "Enter how many you own, 0 to 9,999." : nil
        let chip = value.flatMap { value in count.map { InventoryChip(colour: colour, value: value, count: $0) } }
        let ready = chip != nil && valueError == nil
        ScrollView {
            VStack(alignment: .leading, spacing: PokerDimens.spacingDefault) {
                Text(editing.map { "Edit \(ChipWords.name($0.colour)) \(SetupText.chips($0.value))" } ?? "Add a colour")
                    .font(PokerType.barlow(30, .semiBold, relativeTo: .title)).foregroundStyle(PokerColors.cardWhite)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Colour").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(PokerDimens.minTouch), spacing: 6), count: 6), alignment: .leading, spacing: 6) {
                        ForEach(choices, id: \.self) { choice in
                            Button {
                                colour = choice
                                if !valueTyped { valueText = "\(choice.standardValue)" }
                            } label: {
                                PokerChipView(value: value ?? choice.standardValue, size: 36, selected: choice == colour, colour: choice)
                                    .frame(width: PokerDimens.minTouch, height: PokerDimens.minTouch)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(ChipWords.name(choice))
                            .accessibilityAddTraits(choice == colour ? [.isSelected] : [])
                        }
                    }
                }
                field("Each chip is worth", text: $valueText, digits: 7, error: valueError, id: 0) { valueTyped = true }
                field("How many you own", text: $countText, digits: 4, error: countError, id: 1) {}
                if let editing {
                    Button { onRemove(editing.colour) } label: {
                        Text("Remove \(ChipWords.name(editing.colour)) \(SetupText.chips(editing.value))")
                            .font(PokerType.labelLarge).foregroundStyle(PokerColors.danger)
                            .frame(maxWidth: .infinity).frame(height: PokerDimens.buttonHeightSmall)
                            .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerControl).strokeBorder(PokerColors.danger, lineWidth: 1))
                            .frame(minHeight: PokerDimens.minTouch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: PokerDimens.spacingSmall) {
                    PokerButton(text: "Cancel", variant: .text, small: true, fullWidth: true) { dismiss() }
                    PokerButton(text: editing == nil ? "Add colour" : "Save", small: true, fullWidth: true) {
                        if let chip, ready { onSave(chip, editing?.colour) }
                    }
                    .disabled(!ready)
                    .opacity(ready ? 1 : 0.4)
                }
            }
            .padding(PokerDimens.gutter)
            .padding(.top, 8)
        }
        .scrollDismissesKeyboard(.interactively)
        .presentationDetents([.large])
        .presentationBackground(PokerColors.feltGreen)
        .presentationDragIndicator(.visible)
        .onAppear {
            colour = editing?.colour ?? choices.first ?? .white
            valueText = "\(editing?.value ?? colour.standardValue)"
            valueTyped = editing != nil
            countText = editing.map { "\($0.count)" } ?? ""
        }
    }

    private func field(_ label: String, text: Binding<String>, digits: Int, error: String?, id: Int, onType: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerControl)
        return VStack(alignment: .leading, spacing: 4) {
            Text(label).font(SetupFieldStyle.label).foregroundStyle(PokerColors.chalk)
            TextField(label, text: text)
                .font(PokerType.numberAmount).foregroundStyle(PokerColors.cardWhite)
                .keyboardType(.numberPad)
                .focused($typing, equals: id)
                .padding(.horizontal, PokerDimens.spacingDefault).frame(height: PokerDimens.controlHeight)
                .background(PokerColors.darkGreen, in: shape)
                .overlay(shape.strokeBorder(error != nil ? PokerColors.danger : typing == id ? PokerColors.pokerGold : PokerColors.feltEdge,
                                            lineWidth: typing == id && error == nil ? 2 : 1))
                .accessibilityLabel(label)
                .onChange(of: text.wrappedValue) { old, typed in
                    let clean = String(typed.filter(\.isNumber).prefix(digits))
                    if clean != typed { text.wrappedValue = clean }
                    // Only what you type counts, not the value the sheet fills in
                    if old != typed, typing == id { onType() }
                }
            if let error { Text(error).font(PokerType.bodySmall).foregroundStyle(PokerColors.danger) }
        }
    }
}

// MARK: - Words

/// Chip set wording (Android's ChipSetWords.kt and the chip set strings).
enum ChipWords {
    /// "Green", "Light blue".
    static func name(_ colour: ChipColour) -> String {
        let word = adjective(colour)
        return word.prefix(1).uppercased() + word.dropFirst()
    }

    /// "green", "light blue": in running text.
    static func adjective(_ colour: ChipColour) -> String { colour == .lightBlue ? "light blue" : colour.rawValue }

    /// "black" for one chip, "blacks" for more.
    static func noun(_ colour: ChipColour, _ count: Int) -> String { count == 1 ? adjective(colour) : "\(adjective(colour))s" }

    /// "green 25s": the chips in running text.
    static func spoken(_ chip: ChipRef) -> String { "\(adjective(chip.colour)) \(SetupText.chips(chip.value))s" }

    /// "Green", "Green and black", "Green, black and purple".
    static func joinWithAnd(_ items: [String]) -> String {
        guard let last = items.last else { return "" }
        return items.count == 1 ? last : "\(items.dropLast().joined(separator: ", ")) and \(last)"
    }

    /// "25", "100", "1K", "2.5K", "1M": as the chips are printed.
    static func short(_ value: Int) -> String {
        if value >= 1_000_000 && value % 1_000_000 == 0 { return "\(value / 1_000_000)M" }
        if value >= 1_000 && value % 1_000 == 0 { return "\(value / 1_000)K" }
        if value >= 1_000 && value % 500 == 0 { return "\(value / 1_000).5K" }
        return SetupText.chips(value)
    }

    /// The stepper asks for one more or one fewer; the set moves to the next or previous multiple of 5
    /// instead (152 goes up to 155 and down to 150).
    static func steppedCount(_ current: Int, _ next: Int) -> Int {
        let stepped = next > current ? (current / 5 + 1) * 5 : ((current - 1) / 5) * 5
        return min(max(stepped, 0), ChipInventory.maxCount)
    }

    /// "Short 27 black 100s for 9 players." (or "for 12 stacks" with a reserve).
    static func shortfall(_ fix: ChipShortfall, players: Int) -> String {
        let chips = "\(adjective(fix.colour)) \(SetupText.chips(fix.value))\(fix.more == 1 ? "" : "s")"
        return "Short \(fix.more) \(chips) for \(fix.stacks) \(fix.stacks == players ? "players" : "stacks")."
    }

    /// Where the stacks kept back come from while they follow the Tournament (PP-091 #3).
    static func estimate(_ estimate: KeptBackEstimate) -> String {
        var parts: [String] = []
        if estimate.rebuyStacks > 0 {
            parts.append(estimate.rebuyCutoff ? "\(estimate.rebuyStacks) for rebuys (about half the players)"
                                              : "\(estimate.rebuyStacks) for rebuys (one each, no cutoff)")
        }
        if estimate.addOnStacks > 0 { parts.append("\(estimate.addOnStacks) for add-ons (one each)") }
        if parts.isEmpty { return "From Tournament setup: no rebuys or add-ons." }
        return estimate.capped
            ? "From Tournament setup: \(joinWithAnd(parts)), \(estimate.stacks) at most."
            : "From Tournament setup: \(joinWithAnd(parts))."
    }

    /// Why no stack can be planned, and what to do about it.
    static func problem(_ plan: StackPlan) -> String {
        switch plan {
        case .noChips: "Add the colours you own to plan stacks."
        case let .noChipForSmallBlind(blind):
            "None of your chips pays the \(SetupText.chips(blind)) small blind. Add a colour worth \(SetupText.chips(blind)), or one that divides it."
        case let .stackSmallerThanSmallestChip(stack, smallest):
            "A \(SetupText.chips(stack)) stack is smaller than one \(SetupText.chips(smallest)) chip. Plan a bigger stack."
        case let .stackNotReachable(stack, unit):
            "\(SetupText.chips(stack)) can't be made from your chips (they are all multiples of \(SetupText.chips(unit))). "
                + "Try \(SetupText.chips(stack - stack % unit)) or \(SetupText.chips(stack - stack % unit + unit))."
        case let .stackTooBig(stack, unit):
            "\(SetupText.chips(stack)) is too big a stack to plan with chips of \(SetupText.chips(unit)). Use bigger chips."
        case .invalidInput(.players, _): "Set the players in Tournament to plan stacks."
        case .invalidInput(.smallBlind, _): "Set the smallest chip in Tournament to plan stacks."
        case .invalidInput: "Set a starting stack to plan."
        case .ready, .short: ""
        }
    }

    static func shapeName(_ curve: ChipDistributionCurve) -> String {
        switch curve {
        case .linearSteep: "More small chips"
        case .linearModerate: "Gentle slope"
        case .bellCurve: "Mostly middle chips"
        case .positiveLinear: "More big chips"
        case .exponentialDecay: "Lots of small chips"
        }
    }

    static func shapeDescription(_ curve: ChipDistributionCurve) -> String {
        switch curve {
        case .linearSteep: "Counts fall from the smallest chip up. The classic tournament stack."
        case .linearModerate: "Counts fall gently, so a few more big chips."
        case .bellCurve: "Most chips in the middle values."
        case .positiveLinear: "Counts rise with value, for deep stacks and late starts."
        case .exponentialDecay: "Plenty of small chips for change, as in a cash game."
        }
    }
}
