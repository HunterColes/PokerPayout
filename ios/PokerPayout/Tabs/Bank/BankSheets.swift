import Foundation
import PokerPayoutKit
import SwiftUI

/// "Theo is out" (S5b): who knocked them out, the players still in first, then those already out, or
/// nobody (the bounty goes to the champion). Applies at once; Undo takes it back.
struct KnockoutSheet: View {
    let state: BankState
    let playerId: Int
    let onKnockOut: (Int?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Int?

    var body: some View {
        let name = state.record.name(playerId)
        let place = state.playing.count
        let bounty = state.setup.bountyCents
        let mode = state.setup.money.bountyMode
        ScrollView {
            VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                HStack(alignment: .center) {
                    Text("\(name) is out").font(PokerType.barlow(34, .semiBold, relativeTo: .largeTitle)).foregroundStyle(PokerColors.cardWhite)
                    Spacer()
                    Pill(text: "\(ordinalOf(place)) place", tone: .danger)
                }
                Text(note(name: name, bounty: bounty, mode: mode))
                    .font(PokerType.bodyMedium)
                    .foregroundStyle(PokerColors.chalk)
                PokerEyebrow(text: "Knocked out by")
                grid(state.playing.filter { $0.id != playerId })
                let out = state.out.filter { $0.id != playerId }.reversed()
                if !out.isEmpty {
                    PokerEyebrow(text: "Already out")
                    grid(Array(out))
                }
                choice(label: bounty > 0 ? (mode == .mystery ? "Nobody · envelope stays for the champion" : "Nobody · bounty to the champion") : "Nobody",
                       selected: picked == nil, systemImage: "person.fill") { picked = nil }
            }
            .padding(PokerDimens.gutter)
            .padding(.top, 8)
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: PokerDimens.spacingMedium) {
                PokerButton(text: "Cancel", variant: .text, fullWidth: true) { dismiss() }
                PokerButton(text: "Knock out \(name)", fullWidth: true) { onKnockOut(picked) }
            }
            .padding(.horizontal, PokerDimens.gutter)
            .padding(.vertical, 10)
            .background(PokerColors.feltGreen)
        }
        .presentationDetents([.large])
    }

    private func note(name: String, bounty: Int64, mode: BountyMode) -> String {
        guard bounty > 0 else { return "Who knocked \(name) out?" }
        switch mode {
        case .standard: return "\(name)'s \(SetupText.money(bounty)) bounty goes to whoever knocked \(name) out."
        case .progressive:
            let head = state.settlement.forPlayer(playerId)?.headBountyCents ?? bounty
            return "\(name)'s bounty is \(SetupText.money(head)): half to whoever knocked \(name) out, half onto their own bounty."
        case .mystery:
            let left = state.settlement.envelopesLeft.count
            return "Whoever knocked \(name) out draws one of the \(left) \(left == 1 ? "envelope" : "envelopes") left."
        }
    }

    private func grid(_ rows: [BankState.Row]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: PokerDimens.spacingMedium), GridItem(.flexible())], spacing: PokerDimens.spacingMedium) {
            ForEach(rows) { row in
                choice(label: row.name, selected: picked == row.id, knockouts: row.knockouts) { picked = row.id }
            }
        }
    }

    private func choice(label: String, selected: Bool, knockouts: Int = 0, systemImage: String? = nil, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerControl)
        return Button(action: action) {
            HStack(spacing: 8) {
                if selected { Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)) }
                if let systemImage, !selected { Image(systemName: systemImage).foregroundStyle(PokerColors.chalk) }
                Text(label).font(PokerType.bodyLarge).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if knockouts > 0 {
                    Label("\(knockouts)", systemImage: "xmark.seal.fill")
                        .font(PokerType.numberS)
                        .foregroundStyle(PokerColors.pokerGold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(PokerColors.feltDeep, in: Capsule())
                }
            }
            .foregroundStyle(selected ? PokerColors.pokerGold : PokerColors.cardWhite)
            .padding(.horizontal, PokerDimens.spacingDefault)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(PokerColors.darkGreen, in: shape)
            .overlay(shape.strokeBorder(selected ? PokerColors.pokerGold : PokerColors.feltEdge, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// "Pay Dana" (S5c): the place and its prize, the knockouts, the champion's own bounty and the unclaimed
/// ones, what to hand over, and how the night went for them.
struct PaySheet: View {
    @Environment(BankModel.self) private var bank
    let state: BankState
    let playerId: Int
    let onDone: () -> Void

    var body: some View {
        let name = state.record.name(playerId)
        let owed = state.settlement.forPlayer(playerId)
        let paid = state.record.entry(playerId).paidOut
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
            Text("Pay \(name)").font(PokerType.barlow(34, .semiBold, relativeTo: .largeTitle)).foregroundStyle(PokerColors.cardWhite)
            if let owed {
                VStack(spacing: 0) {
                    line(owed.place.map { $0 == 1 ? "Champion" : "\(ordinalOf($0)) place" } ?? "Still playing", owed.prizeCents)
                    if owed.knockouts > 0 { line("Knockouts · \(owed.knockouts)", owed.knockoutBountyCents) }
                    if owed.kingsBountyCents > 0 { line("King's Bounty · own bounty back", owed.kingsBountyCents) }
                    if owed.unclaimedBountyCents > 0 { line("Unclaimed bounties", owed.unclaimedBountyCents) }
                    PokerDivider()
                    HStack {
                        PokerEyebrow(text: "Hand over")
                        Spacer()
                        Text(SetupText.money(owed.winningsCents)).font(PokerType.numberL).foregroundStyle(PokerColors.pokerGold)
                    }
                    .padding(.top, 10)
                }
                Text(netLine(owed)).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                if owed.winningsCents <= 0 {
                    Text(state.settlement.isComplete ? "Nothing to hand over." : "Nothing to hand over yet.")
                        .font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                } else if paid {
                    PokerButton(text: "Mark not paid", variant: .text, fullWidth: true) { bank.setPaid(playerId, false); onDone() }
                } else {
                    PokerButton(text: "Mark paid · \(SetupText.money(owed.winningsCents))", systemImage: "checkmark", fullWidth: true) {
                        bank.setPaid(playerId, true)
                        onDone()
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(PokerDimens.gutter)
        .padding(.top, 8)
        .presentationDetents([.medium])
    }

    private func line(_ label: String, _ cents: Int64) -> some View {
        HStack {
            Text(label).font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
            Spacer()
            Text(SetupText.money(cents)).font(PokerType.numberM).foregroundStyle(PokerColors.cardWhite)
        }
        .padding(.vertical, 8)
    }

    private func netLine(_ owed: PlayerSettlement) -> String {
        let net = owed.netCents
        let paidIn = "\(state.record.name(playerId)) paid in \(SetupText.money(owed.costCents))."
        if net > 0 { return "\(paidIn) Up \(SetupText.money(net)) for the night." }
        if net < 0 { return "\(paidIn) Down \(SetupText.money(-net)) for the night." }
        return "\(paidIn) Even for the night."
    }
}

/// Hold Rebuy or Add-on: the count, adding at today's price, removing the newest first.
struct CountSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(BankModel.self) private var bank
    let playerId: Int
    let kind: BankModel.Purchase
    let onDone: () -> Void
    @State private var count = 0

    var body: some View {
        let entry = store.bank.entry(playerId)
        let recorded = kind == .rebuy ? entry.rebuyPricesCents : entry.addOnPricesCents
        let open = bank.window(kind).isOpen && bank.price(kind) > 0
        let word = kind == .rebuy ? "Rebuys" : "Add-ons"
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
            Text("\(bank.name(playerId)) · \(word.lowercased())").font(PokerType.barlow(30, .semiBold, relativeTo: .title)).foregroundStyle(PokerColors.cardWhite)
            Text(open ? "\(SetupText.money(bank.price(kind))) each from now. Ones already recorded keep their price."
                 : "\(word) are closed. You can still remove one recorded by mistake.")
                .font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
            HStack {
                Text(word).font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                Spacer()
                PokerStepper(value: count, range: 0...(open ? 20 : recorded.count), label: word) { count = $0 }
            }
            PokerButton(text: "Save", fullWidth: true) {
                bank.setCount(playerId, kind, count)
                onDone()
            }
        }
        .padding(PokerDimens.gutter)
        .padding(.top, 8)
        .onAppear { count = recorded.count }
        .presentationDetents([.height(300)])
    }
}

/// The fewest payments that square everyone (S5e), each ticked off when paid, and Share as text.
struct SettleUpSheet: View {
    @Environment(BankModel.self) private var bank
    let state: BankState
    let onDone: () -> Void

    var body: some View {
        let transfers = state.settleUp?.transfers ?? []
        let ticks = Set(state.record.settlePaid)
        ScrollView {
            VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                Text("Settle up").font(PokerType.barlow(34, .semiBold, relativeTo: .largeTitle)).foregroundStyle(PokerColors.cardWhite)
                Text("The fewest payments that square everyone, counting what the bank has taken in and paid out.")
                    .font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                if !state.settlement.pool.rake.isNone {
                    Text("The bank keeps the \(state.settlement.pool.rake.label) house rake, \(SetupText.money(state.settlement.pool.rakeCents)), for the host.")
                        .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                }
                if transfers.isEmpty {
                    Text("Everyone is square: nobody owes anybody.").font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
                } else {
                    HStack {
                        PokerEyebrow(text: "\(transfers.count) \(transfers.count == 1 ? "payment" : "payments")")
                        Spacer()
                        Text("Tick each one when paid").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                    }
                    ForEach(Array(transfers.enumerated()), id: \.offset) { index, transfer in
                        if index > 0 { PokerDivider() }
                        let paid = ticks.contains(SettleTick(transfer))
                        Button { bank.setSettlePaid(transfer, !paid, all: transfers) } label: {
                            HStack {
                                (Text(party(transfer.fromId, first: true)).foregroundStyle(PokerColors.cardWhite)
                                 + Text(" pays ").foregroundStyle(PokerColors.chalk)
                                 + Text(party(transfer.toId, first: false)).foregroundStyle(PokerColors.cardWhite))
                                    .font(.system(size: 17, weight: .medium))
                                Spacer()
                                Text(SetupText.money(transfer.amountCents)).font(PokerType.numberL).foregroundStyle(PokerColors.cardWhite)
                                Image(systemName: paid ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 26))
                                    .foregroundStyle(paid ? PokerColors.pokerGold : PokerColors.feltEdge)
                                    .padding(.leading, 12)
                            }
                            .frame(minHeight: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(paid ? .isSelected : [])
                    }
                }
                HStack(spacing: PokerDimens.spacingMedium) {
                    PokerButton(text: "Close", variant: .text, fullWidth: true, action: onDone)
                    ShareLink(item: shareText(transfers, ticks)) {
                        Label("Share as text", systemImage: "square.and.arrow.up")
                            .font(PokerType.labelLarge)
                            .foregroundStyle(PokerColors.pokerGold)
                            .frame(maxWidth: .infinity, minHeight: PokerDimens.buttonHeight)
                            .background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerButton))
                            .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerButton).strokeBorder(PokerColors.feltEdge, lineWidth: 1))
                    }
                }
            }
            .padding(PokerDimens.gutter)
            .padding(.top, 8)
        }
        .presentationDetents([.large])
    }

    private func party(_ id: Int, first: Bool) -> String {
        id == SettleUp.bankId ? (first ? "The bank" : "the bank") : state.record.name(id)
    }

    private func shareText(_ transfers: [Transfer], _ ticks: Set<SettleTick>) -> String {
        var lines = ["Poker night: settle up"]
        for transfer in transfers {
            let line = "\(party(transfer.fromId, first: true)) pays \(party(transfer.toId, first: false)) \(SetupText.money(transfer.amountCents))"
            lines.append(ticks.contains(SettleTick(transfer)) ? "\(line) (paid)" : line)
        }
        if state.settlement.pool.foodCents > 0 { lines.append("Food \(SetupText.money(state.settlement.pool.foodCents)), kept by the bank.") }
        return lines.joined(separator: "\n")
    }
}

