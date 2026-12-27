//
// HapticEngineTests.swift
// HapticEngineTests
//

import CoreHaptics
import Testing
@testable import HapticEngine

// CI machines, Macs and the Simulator have no haptic hardware, so these tests check that playback
// is a safe no-op there. On an iPhone they also play every pattern for real.
@Suite("HapticEngine")
struct HapticEngineTests {
    @Test func isHapticsSupportedMatchesHardware() {
        let hasHardware = CHHapticEngine.capabilitiesForHardware().supportsHaptics
        #expect(HapticEngine().isHapticsSupported == hasHardware)
    }

    @Test(arguments: HapticPattern.allCases)
    func playsEachPatternWithoutCrashing(pattern: HapticPattern) {
        HapticEngine().play(pattern)
    }

    @Test func stopsWithoutCrashing() {
        let engine = HapticEngine()
        // With nothing playing, then while a pattern plays.
        engine.stop()
        engine.play(.complex)
        engine.stop()
        engine.stop()
    }

    @Test func canBeSharedAcrossTasks() async {
        // Compiles only because the engine is `Sendable`; on an iPhone the calls also race for real.
        let engine = HapticEngine()
        await withTaskGroup(of: Void.self) { group in
            for pattern in HapticPattern.allCases {
                group.addTask { engine.play(pattern) }
                group.addTask { engine.stop() }
            }
        }
    }
}

@Suite("HapticEngineProtocol")
struct HapticEngineProtocolTests {
    // Only used from one test at a time, so it skips the locking a shared engine would need.
    final class SpyEngine: HapticEngineProtocol, @unchecked Sendable {
        var isHapticsSupported: Bool { true }
        private(set) var played: [HapticPattern] = []

        func play(_ pattern: HapticPattern) {
            played.append(pattern)
        }
    }

    @Test func stopDefaultsToDoingNothing() {
        // Types written before `stop()` existed still conform, and calling it is safe.
        let spy = SpyEngine()
        spy.play(.tick)
        spy.stop()
        #expect(spy.played == [.tick])
    }

