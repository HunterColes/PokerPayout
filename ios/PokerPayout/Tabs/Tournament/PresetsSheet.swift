import PokerPayoutKit
import SwiftUI

/// Presets (S15, Android's PresetsSheet.kt): save tonight's setup under a name, load one of yours or a
/// starter, rename or delete yours, and copy a starter to yours. Loading is off while a game is on, so
/// it can't change the blinds being played. A preset holds the money, blinds and payouts, and the chip
/// set if you choose; never the players, the Bank or the clock.
struct PresetsSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// A load that would replace tonight's setup, waiting for a yes.
    @State private var pending: (name: String, setup: PresetSetup, preset: TournamentPreset?)?
    @State private var naming: PresetNaming?
    @State private var deleting: TournamentPreset?
    @State private var importing = false
    @State private var importNote: String?

    var body: some View {
        let current = CurrentSetup(store: AppSetupStore(app: store))
        let canLoad = current.canLoad
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    if !canLoad {
                        Text("Loading is off while a game is on, so it can't change the blinds being played. New tournament… in the menu starts over; then you can load one.")
                            .font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                    }
                    Button {
                        naming = .save(defaultName(current.capture(includeChipSet: false)))
                    } label: {
                        Label("Save as preset…", systemImage: "plus")
                            .font(PokerType.labelLarge)
                            .foregroundStyle(PokerColors.pokerGold)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
                            .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerCard).strokeBorder(PokerColors.feltEdge, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    Button { importing = true } label: {
                        Label("Open preset file…", systemImage: "folder")
                            .font(PokerType.labelLarge)
                            .foregroundStyle(PokerColors.pokerGold)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
                            .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerCard).strokeBorder(PokerColors.feltEdge, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    PokerEyebrow(text: "Saved")
                    if store.presets.isEmpty {
                        Text("No presets yet. Save this setup to load it another night.")
                            .font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                    }
                    ForEach(store.presets, id: \.id) { preset in
                        Row(title: preset.name, line: line(preset.setup),
                            lastUsed: "Last used \(Date(timeIntervalSince1970: Double(preset.lastUsedMillis) / 1_000).formatted(date: .abbreviated, time: .omitted))",
                            canLoad: canLoad) {
                            ask(preset.name, preset.setup, preset, current)
                        } menu: {
                            Button("Load", systemImage: "arrow.down.doc") { ask(preset.name, preset.setup, preset, current) }.disabled(!canLoad)
                            Button("Rename…", systemImage: "pencil") { naming = .rename(preset) }
                            if let file = Self.file(of: preset) {
                                ShareLink(item: file) { Label("Share as file", systemImage: "square.and.arrow.up") }
                            }
                            Button("Delete", systemImage: "trash", role: .destructive) { deleting = preset }
                        }
                        PokerDivider()
                    }
                    PokerEyebrow(text: "Starters").padding(.top, 8)
                    ForEach(current.starters(), id: \.starter) { item in
                        Row(title: item.starter.title, line: line(item.setup, starter: true), lastUsed: nil, canLoad: canLoad) {
                            ask(item.starter.title, item.setup, nil, current)
                        } menu: {
                            Button("Load", systemImage: "arrow.down.doc") { ask(item.starter.title, item.setup, nil, current) }.disabled(!canLoad)
                            Button("Copy to my presets", systemImage: "doc.on.doc") { save(name: uniqueName(item.starter.title), setup: item.setup) }
                        }
                        PokerDivider()
                    }
                }
                .padding(PokerDimens.gutter)
            }
            .background(PokerColors.feltGreen)
            .navigationTitle("Presets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .alert("Replace tonight's setup?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
                if let pending {
                    Button("Load \(pending.name)") { load(pending.setup, pending.preset, current) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(pending?.setup.chipSet != nil
                     ? "The money, blinds and payouts change, and the chip set in Tools. The players and the Bank stay as they are."
                     : "The money, blinds and payouts change. The players and the Bank stay as they are.")
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .data]) { result in
                if case let .success(url) = result { importNote = add(url) }
            }
            .alert(importNote ?? "", isPresented: Binding(get: { importNote != nil }, set: { if !$0 { importNote = nil } })) {
                Button("OK", role: .cancel) {}
            }
            .alert("Delete \(deleting?.name ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
                Button("Delete", role: .destructive) {
                    if let deleting { store.presets.removeAll { $0.id == deleting.id } }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Tonight's setup stays as it is.")
            }
            .sheet(item: $naming) { naming in
                PresetNameSheet(naming: naming, chipSet: store.chipSet, taken: { name in
                    store.presets.contains { $0.name.caseInsensitiveCompare(name) == .orderedSame && $0.id != naming.preset?.id }
                }) { name, withChipSet in
                    switch naming {
                    case .save: save(name: name, setup: current.capture(includeChipSet: withChipSet))
                    case let .rename(preset): rename(preset, to: name)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(PokerColors.feltGreen)
    }

    // MARK: - Actions

    /// A preset as a file to share (Android's PresetFiles): a backup with that preset alone, "Friday.json".
    static func file(of preset: TournamentPreset) -> URL? {
        let text = BackupContents(meta: BackupMeta(appVersion: nil, created: .now), presets: [preset]).write()
        let name = preset.name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-") + ".json"
        return BackupScreen.temporaryFile(text, name: name)
    }

    /// Adds the presets in a file (a preset file, or a whole backup's presets), as "Add to this phone" does.
    private func add(_ url: URL) -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return BackupProblem.cantRead.message }
        do {
            guard let presets = try BackupContents.open(text).presets else { return BackupProblem.empty.message }
            let new = BackupMerge.presets(here: store.presets, from: presets)
            var next = (store.presets.map(\.id).max() ?? 0) + 1
            store.presets += new.map { preset in
                var copy = preset
                copy.id = next
                next += 1
                return copy
            }
            return new.isEmpty ? "You have these presets already" : "Added \(new.count) \(new.count == 1 ? "preset" : "presets")"
        } catch {
            return (error as? BackupProblem ?? .damaged).message
        }
    }

    private func ask(_ name: String, _ setup: PresetSetup, _ preset: TournamentPreset?, _ current: CurrentSetup) {
        guard current.canLoad else { return }
        if current.wouldOverwrite(setup) { pending = (name, setup, preset) } else { load(setup, preset, current) }
    }

    private func load(_ setup: PresetSetup, _ preset: TournamentPreset?, _ current: CurrentSetup) {
        guard current.apply(setup) else { return }
        if let preset { touch(preset.id) }
        dismiss()
    }

    /// Saving under a name that's taken replaces that preset, as on Android.
    private func save(name: String, setup: PresetSetup) {
        let clean = TournamentPreset.cleanName(name)
        guard !clean.isEmpty else { return }
        let now = Self.nowMillis
        var presets = store.presets
        let id = presets.first { $0.name.caseInsensitiveCompare(clean) == .orderedSame }?.id ?? max(now, (presets.map(\.id).max() ?? 0) + 1)
        presets.removeAll { $0.id == id }
        presets.insert(TournamentPreset(id: id, name: clean, lastUsedMillis: now, setup: setup), at: 0)
        store.presets = presets
    }

    private func rename(_ preset: TournamentPreset, to name: String) {
        let clean = TournamentPreset.cleanName(name)
        guard !clean.isEmpty, let index = store.presets.firstIndex(where: { $0.id == preset.id }) else { return }
        store.presets[index].name = clean
    }

    /// Loaded: it moves to the top as the one used last.
    private func touch(_ id: Int64) {
        guard let index = store.presets.firstIndex(where: { $0.id == id }) else { return }
        var preset = store.presets.remove(at: index)
        preset.lastUsedMillis = Self.nowMillis
        store.presets.insert(preset, at: 0)
    }

    private static var nowMillis: Int64 { Int64(Date().timeIntervalSince1970 * 1_000) }

    /// "Turbo", or "Turbo 2" when you have a Turbo already.
    private func uniqueName(_ base: String) -> String {
        let names = Set(store.presets.map { $0.name.lowercased() })
        guard names.contains(base.lowercased()) else { return base }
        var number = 2
        while names.contains("\(base) \(number)".lowercased()) { number += 1 }
        return "\(base) \(number)"
    }

    // MARK: - Words

    /// "$40 · 20-min levels", the name a new preset is offered.
    private func defaultName(_ setup: PresetSetup) -> String {
        "\(SetupText.money(setup.money.buyInCents)) · \(setup.blinds.roundLengthMinutes)-min levels"
    }

    /// "$40 buy-in · 20-min levels · 5,000 chips · Standard · 3 paid · chip set"; a starter: "… · 2 h · …".
    private func line(_ setup: PresetSetup, starter: Bool = false) -> String {
        let blinds = setup.blinds
        var parts = ["\(SetupText.money(setup.money.buyInCents)) buy-in"]
        if setup.money.bountyCents > 0 { parts.append("\(SetupText.money(setup.money.bountyCents)) bounty") }
        if starter { parts.append("\(blinds.durationMinutes / 60) h") }
        parts += ["\(blinds.roundLengthMinutes)-min levels", "\(SetupText.chips(blinds.startingChips)) chips"]
        if starter {
            if blinds.breakEveryLevels > 0 { parts.append("breaks every \(blinds.breakEveryLevels)") }
            if blinds.anteFromLevel > 0 { parts.append("ante from L\(blinds.anteFromLevel)") }
        } else {
            let places = setup.payouts.settingsFor(store.setup.playerCount).weights.count
            parts += [setup.payouts.preset?.label ?? "Custom", "\(places) paid"]
            if setup.chipSet != nil { parts.append("chip set") }
        }
        return parts.joined(separator: SetupText.separator)
    }

    /// A preset's row: tap to load (when loading is on), ⋯ for the rest.
    private struct Row<Menu: View>: View {
        let title: String
        let line: String
        let lastUsed: String?
        let canLoad: Bool
        let onLoad: () -> Void
        @ViewBuilder var menu: () -> Menu

        var body: some View {
            HStack(alignment: .center, spacing: PokerDimens.spacingSmall) {
                Button(action: onLoad) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                        Text(line).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                        if let lastUsed { Text(lastUsed).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canLoad)
                .accessibilityHint(canLoad ? "Loads it" : "")
                SwiftUI.Menu(content: menu) {
                    Image(systemName: "ellipsis")
                        .rotationEffect(.degrees(90))
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(PokerColors.chalk)
                        .frame(width: PokerDimens.minTouch, height: PokerDimens.minTouch)
                }
                .accessibilityLabel("More options for \(title)")
            }
            .padding(.vertical, 6)
        }
    }
}

/// Saving a new preset, or renaming one of yours.
enum PresetNaming: Identifiable {
    case save(String)
    case rename(TournamentPreset)

    var id: String {
        switch self {
        case .save: "save"
        case let .rename(preset): "rename\(preset.id)"
        }
    }

    var preset: TournamentPreset? {
        if case let .rename(preset) = self { preset } else { nil }
    }
}

/// "Save as preset" (S15_presets_save): the name, whether to keep the chip set too, what a preset keeps,
/// and that a name you have already replaces that preset. Renaming can't take another preset's name.
private struct PresetNameSheet: View {
    let naming: PresetNaming
    let chipSet: ChipSetSettings
    let taken: (String) -> Bool
    let onSave: (String, Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    /// On when the chip set is set up, as on Android.
    @State private var withChipSet = false
    @FocusState private var focused: Bool

    /// "From Tools: 4 colours, 500 chips", or that it isn't set up yet.
    private var chipSetLine: String {
        guard chipSet.inventoryReviewed else { return "Not set up in Tools yet" }
        let colours = chipSet.inventory.owned.count
        let chips = chipSet.inventory.totalChips
        return "From Tools: \(SetupText.plural(colours, "colour", "colours")), \(SetupText.chips(chips)) \(chips == 1 ? "chip" : "chips")"
    }

    var body: some View {
        let clean = TournamentPreset.cleanName(name)
        let clash = !clean.isEmpty && taken(clean)
        let renaming = naming.preset != nil
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
            Text(renaming ? "Rename preset" : "Save as preset")
                .font(PokerType.barlow(30, .semiBold, relativeTo: .title)).foregroundStyle(PokerColors.cardWhite)
            Text("Name").font(SetupFieldStyle.label).foregroundStyle(PokerColors.chalk)
            TextField("Preset name", text: $name)
                .font(PokerType.bodyLarge)
                .foregroundStyle(PokerColors.cardWhite)
                .focused($focused)
                .submitLabel(.done)
                .padding(.horizontal, PokerDimens.spacingDefault)
                .frame(height: PokerDimens.controlHeight)
                .background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerControl))
                .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerControl).strokeBorder(focused ? PokerColors.pokerGold : PokerColors.feltEdge, lineWidth: focused ? 2 : 1))
                .onChange(of: name) { _, typed in
                    if typed.count > TournamentPreset.maxNameLength { name = String(typed.prefix(TournamentPreset.maxNameLength)) }
                }
            if clash {
                Text(renaming ? "Another preset has this name." : "Replaces the preset with this name.")
                    .font(PokerType.bodySmall).foregroundStyle(renaming ? PokerColors.danger : PokerColors.pokerGold)
            }
            if !renaming {
                Toggle(isOn: $withChipSet) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Include the chip set").font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                        Text(chipSetLine).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                    }
                }
                .tint(PokerColors.pokerGold)
                .frame(minHeight: PokerDimens.minTouch)
                Text("Saves the money, blinds and payouts. Not the players, the Bank or the clock.")
                    .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            }
            HStack(spacing: PokerDimens.spacingMedium) {
                PokerButton(text: "Cancel", variant: .text, fullWidth: true) { dismiss() }
                PokerButton(text: renaming ? "Rename" : "Save preset", fullWidth: true) {
                    onSave(clean, !renaming && withChipSet)
                    dismiss()
                }
                .disabled(clean.isEmpty || (renaming && clash))
                .opacity(clean.isEmpty || (renaming && clash) ? 0.4 : 1)
            }
        }
        .padding(PokerDimens.gutter)
        .padding(.top, 8)
        .presentationDetents([.height(renaming ? 300 : 410)])
        .presentationBackground(PokerColors.feltGreen)
        .presentationDragIndicator(.visible)
        .onAppear {
            switch naming {
            case let .save(suggested):
                name = suggested
                withChipSet = chipSet.inventoryReviewed
            case let .rename(preset): name = preset.name
            }
            focused = true
        }
    }
}
