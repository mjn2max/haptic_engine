package dev.codepassion.hapticengine

import android.content.Context

/**
 * Plays the library's haptic patterns. Mirrors `HapticEngineProtocol` on iOS.
 *
 * Depend on this interface rather than the default engine so you can substitute a fake in tests and
 * Compose previews. An implementation only needs [isHapticsSupported] and [play]; [stop] is provided for
 * you.
 */
public interface HapticEngine {
    /** Whether the device has a vibrator that can play haptics. */
    public val isHapticsSupported: Boolean

    /**
     * Plays a built-in pattern, stopping any pattern that is still playing.
     * Does nothing when [isHapticsSupported] is `false`.
     */
    public fun play(pattern: HapticPattern)

    /**
     * Stops the pattern that is playing, if any. Does nothing when no pattern is playing or
     * [isHapticsSupported] is `false`.
     *
     * Does nothing by default, so fakes and other implementations don't need to override it.
     */
    public fun stop() {}
}

/**
 * Creates the default [HapticEngine], backed by the system vibrator.
 *
 * @param usage what the haptics are for, which decides which of the user's vibration settings apply.
 *   Defaults to [HapticUsage.Touch], for feedback on something the user touched.
 */
@JvmOverloads
public fun HapticEngine(context: Context, usage: HapticUsage = HapticUsage.Touch): HapticEngine =
    VibratorHapticEngine(context.applicationContext, usage)
