import PokerPayoutKit
import SwiftUI
import UniformTypeIdentifiers

/// Music (S17; Android's MusicScreen.kt): what plays and the buttons to play it, the music's own volume,
/// "Play with the clock" and what it does on breaks, and the songs: tap one to play it, Edit to move or
/// remove them, Add songs to pick music files in Files. No songs come with the app yet, and it says so.
struct MusicScreen: View {
    @Environment(AppStore.self) private var store
    @State private var music = MusicPlayer.shared
    @State private var editing = false
    @State private var picking = false

    var body: some View {
        let songs = music.playlist.tracks.count
        let count = "\(songs) \(songs == 1 ? "song" : "songs")"
        VStack(spacing: 0) {
            PokerTopBar(title: "Music", subtitle: songs == 0 ? "No songs yet" : music.playing ? "\(count) · playing" : count,
                        back: { store.toolsPath.removeLast() }) { EmptyView() }
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    card { nowPlaying }
                    card { withTheClock }
                    card { songList }
                    card {
                        PokerEyebrow(text: "Built-in songs")
                        Text("None yet. Songs that come with the app will show here.")
                            .font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                    }
                }
                .padding(.horizontal, PokerDimens.gutter)
                .padding(.top, 4)
                .padding(.bottom, 90)
            }
        }
        .background(PokerColors.pokerBlack)
        .toolbar(.hidden, for: .navigationBar)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if case let .success(urls) = result { music.add(urls) }
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: PokerDimens.spacingMedium, content: content)
            .padding(PokerDimens.gutter)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }

    // MARK: - Now playing

    /// What plays (or plays next), the player's buttons, and the music's volume.
    @ViewBuilder
    private var nowPlaying: some View {
        let playlist = music.playlist
        if let current = playlist.current {
            PokerEyebrow(text: music.playing ? "Now playing" : "Up next", color: music.playing ? PokerColors.pokerGold : PokerColors.chalk)
            VStack(alignment: .leading, spacing: 2) {
                Text(current.title).font(PokerType.barlow(26, .semiBold, relativeTo: .title2)).foregroundStyle(PokerColors.cardWhite)
                Text("Song \(playlist.position) of \(playlist.tracks.count)").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                if music.missing.contains(current.ref) { missingLabel }
            }
        } else {
            Text("Add songs below to play music here.").font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
        }
        transport
        HStack(spacing: PokerDimens.spacingMedium) {
            Image(systemName: "speaker.fill").foregroundStyle(PokerColors.chalk)
            Slider(value: Binding(get: { Double(music.volume) }, set: { music.volume = Float($0) }), in: 0...1, step: 0.05)
                .tint(PokerColors.pokerGold)
                .accessibilityLabel("Music volume")
            Image(systemName: "speaker.wave.2.fill").foregroundStyle(PokerColors.chalk)
            Text("\(Int((music.volume * 100).rounded()))%").font(PokerType.numberM).foregroundStyle(PokerColors.cardWhite)
                .frame(width: 52, alignment: .trailing)
        }
    }

    /// Shuffle, previous, play or pause, next, repeat.
    private var transport: some View {
        let hasSongs = !music.playlist.isEmpty
        let repeatMode = music.playlist.repeatMode
        return HStack {
            stateButton("shuffle", lit: music.playlist.shuffle, enabled: hasSongs, label: "Shuffle") { music.setShuffle(!music.playlist.shuffle) }
                .accessibilityAddTraits(music.playlist.shuffle ? [.isSelected] : [])
            Spacer()
            iconButton("backward.fill", enabled: hasSongs, label: "Previous song") { music.previous() }
            Spacer()
            Button { music.toggle() } label: {
                Image(systemName: music.playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(hasSongs ? PokerColors.feltDeep : PokerColors.chalkDim)
                    .frame(width: 56, height: 56)
                    .background(hasSongs ? PokerColors.pokerGold : PokerColors.feltHigh, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!hasSongs)
            .accessibilityLabel(music.playing ? "Pause music" : "Play music")
            Spacer()
            iconButton("forward.fill", enabled: hasSongs, label: "Next song") { music.next() }
            Spacer()
            stateButton(repeatMode == .one ? "repeat.1" : "repeat", lit: repeatMode != .off, enabled: hasSongs,
                        label: repeatMode == .off ? "Repeat: off" : repeatMode == .all ? "Repeat: all songs" : "Repeat: this song") { music.cycleRepeat() }
        }
        .frame(maxWidth: 400)
        .frame(maxWidth: .infinity)
    }

    private func iconButton(_ symbol: String, enabled: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 22)).foregroundStyle(enabled ? PokerColors.cardWhite : PokerColors.chalkDim)
                .frame(width: PokerDimens.minTouch, height: PokerDimens.minTouch).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    /// Gold with a dot under it when on, chalk when off, dim while there are no songs.
    private func stateButton(_ symbol: String, lit: Bool, enabled: Bool, label: String, action: @escaping () -> Void) -> some View {
        let tint = !enabled ? PokerColors.chalkDim : lit ? PokerColors.pokerGold : PokerColors.chalk
        return Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.system(size: 20, weight: .semibold))
                Circle().frame(width: 4, height: 4).opacity(lit ? 1 : 0)
            }
            .foregroundStyle(tint)
            .frame(width: PokerDimens.minTouch, height: PokerDimens.minTouch).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    // MARK: - With the clock

    @ViewBuilder
    private var withTheClock: some View {
        Toggle(isOn: Binding(get: { music.autoPlay }, set: { music.autoPlay = $0 })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Play with the clock").font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                Text("Starts when the clock runs and pauses when it's paused or over.").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
            }
        }
        .tint(PokerColors.pokerGold)
        PokerEyebrow(text: "On breaks", color: PokerColors.chalk)
        PokerSegmentedControl(options: BreakMusic.allCases, selected: music.breakMusic,
                              label: { [.keep: "Keep playing", .pause: "Pause", .quiet: "Quieter"][$0]! },
                              enabled: music.autoPlay) { music.breakMusic = $0 }
        Text("The music plays on with the screen locked and in other apps, with its controls on the Lock Screen.")
            .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
    }

    // MARK: - Songs

    @ViewBuilder
    private var songList: some View {
        let tracks = music.playlist.tracks
        HStack {
            PokerEyebrow(text: "Songs")
            Spacer()
            if !tracks.isEmpty {
                PokerButton(text: editing ? "Done" : "Edit", systemImage: editing ? "checkmark" : "pencil", variant: .text, small: true) { editing.toggle() }
            }
        }
        if tracks.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "music.note").font(.system(size: 28)).foregroundStyle(PokerColors.chalk)
                Text("No songs yet").font(PokerType.titleMedium).foregroundStyle(PokerColors.cardWhite)
                Text("Add music files from your phone: any song it can play.").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        if music.nothingPlayable {
            Text("None of these songs can be found. They may have been removed.").font(PokerType.bodySmall).foregroundStyle(PokerColors.danger)
        }
        VStack(spacing: 2) {
            ForEach(Array(tracks.enumerated()), id: \.element.ref) { index, track in
                if editing { editableSong(track, index, last: tracks.count - 1) } else { songRow(track) }
            }
        }
        PokerButton(text: "Add songs", systemImage: "plus", variant: .text, small: true) { picking = true }
    }

    /// A song: one tap plays it. The current one is lit, with a speaker while it plays.
    private func songRow(_ track: MusicTrack) -> some View {
        let current = track.ref == music.playlist.currentRef
        return Button { music.playTrack(track.ref) } label: {
            HStack(spacing: PokerDimens.spacingMedium) {
                Image(systemName: current && music.playing ? "speaker.wave.2.fill" : "music.note")
                    .foregroundStyle(current ? PokerColors.pokerGold : PokerColors.chalk)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite).multilineTextAlignment(.leading)
                    if music.missing.contains(track.ref) { missingLabel }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, PokerDimens.spacingSmall).padding(.vertical, 6)
            .frame(minHeight: PokerDimens.minTouch)
            .background(current ? PokerColors.feltHigh : .clear, in: RoundedRectangle(cornerRadius: PokerDimens.cornerControl))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play \(track.title)")
    }

    /// A song while editing: up, down and remove.
    private func editableSong(_ track: MusicTrack, _ index: Int, last: Int) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title).font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                if music.missing.contains(track.ref) { missingLabel }
            }
            .padding(.leading, PokerDimens.spacingSmall)
            Spacer(minLength: 4)
            PokerIconButton(systemImage: "arrow.up", label: "Move \(track.title) up", tint: PokerColors.cardWhite) { music.move(from: index, to: index - 1) }
                .disabled(index == 0).opacity(index == 0 ? 0.4 : 1)
            PokerIconButton(systemImage: "arrow.down", label: "Move \(track.title) down", tint: PokerColors.cardWhite) { music.move(from: index, to: index + 1) }
                .disabled(index == last).opacity(index == last ? 0.4 : 1)
            PokerIconButton(systemImage: "xmark", label: "Remove \(track.title)", tint: PokerColors.danger) { music.remove(track.ref) }
        }
        .frame(minHeight: PokerDimens.minTouch)
    }

    private var missingLabel: some View {
        Text("File not found").font(PokerType.bodySmall).foregroundStyle(PokerColors.danger)
    }
}
