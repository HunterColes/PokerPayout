import SwiftUI

/// "Rita is out in 8th · bounty to Marcus   UNDO" (Android's UndoSnackbar.kt): what the Bank just did,
/// for 8 seconds, with Undo. VoiceOver reads it out when it appears.
struct UndoNoteBar: View {
    @Environment(BankModel.self) private var bank
    let note: UndoNote

    var body: some View {
        NoteBar(id: note.id, text: note.text) { bank.undoNote(note) } onTimeUp: { bank.dismissNote(note) }
    }
}

/// The note itself: a line of what was done, Undo, and gone after 8 seconds (`onTimeUp`). History's
/// notes ("Night deleted", "Mike R. now counts as Mike") use it too.
struct NoteBar: View {
    let id: UUID
    let text: String
    /// nil: there is nothing to take back, so no Undo.
    let onUndo: (() -> Void)?
    let onTimeUp: () -> Void

    var body: some View {
        HStack(spacing: PokerDimens.spacingMedium) {
            Text(text)
                .font(PokerType.bodyMedium)
                .foregroundStyle(PokerColors.cardWhite)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onUndo {
                Button("Undo", action: onUndo)
                    .font(PokerType.labelLarge)
                    .foregroundStyle(PokerColors.pokerGold)
                    .frame(minWidth: PokerDimens.minTouch, minHeight: PokerDimens.minTouch)
            }
        }
        .padding(.leading, PokerDimens.spacingDefault)
        .padding(.trailing, PokerDimens.spacingSmall)
        .frame(minHeight: 52)
        .background(PokerColors.feltHigh, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
        .shadow(color: .black.opacity(0.4), radius: 8, y: 2)
        .task(id: id) {
            AccessibilityNotification.Announcement(text).post()
            try? await Task.sleep(for: .seconds(Self.seconds))
            if !Task.isCancelled { onTimeUp() }
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// 8 s, as Android's UNDO_WINDOW_MS. Debug builds take `-noteSeconds 60` for slow simulator checks.
    private static var seconds: Double {
        #if DEBUG
        let asked = UserDefaults.standard.double(forKey: "noteSeconds")
        if asked > 0 { return asked }
        #endif
        return 8
    }
}