/// Where the money in the box comes from and where it goes.
struct BreakdownSheet: View {
    let state: BankState

    var body: some View {
        let pool = state.settlement.pool
        VStack(alignment: .leading, spacing: 0) {
            Text("Breakdown").font(PokerType.barlow(34, .semiBold, relativeTo: .largeTitle)).foregroundStyle(PokerColors.cardWhite)
                .padding(.bottom, PokerDimens.spacingMedium)
            line("Buy-ins", pool.buyInCents)
            if pool.rebuyCents > 0 { line("Rebuys", pool.rebuyCents) }
            if pool.addOnCents > 0 { line("Add-ons", pool.addOnCents) }
            if pool.rakeCents > 0 { line("House rake (\(pool.rake.label))", -pool.rakeCents) }
            line("Prize pool", pool.prizePoolCents, strong: true)
            if pool.bountyCents > 0 { line("Bounties", pool.bountyCents) }
            if pool.foodCents > 0 { line("Food", pool.foodCents) }
            PokerDivider().padding(.vertical, 6)
            line("Taken in", pool.totalCents, strong: true)
            Spacer(minLength: 0)
        }
        .padding(PokerDimens.gutter)
        .padding(.top, 8)
        .presentationDetents([.medium])
    }

    private func line(_ label: String, _ cents: Int64, strong: Bool = false) -> some View {
        HStack {
            Text(label).font(strong ? PokerType.titleMedium : PokerType.bodyMedium)
                .foregroundStyle(strong ? PokerColors.cardWhite : PokerColors.chalk)
            Spacer()
            Text(cents < 0 ? "−\(SetupText.money(-cents))" : SetupText.money(cents))
                .font(strong ? PokerType.numberL : PokerType.numberM)
                .foregroundStyle(strong ? PokerColors.pokerGold : PokerColors.cardWhite)
        }
        .padding(.vertical, 6)
    }
}

