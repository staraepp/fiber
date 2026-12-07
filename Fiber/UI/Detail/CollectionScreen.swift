import SwiftUI

/// The album page, also used for playlists: the cover sits on a field tinted
/// with its own colour, the words are set left-aligned underneath, and the
/// song that is playing carries the thread.
struct CollectionScreen: View {
    enum Source: Hashable {
        case album(Album)
        case playlist(Playlist)

        var item: MediaItem {
            switch self {
            case .album(let album): .album(album)
            case .playlist(let playlist): .playlist(playlist)
            }
        }
    }

    let source: Source

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var state = Loadable<[Track]>.loading
    @State private var notesExpanded = false
    @State private var isEditing = false
    @State private var isConfirmingDelete = false

    private var userPlaylist: UserPlaylist? {
        guard case .playlist(let playlist) = source, playlist.isEditable else { return nil }
        return app.library.playlist(playlist.id)
    }

    private var item: MediaItem { userPlaylist.map { .playlist($0.playlist) } ?? source.item }

    private var tracks: [Track] {
        if let userPlaylist { return userPlaylist.tracks }
        if case .loaded(let tracks) = state { return tracks }
        return []
    }

    private var metaLine: String {
        switch source {
        case .album(let album):
            ([album.genre, album.year.map(String.init)].compactMap { $0 } + album.formatBadges).joined(separator: " · ")
        case .playlist(let playlist):
            playlist.isEditable ? "Playlist" : (playlist.curator ?? "Playlist")
        }
    }

    private var notes: String? {
        switch source {
        case .album(let album): album.notes
        case .playlist(let playlist): playlist.notes
        }
    }

