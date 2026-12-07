import SwiftUI

/// Listen and Discover share this screen: a title and the shelves the browsing
/// service returns. Discover joins what is new with the radio stations.
struct BrowseScreen: View {
    enum Page {
        case listen, discover

        var title: String { self == .listen ? "Listen" : "Discover" }
    }

    let page: Page

    @Environment(AppModel.self) private var app
    @State private var state = Loadable<[Shelf]>.loading
    /// Set when part of a page couldn't load but the rest did.
    @State private var partialNote: String?

    /// "Wednesday evening": the only greeting, and it is true.
    private static var greeting: String {
        let now = Date.now
        let part = switch Calendar.current.component(.hour, from: now) {
        case 5..<12: "morning"
        case 12..<17: "afternoon"
        case 17..<22: "evening"
        default: "night"
        }
        return now.formatted(.dateTime.weekday(.wide)) + " " + part
    }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 34) {
                VStack(alignment: .leading, spacing: 0) {
                    PageHeader(title: page.title, kicker: page == .listen ? Self.greeting : nil)
                    if app.browsingProvider?.service == .demo { DemoNotice() }
                }
                content
                if let partialNote {
                    Text(partialNote)
                        .font(.footnote)
                        .foregroundStyle(Theme.linen)
                        .padding(.horizontal, Theme.margin)
                }
            }
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Theme.paper)
        .background {
            LinearGradient(colors: [Theme.felt, Theme.ink, Theme.ink], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .task(id: app.browsingLoadKey) {
            await load()
            // Scripted screenshots can ask to start part-way down the page.
            if let target = LaunchOptions.scrollTarget { proxy.scrollTo(target, anchor: .top) }
        }
        .refreshable { await load() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.top, 120)
        case .failed(let message):
            FailureView(message: message) { Task { await load() } }
                .padding(.top, 60)
        case .loaded(let shelves):
            if shelves.isEmpty { emptyState }
            ForEach(Array(shelves.enumerated()), id: \.element.id) { position, shelf in
                ShelfView(shelf: shelf).id(shelf.id)
                // Songs you played lately come from your own history, right after the lead.
                if page == .listen, position == 0, !app.library.recents.isEmpty {
                    ShelfView(shelf: Shelf(id: "recently-played", title: "Pick up again", layout: .squares,
                                           entries: app.library.recents.prefix(12).map { ShelfEntry($0) }, canExpand: true))
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        let name = app.browsingProvider?.service.displayName ?? "this service"
        ContentUnavailableView("Nothing here yet", systemImage: "music.note.list",
                               description: Text("Listen to something on \(name) and it will show up here."))
            .padding(.top, 40)
    }

    private func attempt(_ work: () async throws -> [Shelf]) async -> Result<[Shelf], Error> {
        do { return .success(try await work()) } catch { return .failure(error) }
    }

    private func load() async {
        guard let provider = app.browsingProvider else {
            state = .failed(app.browsingProblem)
            return
        }
        if case .failed = state { state = .loading }
        partialNote = nil

        let results: [Result<[Shelf], Error>]
        switch page {
        case .listen:
            results = [await attempt { try await provider.homeShelves() }]
        case .discover:
            results = [await attempt { try await provider.newShelves() }, await attempt { try await provider.radioShelves() }]
        }
        guard !Task.isCancelled else { return }

        var shelves: [Shelf] = []
        var failures: [Error] = []
        for result in results {
            switch result {
            case .success(let found):
                shelves += found
            case .failure(let error):
                // A service without radio or charts simply has none; that is not an error.
                if let known = error as? ProviderError, case .unsupported = known { continue }
                failures.append(error)
            }
        }
        if shelves.isEmpty, let first = failures.first {
            state = .failed(first.localizedDescription)
        } else {
            state = .loaded(shelves)
            if !failures.isEmpty { partialNote = "Part of this page couldn't load. Pull down to try again." }
        }
    }
}

/// Says plainly that what's on screen is the built-in demo, not a live service.
struct DemoNotice: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Button {
            app.isSettingsPresented = true
        } label: {
            HStack(spacing: 6) {
                Text("Demo catalog, invented music")
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(Theme.linen)
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 4)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Settings to connect a music service")
    }
}

/// "See all" for a shelf, and the page behind a search category.
struct ShelfListScreen: View {
    let title: String
    let load: () async throws -> [Shelf]

    @Environment(AppModel.self) private var app
    @State private var state = Loadable<[Shelf]>.loading

    var body: some View {
        ScrollView {
            switch state {
            case .loading:
                ProgressView().padding(.top, 120)
            case .failed(let message):
                FailureView(message: message) { Task { await reload() } }
            case .loaded(let shelves):
                LazyVStack(alignment: .leading, spacing: 28) {
                    ForEach(shelves) { shelf in
                        if shelves.count == 1 {
                            expanded(shelf)
                        } else {
                            ShelfView(shelf: shelf)
                        }
                    }
                }
                .padding(.vertical, 12)
            }
        }
        .foregroundStyle(Theme.paper)
        .background {
            LinearGradient(colors: [Theme.felt, Theme.ink, Theme.ink], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
        .task { await reload() }
    }

    @ViewBuilder
    private func expanded(_ shelf: Shelf) -> some View {
        let tracks = shelf.entries.compactMap { if case .track(let track) = $0.item { track } else { nil } }
        if tracks.count == shelf.entries.count, !tracks.isEmpty {
            LazyVStack(spacing: 0) {
                ForEach(tracks) { track in
                    TrackRow(track: track, showsArtwork: true) {
                        app.play(tracks, at: tracks.firstIndex { $0.id == track.id } ?? 0)
                    }
                    Divider().overlay(Theme.hairline).padding(.leading, 60)
                }
            }
            .padding(.horizontal, Theme.margin)
        } else {
            MediaGrid(items: shelf.entries.map(\.item))
        }
    }

    private func reload() async {
        do {
            state = .loaded(try await load())
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}
