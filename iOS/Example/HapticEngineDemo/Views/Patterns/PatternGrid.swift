//
// PatternGrid.swift
// HapticEngineDemo
//

import HapticEngine
import SwiftUI

/// Patterns as compact tiles, three or more to a row: the quickest to tap.
struct PatternGrid: View {
    let patterns: [HapticPattern]
    /// The row of the launch wave the first of them is in.
    var firstRow: Double = 0
    /// How many tiles fit across, for where each one comes in the launch wave: see `columnCount(width:)`.
    var columnCount = 1
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    nonisolated private static let spacing: CGFloat = 12

    /// The narrowest a tile gets. Wider at accessibility sizes, so names fit two columns rather than being
    /// cut short in three.
    nonisolated static func minimumWidth(for typeSize: DynamicTypeSize) -> CGFloat {
        typeSize.isAccessibilitySize ? 160 : 100
    }

    /// How many tiles the grid fits across `width`, as its adaptive column does.
    nonisolated static func columnCount(width: CGFloat, typeSize: DynamicTypeSize = .large) -> Int {
        max(Int((width + spacing) / (minimumWidth(for: typeSize) + spacing)), 1)
    }

    var body: some View {
        let columns = [GridItem(.adaptive(minimum: Self.minimumWidth(for: dynamicTypeSize)), spacing: Self.spacing)]
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(Array(patterns.enumerated()), id: \.element) { offset, pattern in
                PatternState(pattern) { isPlaying, isFavorite in
                    PatternTile(pattern: pattern, isPlaying: isPlaying, isFavorite: isFavorite)
                }
                .launchReveal(row: firstRow + Double(offset / columnCount), column: offset % columnCount)
            }
        }
    }
}

/// The description isn't shown here; the now-playing bar shows it for the pattern last played.
///
/// Only plain values come in, so on each play only the tiles that start or stop playing update.
private struct PatternTile: View {
    let pattern: HapticPattern
    let isPlaying: Bool
    let isFavorite: Bool

    @Environment(HapticDemoModel.self) private var model

    var body: some View {
        Button {
            model.play(pattern)
        } label: {
            VStack(spacing: 8) {
                PatternIcon(pattern: pattern, isPlaying: isPlaying, isFavorite: isFavorite)
                Text(pattern.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    // Two lines, kept even when one is enough, so every tile is one height: family names
                    // such as "Seven Taps, Steady" were cut short on one.
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .background(isPlaying ? pattern.tint.opacity(0.08) : .clear)
            .overlay {
                RoundedRectangle(cornerRadius: GroupedCard.cornerRadius)
                    .strokeBorder(pattern.tint, lineWidth: isPlaying ? 2 : 0)
            }
        }
        .buttonStyle(CardPressStyle())
        .animation(.snappy, value: isPlaying)
        .accessibilityHint(pattern.subtitle)
        .accessibilityValue(PatternIcon.accessibilityValue(isPlaying: isPlaying, isFavorite: isFavorite))
        .patternActions(pattern, isFavorite: isFavorite)
    }
}
