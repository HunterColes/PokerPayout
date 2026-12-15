import PokerPayoutKit
import SwiftUI

/// The seat draw's saved state (Android's SeatDrawStore): seats a table, the players once changed for the
/// draw, and the last draw, kept until the next. The clock reads the seats a table for its final table.
enum SeatDrawStore {
    static let seatsKey = "seatDraw.seatsPerTable", playersKey = "seatDraw.players", drawKey = "seatDraw.draw"

    static var seatsPerTable: Int {
        let saved = UserDefaults.standard.integer(forKey: seatsKey)
        return saved == 0 ? SeatDrawer.defaultSeatsPerTable : min(max(saved, SeatDrawer.minSeatsPerTable), SeatDrawer.maxSeatsPerTable)
    }
}

/// Seat draw (S14, Android's SeatDrawScreen.kt, PP-036): who's playing (the Bank's names, or changed for
/// this draw) and seats a table, then random seats at balanced tables, then a card each for the button:
/// high card takes it, the suit breaking a tie. Redraw and Deal again come with Undo. Each draw is seeded
/// from the system's secure generator, so nobody at the table can predict or steer it.
struct SeatDrawScreen: View {
    @Environment(AppStore.self) private var store
    let onNote: (HistoryNote) -> Void
    @AppStorage(SeatDrawStore.seatsKey) private var seatsSetting = SeatDrawer.defaultSeatsPerTable
    @AppStorage(SeatDrawStore.playersKey) private var savedPlayers: String?
    @AppStorage(SeatDrawStore.drawKey) private var savedDraw: String?
    @State private var editing = false
    @State private var playersOpen = false

    /// The Bank's names, or nine unnamed players when it has none; never fewer than two.
    private var bankPlayers: [String] {
        let names = store.bank.entries(playerCount: store.setup.playerCount).map { PlayerNames.isPlaceholder($0.name) ? "" : $0.name }
        let taken = Array(names.prefix(SeatDrawer.maxPlayers))
        if taken.isEmpty { return Array(repeating: "", count: 9) }
        return taken + Array(repeating: "", count: max(SeatDrawer.minPlayers - taken.count, 0))
    }

    private var players: [String] { savedPlayers.map(SeatDrawCodec.decodeNames) ?? bankPlayers }
    /// As they'll be seated: a blank name is "Player N".
    private var seatNames: [String] {
        players.enumerated().map { $0.element.trimmingCharacters(in: .whitespaces).isEmpty ? "Player \($0.offset + 1)" : $0.element }
    }
    private var seats: Int { SeatDrawStore.seatsPerTable }
    private var draw: SeatDraw? { savedDraw.flatMap(SeatDrawCodec.decode) }

