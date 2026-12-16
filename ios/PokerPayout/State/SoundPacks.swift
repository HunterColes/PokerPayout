import AVFoundation
import PokerPayoutKit

/// A set of cue sounds, one slot per `CueEvent` (Android's SoundPacks.kt). An empty slot is silent; the
/// vibration and the flash still come. The change sounds start `ClockCueTimes.defaultLeadMillis` before
/// the change and peak on it. The files are Android's `res/raw` sounds converted to CAF (iOS can't play
/// Ogg), so the notifications can play them too.
struct SoundPack: Identifiable, Equatable {
    /// Saved as the host's choice: never change it once the pack has shipped.
    let id: String
    let name: String
    let description: String
    let sounds: [CueEvent: String]

    /// The sound file (in the app bundle) for `event`, or nil when the slot is empty.
    func file(for event: CueEvent) -> String? { sounds[event].map { "\($0).caf" } }

    /// The sounds the clock has always played: the cue sound at every change, nothing with a minute left.
    static let classic = SoundPack(
        id: "classic", name: "Classic", description: "One sound at every change.",
        sounds: [.levelUp: "blind_level_up", .breakStart: "blind_level_up", .breakEnd: "blind_level_up",
                 .gameOver: "blind_level_up", .champion: "blind_level_up"]
    )

    /// Bells for every moment, padded so the strike lands on the change.
    static let chimes = SoundPack(
        id: "chimes", name: "Chimes", description: "Bells for every moment, a soft one with a minute left.",
        sounds: [.levelUp: "cue_chimes_level_up", .oneMinute: "cue_chimes_one_minute", .breakStart: "cue_chimes_break_start",
                 .breakEnd: "cue_chimes_break_end", .gameOver: "cue_chimes_game_over", .bigMoment: "cue_chimes_big_moment",
                 .champion: "cue_chimes_champion"]
    )

    /// The pack until the host picks one (Android's is Classic).
    static let standard = chimes

    static let all = [chimes, classic]

    /// The pack saved as `id`, or the standard one.
    static func byId(_ id: String?) -> SoundPack { all.first { $0.id == id } ?? standard }
}

extension CueEvent {
    /// "New level", as Cue sounds lists them.
    var label: String {
        switch self {
        case .levelUp: "New level"
        case .oneMinute: "1 minute left"
        case .breakStart: "Break starts"
        case .breakEnd: "Break ends"
        case .gameOver: "Game over"
        case .bigMoment: "Bubble, final table, heads-up"
        case .champion: "Champion"
        }
    }
}

/// Plays the cue sounds (Android's SoundManager): over other audio, which dips while one sounds, and
/// heard with the ring switch on silent, as a clock across the room must be.
@MainActor
final class CuePlayer: NSObject, AVAudioPlayerDelegate {
    static let shared = CuePlayer()
    private var player: AVAudioPlayer?

    /// `event`'s sound in the picked pack, unless the cue sounds are muted.
    func play(_ event: CueEvent) {
        guard !PhoneSettings.muted, let file = PhoneSettings.soundPack.file(for: event) else { return }
        play(file: file)
    }

    /// Cue sounds' preview: plays even with the cue sounds off, since hearing it is the point.
    func preview(_ pack: SoundPack, _ event: CueEvent) {
        guard let file = pack.file(for: event) else { return }
        play(file: file)
    }

    func stop() {
        fade?.cancel()
        guard let player, player.isPlaying else { return }
        player.stop()
        // A stopped player doesn't report that it finished: bring the other audio back up here
        audioPlayerDidFinishPlaying(player, successfully: true)
    }

    /// The custom cue sound's file (`uri`, the app's copy) from `offsetMillis` in, fading out over the last
    /// 0.3 s before `endMillis` (0: to the end). Muted, nothing plays but it counts as opened, as on
    /// Android, so the pack doesn't play instead. False when the file can't be opened.
    func playFile(_ uri: String, offsetMillis: Int64, endMillis: Int64) -> Bool {
        PhoneSettings.muted || startFile(uri, offsetMillis: offsetMillis, endMillis: endMillis)
    }

    /// Sound settings' preview of the custom file, from the start: plays even with the cue sounds off.
    func previewFile(_ uri: String, endMillis: Int64) -> Bool {
        startFile(uri, offsetMillis: 0, endMillis: endMillis)
    }

    private var fade: Task<Void, Never>?
    private static let fadeMillis: Int64 = 300

    private func startFile(_ uri: String, offsetMillis: Int64, endMillis: Int64) -> Bool {
        guard let url = CueSoundFiles.url(uri), (try? AVAudioPlayer(contentsOf: url)) != nil else { return false }
        #if DEBUG
        NSLog("CuePlayer: own sound from %lld ms, ending at %lld ms", offsetMillis, endMillis)
        #endif
        play(url: url, offset: Double(max(offsetMillis, 0)) / 1_000)
        guard endMillis > 0, let player else { return true }
        let playMillis = endMillis - max(offsetMillis, 0)
        let fadeMillis = min(Self.fadeMillis, max(playMillis, 0))
        fade = Task { [weak self, weak player] in
            try? await Task.sleep(for: .milliseconds(playMillis - fadeMillis))
            guard !Task.isCancelled, let player, player === self?.player else { return }
            player.setVolume(0, fadeDuration: Double(fadeMillis) / 1_000)
            try? await Task.sleep(for: .milliseconds(fadeMillis))
            guard !Task.isCancelled, player === self?.player else { return }
            player.stop()
            self?.audioPlayerDidFinishPlaying(player, successfully: true)
        }
        return true
    }

    private func play(file: String) {
        guard let url = Bundle.main.url(forResource: file, withExtension: nil) else { return }
        play(url: url, offset: 0)
    }

    private func play(url: URL, offset: TimeInterval) {
        fade?.cancel()
        let music = MusicPlayer.shared
        if music.playing {
            // Our own music is playing: the session is its, and the music dips under the cue
            music.cueStarted()
        } else {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, options: [.mixWithOthers, .duckOthers])
            try? session.setActive(true)
        }
        player?.stop()
        player = try? AVAudioPlayer(contentsOf: url)
        player?.delegate = self
        player?.volume = SimulatorSound.silent ? 0 : PhoneSettings.volume
        if offset > 0 { player?.currentTime = offset }
        if player?.play() != true { music.cueEnded() }
    }

    /// Done: the music, or other apps' audio, comes back up.
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            let music = MusicPlayer.shared
            music.cueEnded()
            if !music.playing { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        }
    }
}
