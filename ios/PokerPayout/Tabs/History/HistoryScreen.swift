import PokerPayoutKit
import SwiftUI

/// History (S16, Android's HistoryScreen.kt, PP-037): the nights saved from the Payouts tab, with the
/// season's points. A season (all time, or a year) shows its leader(s) and standings; tap a player to
/// merge their names (S26b). Below, the nights, the latest first; one opens in full. Deleting a night,
/// merging and separating names apply at once with Undo. A page of the Tools tab, as on Android; its ⋯
/// has Backup and the CSV of every night.
struct HistoryScreen: View {
    @Environment(AppStore.self) private var store
    /// What History just did (a merge, a separate), shown over the Tools tab with its Undo.
    let onNote: (HistoryNote) -> Void
    @State private var year: Int?
    @State private var player: String?
    @State private var showBackup = false

    var body: some View {
        let nights = store.nights
        VStack(spacing: 0) {
            PokerTopBar(title: "History", subtitle: nights.isEmpty ? nil : HistoryText.count(nights.count, "night saved", "nights saved"),
                        back: { store.toolsPath.removeLast() }) {
                Menu {
                    Button("Backup and restore…", systemImage: "externaldrive") { showBackup = true }
                    if !nights.isEmpty, let csv = BackupScreen.temporaryFile(NightCsv.of(nights), name: "poker-nights-\(Backups.fileName().dropFirst("poker-payout-".count).dropLast(".json".count)).csv") {
                        ShareLink(item: csv) { Label("Share as CSV", systemImage: "tablecells") }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(PokerColors.chalk)
                        .frame(width: PokerDimens.minTouch, height: PokerDimens.minTouch)
                }
                .accessibilityLabel("More options")
            }
            if nights.isEmpty {
                VStack(alignment: .leading, spacing: PokerDimens.spacingSmall) {
                    Text("No nights saved yet").font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                    Text("When a tournament is over and everyone is paid, save it from the Payouts tab. It shows up here, with the season's points.")
                        .font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                }
                .padding(PokerDimens.gutter)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    SeasonContent(year: $year) { player = $0 }
                        .padding(.horizontal, PokerDimens.gutter)
                        .padding(.bottom, 90)
                }
            }
        }
        .background(PokerColors.pokerBlack)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showBackup) { BackupScreen() }
        .sheet(item: Binding(get: { player.map(PlayerName.init) }, set: { player = $0?.name })) { opened in
            PlayerSheet(name: opened.name) { message, undo in
                player = nil
                onNote(HistoryNote(text: message, undo: undo))
            }
        }
    }
}

/// What History just did, with its Undo.
struct HistoryNote {
    let id = UUID()
    let text: String
    let undo: () -> Void
}

private struct PlayerName: Identifiable {
    let name: String
    var id: String { name }
}

/// The season picker, its leader(s), the standings, and the nights.
private struct SeasonContent: View {
    @Environment(AppStore.self) private var store
    @Binding var year: Int?
    let openPlayer: (String) -> Void

    var body: some View {
        let nights = store.nights
        let merges = store.merges
        let years = Season.years(nights)
        let shown = year.flatMap { years.contains($0) ? $0 : nil }
        let standings = Season.standings(nights, year: shown, merges: merges)
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
            PokerEyebrow(text: "Season")
            PokerSegmentedControl(options: [nil] + years.map(Optional.some), selected: shown, label: { $0.map(String.init) ?? "All time" }) { year = $0 }
            if let line = HistoryText.leaders(year: shown, Season.leaders(standings)) {
                Label(line, systemImage: "crown.fill")
                    .font(PokerType.titleMedium)
                    .foregroundStyle(PokerColors.cardWhite)
                    .labelStyle(GoldIconLabel())
            }
            VStack(spacing: 0) {
                ForEach(Array(standings.enumerated()), id: \.offset) { index, standing in
                    if index > 0 { PokerDivider() }
                    Button { openPlayer(standing.name) } label: {
                        HStack(spacing: PokerDimens.spacingMedium) {
                            Text(ordinalOf(standing.rank)).font(PokerType.numberAmount)
                                .foregroundStyle(standing.rank == 1 ? PokerColors.pokerGold : PokerColors.cardWhite)
                                .frame(width: 52, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(standing.name).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                                Text(HistoryText.record(standing)).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                            }
                            Spacer()
                            Text("\(standing.points)").font(PokerType.numberL)
                                .foregroundStyle(standing.rank == 1 ? PokerColors.pokerGold : PokerColors.cardWhite)
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(ordinalOf(standing.rank)), \(standing.name), \(standing.points) points, \(HistoryText.record(standing))")
                    .accessibilityHint("Opens \(standing.name)")
                }
            }
            .padding(.horizontal, PokerDimens.spacingDefault)
            .padding(.vertical, 6)
            .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
            Text("Same person under two names? Tap one to merge them.").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            Text("Points: players in the night minus your place, plus 1. 1st of 9 scores 9; the first out scores 1.")
                .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            PokerEyebrow(text: "Nights").padding(.top, 8)
            VStack(spacing: 0) {
                ForEach(Array(nights.enumerated()), id: \.element.id) { index, night in
                    if index > 0 { PokerDivider() }
                    NavigationLink(value: ToolRoute.night(night.id)) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(HistoryText.date(night.date) + (night.structureName.map { "\(HistoryText.separator)\($0)" } ?? ""))
                                    .font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                                Text(HistoryText.nightLine(night)).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                            }
                            Spacer()
                            Text(SetupText.money(night.prizePoolCents)).font(PokerType.numberM).foregroundStyle(PokerColors.pokerGold)
                            Image(systemName: "chevron.right").foregroundStyle(PokerColors.chalkDim)
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, PokerDimens.spacingDefault)
            .padding(.vertical, 6)
            .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
        }
    }
}

/// A label whose icon is gold.
private struct GoldIconLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PokerDimens.spacingSmall) {
            configuration.icon.foregroundStyle(PokerColors.pokerGold)
            configuration.title
        }
    }
}

