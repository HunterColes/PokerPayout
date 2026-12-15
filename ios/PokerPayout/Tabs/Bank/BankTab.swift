import PokerPayoutKit
import SwiftUI

/// The Bank tab (S5), ported from bank-feature's BankContent.kt, BankRow.kt, BankStatusCell.kt and its
/// sheets: what has been collected and paid out, then one row per player with Buy-in, Rebuy, Add-on, Out
/// and Paid, the players still in first and those out after them in the order they went. Tap a name to
/// rename; hold Rebuy or Add-on for the count. The knockout sheet credits a knockout; Paid opens what a
/// player is owed; Settle up lists the fewest payments once there is a champion.
struct BankTab: View {
    @Environment(AppStore.self) private var store
    @Environment(BankModel.self) private var bank
    @State private var sheet: BankSheet?
    @State private var renaming: Int?
    @State private var newName = ""
    @State private var confirmReset = false
    /// A knockout picked in the sheet, recorded once the sheet has gone, so its envelope can open
    @State private var pendingKnockout: (id: Int, by: Int?)?

    var body: some View {
        let state = BankState(setup: store.setup, record: store.bank, settlement: store.settlement(), bank: bank)
        VStack(spacing: 0) {
            PokerTopBar(title: "Bank", subtitle: state.subtitle) {
                PokerIconButton(systemImage: "person.2.fill", label: "Tonight's players") { sheet = .regulars }
                BellButton { sheet = .sound }
                PokerIconButton(systemImage: "arrow.uturn.backward", label: bank.lastAction.map { "Undo: \($0)" } ?? "Nothing to undo",
                                tint: PokerColors.pokerGold, enabled: bank.canUndo) { bank.undo() }
                Menu {
                    Button("Reset the Bank…", systemImage: "arrow.counterclockwise", role: .destructive) { confirmReset = true }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(PokerColors.chalk)
                        .frame(width: PokerDimens.minTouch, height: PokerDimens.minTouch)
                }
                .accessibilityLabel("More options")
            }
            ScrollView {
                VStack(spacing: PokerDimens.spacingMedium) {
                    MoneyHeader(state: state, sheet: $sheet)
                    if let up = state.settleUp, !up.isSquare {
                        PokerButton(text: "Settle up · \(up.transfers.count) \(up.transfers.count == 1 ? "payment" : "payments")",
                                    systemImage: "arrow.left.arrow.right", fullWidth: true) { sheet = .settleUp }
                    }
                    PlayersCard(state: state, sheet: $sheet) { id in
                        renaming = id
                        newName = store.bank.entry(id).name
                    }
                    if bank.canTakeLateEntry {
                        PokerButton(text: "Late entry", systemImage: "person.badge.plus", variant: .text, fullWidth: true) { sheet = .lateEntry }
                    }
                }
                .padding(.horizontal, PokerDimens.gutter)
                .padding(.bottom, PokerDimens.spacingDefault)
            }
        }
        .background(PokerColors.pokerBlack)
        .sheet(item: $sheet, onDismiss: {
            if let knockout = pendingKnockout {
                pendingKnockout = nil
                bank.knockOut(knockout.id, by: knockout.by)
            }
        }) { sheet in
            Group {
                switch sheet {
                case let .knockout(id):
                    KnockoutSheet(state: state, playerId: id) { eliminator in
                        pendingKnockout = (id, eliminator)
                        self.sheet = nil
                    }
                case let .pay(id): PaySheet(state: state, playerId: id) { self.sheet = nil }
                case let .count(id, kind): CountSheet(playerId: id, kind: kind) { self.sheet = nil }
                case .settleUp: SettleUpSheet(state: state) { self.sheet = nil }
                case .breakdown: BreakdownSheet(state: state)
                case .structure: PayoutStructureSheet()
                case .lateEntry: LateEntrySheet { self.sheet = nil }
                case .regulars: RegularsSheet()
                case .sound: SoundSettingsSheet()
                }
            }
            .presentationBackground(PokerColors.feltGreen)
            .presentationDragIndicator(.visible)
        }
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Player \(renaming ?? 0)", text: $newName)
            Button("Save") { if let id = renaming { bank.rename(id, newName) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("A blank name goes back to \"Player \(renaming ?? 0)\".")
        }
        .alert("Reset the Bank?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { bank.reset() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Buy-ins, rebuys, add-ons, knockouts and payouts are cleared. The names stay. Undo brings it all back.")
        }
    }
}

enum BankSheet: Identifiable, Hashable {
    case knockout(Int), pay(Int), count(Int, BankModel.Purchase), settleUp, breakdown, structure, lateEntry, regulars, sound

