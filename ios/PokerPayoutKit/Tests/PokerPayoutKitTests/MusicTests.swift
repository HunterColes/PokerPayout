// Ports core/src/test/.../audio/music/PlaylistTest.kt and MusicAutoPlayTest.kt, with the codec and title
// checks of MusicPreferencesTest.kt. Kotlin's seeded Random can't be matched, so shuffle tests seed
// SplitMix64 and check the same properties.
import Testing
@testable import PokerPayoutKit

private func song(_ n: Int) -> MusicTrack { MusicTrack(ref: "file:\(n).mp3", title: "Song \(n)") }
private let five = (1...5).map(song)
private let refs = five.map(\.ref)
private let none = Set<String>()

private func list(_ repeatMode: RepeatMode = .off) -> Playlist {
    var random = SplitMix64(seed: 0)
    var playlist = Playlist().add(five, using: &random)
    playlist.repeatMode = repeatMode
    return playlist
}

private func advance(_ playlist: Playlist, manual: Bool, _ missing: Set<String> = none) -> Playlist.Advance {
    var random = SplitMix64(seed: 0)
    return playlist.advance(manual: manual, missing: missing, using: &random)
}

@Suite struct PlaylistTests {
    @Test func theFirstSongAddedIsTheOneToPlay() {
        var random = SplitMix64(seed: 0)
        let playlist = Playlist().add([song(1), song(2)], using: &random)
        #expect(playlist.current == song(1))
        #expect(playlist.position == 1)
        #expect(Playlist().isEmpty && Playlist().current == nil && Playlist().position == 0)
    }

    @Test func aSongAlreadyInTheListIsntAddedTwice() {
        var random = SplitMix64(seed: 0)
        #expect(list().add([song(2), song(6), song(6)], using: &random).tracks.map(\.ref) == refs + [song(6).ref])
    }

    @Test func movingSongsKeepsTheOnePlaying() {
        let playing3 = list().select(song(3).ref)
        let moved = playing3.move(from: 2, to: 0)
        #expect(moved.tracks.map(\.ref) == [3, 1, 2, 4, 5].map { song($0).ref })
        #expect(moved.current == song(3) && moved.position == 1)
        #expect(playing3.move(from: 0, to: 9) == playing3)
        #expect(playing3.move(from: 2, to: 2) == playing3)
    }

    @Test func removingTheSongPlayingGoesOnToTheNext() {
        let playing3 = list().select(song(3).ref)
        #expect(playing3.remove(song(3).ref).current == song(4))
        #expect(list().select(song(5).ref).remove(song(5).ref).current == song(1))
        #expect(playing3.remove(song(1).ref).current == song(3))
        var random = SplitMix64(seed: 0)
        #expect(Playlist().add([song(1)], using: &random).remove(song(1).ref).current == nil)
        #expect(playing3.remove("file:99.mp3") == playing3)
    }

    @Test func repeatOffPlaysThroughTheListOnceAndStopsAtTheEnd() {
        var playlist = list(.off)
        var played = [playlist.current!.title]
        for _ in 0..<4 {
            let step = advance(playlist, manual: false)
            #expect(!step.ended)
            playlist = step.playlist
            played.append(playlist.current!.title)
        }
        #expect(played == five.map(\.title))
        let end = advance(playlist, manual: false)
        #expect(end.ended)
        #expect(end.playlist.current == song(1), "ready to start again")
    }

    @Test func repeatAllGoesRoundTheList() {
        let step = advance(list(.all).select(song(5).ref), manual: false)
        #expect(!step.ended && step.playlist.current == song(1))
    }

    @Test func repeatOnePlaysTheSongAgainButNextMovesOn() {
        let one = list(.one).select(song(2).ref)
        #expect(advance(one, manual: false).playlist.current == song(2))
        #expect(advance(one, manual: true).playlist.current == song(3))
        let step = advance(one.select(song(5).ref), manual: true)
        #expect(step.playlist.current == song(1) && !step.ended)
    }

