import SwiftUI

/// A tab's empty state until its screens are ported (PLAN.md, phase 4).
struct TabPlaceholder: View {
    let title: String
    let systemImage: String
    let note: String

    var body: some View {
        NavigationStack {
            ZStack {
                PokerColors.feltGreen.ignoresSafeArea()
                VStack(spacing: 12) {
                    Image(systemName: systemImage)
                        .font(.system(size: 44))
                        .foregroundStyle(PokerColors.pokerGold)
                    Text(note)
                        .font(.body)
                        .foregroundStyle(PokerColors.chalk)
                        .multilineTextAlignment(.center)
                }
                .padding(32)
            }
            .navigationTitle(title)
            .toolbarBackground(PokerColors.feltDeep, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
    }
}
