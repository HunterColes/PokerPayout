// Ports core/audio/music/Playlist.kt, PlaylistCodec.kt, TrackTitles (MusicLibrary.kt), MusicAutoPlay.kt (BreakMusic,
// MusicStep, MusicAutoPlay) and MusicVolume (MusicPlayer.kt). Nothing here plays a sound.
import Foundation

/// A song: where it is (`ref`) and what to call it. On the iPhone a ref names a copy of the file the host
/// picked, kept in the app's own storage ("file:<name>").
public struct MusicTrack: Equatable, Hashable, Sendable {
    public var ref: String
    public var title: String

    public init(ref: String, title: String) {
        self.ref = ref
        self.title = title
    }
}

/// What happens at the end of a song. The raw values are saved: never rename one.
public enum RepeatMode: String, CaseIterable, Sendable {
    /// Through the list once, then stop.
    case off = "OFF"
    /// Round the list again and again.
    case all = "ALL"
    /// The same song again.
    case one = "ONE"

    /// The next mode on the repeat button: off, all, one, off.
    public var next: RepeatMode { Self.allCases[(Self.allCases.firstIndex(of: self)! + 1) % Self.allCases.count] }
}

/// The music playlist as a value: the songs in the host's order, the one playing (`currentRef`), shuffle and
/// its order, and repeat. Every change returns a new playlist. Songs are known by their ref, so moving or
/// removing one never loses the place.
///
/// Shuffle plays every song once in a random order (the song playing when it is turned on goes first), then
/// deals a new order for the next pass. The random numbers come from the caller, so a test can seed them.
public struct Playlist: Equatable, Sendable {
    /// `MusicTrack`, by a name an app that also imports MediaPlayer can use.
    public typealias Track = MusicTrack

    public var tracks: [MusicTrack]
    public var currentRef: String?
    public var shuffle: Bool
    /// While `shuffle` is on: every ref once, in the order they play.
    public var shuffleOrder: [String]
    public var repeatMode: RepeatMode

    public init(tracks: [MusicTrack] = [], currentRef: String? = nil, shuffle: Bool = false, shuffleOrder: [String] = [], repeatMode: RepeatMode = .off) {
        self.tracks = tracks
        self.currentRef = currentRef
        self.shuffle = shuffle
        self.shuffleOrder = shuffleOrder
        self.repeatMode = repeatMode
    }

    /// The song playing, or next to play; nil with no songs.
    public var current: MusicTrack? { tracks.first { $0.ref == currentRef } }
    public var isEmpty: Bool { tracks.isEmpty }
    /// The refs in the order they play.
    public var playOrder: [String] { shuffle ? shuffleOrder : tracks.map(\.ref) }
    /// 1-based place of the current song in `playOrder` ("song 2 of 5"); 0 with none.
    public var position: Int { (currentRef.flatMap { playOrder.firstIndex(of: $0) } ?? -1) + 1 }

    /// The same playlist with its parts agreeing: a shuffle order with every song once, and a current song in
    /// the list. A playlist read back from storage goes through this.
    public func normalized() -> Playlist {
        var seen = Set<String>()
        let unique = tracks.filter { seen.insert($0.ref).inserted }
        let refs = unique.map(\.ref)
        var kept: [String] = []
        for ref in shuffleOrder where refs.contains(ref) && !kept.contains(ref) { kept.append(ref) }
        let order = shuffle ? kept + refs.filter { !kept.contains($0) } : []
        let playing = currentRef.flatMap { refs.contains($0) ? $0 : nil } ?? (shuffle ? order : refs).first
        return Playlist(tracks: unique, currentRef: playing, shuffle: shuffle, shuffleOrder: order, repeatMode: repeatMode)
    }

    /// Adds `newTracks` at the end, leaving out any already in the list. While shuffled, each new song goes to
    /// a random place later in this pass. With no song playing yet, the first in play order becomes current.
    public func add<R: RandomNumberGenerator>(_ newTracks: [MusicTrack], using random: inout R) -> Playlist {
        var known = Set(tracks.map(\.ref))
        let fresh = newTracks.filter { known.insert($0.ref).inserted }
        if fresh.isEmpty { return self }
        var added = self
        if shuffle {
            for track in fresh {
                let from = (currentRef.flatMap { added.shuffleOrder.firstIndex(of: $0) } ?? -1) + 1
                let at = from + Int.random(in: 0...(added.shuffleOrder.count - from), using: &random)
                added.shuffleOrder.insert(track.ref, at: at)
            }
        }
        added.tracks += fresh
        if currentRef == nil { added.currentRef = added.playOrder.first }
        return added
    }

