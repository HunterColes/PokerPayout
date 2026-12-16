import AVFoundation
import MediaPlayer
import Observation
import PokerPayoutKit
import UniformTypeIdentifiers

/// The Kit's song (MediaPlayer has a MusicTrack of its own).
private typealias PlaylistTrack = Playlist.Track

/// The music (Tools > Sound > Music; Android's MusicPlayer, MusicPreferences, MusicLibrary and
/// TournamentMusicLink): one AVAudioPlayer at a time playing the `Playlist`, which is saved whenever it
/// changes (never per tick).
///
/// Songs are the host's own files, picked in Files. Each is copied into the app's own storage when it is
/// added, so it plays whether or not the original stays where it was (an iCloud file need not be downloaded
/// again, a file moved later still plays); removing a song deletes the copy. A song whose copy is gone is
/// marked missing and passed over.
///
/// The music plays on in the background and with the screen locked, as music apps do, with the Lock Screen's
/// controls; a call pauses it and it carries on afterwards, and headphones coming out pause it. The cue sounds
/// dip it while they sound. "Play with the clock" follows the clock through `followClock`.
@MainActor
@Observable
final class MusicPlayer: NSObject {
    static let shared = MusicPlayer()

    private(set) var playlist: Playlist
    /// Playing, or about to.
    private(set) var playing = false
    /// Songs whose files can't be found or played.
    private(set) var missing: Set<String> = []
    var volume: Float { didSet { defaults.set(volume, forKey: Self.volumeKey); applyVolume() } }
    /// "Play with the clock".
    var autoPlay: Bool { didSet { defaults.set(autoPlay, forKey: Self.autoPlayKey); clockChanged() } }
    var breakMusic: BreakMusic { didSet { defaults.set(breakMusic.rawValue, forKey: Self.breakMusicKey); clockChanged() } }

    /// Songs in the list, and not one of them can be played.
    var nothingPlayable: Bool { !playlist.isEmpty && playlist.tracks.allSatisfy { missing.contains($0.ref) } }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let folder: URL?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var loadedRef: String?
    @ObservationIgnored private var random = SystemRandomNumberGenerator()
    @ObservationIgnored private var quiet = false
    @ObservationIgnored private var cueDucked = false
    @ObservationIgnored private var pausedForInterruption = false
    @ObservationIgnored private var autoPlayState = MusicAutoPlay()
    @ObservationIgnored private var lastPhase: ClockPhase = .idle
    @ObservationIgnored private var cueOver: Task<Void, Never>?
    @ObservationIgnored private lazy var delegate = Delegate(owner: self)