/// One night in full (S16_history_night): the date and the setup's name, the prize pool and players
/// (and the house rake), every player in finishing order with what they paid, did and won; Share and
/// Delete.
struct NightView: View {
    @Environment(\.dismiss) private var dismiss
    let night: SavedNight
    let onDelete: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                PokerIconButton(systemImage: "arrow.left", label: "Back", tint: PokerColors.cardWhite) { dismiss() }
                VStack(alignment: .leading, spacing: 2) {
                    Text(HistoryText.date(night.date)).font(PokerType.barlow(34, .semiBold, relativeTo: .largeTitle)).foregroundStyle(PokerColors.pokerGold)
                    if let name = night.structureName { Text(name).font(PokerType.bodyLarge).foregroundStyle(PokerColors.chalk) }
                }
                Spacer()
                ShareLink(item: HistoryText.share(night)) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(PokerColors.pokerGold)
                        .frame(width: PokerDimens.minTouch, height: PokerDimens.minTouch)
                }
                .accessibilityLabel("Share this night")
            }
            .padding(.horizontal, PokerDimens.spacingSmall)
            .padding(.top, 4)
            ScrollView {
                VStack(spacing: PokerDimens.spacingMedium) {
                    HStack(spacing: 0) {
                        stat("Prize pool", SetupText.money(night.prizePoolCents), gold: true)
                        if night.rakeCents > 0 {
                            Rectangle().fill(PokerColors.feltLine).frame(width: 1, height: 52)
                            stat("House rake", SetupText.money(night.rakeCents))
                        }
                        Rectangle().fill(PokerColors.feltLine).frame(width: 1, height: 52)
                        stat("Players", "\(night.players.count)")
                    }
                    .padding(.vertical, PokerDimens.spacingMedium)
                    .background(PokerColors.feltDeep, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
                    VStack(spacing: 0) {
                        ForEach(Array(night.players.enumerated()), id: \.offset) { index, player in
                            if index > 0 { PokerDivider() }
                            HStack(alignment: .top, spacing: PokerDimens.spacingMedium) {
                                Text(ordinalOf(player.place)).font(PokerType.numberAmount)
                                    .foregroundStyle(player.place == 1 ? PokerColors.pokerGold : PokerColors.cardWhite)
                                    .frame(width: 52, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(player.name).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                                    Text(HistoryText.details(player)).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                                }
                                Spacer(minLength: 0)
                                if player.wonCents > 0 {
                                    Text(SetupText.money(player.wonCents)).font(PokerType.numberL)
                                        .foregroundStyle(player.place == 1 ? PokerColors.pokerGold : PokerColors.cardWhite)
                                }
                            }
                            .padding(.vertical, 10)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.horizontal, PokerDimens.spacingDefault)
                    .padding(.vertical, 6)
                    .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
                    Button(action: onDelete) {
                        Text("Delete this night")
                            .font(PokerType.labelLarge)
                            .foregroundStyle(PokerColors.danger)
                            .frame(maxWidth: .infinity, minHeight: PokerDimens.buttonHeight)
                            .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerCard).strokeBorder(PokerColors.danger, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, PokerDimens.gutter)
                .padding(.bottom, 24)
            }
        }
        .background(PokerColors.pokerBlack)
        .toolbar(.hidden, for: .navigationBar)
    }

    private func stat(_ label: String, _ value: String, gold: Bool = false) -> some View {
        VStack(spacing: 2) {
            PokerEyebrow(text: label)
            Text(value).font(PokerType.barlowFixed(40)).foregroundStyle(gold ? PokerColors.pokerGold : PokerColors.cardWhite)
                .lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// A player opened from the standings (S26b, Android's HistoryPlayerSheet.kt, PP-110): their points and
/// nights, their other names (each can be separated again), and who else they could be. Picking one asks
/// which name to keep; the merge (or a separate) applies at once, closes the sheet and offers Undo.
private struct PlayerSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let name: String
    let done: (String, @escaping () -> Void) -> Void
    @State private var picked: String?

    var body: some View {
        let merges = store.merges
        let panel = PlayerPanel.of(name, nights: store.nights, known: store.regulars.knownPlayers, merges: merges, picked: picked)
        ScrollView {
            if let panel {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    Text(panel.name).font(PokerType.barlow(34, .semiBold, relativeTo: .largeTitle)).foregroundStyle(PokerColors.cardWhite)
                    if let standing = panel.standing {
                        Text("\(HistoryText.count(standing.points, "point", "points"))\(HistoryText.separator)\(HistoryText.record(standing))")
                            .font(PokerType.bodyLarge).foregroundStyle(PokerColors.chalk)
                    }
                    if let other = panel.picked {
                        keepQuestion(panel.name, other.name, merges)
                    } else {
                        if !panel.aliases.isEmpty {
                            PokerEyebrow(text: "Their other names")
                            ForEach(panel.aliases, id: \.self) { alias in
                                HStack {
                                    Text(alias).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                                    Spacer()
                                    PokerButton(text: "Separate", variant: .text, small: true) { separate(alias, merges) }
                                        .accessibilityLabel("Separate \(alias)")
                                }
                            }
                        }
                        PokerEyebrow(text: "Same person as…")
                        if panel.candidates.isEmpty {
                            Text("Nobody else could be them yet.").font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                        } else {
                            Text("Pick their other name. Nights, points and wins then add up under one name.")
                                .font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                            VStack(spacing: 0) {
                                ForEach(Array(panel.candidates.enumerated()), id: \.offset) { index, candidate in
                                    if index > 0 { PokerDivider() }
                                    Button { picked = candidate.name } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(candidate.name).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                                                Text(candidate.nights == 0 ? "No saved night yet" : HistoryText.count(candidate.nights, "night", "nights"))
                                                    .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                                            }
                                            Spacer()
                                            Image(systemName: "arrow.triangle.merge").font(.system(size: 20, weight: .semibold)).foregroundStyle(PokerColors.pokerGold)
                                        }
                                        .padding(.vertical, 10)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityHint("Merges \(panel.name) with \(candidate.name)")
                                }
                            }
                        }
                        if panel.leftOut > 0 {
                            Text("Not listed: \(HistoryText.count(panel.leftOut, "player", "players")) who played a night with \(panel.name).")
                                .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                        }
                        PokerButton(text: "Close", variant: .text, fullWidth: true) { dismiss() }
                    }
                }
                .padding(PokerDimens.gutter)
                .padding(.top, 8)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(PokerColors.feltGreen)
        .presentationDragIndicator(.visible)
    }

    /// "Dana R. and Dana are one person. Which name do you keep?"
    private func keepQuestion(_ me: String, _ other: String, _ merges: PlayerMerges) -> some View {
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
            Text("\(me) and \(other) are one person. Which name do you keep?").font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
            PokerButton(text: "Keep \(other)", fullWidth: true) { merge(me, into: other, merges) }
            PokerButton(text: "Keep \(me)", fullWidth: true) { merge(other, into: me, merges) }
            PokerButton(text: "Back", variant: .text, fullWidth: true) { picked = nil }
        }
    }

    /// `from` counts as `into`: never two who played the same night, and nothing if already one person.
    private func merge(_ from: String, into: String, _ before: PlayerMerges) {
        let after = before.merge(from, into: into)
        guard after != before, Roster.sharedNight(store.nights, from, into, merges: before) == nil else { return }
        change(before, after, "\(from.trimmingCharacters(in: .whitespaces)) now counts as \(into.trimmingCharacters(in: .whitespaces))")
    }

    private func separate(_ spelling: String, _ before: PlayerMerges) {
        let after = before.separate(spelling)
        guard after != before else { return }
        change(before, after, "\(spelling.trimmingCharacters(in: .whitespaces)) counts on their own again")
    }

    /// Saves `after` and closes the sheet; Undo puts `before` back, unless the merges have changed since.
    private func change(_ before: PlayerMerges, _ after: PlayerMerges, _ message: String) {
        store.merges = after
        done(message) { [store] in if store.merges == after { store.merges = before } }
    }
}