    var id: String {
        switch self {
        case let .knockout(id): "ko\(id)"
        case let .pay(id): "pay\(id)"
        case let .count(id, kind): "count\(id)\(kind)"
        case .settleUp: "settle"
        case .breakdown: "breakdown"
        case .structure: "structure"
        case .lateEntry: "late"
        case .regulars: "regulars"
        case .sound: "sound"
        }
    }
}

/// What the Bank shows, worked out from the record and one settlement of it.
struct BankState {
    struct Row: Identifiable {
        var id: Int
        var name: String
        var knockouts: Int
        var boughtIn: Bool
        var rebuys: Int
        var addOns: Int
        var place: Int?
        var owedCents: Int64
        var paidOut: Bool
    }

    let setup: TournamentSetup
    let record: BankRecord
    let settlement: Settlement
    let rows: [Row]
    let rebuyWindow: PurchaseWindow
    let addOnWindow: PurchaseWindow
    let settleUp: SettleUp?

    @MainActor
    init(setup: TournamentSetup, record: BankRecord, settlement: Settlement, bank: BankModel) {
        self.setup = setup
        self.record = record
        self.settlement = settlement
        rows = record.entries(playerCount: setup.playerCount).map { entry in
            let owed = settlement.forPlayer(entry.id)
            return Row(
                id: entry.id, name: record.name(entry.id), knockouts: owed?.knockouts ?? 0, boughtIn: entry.boughtIn,
                rebuys: entry.rebuyPricesCents.count, addOns: entry.addOnPricesCents.count,
                place: record.eliminationOrder.contains(entry.id) || settlement.championId == entry.id ? settlement.standings.placeOf(entry.id) : nil,
                owedCents: owed?.winningsCents ?? 0, paidOut: entry.paidOut
            )
        }
        rebuyWindow = bank.window(.rebuy)
        addOnWindow = bank.window(.addOn)
        settleUp = SettleUp.of(settlement, players: record.entries(playerCount: setup.playerCount).map(\.player), money: setup.money)
    }

    var playing: [Row] { rows.filter { $0.place == nil } }
    /// The players out, the latest out first; the champion on top once there is one.
    var out: [Row] { rows.filter { $0.place != nil }.sorted { ($0.place ?? 0) < ($1.place ?? 0) } }
    var allBoughtIn: Bool { rows.allSatisfy(\.boughtIn) }
    var paidOutCents: Int64 { settlement.paidOutCents }

    /// "9 players · $450 to collect", "7 of 9 left · $540 collected", "Finished · Dana wins · all paid".
    var subtitle: String {
        let total = rows.count
        if let champion = settlement.championId {
            let unpaid = settlement.players.filter { !$0.paidOut && $0.winningsCents > 0 }.reduce(0) { $0 + $1.winningsCents }
            return unpaid > 0 ? "Finished · \(record.name(champion)) wins · \(SetupText.money(unpaid)) still to pay"
                : "Finished · \(record.name(champion)) wins · all paid"
        }
        if record.eliminationOrder.isEmpty && settlement.paidInCents == 0 {
            let toCollect = settlement.pool.totalCents
            return "\(total) \(total == 1 ? "player" : "players") · \(SetupText.money(toCollect)) to collect"
        }
        return "\(playing.count) of \(total) left · \(SetupText.money(settlement.paidInCents)) collected"
    }
}

/// Collected (with a tick once everyone has bought in) and Paid out, then Breakdown and Structure.
private struct MoneyHeader: View {
    @Environment(AppStore.self) private var store
    let state: BankState
    @Binding var sheet: BankSheet?

    var body: some View {
        let expected = state.settlement.paidInCents + state.rows.filter { !$0.boughtIn }.reduce(0) { total, row in
            total + (state.record.entry(row.id).player.entry(state.setup.money).totalCents)
        }
        VStack(spacing: PokerDimens.spacingMedium) {
            HStack(spacing: PokerDimens.spacingMedium) {
                tile(bar: expected > 0 ? Double(state.settlement.paidInCents) / Double(expected) : 0) {
                    HStack(spacing: 4) {
                        Text("Collected").font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                        if state.allBoughtIn { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(PokerColors.live) }
                    }
                    Text(SetupText.money(state.settlement.paidInCents)).font(PokerType.numberL).foregroundStyle(PokerColors.cardWhite)
                }
                tile(bar: state.settlement.pool.payableCents > 0 ? Double(state.paidOutCents) / Double(state.settlement.pool.payableCents) : 0) {
                    Text("Paid out").font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(SetupText.money(state.paidOutCents)).font(PokerType.numberL).foregroundStyle(PokerColors.cardWhite)
                        Text("of \(SetupText.money(state.settlement.pool.payableCents))").font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                }
            }
            HStack(spacing: PokerDimens.spacingMedium) {
                outlined("Breakdown", "info.circle.fill") { sheet = .breakdown }
                outlined("Structure", "list.number") { sheet = .structure }
            }
        }
        .padding(PokerDimens.spacingDefault)
        .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }

    private func tile<Content: View>(bar: Double, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PokerDimens.spacingDefault)
            .padding(.vertical, 10)
            .background(PokerColors.feltDeep)
            .overlay(alignment: .bottom) {
                GeometryReader { geometry in
                    Rectangle().fill(PokerColors.pokerGold).frame(width: geometry.size.width * min(max(bar, 0), 1))
                }
                .frame(height: 4)
            }
            .clipShape(RoundedRectangle(cornerRadius: PokerDimens.cornerControl))
            .accessibilityElement(children: .combine)
    }

    private func outlined(_ text: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(text, systemImage: icon)
                .font(PokerType.labelLarge)
                .foregroundStyle(PokerColors.pokerGold)
                .frame(maxWidth: .infinity, minHeight: PokerDimens.minTouch + 4)
                .background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerControl))
                .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerControl).strokeBorder(PokerColors.feltEdge, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// The column heads, then the Playing and Out sections.
private struct PlayersCard: View {
    let state: BankState
    @Binding var sheet: BankSheet?
    let onRename: (Int) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("PLAYER").font(PokerType.eyebrow).tracking(PokerType.eyebrowTracking).foregroundStyle(PokerColors.chalk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                head("Buy-in", "banknote", locked: false)
                head("Rebuy", "arrow.triangle.2.circlepath", locked: !state.rebuyWindow.isOpen && state.setup.rebuyCents > 0)
                head("Add-on", "plus", locked: !state.addOnWindow.isOpen && state.setup.addOnCents > 0)
                head("Out", "rectangle.portrait.and.arrow.right", locked: false)
                head("Paid", "checkmark.rectangle", locked: false)
            }
            .padding(.horizontal, PokerDimens.spacingDefault)
            .padding(.vertical, PokerDimens.spacingMedium)
            .background(PokerColors.feltDeep.opacity(0.4))
            PokerDivider()
            if !state.playing.isEmpty {
                section("Playing · \(state.playing.count)", hint: "tap a name to rename")
                ForEach(Array(state.playing.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { PokerDivider() }
                    PlayerRow(row: row, state: state, sheet: $sheet, onRename: onRename)
                }
            }
            if !state.out.isEmpty {
                if !state.playing.isEmpty { PokerDivider() }
                section(state.settlement.championId != nil ? "Finished" : "Out · \(state.out.count)", hint: nil)
                ForEach(Array(state.out.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { PokerDivider() }
                    PlayerRow(row: row, state: state, sheet: $sheet, onRename: onRename)
                }
            }
        }
        .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
        .clipShape(RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }

    private func head(_ title: String, _ icon: String, locked: Bool) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .overlay(alignment: .bottomTrailing) {
                    if locked { Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(PokerColors.pokerGold).offset(x: 8, y: 3) }
                }
            Text(title.uppercased()).font(PokerType.barlow(12, relativeTo: .caption2)).tracking(0.6)
        }
        .foregroundStyle(locked ? PokerColors.chalk : PokerColors.cardWhite)
        .frame(width: BankCell.width)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(locked ? "\(title), closed" : title)
    }

    private func section(_ title: String, hint: String?) -> some View {
        HStack {
            PokerEyebrow(text: title)
            Spacer()
            if let hint { Text(hint).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk) }
        }
        .padding(.horizontal, PokerDimens.spacingDefault)
        .padding(.top, PokerDimens.spacingMedium)
        .padding(.bottom, 4)
    }
}

/// One player: the name (and knockouts), then a cell per column.
private struct PlayerRow: View {
    @Environment(BankModel.self) private var bank
    let row: BankState.Row
    let state: BankState
    @Binding var sheet: BankSheet?
    let onRename: (Int) -> Void

