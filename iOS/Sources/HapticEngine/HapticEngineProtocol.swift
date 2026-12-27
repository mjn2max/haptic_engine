//
// HapticEngineProtocol.swift
// HapticEngine
//
// Created by Huy D. on 4/8/25
// mjn2max.github.io 😜
//
// Copyright © 2025. All rights reserved.
// CodePassion.dev
//

/// Plays the library's haptic patterns.
///
/// Depend on this protocol rather than ``HapticEngine`` so you can substitute a
/// mock in tests and SwiftUI previews, where haptic hardware is unavailable.
/// A conforming type only needs ``isHapticsSupported`` and ``play(_:)``; ``stop()`` is provided for you.
///
/// Conforming types are `Sendable`, so an engine can be shared across actors and tasks.
public protocol HapticEngineProtocol: Sendable {
    /// Whether haptics can play on this device.
    ///
    /// This is `false` in the Simulator, on most Macs, and on iPads, and also if the
    /// system couldn't create a haptic engine.
    var isHapticsSupported: Bool { get }

    /// Plays a built-in pattern, stopping any pattern that is still playing.
    /// Does nothing when ``isHapticsSupported`` is `false`.
    func play(_ pattern: HapticPattern)

    /// Stops the pattern that is playing, if any. Does nothing when no pattern is playing or
    /// ``isHapticsSupported`` is `false`.
    ///
    /// Has a default implementation that does nothing, so mocks and other conforming types don't
    /// need to implement it.
    func stop()
}

public extension HapticEngineProtocol {
    func stop() {}
}
