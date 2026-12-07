import SwiftUI

struct SearchScreen: View {
    @Environment(AppModel.self) private var app
    @State private var query = ""
    @State private var categories: [BrowseCategory] = []
    @State private var results = Loadable<(catalog: SearchResults, library: SearchResults)>.loaded((SearchResults(), SearchResults()))
    @FocusState private var isFocused: Bool

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(title: "Find")
                searchField
                    .padding(.horizontal, Theme.margin)
                    .padding(.bottom, 12)

                if trimmedQuery.isEmpty {
                    categoryGrid
                } else {
                    resultsList
                }
            }
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .foregroundStyle(Theme.paper)
        .background(Theme.ink)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .task(id: app.browsingLoadKey) {
            // Categories are optional decoration; a service without them just shows none.
            categories = (try? await app.browsingProvider?.browseCategories()) ?? []
        }
        .task(id: app.browsingLoadKey + ":" + trimmedQuery) { await search() }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.linen)
            TextField("Find a song, artist or album", text: $query)
                .font(.body)
                .focused($isFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.linen)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(Theme.felt, in: .rect(cornerRadius: Theme.panelRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
        .contentShape(.rect)
        .onTapGesture { isFocused = true }
    }

    /// Genres as small tiles: a cover swatch and a name. Quiet, and quick to scan.
    private var categoryGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !categories.isEmpty {
                Text("Browse by genre")
                    .font(.serif(.title2, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160, maximum: 260), spacing: 10)], spacing: 10) {
                ForEach(categories) { category in
                    NavigationLink(value: Route.category(category)) {
                        HStack(spacing: 12) {
                            ArtworkView(artwork: category.artwork, cornerRadius: Theme.coverRadius, points: 52)
                                .frame(width: 52, height: 52)
                            Text(category.name)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(6)
                        .background(Theme.felt, in: .rect(cornerRadius: Theme.panelRadius - 4, style: .continuous))
                        .contentShape(.rect)
                    }
                    .buttonStyle(PressableStyle())
                }
            }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var resultsList: some View {
        switch results {
        case .loading:
            ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
        case .failed(let message):
            FailureView(message: message) { Task { await search() } }
        case .loaded(let found):
            if found.catalog.isEmpty, found.library.isEmpty {
                ContentUnavailableView.search(text: trimmedQuery).padding(.top, 40)
            } else {
                VStack(alignment: .leading, spacing: 26) {
                    section("In Your Library", found.library)
                    section(app.browsingProvider?.service.displayName ?? "Catalog", found.catalog)
                }
                .padding(.top, 8)
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ found: SearchResults) -> some View {
        if !found.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ShelfHeader(title: title)
                if !found.tracks.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(found.tracks.prefix(8)) { track in
                            TrackRow(track: track, showsArtwork: true) { app.play([track]) }
                            Divider().overlay(Theme.hairline).padding(.leading, 60)
                        }
                    }
                    .padding(.horizontal, Theme.margin)
                }
                let collections: [MediaItem] = found.artists.map { .artist($0) } + found.albums.map { .album($0) } + found.playlists.map { .playlist($0) }
                if !collections.isEmpty {
                    HorizontalShelf(spacing: 12) {
                        ForEach(collections) { SquareCard(item: $0, side: 140) }
                    }
                    .padding(.top, 6)
                }
            }
        }
    }

    private func search() async {
        let term = trimmedQuery
        guard !term.isEmpty else {
            results = .loaded((SearchResults(), SearchResults()))
            return
        }
        results = .loading
        // Wait for a pause in typing before asking the service.
        do { try await Task.sleep(for: .milliseconds(280)) } catch { return }
        do {
            let library = try await app.local.search(term)
            let catalog = try await app.browsingProvider?.search(term) ?? SearchResults()
            guard !Task.isCancelled else { return }
            results = .loaded((catalog, library))
        } catch is CancellationError {
            return
        } catch {
            results = .failed(error.localizedDescription)
        }
    }
}
