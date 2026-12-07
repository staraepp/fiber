import SwiftUI

/// Fiber Blue: luminous controls over a quiet midnight canvas.
nonisolated enum Theme {
    static let ink = Color(red: 0.020, green: 0.035, blue: 0.075)
    static let felt = Color(red: 0.055, green: 0.090, blue: 0.160)
    static let paper = Color(red: 0.945, green: 0.967, blue: 1)
    static let linen = Color(red: 0.60, green: 0.68, blue: 0.80)
    static let thread = Color(red: 0.29, green: 0.58, blue: 1)
    static let ice = Color(red: 0.58, green: 0.84, blue: 1)
    static let hairline = paper.opacity(0.10)
    static let margin: CGFloat = 24
    static let coverRadius: CGFloat = 8
    static let panelRadius: CGFloat = 20
    static let accent = thread
    static let secondaryText = linen
    static let separator = hairline
}

extension Font {
    /// Titles and lyrics: the system serif, which scales with Dynamic Type.
    static func serif(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .default, weight: weight)
    }
}

/// A small caps label above a title.
struct Kicker: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .tracking(0.2)
            .foregroundStyle(Theme.linen)
            .lineLimit(1)
    }
}

/// Loads a palette for a cover and hands it to its content.
struct PaletteReader<Content: View>: View {
    let artwork: Artwork
    @ViewBuilder var content: (ArtPalette) -> Content

    @State private var palette: ArtPalette?

    var body: some View {
        content(palette ?? ArtworkLoader.shared.cachedPalette(for: artwork) ?? .neutral)
            .task(id: artwork) {
                let loaded = await ArtworkLoader.shared.palette(for: artwork)
                withAnimation(.easeInOut(duration: 0.35)) { palette = loaded }
            }
    }
}

/// The page title with the account button, on every main tab.
struct PageHeader<Accessory: View>: View {
    let title: String
    var kicker: String?
    @ViewBuilder var accessory: Accessory

    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                if let kicker { Kicker(text: kicker) }
                Text(title)
                    .font(.system(.largeTitle, design: .default, weight: .bold))
                    .tracking(-1.2)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            accessory
            Button {
                app.isSettingsPresented = true
            } label: {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(Theme.linen)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Account and Settings")
        }
        .padding(.horizontal, Theme.margin)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }
}

extension PageHeader where Accessory == EmptyView {
    init(title: String, kicker: String? = nil) {
        self.init(title: title, kicker: kicker) { EmptyView() }
    }
}

/// A shelf title, with a plain "See all" link when the shelf opens in full.
struct ShelfHeader: View {
    let title: String
    var route: Route?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.serif(.title2, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let route {
                NavigationLink(value: route) {
                    Text("See all")
                        .font(.subheadline)
                        .foregroundStyle(Theme.linen)
                        .padding(.vertical, 8)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Theme.margin)
    }
}

struct ExplicitBadge: View {
    var body: some View {
        Text("E")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 3.5)
            .padding(.vertical, 1)
            .background(Theme.linen, in: .rect(cornerRadius: 2))
            .accessibilityLabel("Explicit")
    }
}