    var body: some View {
        PaletteReader(artwork: item.artwork) { palette in
            ScrollView {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 40) {
                        header.frame(width: 400)
                        trackList.frame(minWidth: 420, maxWidth: 900)
                    }
                    .padding(32)
                    VStack(spacing: 0) {
                        header.frame(maxWidth: 620)
                        trackList.frame(maxWidth: 620)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .foregroundStyle(Theme.paper)
            // The cover's own colour, held back with the ink so type stays easy to read.
            .background { PlayerBackdrop(palette: palette, artwork: item.artwork, isAnimating: app.playback.status.isPlaying) }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .task(id: source) { await load() }
        .sheet(isPresented: $isEditing) {
            if let userPlaylist { PlaylistEditor(playlist: userPlaylist) }
        }
        .confirmationDialog("Delete this playlist?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete Playlist", role: .destructive) {
                if let userPlaylist { app.library.deletePlaylist(userPlaylist.id) }
                dismiss()
            }
        } message: {
            Text("The songs stay in your library.")
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            ArtworkView(artwork: item.artwork, cornerRadius: Theme.coverRadius, points: 420)
                .shadow(color: .black.opacity(0.35), radius: 20, y: 10)
                .padding(.horizontal, Theme.margin)
                .padding(.top, 8)

            VStack(alignment: .leading, spacing: 4) {
                Kicker(text: metaLine)
                Text(item.title)
                    .font(.serif(.largeTitle, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                if case .album(let album) = source {
                    Text(album.artistName)
                        .font(.title3)
                        .foregroundStyle(Theme.linen)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.margin)
            .padding(.top, 20)

            actionRow
                .padding(.horizontal, Theme.margin)
                .padding(.top, 18)

            if let notes {
                Button {
                    withAnimation(.snappy) { notesExpanded.toggle() }
                } label: {
                    Text(notes)
                        .font(.subheadline)
                        .foregroundStyle(Theme.paper.opacity(0.85))
                        .lineLimit(notesExpanded ? nil : 3)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, Theme.margin)
                .padding(.top, 16)
                .accessibilityHint(notesExpanded ? "Collapses the description" : "Shows the full description")
            }
        }
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                app.play(tracks, context: item)
            } label: {
                Label("Play", systemImage: "play.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Theme.paper, in: .rect(cornerRadius: Theme.panelRadius, style: .continuous))
            }
            .buttonStyle(PressableStyle())
            squareButton("shuffle", label: "Shuffle") {
                app.play(tracks, shuffled: true, context: item)
            }
            if userPlaylist != nil {
                squareButton("pencil", label: "Edit Playlist") { isEditing = true }
            } else {
                let saved = app.library.isSaved(item.id)
                squareButton(saved ? "checkmark" : "plus", label: saved ? "Remove from Shelf" : "Add to Shelf") {
                    app.toggleSaved(item)
                }
                .sensoryFeedback(.success, trigger: saved)
            }
        }
        .disabled(tracks.isEmpty)
    }

    private func squareButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.paper)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 48, height: 48)
                .background(Theme.paper.opacity(0.1), in: .rect(cornerRadius: Theme.panelRadius, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }

    // MARK: Tracks

    @ViewBuilder
    private var trackList: some View {
        switch state {
        case .loading where userPlaylist == nil:
            ProgressView().tint(Theme.paper).padding(.top, 40)
        case .failed(let message) where userPlaylist == nil:
            FailureView(message: message) { Task { await load() } }
        default:
            let isAlbum = if case .album = source { true } else { false }
            let albumArtist = if case .album(let album) = source { album.artistName } else { "" }
            VStack(spacing: 0) {
                Divider().overlay(Theme.hairline)
                if tracks.isEmpty {
                    Text("No songs yet. Use “Add to a Playlist” from any song's menu.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.linen)
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 40)
                }
                ForEach(Array(tracks.enumerated()), id: \.offset) { position, track in
                    TrackRow(track: track, number: isAlbum ? (track.trackNumber ?? position + 1) : nil,
                             showsArtwork: !isAlbum, showsArtist: !isAlbum || track.artistName != albumArtist) {
                        app.play(tracks, at: position, context: item)
                    }
                    Divider().overlay(Theme.hairline).padding(.leading, isAlbum ? 42 : 60)
                }
                if !tracks.isEmpty {
                    let minutes = Int((tracks.reduce(0) { $0 + $1.duration } / 60).rounded())
                    Text("\(tracks.count) \(tracks.count == 1 ? "song" : "songs"), \(minutes) \(minutes == 1 ? "minute" : "minutes")")
                        .font(.footnote)
                        .foregroundStyle(Theme.linen)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 14)
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 22)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if case .album(let album) = source, let url = album.shareURL {
                ShareLink(item: url)
            }
            Menu("More", systemImage: "ellipsis") {
                Button("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward") {
                    for track in tracks.reversed() { app.playback.playNext(track) }
                    app.showToast("Playing Next")
                }
                Button("Add to Queue", systemImage: "text.line.last.and.arrowtriangle.forward") {
                    app.playback.addToQueue(tracks)
                    app.showToast("Added to Queue")
                }
                if userPlaylist != nil {
                    Divider()
                    Button("Edit Playlist", systemImage: "pencil") { isEditing = true }
                    Button("Delete Playlist", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
                } else {
                    Button(app.library.isSaved(item.id) ? "Remove from Shelf" : "Add to Shelf",
                           systemImage: app.library.isSaved(item.id) ? "minus.circle" : "plus") {
                        app.toggleSaved(item)
                    }
                }
            }
            .disabled(tracks.isEmpty && userPlaylist == nil)
        }
    }

    private func load() async {
        guard userPlaylist == nil else { return }
        guard let provider = app.provider(for: item.id.service) else {
            state = .failed(ProviderError.notConnected(item.id.service).localizedDescription)
            return
        }
        do {
            switch source {
            case .album(let album): state = .loaded(try await provider.albumDetail(album.id).tracks)
            case .playlist(let playlist): state = .loaded(try await provider.playlistDetail(playlist.id).tracks)
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}

/// Rename a playlist, reorder its songs, or remove some.
struct PlaylistEditor: View {
    let playlist: UserPlaylist

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var tracks: [Track] = []

    var body: some View {
        NavigationStack {
            List {
                Section("Name") {
                    TextField("Playlist Name", text: $name)
                }
                Section("Songs") {
                    ForEach(Array(tracks.enumerated()), id: \.offset) { _, track in
                        VStack(alignment: .leading) {
                            Text(track.title)
                            Text(track.artistName).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .onMove { tracks.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { tracks.remove(atOffsets: $0) }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Edit Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        let trimmed = name.trimmingCharacters(in: .whitespaces)
                        if !trimmed.isEmpty, trimmed != playlist.name { app.library.renamePlaylist(playlist.id, to: trimmed) }
                        if tracks != playlist.tracks { app.library.setTracks(tracks, in: playlist.id) }
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            name = playlist.name
            tracks = playlist.tracks
        }
    }
}
