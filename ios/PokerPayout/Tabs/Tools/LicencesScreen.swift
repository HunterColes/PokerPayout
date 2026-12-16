import SwiftUI

/// Licences (the paid Android edition's LicencesScreen.kt and Licence.kt, on the branch `play-store`): the
/// app's own and the typeface's, whole. Android's third, the Apache License, is for libraries the iPhone
/// app doesn't use.
struct LicencesScreen: View {
    @Environment(AppStore.self) private var store

    private struct Licence: Identifiable {
        let id: String
        let title: String
        let note: String
        let paragraphs: [String]

        init(file: String, title: String, note: String) {
            id = file
            self.title = title
            self.note = note
            let text = Bundle.main.url(forResource: file, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            paragraphs = LicencesScreen.paragraphs(text ?? "")
        }
    }

    @State private var licences = [
        Licence(file: "Licences-MIT", title: "Poker Payout", note: "The app's code is under the MIT License."),
        Licence(file: "OFL-BarlowCondensed", title: "Barlow Condensed",
                note: "The typeface of the titles and the clock, under the SIL Open Font License 1.1."),
    ]

    var body: some View {
        VStack(spacing: 0) {
            PokerTopBar(title: "Licences", back: { store.toolsPath.removeLast() })
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    ForEach(licences) { licence in
                        Text(licence.title).font(PokerType.barlow(24, .semiBold, relativeTo: .title3)).foregroundStyle(PokerColors.pokerGold)
                            .accessibilityAddTraits(.isHeader)
                        Text(licence.note).font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
                        ForEach(Array(licence.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                            Text(paragraph).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                        }
                        Spacer().frame(height: PokerDimens.spacingMedium)
                    }
                }
                .padding(.horizontal, PokerDimens.gutter)
                .padding(.bottom, 90)
            }
        }
        .background(PokerColors.pokerBlack)
        .toolbar(.hidden, for: .navigationBar)
    }

    /// The files are wrapped at about 80 characters, which breaks badly on a phone: joins each paragraph's
    /// lines again and leaves out rules drawn with dashes. The words stay as they are.
    nonisolated private static func paragraphs(_ text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .map { $0.allSatisfy { $0 == "-" } ? "" : $0 }
            .split(separator: "")
            .map { $0.joined(separator: " ") }
    }
}