/// Late entry (S27): a player who arrives late joins at today's price, or a player who is out buys back in.
struct LateEntrySheet: View {
    @Environment(AppStore.self) private var store
    @Environment(BankModel.self) private var bank
    let onDone: () -> Void
    @State private var name = ""

    var body: some View {
        let money = store.setup.money
        let entry = money.entryCents
        let window = PurchaseWindow.lateEntries(cutoffLevel: store.setup.lateEntryUntilLevel, clock: bank.clockStatus)
        ScrollView {
            VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                Text("Late entry").font(PokerType.barlow(34, .semiBold, relativeTo: .largeTitle)).foregroundStyle(PokerColors.cardWhite)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(SetupText.money(entry)) to sit down · \(SetupText.chips(store.setup.clockInput.startingStack)) chips")
                        .font(.system(size: 18)).foregroundStyle(PokerColors.cardWhite)
                    if case let .openUntilLevel(level) = window {
                        Text("Open until the end of level \(level).").font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                    } else {
                        Text("Open all night.").font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                    }
                }
                NoteField(label: "Name", placeholder: "Player \(store.bank.entries(playerCount: store.setup.playerCount).count + 1)",
                          text: name, maxLength: PlayerNames.maxLength) { name = $0 }
                HStack(spacing: PokerDimens.spacingMedium) {
                    PokerButton(text: "Cancel", variant: .text, fullWidth: true, action: onDone)
                    PokerButton(text: "Add · \(SetupText.money(entry)) paid", fullWidth: true) {
                        bank.addLateEntry(name)
                        onDone()
                    }
                }
                let candidates = bank.reEntryCandidates
                if !candidates.isEmpty {
                    PokerEyebrow(text: "Or re-enter a player who is out").padding(.top, 8)
                    ForEach(candidates) { candidate in
                        Button {
                            bank.reEnter(candidate.id)
                            onDone()
                        } label: {
                            HStack(spacing: PokerDimens.spacingMedium) {
                                Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(PokerColors.pokerGold)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(candidate.name).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                                    if let place = candidate.place {
                                        Text("Out in \(ordinalOf(place))").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                                    }
                                }
                                Spacer()
                            }
                            .padding(.horizontal, PokerDimens.spacingDefault)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerControl))
                            .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerControl).strokeBorder(PokerColors.feltEdge, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Re-enter \(candidate.name)")
                    }
                }
            }
            .padding(PokerDimens.gutter)
            .padding(.top, 8)
        }
        .presentationDetents([.medium, .large])
    }
}

