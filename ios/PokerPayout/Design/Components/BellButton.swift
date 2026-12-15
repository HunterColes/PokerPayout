import SwiftUI

/// The bell (Android's BellButton): mutes or unmutes the cue sounds for this phone. A muted bell is
/// struck through and dimmer. The vibration and the gold flash still come when muted. Holding it opens
/// Sound settings.
struct BellButton: View {
    @AppStorage(PhoneSettings.mutedKey) private var muted = false
    /// Hold: Sound settings.
    var onHold: (() -> Void)?

    var body: some View {
        Button { muted.toggle() } label: {
            Image(systemName: muted ? "bell.slash.fill" : "bell.fill")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(muted ? PokerColors.chalkDim : PokerColors.chalk)
                .frame(width: PokerDimens.minTouch, height: PokerDimens.minTouch)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in onHold?() })
        .accessibilityLabel(muted ? "Unmute cue sounds" : "Mute cue sounds")
        .accessibilityAction(named: "Sound settings") { onHold?() }
    }
}
