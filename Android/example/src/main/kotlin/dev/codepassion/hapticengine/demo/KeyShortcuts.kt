package dev.codepassion.hapticengine.demo

import android.view.KeyEvent
import androidx.compose.runtime.staticCompositionLocalOf

/**
 * Keyboard shortcuts for the home screen, for a tablet or a Chromebook with a keyboard. The activity hands them
 * keys nothing else took; the home screen says what they do while it's in front. Mirrors `HomeCommands.swift`.
 */
class KeyShortcuts {
    var onSearch: (() -> Unit)? = null
    var onPlay: (() -> Unit)? = null

    /** Runs the shortcut for a key pressed with Ctrl. Returns whether there was one. */
    fun handle(keyCode: Int): Boolean {
        val action = when (keyCode) {
            KeyEvent.KEYCODE_F -> onSearch
            KeyEvent.KEYCODE_P -> onPlay
            else -> null
        } ?: return false
        action()
        return true
    }
}

val LocalKeyShortcuts = staticCompositionLocalOf { KeyShortcuts() }
