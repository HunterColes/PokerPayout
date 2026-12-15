import PokerPayoutKit
import SwiftUI

/// The host's own sound for the changes (Android's CueSoundsViewModel's custom part, `cue_custom_*`):
/// on or off, the kept file with its peak and end, whether it went missing or a pick was refused, and the
/// preview's runs. The settings are this phone's (UserDefaults); the file is the app's copy.
@MainActor @Observable
final class OwnSoundModel {
    private(set) var on = false
    private(set) var sound: CustomCueSound?
    private(set) var missing = false
    /// The last pick was a file that can't be played, so nothing changed.
    private(set) var refused = false
    /// Counts the previews started; each new value runs the preview bar once from the start.
    private(set) var previewRun = 0

    private let prefs = CueSoundFiles.prefs

    init() {
        read()
        // A file that went away since the last cue says so at once
        if let uri = sound?.uri, !missing, !CueSoundFiles.exists(uri) {
            prefs.setMissing(true)
            read()
        }
    }

    /// The preview bar's length: the end, or the whole file when it plays to the end.
    var barMillis: Int64 { sound?.playedMillis ?? 0 }

    private func read() {
        on = prefs.isOn
        sound = prefs.sound
        missing = prefs.isMissing
    }

    /// The file picker came back: keeps the file and turns it on; the old peak carries over, clamped.
    func picked(_ url: URL) {
        guard let kept = CueSoundFiles.keep(url) else {
            refused = true
            return
        }
        refused = false
        let old = prefs.sound
        if let old, old.uri != kept.uri { CueSoundFiles.forget(old.uri) }
        var sound = kept
        sound.peakMillis = old?.peakMillis ?? 0
        prefs.setSound(sound)
        prefs.setMissing(false)
        prefs.setOn(true)
        read()
    }

    func setOn(_ on: Bool) {
        if on && prefs.sound == nil { return }
        prefs.setOn(on)
        read()
    }

    func setPeak(_ millis: Int64) {
        prefs.setPeak(millis)
        read()
    }

    /// Where the file stops; 0 plays it to the end.
    func setEnd(_ millis: Int64) {
        prefs.setEnd(millis)
        read()
    }

    /// Plays the file from the start to its end, even with the sound off, and runs the preview bar.
    func preview() {
        guard let sound = prefs.sound else { return }
        let played = CuePlayer.shared.previewFile(sound.uri, endMillis: sound.endMillis)
        if !played { prefs.setMissing(true) }
        read()
        if played { previewRun += 1 }
    }

    /// Lets go of the file: its copy is deleted and the pack plays again.
    func stop() {
        let uri = prefs.sound?.uri
        prefs.clear()
        refused = false
        read()
        if let uri { CueSoundFiles.forget(uri) }
    }
}