/// Tonight's players (S26, PP-110): everyone the host has played with, regulars first. Tap a name to
/// seat them, or again to free the seat; Add seats a new name and remembers it.
struct RegularsSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(BankModel.self) private var bank
    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""

    var body: some View {
        let seats = store.bank.entries(playerCount: store.setup.playerCount).count
        let named = bank.namedSeats
        let typedKey = Season.key(typed)
        let roster = bank.roster.filter { typedKey.isEmpty || $0.key.contains(typedKey) }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    Text(named < seats
                         ? "\(named) of \(seats) \(seats == 1 ? "seat" : "seats") named. Tap a name to seat them, or again to free the seat."
                         : "All \(seats) \(seats == 1 ? "seat" : "seats") named. Picking another adds a seat.")
                        .font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                    HStack(alignment: .bottom, spacing: PokerDimens.spacingMedium) {
                        NoteField(label: "Add a name", placeholder: "", text: typed, maxLength: PlayerNames.maxLength) { typed = $0 }
                        Button {
                            bank.addRegular(typed)
                            hideKeyboard()
                            typed = ""
                        } label: {
                            Label("Add", systemImage: "person.badge.plus")
                                .font(PokerType.labelLarge)
                                .foregroundStyle(PlayerNames.isPlaceholder(typed) ? PokerColors.chalkDim : PokerColors.pokerGold)
                                .padding(.horizontal, 16)
                                .frame(height: PokerDimens.controlHeight)
                                .background(PokerColors.feltDeep, in: RoundedRectangle(cornerRadius: PokerDimens.cornerControl))
                        }
                        .buttonStyle(.plain)
                        .disabled(PlayerNames.isPlaceholder(typed))
                    }
                    if bank.roster.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("No regulars yet").font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                            Text("Names you type in the Bank and the players of saved nights show up here.")
                                .font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                        }
                        .padding(.top, 8)
                    } else {
                        HStack(spacing: 8) {
                            PokerEyebrow(text: "Regulars")
                            Text("most nights lately first").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                        }
                        if roster.isEmpty {
                            Text("Nobody called “\(typed)” yet. Add seats them.").font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                        }
                        ForEach(Array(roster.enumerated()), id: \.element.key) { index, regular in
                            if index > 0 { PokerDivider() }
                            let seated = bank.seat(of: regular.name) != nil
                            Button { bank.toggleRegular(regular.name) } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(regular.name).font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                                        Text(detail(regular)).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                                    }
                                    Spacer()
                                    Image(systemName: seated ? "checkmark.square.fill" : "square")
                                        .font(.system(size: 26))
                                        .foregroundStyle(seated ? PokerColors.pokerGold : PokerColors.feltEdge)
                                }
                                .frame(minHeight: 52)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(seated ? .isSelected : [])
                        }
                    }
                }
                .padding(PokerDimens.gutter)
            }
            .background(PokerColors.feltGreen)
            .navigationTitle("Tonight's players")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationBackground(PokerColors.feltGreen)
        .presentationDetents([.large])
    }

    /// "5 nights · last Oct 2, 2026", or "No saved night yet".
    private func detail(_ regular: Regular) -> String {
        guard regular.nights > 0, let last = regular.lastPlayed else { return "No saved night yet" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.date(from: DateComponents(year: last.year, month: last.month, day: last.day)) ?? Date()
        return "\(regular.nights) \(regular.nights == 1 ? "night" : "nights") · last \(date.formatted(date: .abbreviated, time: .omitted))"
    }
}
