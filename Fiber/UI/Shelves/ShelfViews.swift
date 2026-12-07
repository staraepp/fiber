import SwiftUI

/// Draws one shelf in the layout its service asked for. The layouts are Fiber's
/// own: one lead feature with rows under it, charts as numbered lists, live
/// shows as wide cards with a thread-coloured dot.
struct ShelfView: View {
    let shelf: Shelf

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title = shelf.title {
                ShelfHeader(title: title, route: shelf.canExpand ? .shelf(shelf) : nil)
            }
            switch shelf.layout {
            case .heroCards:
                LeadFeature(entries: shelf.entries)
            case .squares:
                HorizontalShelf(spacing: 14) {
                    ForEach(shelf.entries) { SquareCard(item: $0.item) }
                }
            case .editorial:
                HorizontalShelf(spacing: 16) {
                    ForEach(shelf.entries) { EditorialCard(entry: $0) }
                }
            case .onAir:
                HorizontalShelf(spacing: 16) {
                    ForEach(shelf.entries) { LiveCard(entry: $0) }
                }
            case .songColumns:
                ChartList(tracks: shelf.entries.compactMap { if case .track(let track) = $0.item { track } else { nil } })
            case .stationGrid:
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 14)], spacing: 14) {
                    ForEach(shelf.entries) { entry in
                        MediaLink(item: entry.item) {
                            ArtworkView(artwork: entry.item.artwork, cornerRadius: Theme.coverRadius, points: 180)
                        }
                        .accessibilityLabel(entry.item.title)
                    }
                }
                .padding(.horizontal, Theme.margin)
            }
        }
    }
}

/// A horizontally scrolling row that snaps to its cards and bleeds to the screen edges.
struct HorizontalShelf<Content: View>: View {
    var spacing: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: spacing) {
                content
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, Theme.margin, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
    }
}

struct SquareCard: View {
    let item: MediaItem
    var side: CGFloat = 160

    var body: some View {
        MediaLink(item: item) {
            VStack(alignment: .leading, spacing: 8) {
                ArtworkView(artwork: item.artwork, cornerRadius: isRound ? side / 2 : Theme.coverRadius, points: side)
                    .frame(width: side, height: side)
                CoverCaption(title: item.title, subtitle: item.subtitle, isExplicit: item.isExplicit)
                    .multilineTextAlignment(isRound ? .center : .leading)
            }
            .frame(width: side)
        }
    }

    private var isRound: Bool {
        if case .artist = item { true } else { false }
    }
}

/// The first pick as a big cover with its words underneath, then the rest as rows.
/// Reads like the front page of a magazine rather than a wall of equal cards.
struct LeadFeature: View {
    let entries: [ShelfEntry]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 24) {
                feature.frame(width: 480)
                picks.frame(minWidth: 360, maxWidth: .infinity)
            }
            VStack(alignment: .leading, spacing: 0) {
                feature
                picks
            }
        }
    }

    @ViewBuilder private var feature: some View {
            if let lead = entries.first {
                MediaLink(item: lead.item) {
                    ZStack(alignment: .bottomLeading) {
                        ArtworkView(artwork: lead.item.artwork, cornerRadius: 24, points: 560)
                            .aspectRatio(1, contentMode: .fit)
                            .clipped()
                        LinearGradient(colors: [.clear, Theme.ink.opacity(0.35), Theme.ink.opacity(0.97)], startPoint: .center, endPoint: .bottom)
                        VStack(alignment: .leading, spacing: 7) {
                            if let kicker = lead.kicker { Kicker(text: kicker) }
                            HStack(alignment: .bottom, spacing: 16) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(lead.item.title)
                                        .font(.system(.largeTitle, design: .default, weight: .bold))
                                        .tracking(-0.8)
                                        .multilineTextAlignment(.leading)
                                    if let subtitle = lead.item.subtitle {
                                        Text(subtitle).font(.subheadline).foregroundStyle(Theme.paper.opacity(0.75))
                                    }
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 18, weight: .semibold))
                                    .frame(width: 44, height: 44)
                                    .background(Theme.thread, in: .circle)
                            }
                        }
                        .padding(24)
                    }
                    .clipShape(.rect(cornerRadius: 24))
                    .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(Theme.paper.opacity(0.12), lineWidth: 1) }
                    .frame(maxWidth: 560, alignment: .leading)
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 18)
                .accessibilityElement(children: .combine)
            }
    }

    private var picks: some View {
        VStack(spacing: 8) {
            ForEach(Array(entries.dropFirst().enumerated()), id: \.element.id) { _, entry in
                FeatureRow(entry: entry)
                Divider().overlay(Theme.hairline).padding(.leading, Theme.margin + 78)
            }
        }
    }
}

