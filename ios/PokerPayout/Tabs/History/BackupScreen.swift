import PokerPayoutKit
import SwiftUI
import UniformTypeIdentifiers

/// Backup (S17, Android's BackupScreen): save everything in one file (to Files, or sent with AirDrop),
/// or open a backup, or a preset file from a friend, to see what's in it. Nothing changes until the host
/// chooses: "Add to this phone" (with Undo) or "Replace this phone's data". The files are the Android
/// app's own format, so a game moves between the two.
struct BackupScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(ClockModel.self) private var clock
    @Environment(\.dismiss) private var dismiss
    @State private var exporting = false
    @State private var importing = false
    @State private var opened: OpenedFile?
    @State private var problem: BackupProblem?
    @State private var note: HistoryNote?
    /// The note on screen can be taken back (an Add that added something).
    @State private var undoable = false
    @State private var shareURL: URL?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    card(icon: "square.and.arrow.down", title: "Save a backup",
                         body: "One file with your presets, History, regulars, settings and tonight's game. Keep it in Files or iCloud Drive, or send it to another phone. The Android app opens it too.") {
                        PokerButton(text: "Save backup…", systemImage: "square.and.arrow.down", fullWidth: true) { exporting = true }
                        if let shareURL {
                            ShareLink(item: shareURL) {
                                Label("Send with AirDrop or Messages…", systemImage: "square.and.arrow.up")
                                    .font(PokerType.labelLarge).foregroundStyle(PokerColors.pokerGold)
                                    .frame(maxWidth: .infinity, minHeight: PokerDimens.buttonHeight)
                            }
                        }
                    }
                    card(icon: "folder", title: "Restore from a file",
                         body: "Open a backup, or a preset file from a friend, to see what's in it. Nothing changes until you choose.") {
                        Button { importing = true } label: {
                            Label("Open a file…", systemImage: "folder")
                                .font(PokerType.labelLarge).foregroundStyle(PokerColors.pokerGold)
                                .frame(maxWidth: .infinity, minHeight: PokerDimens.buttonHeight)
                                .background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerButton))
                                .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerButton).strokeBorder(PokerColors.feltEdge, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                    Text("Your files stay where you put them. The app has no internet access and sends nothing.")
                        .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                }
                .padding(PokerDimens.gutter)
            }
            .background(PokerColors.pokerBlack)
            .navigationTitle("Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.foregroundStyle(PokerColors.pokerGold) } }
            .overlay(alignment: .bottom) {
                if let note {
                    NoteBar(id: note.id, text: note.text, onUndo: undoable ? {
                        note.undo()
                        self.note = nil
                    } : nil) { if self.note?.id == note.id { self.note = nil } }
                    .padding(PokerDimens.gutter)
                }
            }
        }
        .onAppear { refreshShareFile() }
        // After an Add, its Undo or a Replace, the file to send holds what's here now
        .onChange(of: note?.id) { refreshShareFile() }
        .fileExporter(isPresented: $exporting, document: TextFile(text: Backups.export(store).write()), contentType: .json,
                      defaultFilename: Backups.fileName()) { result in
            if case .success = result { undoable = false; note = HistoryNote(text: "Backup saved") {} }
            if case .failure = result { problem = .cantWrite }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .data]) { result in
            guard case let .success(url) = result else { return }
            open(url)
        }
        .sheet(item: $opened) { file in
            RestoreSheet(file: file) { action in
                opened = nil
                switch action {
                case .merge:
                    let result = Backups.merge(file.contents, into: store)
                    undoable = !result.added.isEmpty
                    note = HistoryNote(text: result.added.isEmpty ? "Nothing new: this phone has it all already."
                                       : "Added \(Self.list(result.added))", undo: result.undo)
                case .replace:
                    Backups.replace(file.contents, in: store, clock: clock)
                    undoable = false
                    note = HistoryNote(text: "Backup restored") {}
                }
            }
        }
        .alert("Can't use this file", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem?.message ?? "")
        }
    }

    private func refreshShareFile() {
        shareURL = Self.temporaryFile(Backups.export(store).write(), name: Backups.fileName())
    }

    private func open(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { problem = .cantRead; return }
        guard data.count <= BackupJson.maxBytes else { problem = .tooBig; return }
        guard let text = String(data: data, encoding: .utf8) else { problem = .notBackup; return }
        do {
            opened = OpenedFile(name: url.lastPathComponent, contents: try BackupContents.open(text))
        } catch {
            problem = error as? BackupProblem ?? .damaged
        }
    }

    /// "2 presets and 3 nights in History", "a, b and c".
    static func list(_ items: [String]) -> String {
        items.count <= 1 ? (items.first ?? "") : items.dropLast().joined(separator: ", ") + " and \(items.last!)"
    }

    /// `text` as a file to share, in the app's temporary folder.
    static func temporaryFile(_ text: String, name: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appending(path: name)
        return (try? text.write(to: url, atomically: true, encoding: .utf8)) == nil ? nil : url
    }

    private func card<Content: View>(icon: String, title: String, body: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
            HStack(spacing: PokerDimens.spacingMedium) {
                Image(systemName: icon).font(.system(size: 22, weight: .semibold)).foregroundStyle(PokerColors.pokerGold)
                    .frame(width: 48, height: 48).background(PokerColors.darkGreen, in: RoundedRectangle(cornerRadius: 12))
                Text(title).font(PokerType.barlow(28, .semiBold, relativeTo: .title)).foregroundStyle(PokerColors.cardWhite)
            }
            Text(body).font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
            content()
        }
        .padding(PokerDimens.spacingDefault)
        .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }
}