/// Title and subtitle under a square cover.
struct CoverCaption: View {
    let title: String
    let subtitle: String?
    var isExplicit = false

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                if isExplicit { ExplicitBadge() }
            }
            if let subtitle {
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(Theme.linen)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Wraps a label so tapping it does the right thing for that kind of item:
/// collections open, stations and songs play.
struct MediaLink<Label: View>: View {
    let item: MediaItem
    /// The list a song belongs to, so tapping it queues its neighbours too.
    var siblings: [Track] = []
    @ViewBuilder var label: Label

    @Environment(AppModel.self) private var app

    var body: some View {
        Group {
            switch item {
            case .album(let album): NavigationLink(value: Route.album(album)) { label }
            case .playlist(let playlist): NavigationLink(value: Route.playlist(playlist)) { label }
            case .artist(let artist): NavigationLink(value: Route.artist(artist)) { label }
            case .category(let category): NavigationLink(value: Route.category(category)) { label }
            case .station(let station):
                Button { app.play(station: station) } label: { label }
                    .accessibilityHint("Plays this station")
            case .track(let track):
                Button {
                    let list = siblings.isEmpty ? [track] : siblings
                    app.play(list, at: list.firstIndex { $0.id == track.id } ?? 0)
                } label: { label }
            }
        }
        .buttonStyle(PressableStyle())
    }
}

/// A gentle press-down, used for artwork and rows.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

/// The actions offered for a song wherever it appears.
struct TrackMenuItems: View {
    let track: Track

    @Environment(AppModel.self) private var app

    var body: some View {
        Button("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward") {
            app.playback.playNext(track)
            app.showToast("Playing Next")
        }
        Button("Add to Queue", systemImage: "text.line.last.and.arrowtriangle.forward") {
            app.playback.addToQueue([track])
            app.showToast("Added to Queue")
        }
        Divider()
        Button(app.library.isFavorite(track.id) ? "Undo Favorite" : "Favorite",
               systemImage: app.library.isFavorite(track.id) ? "heart.slash" : "heart") {
            app.toggleFavorite(track)
        }
        if track.id.service != .local {
            Button(app.library.isSaved(track.id) ? "Remove from Shelf" : "Add to Shelf",
                   systemImage: app.library.isSaved(track.id) ? "minus.circle" : "plus") {
                app.toggleSaved(.track(track))
            }
        }
        Menu("Add to a Playlist", systemImage: "text.badge.plus") {
            Button("New Playlist", systemImage: "plus") {
                app.library.createPlaylist(named: track.title, tracks: [track])
                app.showToast("Playlist Created")
            }
            ForEach(app.library.playlists) { playlist in
                Button(playlist.name) {
                    app.library.add(track, to: playlist.id)
                    app.showToast("Added to \(playlist.name)")
                }
            }
        }
    }
}

/// One song in a list: optional number and cover, title, artist, and the menu.
/// The song that is playing gets a thread along its foot that fills with the song.
struct TrackRow: View {
    let track: Track
    var number: Int?
    var showsArtwork = false
    var showsArtist = true
    let action: () -> Void

    @Environment(AppModel.self) private var app

    private var isCurrent: Bool { app.playback.current?.id == track.id }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: action) {
                HStack(spacing: 12) {
                    if let number {
                        ZStack {
                            if isCurrent {
                                Image(systemName: "waveform")
                                    .symbolEffect(.variableColor.iterative, isActive: app.playback.status.isPlaying)
                                    .font(.system(size: 15))
                                    .foregroundStyle(Theme.thread)
                            } else {
                                Text("\(number)")
                                    .font(.serif(.title3, weight: .regular))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.linen)
                            }
                        }
                        .frame(width: 30)
                    }
                    if showsArtwork {
                        ArtworkView(artwork: track.artwork, cornerRadius: Theme.coverRadius, points: 48)
                            .frame(width: 48, height: 48)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(track.title)
                                .font(.body)
                                .foregroundStyle(isCurrent ? Theme.thread : Theme.paper)
                                .lineLimit(1)
                            if track.isExplicit { ExplicitBadge() }
                        }
                        if showsArtist {
                            Text(track.artistName)
                                .font(.footnote)
                                .foregroundStyle(Theme.linen)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    if track.duration > 0 {
                        Text(track.duration.clockText)
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(Theme.linen)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            Menu {
                TrackMenuItems(track: track)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.linen)
                    .frame(width: 36, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel("More for \(track.title)")
        }
        .foregroundStyle(Theme.paper)
        .frame(minHeight: showsArtwork ? 58 : 50)
        .overlay(alignment: .bottomLeading) {
            if isCurrent { ThreadLine(progress: app.playback.duration > 0 ? app.playback.elapsed / app.playback.duration : 0) }
        }
    }
}

/// The thread: a hairline in the accent colour that grows with the song.
struct ThreadLine: View {
    var progress: Double

    var body: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(Theme.thread)
                .frame(width: proxy.size.width * min(max(progress, 0), 1), height: 1.5)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(height: 1.5)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Loading, failure and empty states for anything that fetches from a service.
enum Loadable<Value> {
    case loading
    case loaded(Value)
    case failed(String)
}

struct FailureView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Couldn't load this", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            Button("Try Again", action: retry)
                .buttonStyle(.glass)
        }
    }
}

struct ToastView: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.paper)
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .glassEffect(.regular, in: .capsule)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityAddTraits(.isStaticText)
    }
}
