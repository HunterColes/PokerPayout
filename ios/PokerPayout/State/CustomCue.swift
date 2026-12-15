import AVFoundation
import PokerPayoutKit

/// UserDefaults as the Kit's `PhoneValues`, for this phone's own settings.
final class DefaultsValues: PhoneValues {
    private let defaults: UserDefaults
    init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }
    func bool(_ key: String) -> Bool? { defaults.object(forKey: key) as? Bool }
    func string(_ key: String) -> String? { defaults.string(forKey: key) }
    func int64(_ key: String) -> Int64? { (defaults.object(forKey: key) as? NSNumber)?.int64Value }
    func set(_ key: String, _ value: Bool) { defaults.set(value, forKey: key) }
    func set(_ key: String, _ value: String) { defaults.set(value, forKey: key) }
    func set(_ key: String, _ value: Int64) { defaults.set(NSNumber(value: value), forKey: key) }
    func remove(_ key: String) { defaults.removeObject(forKey: key) }
}

/// The host's own cue sound file (Android's CueSoundFiles): the file picked from Files is copied into the
/// app's storage, since iOS lends no lasting access to a file elsewhere (as with the music's songs). The
/// copy's name is the setting's `uri`. Like Android, no backup carries it: it is this phone's.
///
/// The notifications can't start a sound part way in or stop it early, so a copy for them is kept in
/// Library/Sounds, cut to what plays (to the end, or the end mark) and at most 30 s, as iOS requires.
@MainActor
enum CueSoundFiles {
    static let prefs = CustomCueSoundPrefs(DefaultsValues())

    /// The longest notification sound iOS plays; a longer one plays the default sound.
    private static let maxNotificationSeconds = 29.9

    private static var folder: URL? {
        guard let support = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        else { return nil }
        let folder = support.appending(path: "CueSound", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static var soundsFolder: URL? {
        guard let library = try? FileManager.default.url(for: .libraryDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        else { return nil }
        let folder = library.appending(path: "Sounds", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func url(_ uri: String) -> URL? { folder?.appending(path: uri) }

    /// Copies the file at `picked` (from the file picker) into the app and measures it; nil when it can't
    /// be played or has no length, and then nothing is kept.
    static func keep(_ picked: URL) -> CustomCueSound? {
        let scoped = picked.startAccessingSecurityScopedResource()
        defer { if scoped { picked.stopAccessingSecurityScopedResource() } }
        guard let folder else { return nil }
        let name = "\(UUID().uuidString.prefix(8))-\(picked.lastPathComponent)"
        let copy = folder.appending(path: name)
        do { try FileManager.default.copyItem(at: picked, to: copy) } catch { return nil }
        guard let player = try? AVAudioPlayer(contentsOf: copy), player.duration > 0 else {
            try? FileManager.default.removeItem(at: copy)
            return nil
        }
        return CustomCueSound(uri: name, lengthMillis: Int64((player.duration * 1_000).rounded()))
    }

    /// Whether the app's copy is still there and opens.
    static func exists(_ uri: String) -> Bool {
        guard let url = url(uri), FileManager.default.fileExists(atPath: url.path) else { return false }
        return (try? AVAudioPlayer(contentsOf: url)) != nil
    }

    /// Deletes a copy the host no longer uses, and the notifications' copy with it.
    static func forget(_ uri: String) {
        if let url = url(uri) { try? FileManager.default.removeItem(at: url) }
        removeNotificationCopies()
    }

    // MARK: - The notifications' copy

    /// The notifications' copy of the custom sound when it plays: its file name in Library/Sounds.
    static var notificationSound: String? {
        guard let sound = prefs.playing, let folder = soundsFolder else { return nil }
        let name = notificationName(sound)
        return FileManager.default.fileExists(atPath: folder.appending(path: name).path) ? name : nil
    }

    /// Writes the notifications' copy for the current setting, cut to what plays; a no-op when it's there.
    /// Each cut has its own name, since iOS keeps playing a sound it has seen under the same name.
    static func prepareNotificationSound() {
        guard let sound = prefs.playing, let source = url(sound.uri), let folder = soundsFolder else {
            removeNotificationCopies()
            return
        }
        let name = notificationName(sound)
        let target = folder.appending(path: name)
        if FileManager.default.fileExists(atPath: target.path) { return }
        removeNotificationCopies()
        do {
            let input = try AVAudioFile(forReading: source)
            let format = input.processingFormat
            let seconds = min(Double(sound.playedMillis) / 1_000, maxNotificationSeconds)
            var frames = AVAudioFrameCount(min(Double(input.length), seconds * format.sampleRate))
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: format.channelCount, AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
            ]
            let output = try AVAudioFile(forWriting: target, settings: settings, commonFormat: format.commonFormat, interleaved: format.isInterleaved)
            let chunk: AVAudioFrameCount = 32_768
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { return }
            while frames > 0 {
                try input.read(into: buffer, frameCount: min(chunk, frames))
                if buffer.frameLength == 0 { break }
                try output.write(from: buffer)
                frames -= min(frames, buffer.frameLength)
            }
        } catch {
            try? FileManager.default.removeItem(at: target)
        }
    }

    private static func notificationName(_ sound: CustomCueSound) -> String {
        // The copy's name starts with its own 8 random characters: stable across launches, unlike hashValue
        "cue_custom_\(sound.uri.prefix(8))_\(sound.playedMillis).caf"
    }

    private static func removeNotificationCopies() {
        guard let folder = soundsFolder,
              let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        for name in names where name.hasPrefix("cue_custom_") { try? FileManager.default.removeItem(at: folder.appending(path: name)) }
    }
}