private struct FeatureRow: View {
    let entry: ShelfEntry

    var body: some View {
        MediaLink(item: entry.item) {
            HStack(spacing: 14) {
                ArtworkView(artwork: entry.item.artwork, cornerRadius: Theme.coverRadius, points: 64)
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 2) {
                    if let kicker = entry.kicker { Kicker(text: kicker) }
                    HStack(spacing: 5) {
                        Text(entry.item.title).font(.body.weight(.medium)).lineLimit(1)
                        if entry.item.isExplicit { ExplicitBadge() }
                    }
                    if let subtitle = entry.item.subtitle {
                        Text(subtitle).font(.footnote).foregroundStyle(Theme.linen).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.linen.opacity(0.6))
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 8)
            .contentShape(.rect)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A wide card for a feature story: kicker and headline first, then the picture.
struct EditorialCard: View {
    let entry: ShelfEntry

    private let width: CGFloat = 330

    var body: some View {
        MediaLink(item: entry.item) {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    if let kicker = entry.kicker { Kicker(text: kicker) }
                    Text(entry.headline ?? entry.item.title)
                        .font(.serif(.title3, weight: .semibold))
                        .lineLimit(3, reservesSpace: true)
                        .multilineTextAlignment(.leading)
                }
                Color.clear
                    .frame(width: width, height: 206)
                    .overlay(alignment: .top) {
                        ArtworkView(artwork: entry.item.artwork, cornerRadius: 0, points: width)
                            .frame(width: width, height: width)
                    }
                    .clipShape(.rect(cornerRadius: Theme.coverRadius, style: .continuous))
                CoverCaption(title: entry.item.title, subtitle: entry.item.subtitle, isExplicit: entry.item.isExplicit)
            }
            .frame(width: width, alignment: .leading)
            .foregroundStyle(Theme.paper)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A live show: wide picture, then a thread-coloured dot and what is on.
struct LiveCard: View {
    let entry: ShelfEntry

    private let width: CGFloat = 330

    var body: some View {
        MediaLink(item: entry.item) {
            VStack(alignment: .leading, spacing: 10) {
                Color.clear
                    .frame(width: width, height: 206)
                    .overlay(alignment: .top) {
                        ArtworkView(artwork: entry.item.artwork, cornerRadius: 0, points: width)
                            .frame(width: width, height: width)
                    }
                    .clipShape(.rect(cornerRadius: Theme.coverRadius, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Circle().fill(Theme.thread).frame(width: 7, height: 7)
                        Kicker(text: entry.kicker ?? "Live")
                    }
                    Text(entry.headline ?? entry.item.title)
                        .font(.serif(.headline, weight: .semibold))
                        .lineLimit(1)
                    if let caption = entry.caption {
                        Text(caption).font(.subheadline).foregroundStyle(Theme.linen).lineLimit(2)
                    }
                }
            }
            .frame(width: width, alignment: .leading)
            .foregroundStyle(Theme.paper)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A chart: numbers in serif, a small cover, and the song. Five rows, then "See all".
struct ChartList: View {
    let tracks: [Track]

    @Environment(AppModel.self) private var app

    var body: some View {
        let shown = Array(tracks.prefix(5))
        VStack(spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { position, track in
                TrackRow(track: track, number: position + 1, showsArtwork: true) {
                    app.play(tracks, at: position)
                }
                if track.id != shown.last?.id {
                    Divider().overlay(Theme.hairline).padding(.leading, 90)
                }
            }
        }
        .padding(.horizontal, Theme.margin)
    }
}

/// A full-screen grid for "see all", category pages and library lists.
struct MediaGrid: View {
    let items: [MediaItem]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 240), spacing: 14)], spacing: 22) {
            ForEach(items) { item in
                GridCard(item: item)
            }
        }
        .padding(.horizontal, Theme.margin)
    }
}

struct GridCard: View {
    let item: MediaItem

    var body: some View {
        MediaLink(item: item) {
            VStack(alignment: .leading, spacing: 8) {
                ArtworkView(artwork: item.artwork, cornerRadius: Theme.coverRadius, points: 190)
                CoverCaption(title: item.title, subtitle: item.subtitle, isExplicit: item.isExplicit)
            }
        }
    }
}