/// A file opened, before anything changes.
struct OpenedFile: Identifiable {
    let id = UUID()
    let name: String
    let contents: BackupContents
}

/// "Restore this file?" (S17_backup_preview): the file, when and by which version it was saved, what's in
/// it, and Add, Replace or Cancel.
private struct RestoreSheet: View {
    enum Action { case merge, replace }
    let file: OpenedFile
    let onChoose: (Action) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReplace = false

    var body: some View {
        let contents = file.contents
        ScrollView {
            VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                Text("Restore this file?").font(PokerType.barlow(30, .semiBold, relativeTo: .title)).foregroundStyle(PokerColors.cardWhite)
                VStack(alignment: .leading, spacing: 2) {
                    Text(file.name).font(PokerType.bodyLarge.weight(.semibold)).foregroundStyle(PokerColors.cardWhite)
                    if let saved = savedLine(contents.meta) { Text(saved).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk) }
                }
                PokerEyebrow(text: "In this file")
                ForEach(contents.lines, id: \.self) { line in
                    Label(line, systemImage: "checkmark").font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                        .labelStyle(CheckLabel())
                }
                if contents.unread > 0 {
                    Text("Parts of it are for the Android app alone, or from a newer version, and will be left out.")
                        .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                }
                if contents.canMerge {
                    PokerButton(text: "Add to this phone", fullWidth: true) { onChoose(.merge) }
                    Text("Adds the presets, nights and names this phone doesn't have. Your settings and tonight's game stay as they are.")
                        .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                }
                Button { confirmReplace = true } label: {
                    Text("Replace this phone's data").font(PokerType.labelLarge).foregroundStyle(PokerColors.cardWhite)
                        .frame(maxWidth: .infinity, minHeight: PokerDimens.buttonHeight)
                        .background(PokerColors.dangerFill, in: RoundedRectangle(cornerRadius: PokerDimens.cornerButton))
                }
                .buttonStyle(.plain)
                Text("What's in the file takes the place of what's here. Save a backup first if you may want it back.")
                    .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                PokerButton(text: "Cancel", variant: .text, fullWidth: true) { dismiss() }
            }
            .padding(PokerDimens.gutter)
            .padding(.top, 8)
        }
        .presentationDetents([.large])
        .presentationBackground(PokerColors.feltGreen)
        .presentationDragIndicator(.visible)
        .alert("Replace this phone's data?", isPresented: $confirmReplace) {
            Button("Replace", role: .destructive) { onChoose(.replace) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("What's here is replaced by the file's \(replaced(contents)). This can't be undone.")
        }
    }

    /// "presets, History, tournament setup and tonight's game and sound settings": what Replace replaces.
    private func replaced(_ contents: BackupContents) -> String {
        var parts: [String] = []
        if contents.presets != nil { parts.append("presets") }
        if contents.nights != nil { parts.append("History") }
        if contents.regulars != nil { parts.append("regulars") }
        if contents.game != nil { parts.append("tournament setup and tonight's game") }
        if contents.chipSet != nil { parts.append("chip set") }
        if contents.sound != nil || contents.music != nil { parts.append("sound settings") }
        return BackupScreen.list(parts)
    }

    /// "Saved Oct 8, 2026 by version 1.4.0".
    private func savedLine(_ meta: BackupMeta) -> String? {
        guard let created = meta.created else { return meta.appVersion.map { "Saved by version \($0)" } }
        let day = created.formatted(date: .abbreviated, time: .omitted)
        return meta.appVersion.map { "Saved \(day) by version \($0)" } ?? "Saved \(day)"
    }

    private struct CheckLabel: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: PokerDimens.spacingMedium) {
                configuration.icon.foregroundStyle(PokerColors.pokerGold)
                configuration.title
            }
        }
    }
}

/// Text as a document, for the file exporter.
struct TextFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        text = configuration.file.regularFileContents.flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