    @Test func previousGoesBackASongAndFromTheFirstOnlyWithRepeatAll() {
        #expect(list().select(song(3).ref).previous(missing: none).current == song(2))
        #expect(list(.off).previous(missing: none).current == song(1))
        #expect(list(.all).previous(missing: none).current == song(5))
    }

    @Test func songsWhoseFilesHaveGoneArePassedOver() {
        let gone: Set = [song(2).ref, song(3).ref]
        #expect(advance(list(), manual: false, gone).playlist.current == song(4))
        #expect(list().select(song(4).ref).previous(missing: gone).current == song(1))
        #expect(advance(list(.one).select(song(2).ref), manual: false, gone).playlist.current == song(4))
    }

    @Test func withEveryFileGoneTheListHasEnded() {
        let step = advance(list(.all), manual: true, Set(refs))
        #expect(step.ended && step.playlist == list(.all))
        #expect(advance(Playlist(), manual: true).ended)
    }

    @Test func shuffleKeepsTheSongPlayingFirstAndDealsTheRest() {
        var random = SplitMix64(seed: 42)
        let shuffled = list().select(song(3).ref).withShuffle(true, using: &random)
        #expect(shuffled.shuffleOrder.first == song(3).ref)
        #expect(Set(shuffled.shuffleOrder) == Set(refs) && shuffled.shuffleOrder.count == refs.count)
        #expect(shuffled.position == 1)
        #expect(shuffled.tracks.map(\.ref) == refs, "the host's order is untouched")
    }

    @Test func theSameSeedDealsTheSameOrderAndOtherSeedsOtherOrders() {
        var r0 = SplitMix64(seed: 0)
        let ten = Playlist().add((1...10).map(song), using: &r0)
        var a = SplitMix64(seed: 7), b = SplitMix64(seed: 7)
        #expect(ten.withShuffle(true, using: &a).shuffleOrder == ten.withShuffle(true, using: &b).shuffleOrder)
        let others = Set((1...20).map { seed -> [String] in
            var r = SplitMix64(seed: UInt64(seed))
            return ten.withShuffle(true, using: &r).shuffleOrder
        })
        #expect(others.count > 10, "20 seeds dealt only \(others.count) orders")
    }

    @Test func aShuffledPassPlaysEverySongOnceThenDealsANewOrder() {
        var random = SplitMix64(seed: 1234)
        var playlist = list(.all).withShuffle(true, using: &random)
        var firstPass = [playlist.currentRef!]
        for _ in 0..<4 {
            playlist = playlist.advance(manual: false, missing: none, using: &random).playlist
            firstPass.append(playlist.currentRef!)
        }
        #expect(Set(firstPass) == Set(refs))
        #expect(playlist.shuffleOrder == firstPass)
        let next = playlist.advance(manual: false, missing: none, using: &random).playlist
        #expect(Set(next.shuffleOrder) == Set(refs))
        #expect(next.currentRef != firstPass.last)
        #expect(next.shuffleOrder.first == next.currentRef)
    }

    @Test func noSongPlaysTwiceInARowAcrossPassesWhateverTheSeed() {
        for seed in 0..<200 {
            var random = SplitMix64(seed: UInt64(seed))
            var playlist = Playlist(repeatMode: .all).add([song(1), song(2), song(3)], using: &random).withShuffle(true, using: &random)
            var last = playlist.currentRef
            for _ in 0..<9 {
                playlist = playlist.advance(manual: false, missing: none, using: &random).playlist
                #expect(last != playlist.currentRef, "seed \(seed)")
                last = playlist.currentRef
            }
        }
    }