    @Test func patternRawValuesAreStable() {
        // Raw values appear in logs and may be persisted by apps, so renaming a case must be deliberate.
        #expect(HapticPattern.allCases.prefix(100).map(\.rawValue) == [
            // Shared with Android
            "simple", "complex", "tick", "success", "warning",
            "error", "heartbeat", "knock", "rumble", "pulse",
            // Feedback
            "selection", "lightImpact", "mediumImpact", "heavyImpact", "softImpact", "rigidImpact",
            "toggleOn", "toggleOff", "buttonPress", "longPress", "dragStart", "drop",
            "snap", "swipe", "refresh", "delete", "undo", "doubleTap",
            // Alerts
            "notification", "message", "mention", "reminder", "alarm", "ring",
            "doorbell", "siren", "countdown", "timerDone", "lowBattery", "sos",
            // Rhythm
            "drumroll", "gallop", "march", "waltz", "clockTick", "metronome", "racingHeart",
            "restingHeart", "footsteps", "clap", "bounce", "echo", "syncopation",
            // Texture
            "buzz", "hum", "purr", "zipper", "sandpaper", "gravel",
            "bubbles", "sparkle", "crescendo", "fadeOut", "wobble", "throb",
            // Nature
            "raindrop", "rain", "thunder", "earthquake", "oceanWave", "gust",
            "breathe", "crickets", "woodpecker", "campfire", "hail", "avalanche",
            // Mechanical
            "typewriter", "ratchet", "dial", "spring", "engineStart", "engineRev",
            "shutter", "lock", "unlock", "gears", "drill",
            // Game
            "coin", "powerUp", "levelUp", "jump", "landing", "hit",
            "criticalHit", "explosion", "laser", "shield", "gameOver", "victory",
        ])
    }

    @Test func familyRawValuesAreStable() {
        // The 900 family patterns' names, all at once: any rename changes this. If one was meant, update it
        // to the value the failure shows, and note the rename in CHANGELOG.md.
        let names = HapticPattern.allCases.dropFirst(100).prefix(900).map(\.rawValue).joined(separator: ",")
        #expect(fingerprint(names) == 12_892_458_424_837_815_209)
        // And the ends of each family, readably.
        let families = Array(HapticPattern.allCases.dropFirst(100).prefix(900)).chunked(into: 90)
        #expect(families.map { [$0.first!.rawValue, $0.last!.rawValue] } == [
            ["featherWoodHit", "crushingCeramicHit"],
            ["twoTapsLazy", "elevenTapsRapid"],
            ["calmPing", "criticalHorn"],
            ["marchLargo", "bossaNovaPresto"],
            ["crawlOverSand", "rushOverCarpet"],
            ["glacialSwell", "franticWobble"],
            ["flashCrescendo", "sustainedPlateau"],
            ["faintDrizzle", "extremeSleet"],
            ["idleMotor", "redlineSewingMachine"],
            ["tinyJump", "epicShield"],
        ])
    }

    @Test func motifFamilyRawValuesAreStable() {
        // The next 1,000, from the twenty five-level families, the same way as the 900 before them.
        let names = HapticPattern.allCases.dropFirst(1000).prefix(1000).map(\.rawValue).joined(separator: ",")
        #expect(fingerprint(names) == 17_137_281_602_411_345_683)
        let families = Array(HapticPattern.allCases.dropFirst(1000).prefix(1000)).chunked(into: 50)
        #expect(families.count == 20)
        #expect(families.first.map { [$0.first!.rawValue, $0.last!.rawValue] } == ["tinyPurr", "hugeWhale"])
        #expect(families.last.map { [$0.first!.rawValue, $0.last!.rawValue] } == ["faintPowerOn", "intenseStatic"])
    }

    @Test func builtInGroupRawValuesAreStable() {
        // The last 1,000, shown with the hand-built groups in the demo, the same way again.
        let names = HapticPattern.allCases.dropFirst(2000).prefix(1000).map(\.rawValue).joined(separator: ",")
        #expect(fingerprint(names) == 12_716_613_784_444_698_158)
        let sets = Array(HapticPattern.allCases.dropFirst(2000).prefix(1000)).chunked(into: 50)
        #expect(sets.count == 20)
        #expect(sets.first.map { [$0.first!.rawValue, $0.last!.rawValue] } == ["faintButton", "intenseMenuItem"])
        #expect(sets.last.map { [$0.first!.rawValue, $0.last!.rawValue] } == ["singleGem", "quintupleScroll"])
    }

    @Test func randomRawValuesAreStable() {
        // The thousand drawn at random: their names, and through `encoded`, their events, fixed for good.
        let names = HapticPattern.allCases.dropFirst(3000).map(\.rawValue).joined(separator: ",")
        #expect(fingerprint(names) == 6_843_678_918_354_534_162)
        #expect(fingerprint(RandomPatterns.encoded.joined(separator: "\n")) == 13_282_491_639_123_566_019)
        #expect(HapticPattern.allCases.dropFirst(3000).allSatisfy { $0.variant?.family == .random })
    }

    @Test func hasFourThousandPatterns() {
        #expect(HapticPattern.allCases.count == 4000)
    }

    @Test func theHandWrittenHundredComeFirstThenTheFamiliesInOrder() {
        #expect(HapticPattern.allCases.prefix(100).allSatisfy { $0.variant == nil })
        // Family by family, each variant through its nine levels, as the generator writes them.
        let expected = PatternFamily.allCases.flatMap { family in
            (0..<family.variantCount).flatMap { variant in
                (0..<family.levelCount).map { PatternVariant(family, variant, $0) }
            }
        }
        #expect(HapticPattern.allCases.dropFirst(100).map(\.variant) == expected)
    }

    /// FNV-1a: stable across runs and platforms, unlike `hashValue`.
    private func fingerprint(_ text: String) -> UInt64 {
        text.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
    }
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}
