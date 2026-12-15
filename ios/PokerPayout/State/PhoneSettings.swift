import Foundation

/// This phone's own settings (Android's AudioPreferences and TimerPreferences' welcome), kept in
/// UserDefaults rather than with the night: whether the cue sounds are muted, and the welcome card.
enum PhoneSettings {
    /// The bell (mute the cue sounds). Read with `@AppStorage(PhoneSettings.mutedKey)`.
    static let mutedKey = "cues.muted"
    /// Whether the setup page shows the welcome card (PP-113). Read with `@AppStorage`.
    static let welcomeKey = "welcome.show"

    /// The sound pack picked (Android's `sound_pack`): "classic" or "chimes".
    static let soundPackKey = "cues.pack"
    /// The cue sounds' volume, 0 to 1 (1 by default, as on Android).
    static let volumeKey = "cues.volume"
    /// The quiet cues (PP-083): a vibration and a gold flash at each change and with a minute left.
    static let vibrateKey = "cues.vibrate"
    static let flashKey = "cues.flash"
    /// The screen stays on while the clock runs, unless turned off here.
    static let keepAwakeKey = "clock.keepAwake"

    static var muted: Bool { UserDefaults.standard.bool(forKey: mutedKey) }
    static var soundPack: SoundPack { SoundPack.byId(UserDefaults.standard.string(forKey: soundPackKey)) }
    /// Stored as a Double by the slider: read through NSNumber, since 0.7 isn't exact as a Float.
    static var volume: Float { (UserDefaults.standard.object(forKey: volumeKey) as? NSNumber)?.floatValue ?? 1 }
    static var vibrate: Bool { UserDefaults.standard.object(forKey: vibrateKey) as? Bool ?? true }
    static var flash: Bool { UserDefaults.standard.object(forKey: flashKey) as? Bool ?? true }
    static var keepAwake: Bool { UserDefaults.standard.object(forKey: keepAwakeKey) as? Bool ?? true }

    /// The first launch decides the welcome once (Android's FirstRun): shown on a new install, never
    /// on a phone that already holds a night, and hidden for good when dismissed.
    static func settleWelcome(newInstall: Bool) {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: welcomeKey) == nil else { return }
        defaults.set(newInstall, forKey: welcomeKey)
    }
}