    /// Takes song `ref` out. If it was the current one, the next in play order takes its place (the first, at
    /// the end of the list); with no songs left there is none.
    public func remove(_ ref: String) -> Playlist {
        guard tracks.contains(where: { $0.ref == ref }) else { return self }
        let order = playOrder
        var next = currentRef
        if ref == currentRef, let at = order.firstIndex(of: ref) {
            next = (Array(order.dropFirst(at + 1)) + order.prefix(at)).first
        }
        var after = self
        after.tracks.removeAll { $0.ref == ref }
        after.currentRef = next
        after.shuffleOrder.removeAll { $0 == ref }
        return after
    }

    /// Moves the song at `from` to `to` in the host's order; the song playing stays the current one.
    public func move(from: Int, to: Int) -> Playlist {
        guard tracks.indices.contains(from), tracks.indices.contains(to), from != to else { return self }
        var moved = self
        moved.tracks.insert(moved.tracks.remove(at: from), at: to)
        return moved
    }

    /// Makes `ref` the current song, if it is in the list.
    public func select(_ ref: String) -> Playlist {
        guard tracks.contains(where: { $0.ref == ref }) else { return self }
        var selected = self
        selected.currentRef = ref
        return selected
    }

    /// Turns shuffle on (a fresh order, the current song first) or off (back to the host's order).
    public func withShuffle<R: RandomNumberGenerator>(_ on: Bool, using random: inout R) -> Playlist {
        if on == shuffle { return self }
        var after = self
        after.shuffle = on
        after.shuffleOrder = on ? dealt(&random, first: currentRef) : []
        return after
    }

    /// Where `advance` leads: the playlist on the next song, and whether the list has ended there.
    public struct Advance: Equatable, Sendable {
        public var playlist: Playlist
        public var ended: Bool
    }

    /// The next song. At the end of a song (`manual` false) repeat-one plays it again; a tap on Next always
    /// moves on. Past the last song the list starts over (a new shuffle order when shuffled) and, with repeat
    /// off, `ended` says to stop there. Songs in `missing` are passed over; when none is left it has ended.
    public func advance<R: RandomNumberGenerator>(manual: Bool, missing: Set<String>, using random: inout R) -> Advance {
        let playable = tracks.contains { !missing.contains($0.ref) }
        let sameAgain = !manual && repeatMode == .one && current != nil && !missing.contains(currentRef ?? "")
        if !playable { return Advance(playlist: self, ended: true) }
        if sameAgain { return Advance(playlist: self, ended: false) }
        return moveOn(missing, &random)
    }

    /// The next playable song in play order; past the last, the first of the next pass.
    private func moveOn<R: RandomNumberGenerator>(_ missing: Set<String>, _ random: inout R) -> Advance {
        let order = playOrder
        let here = currentRef.flatMap { order.firstIndex(of: $0) } ?? -1
        if let after = order.dropFirst(here + 1).first(where: { !missing.contains($0) }) {
            return Advance(playlist: select(after), ended: false)
        }
        var nextPass = self
        if shuffle { nextPass.shuffleOrder = dealt(&random, avoidFirst: currentRef) }
        nextPass.currentRef = nextPass.playOrder.first { !missing.contains($0) }
        return Advance(playlist: nextPass, ended: repeatMode == .off)
    }

    /// The song before the current one in play order, passing over `missing` ones. At the first song,
    /// repeat-all goes round to the last; otherwise the first stays.
    public func previous(missing: Set<String>) -> Playlist {
        let order = playOrder
        let here = currentRef.flatMap { order.firstIndex(of: $0) } ?? 0
        let before = order.prefix(max(here, 0)).last { !missing.contains($0) }
        let wrapped = repeatMode == .all ? order.last { !missing.contains($0) } : nil
        return (before ?? wrapped).map(select) ?? self
    }

    /// Every ref once in a random order: `first` at the front if given; otherwise, with more than one song,
    /// never `avoidFirst` at the front (no song twice in a row across two passes).
    private func dealt<R: RandomNumberGenerator>(_ random: inout R, first: String? = nil, avoidFirst: String? = nil) -> [String] {
        let refs = tracks.map(\.ref)
        if let first, refs.contains(first) { return [first] + refs.filter { $0 != first }.shuffled(using: &random) }
        var order = refs.shuffled(using: &random)
        if order.count > 1, order[0] == avoidFirst {
            order.swapAt(0, 1 + Int.random(in: 0..<(order.count - 1), using: &random))
        }
        return order
    }
}