    var body: some View {
        let draw = draw
        let names = seatNames
        let tables = SeatDrawer.tableCount(names.count, seats)
        VStack(spacing: 0) {
            PokerTopBar(title: "Seat draw", subtitle: "\(SetupText.plural(names.count, "player", "players")) · \(SetupText.plural(tables, "table", "tables"))",
                        back: { store.toolsPath.removeLast() }) {
                if let draw {
                    ShareLink(item: Self.share(draw)) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 20, weight: .semibold)).foregroundStyle(PokerColors.pokerGold)
                            .frame(width: PokerDimens.minTouch, height: PokerDimens.minTouch)
                    }
                    .accessibilityLabel("Share the seats")
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    playersCard(names, folded: draw != nil && !playersOpen)
                    if let draw {
                        if !draw.buttonDealt {
                            PokerButton(text: "Deal for the button", systemImage: "suit.spade.fill", fullWidth: true) { deal() }
                        }
                        HStack(spacing: PokerDimens.spacingMedium) {
                            outlined("Redraw seats", "arrow.clockwise") { drawSeats() }
                            if draw.buttonDealt { outlined("Deal again", "suit.spade.fill") { deal() } }
                        }
                        if draw.players.sorted() != names.sorted() {
                            Text("The players changed since this draw. Redraw seats to seat everyone.").font(PokerType.bodySmall).foregroundStyle(PokerColors.danger)
                        }
                        note("High card gets the button. If ranks tie, the suit decides: ♠\u{FE0E} beats ♥\u{FE0E} beats ♦\u{FE0E} beats ♣\u{FE0E}.")
                        ForEach(draw.tables, id: \.number) { TableCard(table: $0) }
                    } else {
                        PokerButton(text: "Draw seats", systemImage: "chair.fill", fullWidth: true) { drawSeats() }
                        note("Seats are drawn at random, and the tables balanced: their sizes differ by at most one.")
                    }
                }
                .padding(.horizontal, PokerDimens.gutter)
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
        .onAppear { if seatsSetting != seats { seatsSetting = seats } }
    }

    // MARK: - Who's playing

    @ViewBuilder
    private func playersCard(_ names: [String], folded: Bool) -> some View {
        let fromBank = savedPlayers == nil
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
            if folded {
                Button { playersOpen = true } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            PokerEyebrow(text: "Who's playing")
                            Text("\(SetupText.plural(names.count, "player", "players")) · \(seats) per table · \(fromBank ? "from the Bank" : "changed for this draw")")
                                .font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                        }
                        Spacer()
                        Image(systemName: "chevron.down").foregroundStyle(PokerColors.pokerGold)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows players")
            } else {
                HStack {
                    PokerEyebrow(text: "Who's playing")
                    Spacer()
                    Text(fromBank ? "From the Bank" : "Changed for this draw").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                    if draw != nil {
                        PokerIconButton(systemImage: "chevron.up", label: "Hide players", tint: PokerColors.pokerGold) { playersOpen = false }
                    }
                }
                HStack {
                    Text("Players").font(PokerType.bodyLarge.weight(.medium)).foregroundStyle(PokerColors.cardWhite)
                    Spacer()
                    PokerStepper(value: names.count, range: SeatDrawer.minPlayers...SeatDrawer.maxPlayers, label: "Players") { count in
                        var list = players
                        if count > list.count { list += Array(repeating: "", count: count - list.count) } else { list = Array(list.prefix(count)) }
                        savedPlayers = SeatDrawCodec.encodeNames(list)
                    }
                }
                HStack {
                    Text("Seats per table").font(PokerType.bodyLarge.weight(.medium)).foregroundStyle(PokerColors.cardWhite)
                    Spacer()
                    PokerStepper(value: seats, range: SeatDrawer.minSeatsPerTable...SeatDrawer.maxSeatsPerTable, label: "Seats per table") { seatsSetting = $0 }
                }
                if editing {
                    ForEach(players.indices, id: \.self) { index in
                        TextField("Player \(index + 1)", text: Binding(get: { players.indices.contains(index) ? players[index] : "" }, set: { typed in
                            var list = players
                            // A removed row's field can still send its last edit: drop it
                            guard list.indices.contains(index) else { return }
                            list[index] = String(typed.prefix(24))
                            savedPlayers = SeatDrawCodec.encodeNames(list)
                        }))
                        .font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                        .padding(.horizontal, PokerDimens.spacingDefault).frame(height: PokerDimens.controlHeight)
                        .background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerControl))
                        .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerControl).strokeBorder(PokerColors.feltEdge, lineWidth: 1))
                        .accessibilityLabel("Player \(index + 1) name")
                    }
                } else {
                    Text(names.joined(separator: ", ")).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                }
                Label(plan(names.count), systemImage: "chair.fill").font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                HStack(spacing: PokerDimens.spacingMedium) {
                    outlined(editing ? "Done" : "Edit names", editing ? "checkmark" : "pencil") {
                        if editing { hideKeyboard() }
                        editing.toggle()
                    }
                    if !fromBank { PokerButton(text: "Use the Bank's names", variant: .text, small: true) { savedPlayers = nil } }
                }
            }
        }
        .padding(PokerDimens.spacingDefault)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }

    /// "1 table of 9", "2 tables of 5", "3 tables: 7, 6 and 6".
    private func plan(_ players: Int) -> String {
        let sizes = SeatDrawer.tableSizes(players, seats)
        if Set(sizes).count <= 1 { return "\(sizes.count) \(sizes.count == 1 ? "table" : "tables") of \(sizes.first ?? 0)" }
        let parts = sizes.map(String.init)
        return "\(sizes.count) tables: \(parts.dropLast().joined(separator: ", ")) and \(parts.last!)"
    }

    // MARK: - Drawing

    private func drawSeats() {
        let before = savedDraw
        var random = SystemRandomNumberGenerator()
        savedDraw = SeatDrawCodec.encode(SeatDrawer.drawSeats(seatNames, seatsPerTable: seats, using: &random))
        playersOpen = false
        editing = false
        if let before {
            let after = savedDraw
            onNote(HistoryNote(text: "Seats redrawn") { if UserDefaults.standard.string(forKey: SeatDrawStore.drawKey) == after { savedDraw = before } })
        }
    }

    private func deal() {
        guard let draw else { return }
        let before = savedDraw
        var random = SystemRandomNumberGenerator()
        savedDraw = SeatDrawCodec.encode(SeatDrawer.dealButtons(draw, using: &random))
        if draw.buttonDealt {
            let after = savedDraw
            onNote(HistoryNote(text: "Button dealt again") { if UserDefaults.standard.string(forKey: SeatDrawStore.drawKey) == after { savedDraw = before } })
        }
    }

    // MARK: - Pieces

    private func outlined(_ text: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(text, systemImage: icon).font(PokerType.labelLarge).foregroundStyle(PokerColors.pokerGold)
                .padding(.horizontal, PokerDimens.spacingDefault).frame(minHeight: 48)
                .background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerButton))
                .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerButton).strokeBorder(PokerColors.feltEdge, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func note(_ text: String) -> some View {
        Label { Text(text) } icon: { Image(systemName: "info.circle.fill") }
            .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
    }

    /// The draw as text to share: each table, its seats and roles, and who has the button with what card.
    static func share(_ draw: SeatDraw) -> String {
        var text = "Seat draw: \(SetupText.plural(draw.players.count, "player", "players")) at \(SetupText.plural(draw.tables.count, "table", "tables"))"
        for table in draw.tables {
            text += "\n\nTable \(table.number)"
            let result = table.button
            for (index, name) in table.seats.enumerated() {
                let seat = index + 1
                let role: String? = result.flatMap { r in
                    if seat == r.buttonSeat { return seat == r.smallBlindSeat ? "button and small blind" : "button" }
                    if seat == r.smallBlindSeat { return "small blind" }
                    if seat == r.bigBlindSeat { return "big blind" }
                    return nil
                }
                text += "\n\(seat). \(name)" + (role.map { " · \($0)" } ?? "")
            }
            if let result { text += "\nButton: \(table.seats[result.buttonSeat - 1]), seat \(result.buttonSeat), with \(cardText(result.winningCard))" }
        }
        if draw.buttonDealt { text += "\n\nHigh card gets the button. If ranks tie, the suit decides: ♠\u{FE0E} beats ♥\u{FE0E} beats ♦\u{FE0E} beats ♣\u{FE0E}." }
        return text
    }

    /// "K♠".
    static func cardText(_ card: Int) -> String {
        let rank = Cards.rankChars[Cards.rank(card)]
        return (rank == "T" ? "10" : String(rank)) + ["♣\u{FE0E}", "♦\u{FE0E}", "♥\u{FE0E}", "♠\u{FE0E}"][Cards.suit(card)]
    }
}