    @Test func songsAddedWhileShuffledComeLaterInThisPass() {
        var random = SplitMix64(seed: 99)
        let shuffled = list().withShuffle(true, using: &random)
        let playing = shuffled.select(shuffled.shuffleOrder[2])
        let order = playing.add([song(6), song(7)], using: &random).shuffleOrder
        #expect(Array(order.prefix(3)) == Array(playing.shuffleOrder.prefix(3)), "what has played stays put")
        #expect(order.firstIndex(of: song(6).ref)! > 2 && order.firstIndex(of: song(7).ref)! > 2)
        #expect(Set(order).count == 7)
    }

    @Test func shuffleOffGoesBackToTheHostsOrderSameSongPlaying() {
        var random = SplitMix64(seed: 5)
        let plain = list().select(song(4).ref).withShuffle(true, using: &random).withShuffle(false, using: &random)
        #expect(plain.playOrder == refs && plain.current == song(4) && plain.shuffleOrder.isEmpty)
    }

    @Test func aPlaylistReadBackWithPartsThatDisagreeIsPutRight() {
        let broken = Playlist(
            tracks: [song(1), song(2), song(1), song(3)], currentRef: "file:gone", shuffle: true,
            shuffleOrder: [song(3).ref, "file:gone", song(3).ref]
        ).normalized()
        #expect(broken.tracks == [song(1), song(2), song(3)])
        #expect(broken.shuffleOrder == [song(3).ref, song(1).ref, song(2).ref])
        #expect(broken.current == song(3))
    }

    @Test func theRepeatButtonGoesOffAllOneOff() {
        #expect(RepeatMode.off.next == .all && RepeatMode.all.next == .one && RepeatMode.one.next == .off)
    }