/// Sound settings' "Your own sound" (Android's OwnSoundCard, S18): on or off (on with no file opens the
/// picker), then, with it on, the file's length, the peak and end, and the preview with its bar; Choose
/// another file and "Use <pack> again" whenever a file is kept. A file gone since the last cue, or a pick
/// that can't be played, says so in one line.
struct OwnSoundCard: View {
    @Bindable var model: OwnSoundModel
    let packName: String
    /// Opens the file picker (on the sheet's root: a picker presented from inside the scrolling card
    /// came up only now and then); the pick comes back through `model.picked`.
    let onPickFile: () -> Void
    /// Something the clock plays changed: the notifications follow.
    let onChange: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerCard)
        VStack(alignment: .leading, spacing: PokerDimens.spacingSmall) {
            Toggle(isOn: Binding(get: { model.on }, set: { on in
                if on && model.sound == nil { onPickFile() } else { model.setOn(on); onChange() }
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your own sound").font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                    Text(model.on
                         ? "Plays at each new level, break and the game over. 1 minute left and the big moments stay \(packName)."
                         : "Pick a sound file on this phone to play at each change. \(packName) plays the rest.")
                        .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(PokerColors.pokerGold)
            if model.missing, model.sound != nil { notice("Your sound file can't be found; playing \(packName) instead.") }
            if model.refused { notice("That file can't be played. Try another one.") }
            if model.on, let sound = model.sound { details(sound) }
            if model.sound != nil || model.refused {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: PokerDimens.spacingSmall) { fileActions }
                    VStack(alignment: .leading, spacing: PokerDimens.spacingSmall) { fileActions }
                }
            }
        }
        .padding(PokerDimens.spacingDefault)
        .background(PokerColors.feltGreen, in: shape)
        .overlay(shape.strokeBorder(model.on ? PokerColors.darkGold : .clear, lineWidth: 1))
    }

    @ViewBuilder private var fileActions: some View {
        Button(action: onPickFile) {
            Label("Choose another file", systemImage: "folder")
                .font(PokerType.labelLarge).foregroundStyle(PokerColors.pokerGold)
                .padding(.horizontal, 14)
                .frame(height: PokerDimens.buttonHeightSmall)
                .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerControl).strokeBorder(PokerColors.feltEdge, lineWidth: 1))
                .frame(minHeight: PokerDimens.minTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        if model.sound != nil {
            PokerButton(text: "Use \(packName) again", variant: .text, small: true) {
                model.stop()
                onChange()
            }
        }
    }

    /// The kept file's length, its peak, its end (or to the end), and the preview bar with its button.
    @ViewBuilder private func details(_ sound: CustomCueSound) -> some View {
        PokerDivider()
        Text("Your file · \(Self.seconds(sound.lengthMillis)) long").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
        SecondsSlider(label: "Peak", hint: "The change lands here", millis: sound.peakMillis, range: 0...sound.lengthMillis) {
            model.setPeak($0)
            onChange()
        }
        Toggle(isOn: Binding(get: { sound.endMillis == 0 }, set: { toEnd in
            model.setEnd(toEnd ? 0 : sound.lengthMillis)
            onChange()
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Play to the end").font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                Text("Turn off to stop it sooner").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            }
        }
        .tint(PokerColors.pokerGold)
        if sound.endMillis > 0 {
            SecondsSlider(label: "Ends at", hint: "Fades out here", millis: sound.endMillis, range: sound.peakMillis...sound.lengthMillis) {
                model.setEnd($0)
                onChange()
            }
        }
        PokerDivider()
        PreviewBar(barMillis: model.barMillis, markMillis: sound.peakMillis, run: model.previewRun)
        PokerButton(text: "Preview", systemImage: "play.fill", fullWidth: true) { model.preview() }
    }

    private func notice(_ text: String) -> some View {
        HStack(alignment: .top, spacing: PokerDimens.spacingSmall) {
            Image(systemName: "info.circle").foregroundStyle(PokerColors.pokerGold).accessibilityHidden(true)
            Text(text).font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Seconds with one decimal ("8.0 s").
    static func seconds(_ millis: Int64) -> String { String(format: "%.1f s", Double(millis) / 1_000) }
}

/// A point in the file, in 0.1 s steps: its name, what it does and its value ("Peak 8.0 s") over a slider.
/// VoiceOver hears the name and the value in seconds. The value is saved when the drag ends.
private struct SecondsSlider: View {
    let label: String
    let hint: String
    let millis: Int64
    let range: ClosedRange<Int64>
    let onMillis: (Int64) -> Void
    @State private var dragging: Double?

    var body: some View {
        let shown = Int64(dragging ?? Double(millis))
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: PokerDimens.spacingMedium) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                    Text(hint).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                }
                Spacer()
                Text(OwnSoundCard.seconds(shown)).font(PokerType.numberM).foregroundStyle(PokerColors.pokerGold)
                    .frame(minWidth: 56, alignment: .trailing)
            }
            let low = Double(range.lowerBound)
            let high = max(Double(range.upperBound), low + 100)
            Slider(value: Binding(get: { min(max(dragging ?? Double(millis), low), high) }, set: { dragging = $0 }),
                   in: low...high, step: 100) { editing in
                if !editing, let dragging {
                    onMillis(Int64((dragging / 100).rounded()) * 100)
                    self.dragging = nil
                }
            }
            .tint(PokerColors.pokerGold)
            .frame(minHeight: PokerDimens.minTouch)
            .accessibilityLabel(label)
            .accessibilityValue(String(format: "%.1f seconds", Double(shown) / 1_000))
        }
    }
}

/// The preview: a bar the length of what plays, with a "Change" mark at the peak. Each new `run` fills it
/// from the start in real time, so the host sees the peak land on the mark.
private struct PreviewBar: View {
    let barMillis: Int64
    let markMillis: Int64
    let run: Int
    @State private var start: Date?
    /// The last run reached the end: the bar stays full, as Android's does.
    @State private var filled = false

    var body: some View {
        let mark = barMillis > 0 ? min(max(Double(markMillis) / Double(barMillis), 0), 1) : 0
        VStack(alignment: .leading, spacing: PokerDimens.spacingSmall) {
            TimelineView(.animation(paused: start == nil)) { context in
                let progress = start.map { min(max(context.date.timeIntervalSince($0) * 1_000 / Double(max(barMillis, 1)), 0), 1) } ?? (filled ? 1 : 0)
                GeometryReader { geometry in
                    let width = geometry.size.width
                    let x = min(max(width * mark, 1.5), width - 1.5)
                    ZStack(alignment: .leading) {
                        Capsule().fill(PokerColors.feltDeep).frame(height: 8)
                        Capsule().fill(PokerColors.pokerGold).frame(width: width * progress, height: 8)
                        Rectangle().fill(PokerColors.cardWhite).frame(width: 3, height: 20).offset(x: x - 1.5)
                    }
                    .frame(height: 20)
                }
                .frame(height: 20)
            }
            GeometryReader { geometry in
                Text("Change").font(PokerType.labelLarge).foregroundStyle(PokerColors.cardWhite)
                    .fixedSize()
                    .position(x: min(max(geometry.size.width * mark, 28), geometry.size.width - 28), y: 9)
            }
            .frame(height: 18)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview, the change at \(OwnSoundCard.seconds(markMillis))")
        .onChange(of: run) { _, _ in
            guard barMillis > 0 else { return }
            let now = Date.now
            start = now
            filled = false
            Task {
                try? await Task.sleep(for: .milliseconds(barMillis + 100))
                if start == now {
                    start = nil
                    filled = true
                }
            }
        }
    }
}