/// One table: its seats, and once the button is dealt, who has it, the blinds and each seat's card.
private struct TableCard: View {
    let table: DrawnTable

    var body: some View {
        let result = table.button
        VStack(alignment: .leading, spacing: PokerDimens.spacingSmall) {
            HStack {
                PokerEyebrow(text: "Table \(table.number)", color: PokerColors.pokerGold)
                Spacer()
                Text(SetupText.plural(table.seats.count, "player", "players")).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            }
            if let result {
                Text("Button: \(table.seats[result.buttonSeat - 1]), seat \(result.buttonSeat)").font(PokerType.titleMedium).foregroundStyle(PokerColors.pokerGold)
                if result.tiedOnRank {
                    Text("Tie on \(Self.rankPlural(result.winningCard)): \(SeatDrawScreen.cardText(result.winningCard)) wins on suit.")
                        .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                }
            }
            ForEach(Array(table.seats.enumerated()), id: \.offset) { index, name in
                let seat = index + 1
                let isButton = result?.buttonSeat == seat
                HStack(spacing: PokerDimens.spacingMedium) {
                    Text("\(seat)").font(PokerType.numberM)
                        .foregroundStyle(isButton ? PokerColors.feltDeep : PokerColors.cardWhite)
                        .frame(width: 34, height: 34)
                        .background(isButton ? PokerColors.pokerGold : PokerColors.feltDeep, in: Circle())
                    Text(name).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite).lineLimit(1)
                    if let result {
                        if seat == result.buttonSeat { role("Button", filled: true) }
                        if seat == result.smallBlindSeat { role("Small blind", filled: false) }
                        if seat == result.bigBlindSeat { role("Big blind", filled: false) }
                    }
                    Spacer(minLength: 0)
                    if let card = table.buttonCards?[index] { CardFace(text: Cards.format(card)) }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, isButton ? 6 : 0)
                .background(isButton ? PokerColors.goldWash : .clear, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(isButton ? PokerColors.pokerGold : .clear, lineWidth: 1))
                .accessibilityElement(children: .combine)
            }
        }
        .padding(PokerDimens.spacingDefault)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }

    private func role(_ text: String, filled: Bool) -> some View {
        Text(text.uppercased()).font(PokerType.barlow(12, relativeTo: .caption2)).tracking(1)
            .foregroundStyle(filled ? PokerColors.feltDeep : PokerColors.chalk)
            .padding(.horizontal, 8).frame(height: 22)
            .background(filled ? PokerColors.pokerGold : .clear, in: Capsule())
            .overlay(Capsule().strokeBorder(filled ? .clear : PokerColors.feltEdge, lineWidth: 1))
            .fixedSize()
    }

    /// "queens", "tens".
    static func rankPlural(_ card: Int) -> String {
        ["twos", "threes", "fours", "fives", "sixes", "sevens", "eights", "nines", "tens", "jacks", "queens", "kings", "aces"][Cards.rank(card)]
    }
}
