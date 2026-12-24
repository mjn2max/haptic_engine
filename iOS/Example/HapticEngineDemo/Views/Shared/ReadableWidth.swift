//
// ReadableWidth.swift
// HapticEngineDemo
//

import SwiftUI

/// Keeps lists from stretching across an iPad.
enum ReadableWidth {
    /// The widest a list grows, so the two ends of a row stay within one glance.
    static let maximum: CGFloat = 700
}

extension View {
    /// Centers a `List`'s rows in a readable width when there's more. The list itself still fills the screen,
    /// so it scrolls from anywhere on it.
    func readableListWidth() -> some View {
        modifier(ReadableListWidth())
    }
}

private struct ReadableListWidth: ViewModifier {
    @State private var width: CGFloat = 0

    /// Nothing while the list fits, which leaves the system's own margins.
    private var margin: CGFloat? {
        let spare = (width - ReadableWidth.maximum) / 2
        return spare > 20 ? spare : nil
    }

    func body(content: Content) -> some View {
        content
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}
