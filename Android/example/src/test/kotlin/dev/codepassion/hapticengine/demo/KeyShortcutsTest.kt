package dev.codepassion.hapticengine.demo

import android.view.KeyEvent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class KeyShortcutsTest {
    @Test
    fun eachKeyRunsItsActionAndOthersAreLeftAlone() {
        val ran = mutableListOf<String>()
        val shortcuts = KeyShortcuts()
        assertFalse("Nothing's in front yet", shortcuts.handle(KeyEvent.KEYCODE_F))

        shortcuts.onSearch = { ran += "search" }
        shortcuts.onPlay = { ran += "play" }
        assertTrue(shortcuts.handle(KeyEvent.KEYCODE_F))
        assertTrue(shortcuts.handle(KeyEvent.KEYCODE_P))
        assertFalse(shortcuts.handle(KeyEvent.KEYCODE_C))
        assertEquals(listOf("search", "play"), ran)
    }
}
