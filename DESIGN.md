# Fiber design

Fiber's look is its own: calm, editorial, list-first. It deliberately does not copy any other player's layout.

## Tokens (`Theme` in `Fiber/UI/Components/Components.swift`)
- ink `#14110F` (background), felt `#1F1B18` (rows, fields), paper `#F4EFE8` (text), linen `#A79E94` (secondary), hairline = paper at 12%.
- thread `#F2A33A` is the only accent. It means "playing / live": the played part of the scrubber, the line under the active lyric, the ring on the mini-player, the current track.
- Corners: 4pt covers, 12pt panels, squircle controls.
- Type: SF serif (`Font.serif`) for titles and lyrics, SF for everything small. Tabular digits on times and counts.

## Signature: the thread
Stitched scrubber (dashed unplayed, solid played, knot), thread underline on the lyric, thread ring on the mini-player.

## Left out on purpose
Gradients, blur on lyrics, hero-card carousels, radio tiles, glass outside system chrome.

## Tabs
Listen, Discover, Shelf (library), Find (search). Launch aliases for the old names still work.

## Icon
Amber strands on warm ink (`scripts/make_icon.py`).