/// The playlist as text, as Android saves it: one JSON object, versioned by "format". Reading never throws:
/// text that isn't a playlist of this format reads as an empty playlist, a song without a ref is skipped, an
/// unknown repeat mode reads as off, and unknown fields are ignored. Never rename a key.
public enum PlaylistCodec {
    public static let format = 1

    public static func encode(_ playlist: Playlist) -> String {
        var json: [String: Any] = [
            "format": format,
            "tracks": playlist.tracks.map { ["ref": $0.ref, "title": $0.title] },
            "shuffle": playlist.shuffle,
            "order": playlist.shuffleOrder,
            "repeat": playlist.repeatMode.rawValue,
        ]
        if let current = playlist.currentRef { json["current"] = current }
        guard let data = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    public static func decode(_ text: String?) -> Playlist {
        guard let text, let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (json["format"] as? NSNumber)?.intValue == format else { return Playlist() }
        let tracks = (json["tracks"] as? [Any] ?? []).compactMap { item -> MusicTrack? in
            guard let entry = item as? [String: Any], let ref = entry["ref"] as? String, !ref.isEmpty else { return nil }
            let title = (entry["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? ref
            return MusicTrack(ref: ref, title: title)
        }
        let order = (json["order"] as? [Any] ?? []).compactMap { ($0 as? String).flatMap { $0.isEmpty ? nil : $0 } }
        return Playlist(
            tracks: tracks,
            currentRef: (json["current"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            shuffle: json["shuffle"] as? Bool ?? false,
            shuffleOrder: order,
            repeatMode: RepeatMode(rawValue: json["repeat"] as? String ?? "") ?? .off
        ).normalized()
    }
}

/// Song titles from file names.
public enum TrackTitles {
    /// "Night_Owl.mp3" is "Night Owl": no folders, no extension, underscores as spaces.
    public static func fromFileName(_ name: String) -> String {
        let base = name.split(separator: "/", omittingEmptySubsequences: false).last.map(String.init) ?? name
        let bare = base.lastIndex(of: ".").flatMap { $0 > base.startIndex ? String(base[..<$0]) : nil } ?? base
        return bare.replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces)
    }
}

/// What the music does on a break while it plays with the clock. The raw values are saved: never rename one.
public enum BreakMusic: String, CaseIterable, Sendable {
    /// Keeps playing as in a level.
    case keep = "KEEP"
    /// Pauses for the break and starts again with the next level.
    case pause = "PAUSE"
    /// Plays on, quieter, so the table can talk.
    case quiet = "QUIET"
}

/// What the clock asks of the music at one look: play or pause it (`play`, nil to leave it), and whether it is quieter.
public struct MusicStep: Equatable, Sendable {
    public var play: Bool?
    public var quiet: Bool

    public init(play: Bool?, quiet: Bool) {
        self.play = play
        self.quiet = quiet
    }
}

/// "Play with the clock": the music starts when the clock runs and pauses when it is paused, and on a break
/// does what `BreakMusic` says. It acts on changes, not on every look, so the host's own Play and Pause stand
/// in between; it only pauses music it would itself have played; quieter lasts as long as a break.
public struct MusicAutoPlay: Sendable {
    /// Whether the clock wanted music at the last look; nil while the link is off.
    private var wanted: Bool?

    public init() {}

    public mutating func update(_ phase: ClockPhase, autoPlay: Bool, breakMusic: BreakMusic) -> MusicStep {
        let want: Bool? = autoPlay ? Self.wants(phase, breakMusic) : nil
        let play: Bool?
        if want == nil || want == wanted {
            play = nil
        } else if want == true {
            play = true
        } else {
            // Pause only what the clock itself wanted playing
            play = wanted == true ? false : nil
        }
        wanted = want
        return MusicStep(play: play, quiet: autoPlay && phase == .breakTime && breakMusic == .quiet)
    }

    private static func wants(_ phase: ClockPhase, _ breakMusic: BreakMusic) -> Bool {
        switch phase {
        case .level: true
        case .breakTime: breakMusic != .pause
        case .idle, .paused, .finished: false
        }
    }
}

/// How loud the music plays: its own volume, less on a quiet break, much less under a cue.
public enum MusicVolume {
    /// A break played quieter keeps this much of the volume.
    public static let quiet: Float = 0.4
    /// Under a cue, the music keeps this much.
    public static let ducked: Float = 0.2

    public static func of(_ volume: Float, quiet: Bool, ducked: Bool) -> Float {
        min(max(volume, 0), 1) * (quiet ? Self.quiet : 1) * (ducked ? Self.ducked : 1)
    }
}