    /// Previous, this far into a song, starts it again; earlier, it goes to the song before.
    private static let restartSeconds: TimeInterval = 3
    /// The longest a cue sounds: past this the music comes back up whatever the cue says.
    private static let maxCue = Duration.seconds(15)

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        folder = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: "Music", directoryHint: .isDirectory)
        if let folder { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        playlist = PlaylistCodec.decode(defaults.string(forKey: Self.playlistKey))
        volume = defaults.object(forKey: Self.volumeKey) == nil ? 0.8 : defaults.float(forKey: Self.volumeKey)
        autoPlay = defaults.bool(forKey: Self.autoPlayKey)
        breakMusic = BreakMusic(rawValue: defaults.string(forKey: Self.breakMusicKey) ?? "") ?? .keep
        super.init()
        missing = Set(playlist.tracks.map(\.ref).filter { !exists($0) })
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(interrupted(_:)), name: AVAudioSession.interruptionNotification, object: nil)
        center.addObserver(self, selector: #selector(routeChanged(_:)), name: AVAudioSession.routeChangeNotification, object: nil)
        setUpRemoteCommands()
    }

    // MARK: - The buttons

    /// Plays the current song from where it was paused (the first song with none yet).
    func play() {
        guard let ref = playlist.current?.ref else { return }
        pausedForInterruption = false
        if ref == loadedRef, let player {
            startSession()
            setPlaying(player.play())
        } else {
            load(ref, startAt: savedPosition(ref), andPlay: true)
        }
    }

    func pause() {
        pauseHere()
        pausedForInterruption = false
    }

    func toggle() { playing ? pause() : play() }

    /// On to the next song (a new shuffle pass after the last; with repeat off, it stops there).
    func next() {
        let step = playlist.advance(manual: true, missing: missing, using: &random)
        moveTo(step.playlist, ended: step.ended)
    }

    /// Back to the start of the song, or, in its first seconds, to the song before.
    func previous() {
        if let player, player.currentTime > Self.restartSeconds {
            player.currentTime = 0
            savePosition(loadedRef, 0)
        } else {
            moveTo(playlist.previous(missing: missing), ended: false)
        }
    }

    /// Plays song `ref` from its start (a tap on it in the list). One marked missing is tried again.
    func playTrack(_ ref: String) {
        guard playlist.tracks.contains(where: { $0.ref == ref }) else { return }
        if ref == loadedRef, let player { player.currentTime = 0 } else { releasePlayer() }
        savePosition(nil, 0)
        missing.remove(ref)
        save(playlist.select(ref))
        play()
    }

    // MARK: - The list

    /// Copies the files the host picked into the app's storage and adds them, each named from its file name.
    func add(_ urls: [URL]) {
        var tracks: [PlaylistTrack] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let folder else { continue }
            let stored = "\(UUID().uuidString.prefix(8))-\(url.lastPathComponent)"
            do {
                try FileManager.default.copyItem(at: url, to: folder.appending(path: stored))
                tracks.append(PlaylistTrack(ref: "file:\(stored)", title: TrackTitles.fromFileName(url.lastPathComponent)))
            } catch {
                continue
            }
        }
        guard !tracks.isEmpty else { return }
        save(playlist.add(tracks, using: &random))
    }

    /// Takes song `ref` off the list (and deletes its copy); if it was playing, the next one plays.
    func remove(_ ref: String) {
        let before = playlist
        let after = before.remove(ref)
        guard after != before else { return }
        if let url = url(ref) { try? FileManager.default.removeItem(at: url) }
        missing.remove(ref)
        if ref == before.currentRef { moveTo(after, ended: after.isEmpty) } else { save(after) }
    }

    func move(from: Int, to: Int) { save(playlist.move(from: from, to: to)) }
    func setShuffle(_ on: Bool) { save(playlist.withShuffle(on, using: &random)) }

    func cycleRepeat() {
        var next = playlist
        next.repeatMode = playlist.repeatMode.next
        save(next)
    }

    // MARK: - The clock and the cues

    /// "Play with the clock": called at every look the clock takes (each second while it runs, and at each
    /// change), with the phase it is in.
    func followClock(_ phase: ClockPhase) {
        lastPhase = phase
        clockChanged()
    }

    private func clockChanged() {
        let step = autoPlayState.update(lastPhase, autoPlay: autoPlay, breakMusic: breakMusic)
        if quiet != step.quiet {
            quiet = step.quiet
            applyVolume()
        }
        switch step.play {
        case true?: play()
        case false?: pause()
        case nil: break
        }
    }

    /// A cue is sounding: the music dips until it ends (or 15 s, whatever the cue says).
    func cueStarted() {
        cueDucked = true
        applyVolume()
        cueOver?.cancel()
        cueOver = Task { [weak self] in
            try? await Task.sleep(for: Self.maxCue)
            if !Task.isCancelled { self?.cueEnded() }
        }
    }

    func cueEnded() {
        cueOver?.cancel()
        cueDucked = false
        applyVolume()
    }

    // MARK: - Inside

    private func save(_ next: Playlist) {
        playlist = next
        defaults.set(PlaylistCodec.encode(next), forKey: Self.playlistKey)
        updateNowPlaying()
    }

    /// Goes to `next`'s current song: playing it if music was playing and the list hasn't ended.
    private func moveTo(_ next: Playlist, ended: Bool) {
        let keepPlaying = playing && !ended
        releasePlayer()
        savePosition(nil, 0)
        save(next)
        if keepPlaying, let ref = next.current?.ref { load(ref, startAt: 0, andPlay: true) } else { stopped() }
    }

    private func load(_ ref: String, startAt: TimeInterval, andPlay: Bool) {
        releasePlayer()
        guard let url = url(ref), let fresh = try? AVAudioPlayer(contentsOf: url) else {
            songFailed(ref, wasPlaying: andPlay)
            return
        }
        fresh.delegate = delegate
        fresh.prepareToPlay()
        if startAt > 0, startAt < fresh.duration { fresh.currentTime = startAt }
        player = fresh
        loadedRef = ref
        applyVolume()
        guard andPlay else { return }
        startSession()
        if fresh.play() {
            setPlaying(true)
        } else {
            songFailed(ref, wasPlaying: true)
        }
    }

    fileprivate func songEnded() {
        let step = playlist.advance(manual: false, missing: missing, using: &random)
        moveTo(step.playlist, ended: step.ended)
    }

    /// Song `ref` can't be played: marked missing, and the next one that can plays instead.
    private func songFailed(_ ref: String?, wasPlaying: Bool) {
        releasePlayer()
        if let ref { missing.insert(ref) }
        playing = wasPlaying
        let step = playlist.advance(manual: true, missing: missing, using: &random)
        moveTo(step.playlist, ended: step.ended || nothingPlayable)
    }

    /// Pauses, keeping the place in the song for next time.
    private func pauseHere() {
        if let player {
            player.pause()
            savePosition(loadedRef, player.currentTime)
        }
        setPlaying(false)
    }

    private func stopped() {
        pausedForInterruption = false
        setPlaying(false)
    }

    private func setPlaying(_ now: Bool) {
        playing = now
        updateNowPlaying()
    }

    private func applyVolume() {
        player?.volume = SimulatorSound.silent ? 0 : MusicVolume.of(volume, quiet: quiet, ducked: cueDucked)
    }

    private func releasePlayer() {
        player?.stop()
        player = nil
        loadedRef = nil
    }

    /// Music is the app's main sound: it plays with the ring switch on silent and stops other apps' music.
    private func startSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
    }

    // MARK: Files and saving

    private func url(_ ref: String) -> URL? {
        guard ref.hasPrefix("file:"), let folder else { return nil }
        return folder.appending(path: String(ref.dropFirst(5)))
    }

    private func exists(_ ref: String) -> Bool { url(ref).map { FileManager.default.fileExists(atPath: $0.path) } ?? false }

    private func savedPosition(_ ref: String) -> TimeInterval {
        defaults.string(forKey: Self.positionRefKey) == ref ? defaults.double(forKey: Self.positionKey) : 0
    }

    private func savePosition(_ ref: String?, _ seconds: TimeInterval) {
        defaults.set(ref, forKey: Self.positionRefKey)
        defaults.set(max(seconds, 0), forKey: Self.positionKey)
    }

    static let playlistKey = "music.playlist"
    static let volumeKey = "music.volume"
    static let autoPlayKey = "music.autoPlay"
    static let breakMusicKey = "music.breakMusic"
    private static let positionRefKey = "music.positionRef"
    private static let positionKey = "music.positionSeconds"

    // MARK: Interruptions, headphones and the Lock Screen

    /// A call or an alarm pauses the music; it plays again when that's over, if iOS says it may.
    @objc nonisolated private func interrupted(_ note: Notification) {
        let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
        let options = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt).map(AVAudioSession.InterruptionOptions.init)
        Task { @MainActor in
            switch type {
            case .began?:
                guard self.playing else { return }
                self.pauseHere()
                self.pausedForInterruption = true
            case .ended?:
                if self.pausedForInterruption, options?.contains(.shouldResume) == true { self.play() }
            default: break
            }
        }
    }

    /// Headphones out: pause, as every music player does, rather than play to the room.
    @objc nonisolated private func routeChanged(_ note: Notification) {
        let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt).flatMap(AVAudioSession.RouteChangeReason.init)
        guard reason == .oldDeviceUnavailable else { return }
        Task { @MainActor in self.pause() }
    }

    private func setUpRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.play() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.toggle() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let current = playlist.current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [MPMediaItemPropertyTitle: current.title, MPMediaItemPropertyArtist: "Poker Payout"]
        if let player, loadedRef == current.ref {
            info[MPMediaItemPropertyPlaybackDuration] = player.duration
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = player.currentTime
        }
        info[MPNowPlayingInfoPropertyPlaybackRate] = playing ? 1.0 : 0.0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// Hears the player's end and errors (AVAudioPlayer's delegate runs off the main actor).
    private final class Delegate: NSObject, AVAudioPlayerDelegate {
        weak var owner: MusicPlayer?

        init(owner: MusicPlayer) { self.owner = owner }

        func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
            Task { @MainActor [weak owner] in owner?.songEnded() }
        }

        func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
            Task { @MainActor [weak owner] in owner?.songEnded() }
        }
    }
}
