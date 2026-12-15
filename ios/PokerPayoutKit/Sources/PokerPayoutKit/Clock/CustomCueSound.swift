// Ports core's audio/custom/CustomCueSound.kt and preferences/CustomCueSoundPreferences.kt: the host's own
// sound file for the clock's change cues, its peak and end, and the six phone-only settings under Android's
// keys (`cue_custom_*`). Deliberate difference: `uri` holds the name of the app's own copy of the picked
// file (iOS lends no lasting access to a file elsewhere, as with the music's songs), not a content URI.
// Like Android, no backup carries these: the file is this phone's.

/// A sound file the host picked for the clock's change cues (level up, break start and end, game over).
public struct CustomCueSound: Equatable, Sendable {
    /// The file: on iPhone, the name of the app's own copy.
    public var uri: String
    /// How long it is, measured when it was picked.
    public var lengthMillis: Int64
    /// Where in the file the change should land: the cue starts this long before it.
    public var peakMillis: Int64
    /// Where it stops, with a short fade; 0 plays it to the end.
    public var endMillis: Int64

    public init(uri: String, lengthMillis: Int64, peakMillis: Int64 = 0, endMillis: Int64 = 0) {
        self.uri = uri
        self.lengthMillis = lengthMillis
        self.peakMillis = peakMillis
        self.endMillis = endMillis
    }

    /// The same sound with its peak in 0...length and its end in peak...length (0 stays "to the end").
    public func clamped() -> CustomCueSound {
        let length = max(lengthMillis, 0)
        let peak = min(max(peakMillis, 0), length)
        let end = endMillis <= 0 ? 0 : min(max(endMillis, peak), length)
        return CustomCueSound(uri: uri, lengthMillis: length, peakMillis: peak, endMillis: end)
    }

    /// What plays: up to the end, or the whole file when it plays to the end.
    public var playedMillis: Int64 { endMillis > 0 ? endMillis : lengthMillis }
}

/// Where the phone keeps simple values (UserDefaults in the app, a dictionary in tests).
public protocol PhoneValues: AnyObject {
    func bool(_ key: String) -> Bool?
    func string(_ key: String) -> String?
    func int64(_ key: String) -> Int64?
    func set(_ key: String, _ value: Bool)
    func set(_ key: String, _ value: String)
    func set(_ key: String, _ value: Int64)
    func remove(_ key: String)
}

/// The custom cue sound's settings: whether it plays, the picked file with its peak and end, and whether
/// the file could not be read at the last try. The pack picked stays the fallback; "custom" is `isOn`,
/// not a pack id. The keys are saved data: never rename one.
public final class CustomCueSoundPrefs {
    public static let onKey = "cue_custom_on"
    public static let uriKey = "cue_custom_uri"
    public static let lengthKey = "cue_custom_length_ms"
    public static let peakKey = "cue_custom_peak_ms"
    public static let endKey = "cue_custom_end_ms"
    public static let missingKey = "cue_custom_missing"
    public static let allKeys = [onKey, uriKey, lengthKey, peakKey, endKey, missingKey]

    private let values: PhoneValues

    public init(_ values: PhoneValues) { self.values = values }

    /// Whether the clock's change cues play the picked file instead of the pack's.
    public var isOn: Bool { values.bool(Self.onKey) ?? false }

    public func setOn(_ on: Bool) { values.set(Self.onKey, on) }

    /// The picked file, its peak and end clamped to its length; nil when none was picked.
    public var sound: CustomCueSound? {
        guard let uri = values.string(Self.uriKey) else { return nil }
        return CustomCueSound(
            uri: uri,
            lengthMillis: values.int64(Self.lengthKey) ?? 0,
            peakMillis: values.int64(Self.peakKey) ?? 0,
            endMillis: values.int64(Self.endKey) ?? 0
        ).clamped()
    }

    /// Saves `sound` (a new pick, or a new peak or end), clamped; a newly picked file is no longer missing.
    public func setSound(_ sound: CustomCueSound) {
        let clamped = sound.clamped()
        if values.string(Self.uriKey) != clamped.uri { values.set(Self.missingKey, false) }
        values.set(Self.uriKey, clamped.uri)
        values.set(Self.lengthKey, clamped.lengthMillis)
        values.set(Self.peakKey, clamped.peakMillis)
        values.set(Self.endKey, clamped.endMillis)
    }

    /// Moves the peak (clamped to 0...length, the end kept at or after it); a no-op with no file.
    public func setPeak(_ millis: Int64) {
        guard var sound else { return }
        sound.peakMillis = millis
        setSound(sound)
    }

    /// Moves the end (clamped to peak...length; 0 plays to the end); a no-op with no file.
    public func setEnd(_ millis: Int64) {
        guard var sound else { return }
        sound.endMillis = millis
        setSound(sound)
    }

    /// Whether the file could not be read at the last try.
    public var isMissing: Bool { values.bool(Self.missingKey) ?? false }

    public func setMissing(_ missing: Bool) { values.set(Self.missingKey, missing) }

    /// Forgets the picked file: the pack plays again.
    public func clear() {
        values.set(Self.onKey, false)
        for key in [Self.uriKey, Self.lengthKey, Self.peakKey, Self.endKey] { values.remove(key) }
        values.set(Self.missingKey, false)
    }

    /// The custom cue sound when it is on, picked and readable at the last try; nil plays the pack.
    public var playing: CustomCueSound? {
        guard isOn, !isMissing else { return nil }
        return sound
    }
}