    var body: some View {
        let out = row.place != nil
        let champion = state.settlement.championId == row.id
        HStack(spacing: 0) {
            Button { onRename(row.id) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name).font(PokerType.titleMedium).foregroundStyle(out && !champion ? PokerColors.chalk : PokerColors.cardWhite)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    if row.knockouts > 0 {
                        Label("\(row.knockouts) KO", systemImage: "xmark.seal.fill")
                            .font(PokerType.bodySmall)
                            .foregroundStyle(PokerColors.chalk)
                            .labelStyle(KnockoutLabel())
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Renames")
            BankCell(label: "\(row.name), buy-in", icon: "banknote", status: row.boughtIn ? .done(1) : .open) {
                bank.toggleBuyIn(row.id)
            }
            purchaseCell(.rebuy, count: row.rebuys, out: out)
            purchaseCell(.addOn, count: row.addOns, out: out)
            if let place = row.place {
                BankCell(label: "\(row.name), \(ordinalOf(place)), bring back", icon: "", status: champion ? .champion : .place(place)) {
                    if !champion { bank.bringBack(row.id) }
                }
            } else {
                BankCell(label: "\(row.name), knock out", icon: "rectangle.portrait.and.arrow.right",
                         status: state.playing.count > 1 ? .open : .muted) {
                    if state.playing.count > 1 { sheet = .knockout(row.id) }
                }
            }
            BankCell(label: "\(row.name), paid", icon: "checkmark.rectangle",
                     status: row.paidOut ? .paid : row.owedCents > 0 ? .owed(row.owedCents) : .muted) {
                sheet = .pay(row.id)
            }
        }
        .padding(.horizontal, PokerDimens.spacingDefault)
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func purchaseCell(_ kind: BankModel.Purchase, count: Int, out: Bool) -> some View {
        let window = kind == .rebuy ? state.rebuyWindow : state.addOnWindow
        let price = kind == .rebuy ? state.setup.rebuyCents : state.setup.addOnCents
        let icon = kind == .rebuy ? "arrow.triangle.2.circlepath" : "plus"
        let status: BankCell.Status = count > 0 ? .done(count) : (price > 0 && window.isOpen && !out) ? .open : .closed
        BankCell(label: "\(row.name), \(kind == .rebuy ? "rebuys" : "add-ons") \(count)", icon: icon, status: status) {
            if price > 0 && window.isOpen && !out { bank.addPurchase(row.id, kind) }
        }
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in
            if price > 0 || count > 0 { sheet = .count(row.id, kind) }
        })
    }

    private struct KnockoutLabel: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 4) {
                configuration.icon.foregroundStyle(PokerColors.pokerGold).font(.system(size: 11))
                configuration.title
            }
        }
    }
}

/// One status cell (Android's BankStatusCell): a dashed ring (open), solid gold (done, with a count
/// from 2), a dot (closed, none taken), the place once out, what is owed, or a green tick once paid.
struct BankCell: View {
    enum Status: Equatable {
        case open, muted, closed, done(Int), place(Int), champion, owed(Int64), paid
    }

    static let width: CGFloat = 52

    let label: String
    let icon: String
    let status: Status
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                switch status {
                case .open:
                    ring(PokerColors.feltEdge)
                    Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(PokerColors.chalk)
                case .muted:
                    ring(PokerColors.feltLine)
                    Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(PokerColors.chalkDim)
                case .closed:
                    Circle().fill(PokerColors.chalkDim).frame(width: 6, height: 6)
                case let .done(count):
                    Circle().fill(PokerColors.pokerGold).frame(width: 38, height: 38)
                    Image(systemName: icon).font(.system(size: 16, weight: .bold)).foregroundStyle(PokerColors.feltDeep)
                    if count >= 2 {
                        Text("\(count)").font(.system(size: 11, weight: .bold)).foregroundStyle(PokerColors.feltDeep)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(PokerColors.cardWhite, in: Circle())
                            .offset(x: 16, y: -16)
                    }
                case let .place(place):
                    Circle().fill(PokerColors.dangerWash).frame(width: 38, height: 38)
                    Text(ordinalOf(place)).font(PokerType.barlowFixed(14, .bold)).foregroundStyle(PokerColors.danger)
                case .champion:
                    Circle().fill(PokerColors.pokerGold).frame(width: 38, height: 38)
                    Image(systemName: "trophy.fill").font(.system(size: 16)).foregroundStyle(PokerColors.feltDeep)
                case let .owed(cents):
                    Text(SetupText.money(cents))
                        .font(PokerType.barlowFixed(14, .bold))
                        .foregroundStyle(PokerColors.pokerGold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 38, minHeight: 34)
                        .overlay(Capsule().strokeBorder(PokerColors.pokerGold, lineWidth: 2))
                case .paid:
                    Circle().fill(PokerColors.live).frame(width: 38, height: 38)
                    Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(PokerColors.feltDeep)
                }
            }
            .frame(width: Self.width, height: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }

    private func ring(_ color: Color) -> some View {
        Circle().strokeBorder(color, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).frame(width: 38, height: 38)
    }

    private var value: String {
        switch status {
        case .open: "not yet"
        case .muted, .closed: "none"
        case let .done(count): count > 1 ? "\(count)" : "done"
        case let .place(place): ordinalOf(place)
        case .champion: "champion"
        case let .owed(cents): "owed \(SetupText.money(cents))"
        case .paid: "paid"
        }
    }
}

#Preview {
    let store = AppStore(folder: nil)
    let clock = ClockModel(store: store)
    return BankTab()
        .environment(store)
        .environment(clock)
        .environment(BankModel(store: store, clock: clock))
        .preferredColorScheme(.dark)
}