    @Test func aPlaylistSavesAndReadsBack() {
        var random = SplitMix64(seed: 3)
        let playlist = list(.one).select(song(2).ref).withShuffle(true, using: &random)
        #expect(PlaylistCodec.decode(PlaylistCodec.encode(playlist)) == playlist)
        #expect(PlaylistCodec.decode(PlaylistCodec.encode(list())) == list())
        // Anything else reads as an empty playlist, never a crash
        for text in [nil, "", "not json", "[]", #"{"format": 2, "tracks": []}"#] { #expect(PlaylistCodec.decode(text) == Playlist()) }
        // A song without a ref is skipped, a missing title is the ref, an unknown repeat is off
        let odd = PlaylistCodec.decode(#"{"format": 1, "tracks": [{"title": "x"}, {"ref": "file:a"}], "repeat": "SOMETIMES", "extra": 1}"#)
        #expect(odd.tracks == [MusicTrack(ref: "file:a", title: "file:a")])
        #expect(odd.repeatMode == .off && odd.current?.ref == "file:a")
    }

    @Test func titlesComeFromFileNames() {
        #expect(TrackTitles.fromFileName("Night_Owl.mp3") == "Night Owl")
        #expect(TrackTitles.fromFileName("music/Blues for Ace.m4a") == "Blues for Ace")
        #expect(TrackTitles.fromFileName(".hidden") == ".hidden")
        #expect(TrackTitles.fromFileName("no extension") == "no extension")
    }

    @Test func theMusicIsQuieterOnABreakAndUnderACue() {
        #expect(MusicVolume.of(0.8, quiet: false, ducked: false) == 0.8)
        #expect(abs(MusicVolume.of(0.8, quiet: true, ducked: false) - 0.32) < 1e-6)
        #expect(abs(MusicVolume.of(1, quiet: true, ducked: true) - 0.08) < 1e-6)
        #expect(MusicVolume.of(2, quiet: false, ducked: false) == 1)
    }
}

@Suite struct MusicAutoPlayTests {
    private let play = MusicStep(play: true, quiet: false)
    private let pause = MusicStep(play: false, quiet: false)
    private let leave = MusicStep(play: nil, quiet: false)
    private let quiet = MusicStep(play: nil, quiet: true)

    private func steps(_ phases: ClockPhase..., breaks: BreakMusic = .keep, on: Bool = true) -> [MusicStep] {
        var autoPlay = MusicAutoPlay()
        return phases.map { autoPlay.update($0, autoPlay: on, breakMusic: breaks) }
    }

    @Test func theMusicStartsWithTheClockAndPausesWithIt() {
        #expect(steps(.idle, .paused, .level, .paused, .level) == [leave, leave, play, pause, play])
    }

    @Test func aNewLevelChangesNothingSoAHostsPauseStands() {
        #expect(steps(.level, .level, .level) == [play, leave, leave])
    }

    @Test func onABreakTheMusicKeepsPlayingPausesOrPlaysQuieterAsChosen() {
        #expect(steps(.level, .breakTime, .level, breaks: .keep) == [play, leave, leave])
        #expect(steps(.level, .breakTime, .level, breaks: .pause) == [play, pause, play])
        #expect(steps(.level, .breakTime, .level, breaks: .quiet) == [play, quiet, leave])
    }

    @Test func quieterLastsTheBreakThroughAPauseInIt() {
        #expect(steps(.level, .breakTime, .breakTime, .paused, .breakTime, .level, breaks: .quiet)
            == [play, quiet, quiet, pause, MusicStep(play: true, quiet: true), leave])
    }

    @Test func aGameThatStartsOnABreakWaitsForTheFirstLevelWhenBreaksPause() {
        #expect(steps(.breakTime, .level, breaks: .pause) == [leave, play])
    }

    @Test func theEndOfTheGameOrAResetPausesTheMusicItStarted() {
        #expect(steps(.level, .finished) == [play, pause])
        #expect(steps(.level, .idle) == [play, pause])
        #expect(steps(.level, .paused, .idle) == [play, pause, leave])
    }

    @Test func turnedOnWhileTheClockIsPausedItLeavesTheHostsMusicAlone() {
        var autoPlay = MusicAutoPlay()
        #expect(autoPlay.update(.paused, autoPlay: false, breakMusic: .keep) == leave)
        #expect(autoPlay.update(.paused, autoPlay: true, breakMusic: .keep) == leave)
        #expect(autoPlay.update(.level, autoPlay: true, breakMusic: .keep) == play)
    }

    @Test func turnedOnWhileTheClockRunsTheMusicStarts() {
        var autoPlay = MusicAutoPlay()
        #expect(autoPlay.update(.level, autoPlay: false, breakMusic: .keep) == leave)
        #expect(autoPlay.update(.level, autoPlay: true, breakMusic: .keep) == play)
    }

    @Test func turnedOffItDoesNothingMoreAndAQuietBreakIsOver() {
        var autoPlay = MusicAutoPlay()
        #expect(autoPlay.update(.level, autoPlay: true, breakMusic: .quiet) == play)
        #expect(autoPlay.update(.breakTime, autoPlay: true, breakMusic: .quiet) == quiet)
        #expect(autoPlay.update(.breakTime, autoPlay: false, breakMusic: .quiet) == leave)
        #expect(autoPlay.update(.paused, autoPlay: false, breakMusic: .quiet) == leave)
        #expect(autoPlay.update(.finished, autoPlay: false, breakMusic: .quiet) == leave)
    }

    @Test func offFromTheStartTheClockNeverTouchesTheMusic() {
        #expect(steps(.idle, .level, .breakTime, .paused, .level, .finished, breaks: .pause, on: false) == Array(repeating: leave, count: 6))
    }

    @Test func changingWhatBreaksDoMidBreakTakesEffectAtOnce() {
        var autoPlay = MusicAutoPlay()
        #expect(autoPlay.update(.level, autoPlay: true, breakMusic: .keep) == play)
        #expect(autoPlay.update(.breakTime, autoPlay: true, breakMusic: .keep) == leave)
        #expect(autoPlay.update(.breakTime, autoPlay: true, breakMusic: .pause) == pause)
        #expect(autoPlay.update(.breakTime, autoPlay: true, breakMusic: .keep) == play)
        #expect(autoPlay.update(.breakTime, autoPlay: true, breakMusic: .quiet) == quiet)
    }
}
