import PokerPayoutKit
import SwiftUI

/// Sound settings (Android's Cue sounds, S18, with the quiet cues from Tools > Sound and music): the cue
/// sounds on or off (the same switch as the bell) and their volume, the sound packs with each moment's
/// sound to hear, the vibration and the gold flash, and keeping the screen on while the clock runs. A
/// preview plays even with the cue sounds off: hearing it is the point. Your own sound (`OwnSoundCard`) plays
/// at the changes in place of the pack's, as on Android.
struct SoundSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ClockModel.self) private var clock
    @AppStorage(PhoneSettings.mutedKey) private var muted = false
    @AppStorage(PhoneSettings.volumeKey) private var volume: Double = 1
    @AppStorage(PhoneSettings.soundPackKey) private var packId = SoundPack.standard.id
    @AppStorage(PhoneSettings.vibrateKey) private var vibrate = true
    @AppStorage(PhoneSettings.flashKey) private var flash = true
    @AppStorage(PhoneSettings.keepAwakeKey) private var keepAwake = true
    @State private var ownSound = OwnSoundModel()
    @State private var pickingOwnSound = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    card {
                        Toggle(isOn: Binding(get: { !muted }, set: { muted = !$0 })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Play cue sounds").font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                                Text("A sound 4 s before each level, break and the end.").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                            }
                        }
                        .tint(PokerColors.pokerGold)
                        HStack(spacing: PokerDimens.spacingMedium) {
                            Image(systemName: "speaker.fill").foregroundStyle(PokerColors.chalk)
                            Slider(value: $volume, in: 0...1, step: 0.05).tint(PokerColors.pokerGold)
                                .accessibilityLabel("Cue sound volume")
                            Image(systemName: "speaker.wave.2.fill").foregroundStyle(PokerColors.chalk)
                            Text("\(Int((volume * 100).rounded()))%").font(PokerType.numberM).foregroundStyle(PokerColors.cardWhite)
                                .frame(width: 52, alignment: .trailing)
                        }
                        .opacity(muted ? 0.5 : 1)
                    }
                    if muted {
                        Text("Cue sounds are off, so the clock plays none of these. You can still hear each one here.")
                            .font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                    }
                    OwnSoundCard(model: ownSound, packName: SoundPack.byId(packId).name, onPickFile: { pickingOwnSound = true }) { clock.syncLive() }
                    ForEach(SoundPack.all) { pack in PackCard(pack: pack, selected: pack.id == packId) { packId = pack.id } }
                    Text("More sound packs will come with updates.").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                    PokerEyebrow(text: "Quiet cues").padding(.top, 8)
                    card {
                        toggle("Vibrate", "At each level change and with 1 minute left", $vibrate)
                        PokerDivider()
                        toggle("Flash the clock", "A gold flash at each level change and with 1 minute left", $flash)
                    }
                    PokerEyebrow(text: "Screen").padding(.top, 8)
                    card {
                        toggle("Keep the screen on", "While the clock runs", $keepAwake)
                    }
                }
                .padding(PokerDimens.gutter)
            }
            .background(PokerColors.pokerBlack)
            .navigationTitle("Sound settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.foregroundStyle(PokerColors.pokerGold) } }
        }
        .fileImporter(isPresented: $pickingOwnSound, allowedContentTypes: [.audio]) { result in
            if case let .success(url) = result {
                ownSound.picked(url)
                clock.syncLive()
            }
        }
        .onChange(of: keepAwake) { _, _ in clock.keepAwake() }
        // The pack, the bell and the volume reach the clock's notifications
        .onChange(of: packId) { _, _ in clock.syncLive() }
        .onChange(of: muted) { _, _ in clock.syncLive() }
        .onDisappear { CuePlayer.shared.stop() }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium, content: content)
            .padding(PokerDimens.spacingDefault)
            .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }

    private func toggle(_ title: String, _ note: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                Text(note).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            }
        }
        .tint(PokerColors.pokerGold)
    }
}

/// A sound pack: picked with its radio; picked, it lists each moment with a play button (or "No sound").
private struct PackCard: View {
    let pack: SoundPack
    let selected: Bool
    let onPick: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerCard)
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onPick) {
                HStack(spacing: PokerDimens.spacingMedium) {
                    Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 24)).foregroundStyle(selected ? PokerColors.pokerGold : PokerColors.chalk)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pack.name).font(PokerType.barlow(26, relativeTo: .title2)).foregroundStyle(selected ? PokerColors.pokerGold : PokerColors.cardWhite)
                        Text(pack.description).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                    }
                    Spacer()
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            if selected {
                PokerDivider().padding(.vertical, 6)
                ForEach(CueEvent.allCases, id: \.self) { event in
                    HStack {
                        Text(event.label).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                        Spacer()
                        if pack.file(for: event) != nil {
                            Button { CuePlayer.shared.preview(pack, event) } label: {
                                Image(systemName: "play.fill").font(.system(size: 18)).foregroundStyle(PokerColors.pokerGold)
                                    .frame(width: PokerDimens.minTouch, height: PokerDimens.minTouch)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Play \(pack.name), \(event.label)")
                        } else {
                            Text("No sound").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                                .frame(minHeight: PokerDimens.minTouch)
                        }
                    }
                }
            }
        }
        .padding(PokerDimens.spacingDefault)
        .background(PokerColors.feltGreen, in: shape)
        .overlay(shape.strokeBorder(selected ? PokerColors.darkGold : .clear, lineWidth: 1))
    }
}
