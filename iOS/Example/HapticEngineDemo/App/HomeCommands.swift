//
// HomeCommands.swift
// HapticEngineDemo
//

import SwiftUI

/// Shortcuts for a hardware keyboard. Commands of the scene, rather than shortcuts on the buttons themselves,
/// so an iPad lists them together, and a button covered by the menu or History doesn't answer.
struct HomeCommands: Commands {
    @FocusedValue(\.homeActions) private var actions

    var body: some Commands {
        CommandMenu("Patterns") {
            command("Search", "f", action: actions?.search)
            command("Play Again or Stop", "p", action: actions?.playAgain)
            command("Back", "[", action: actions?.back)
        }
    }

    private func command(_ title: LocalizedStringKey, _ key: KeyEquivalent, action: (() -> Void)?) -> some View {
        Button(title) { action?() }
            .keyboardShortcut(key)
            .disabled(action == nil)
    }
}

/// What the commands do in the window in front. `nil` for what can't be done now, as with the patterns covered.
struct HomeActions {
    var search: (() -> Void)?
    var playAgain: (() -> Void)?
    var back: (() -> Void)?
}

extension FocusedValues {
    @Entry var homeActions: HomeActions?
}
