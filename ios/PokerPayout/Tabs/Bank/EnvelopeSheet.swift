import SwiftUI

/// The mystery envelope opened (S5d, Android's EnvelopeSheet.kt, PP-035): "Priya draws", the amount
/// growing in on a gold card (simply there under Reduce Motion), how many envelopes are left and, once
/// the night is over, what the champion takes. The knockout is already recorded; the note's Undo puts
/// the envelope back.
struct EnvelopeSheet: View {
    let reveal: EnvelopeReveal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var opened = false
    @State private var height: CGFloat = 360

    var body: some View {
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
            HStack {
                Text("\(reveal.eliminator) draws")
                    .font(PokerType.barlow(34, .semiBold, relativeTo: .largeTitle))
                    .foregroundStyle(PokerColors.cardWhite)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer()
                Pill(text: "Mystery", tone: .gold)
            }
            Text(SetupText.money(reveal.cents))
                .font(PokerType.barlowFixed(52))
                .foregroundStyle(PokerColors.pokerGold)
                .scaleEffect(opened || reduceMotion ? 1 : 0.6)
                .opacity(opened || reduceMotion ? 1 : 0)
                .frame(maxWidth: .infinity, minHeight: 112)
                .background(PokerColors.goldWash, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
                .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerCard).strokeBorder(PokerColors.pokerGold, lineWidth: 2))
                .accessibilityLabel("\(reveal.eliminator) draws \(SetupText.money(reveal.cents))")
            Text("For knocking \(reveal.victim) out. \(reveal.envelopesLeft) \(reveal.envelopesLeft == 1 ? "envelope" : "envelopes") left in the pool.")
                .font(PokerType.bodyMedium)
                .foregroundStyle(PokerColors.chalk)
            if let champion = reveal.champion {
                Text("\(champion) wins and takes the \(reveal.envelopesLeft) \(reveal.envelopesLeft == 1 ? "envelope" : "envelopes") left: \(SetupText.money(reveal.championCents)).")
                    .font(PokerType.bodyMedium)
                    .foregroundStyle(PokerColors.cardWhite)
            }
            PokerButton(text: "Close", fullWidth: true) { dismiss() }
        }
        .padding(PokerDimens.gutter)
        .padding(.top, 8)
        // As tall as what it says
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .presentationDetents([.height(height)])
        .presentationBackground(PokerColors.feltGreen)
        .presentationDragIndicator(.visible)
        .onAppear { withAnimation(.easeOut(duration: 0.45)) { opened = true } }
    }
}
