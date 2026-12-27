//
// HapticDemoModel.swift
// HapticEngineDemo
//

import Foundation
import HapticEngine
import Observation
import SwiftUI

@MainActor
@Observable
final class HapticDemoModel {
    /// A pattern the user switched to.
    struct LogEntry: Identifiable, Equatable {
        let id: UUID
        let date: Date
        let pattern: HapticPattern

        init(id: UUID = UUID(), date: Date = .now, pattern: HapticPattern) {
            self.id = id
            self.date = date
            self.pattern = pattern
        }
    }

    /// The pattern most recently played, while it's still playing.
    struct Playback: Identifiable {
        /// Keeps very short patterns, like `.tick`, on screen long enough to notice.
        static let minimumDisplayDuration: TimeInterval = 0.6
        /// The shortest pattern worth stopping.
        static let minimumStoppableDuration: TimeInterval = 1
        /// How long after a pattern ends a tap still means Stop.
        static let lateStopGrace: TimeInterval = 0.35

        let id = UUID()
        let pattern: HapticPattern
        /// The log entry this playback belongs to, so the activity screen highlights the right row.
        var entryID: LogEntry.ID?
        let start = Date()

        var displayDuration: TimeInterval { max(pattern.duration, Self.minimumDisplayDuration) }
        /// Whether to offer Stop in place of Play Again. Not for short patterns: they're over before Stop
        /// could be reached, and someone tapping to feel one again and again would stop it instead.
        var isStoppable: Bool { pattern.duration >= Self.minimumStoppableDuration }
    }

    /// The most entries the log keeps; the oldest go first.
    static let logLimit = ActivityStore.limit

    private let engine: any HapticEngineProtocol
    private let preferences: Preferences
    /// Where the log is saved between launches.
    private let activity: ActivityStore
    /// Where patterns are handed to the engine. Off the main thread: starting the engine again after the
    /// system idled it can take long enough to drop frames just as a tapped pattern starts animating.
    /// Serial, so patterns still play in the order they were tapped.
    @ObservationIgnored private let playbackQueue: DispatchQueue

    /// Patterns the user starred, in the order they were starred. Saved between launches.
    private(set) var favorites: [HapticPattern] {
        didSet { preferences.favorites = favorites }
    }
    /// What the browser shows. Saved between launches.
    var filter: PatternFilter {
        didSet {
            preferences.filter = filter
            // Choosing Recent, even again, brings it up to date: see `recentPatterns`.
            if filter == .recent { refreshRecentPatterns() }
        }
    }
    /// How the browser lays out the patterns. Saved between launches.
    var layout: PatternLayout {
        didSet { preferences.layout = layout }
    }
    /// Newest first. Only records a pattern when it differs from the one before, so replays don't add entries.
    /// Saved between launches; empty for a moment at launch, until what was saved has loaded.
    private(set) var log: [LogEntry] = []
    /// The log split into days, for the activity screen. Kept as the log changes, not worked out on every
    /// redraw or play, which would go through a thousand entries each time.
    private(set) var logDays: [ActivityDay] = []
    /// The patterns in the log, newest first, each once: what the Recent filter shows.
    ///
    /// Held still while Recent is showing: kept live, playing a pattern there moved it to the top, out
    /// from under the finger that tapped it. It catches up when Recent is chosen again, and whenever
    /// entries are removed, which happens on the activity screen, out of sight.
    private(set) var recentPatterns: [HapticPattern] = []
    private(set) var nowPlaying: Playback?
    /// Stays set after the pattern finishes, so its description can still be read.
    private(set) var lastPlayed: HapticPattern?
    /// Whether a pattern that offered Stop ended just now, and a finger may be on its way there.
    @ObservationIgnored private var hasJustEnded = false
    @ObservationIgnored private var playbackEndTask: Task<Void, Never>?
    /// Whether the saved log has loaded, or been cleared before it could.
    private(set) var isLogLoaded = false

    var isHapticsSupported: Bool { engine.isHapticsSupported }

    init(
        engine: any HapticEngineProtocol = HapticEngine(),
        preferences: Preferences = Preferences(),
        activity: ActivityStore? = nil,
        playbackQueue: DispatchQueue = DispatchQueue(label: "dev.codepassion.HapticEngineDemo.playback", qos: .userInteractive)
    ) {
        self.engine = engine
        self.preferences = preferences
        // In memory unless given one, so tests and previews start empty and save nothing.
        self.activity = activity ?? .inMemory()
        self.playbackQueue = playbackQueue
        favorites = preferences.favorites
        filter = preferences.filter
        layout = preferences.layout
        self.activity.load { [weak self] saved in self?.showSavedLog(saved) }
    }

    /// Adds the saved log beneath anything played while it loaded.
    private func showSavedLog(_ saved: [LogEntry]) {
        guard !isLogLoaded else { return }
        isLogLoaded = true
        guard !saved.isEmpty else { return }
        log = Array((log + saved).prefix(Self.logLimit))
        regroupLog()
        refreshRecentPatterns()
    }

    /// Splits the log into days again, for a new day or time zone having begun since: the activity screen may
    /// still be showing "Today" for yesterday.
    func regroupLog() {
        logDays = ActivityDay.group(log)
    }

    private func refreshRecentPatterns() {
        var seen = Set<HapticPattern>()
        recentPatterns = log.map(\.pattern).filter { seen.insert($0).inserted }
    }

    /// Whether the launch reveal's haptic ripple should play: once, on the first launch, where haptics play.
    /// Asking counts as playing it, so it never plays again.
    func claimLaunchRipple() -> Bool {
        guard isHapticsSupported, !preferences.hasFeltLaunchRipple else { return false }
        preferences.hasFeltLaunchRipple = true
        return true
    }

    func isFavorite(_ pattern: HapticPattern) -> Bool {
        favorites.contains(pattern)
    }

    func toggleFavorite(_ pattern: HapticPattern) {
        if let index = favorites.firstIndex(of: pattern) {
            favorites.remove(at: index)
        } else {
            favorites.append(pattern)
        }
    }

    /// Plays a pattern chosen on the home screen, logging it if it differs from the last one logged.
    func play(_ pattern: HapticPattern) {
        if log.first?.pattern != pattern {
            let entry = LogEntry(pattern: pattern)
            log.insert(entry, at: 0)
            logDays.addNewest(entry)
            if log.count > Self.logLimit { logDays.removeOldest(log.removeLast()) }
            activity.add(entry)
            if filter != .recent { refreshRecentPatterns() }
        }
        startPlayback(pattern, entryID: log.first?.id)
    }

    /// Plays a pattern from the activity log without logging it again, so the list doesn't change
    /// under the user's finger.
    func replay(_ entry: LogEntry) {
        startPlayback(entry.pattern, entryID: entry.id)
    }

    /// Plays a pattern at random from those the filter shows, never the one just played unless it's the
    /// only one. From every pattern when the filter shows none.
    func playRandom() {
        let shown = PatternCatalog.patterns(in: filter, favorites: favorites, recents: recentPatterns)
        let choices = shown.isEmpty ? HapticPattern.allCases : shown
        guard let pattern = choices.filter({ $0 != lastPlayed }).randomElement() ?? choices.first else { return }
        play(pattern)
    }

    /// What the bar's button does: stops a pattern long enough to, and otherwise plays the last one again. A
    /// tap that comes just as the pattern ends was meant to stop it, so it doesn't start it over.
    func stopOrPlayAgain() {
        if nowPlaying?.isStoppable == true {
            stop()
        } else if let lastPlayed, !hasJustEnded {
            play(lastPlayed)
        }
    }

    /// Stops the pattern that's playing. It stays in the bar, to play again.
    func stop() {
        let engine = engine
        // After any play still waiting its turn, which would otherwise start once stopped.
        playbackQueue.async { engine.stop() }
        playbackEndTask?.cancel()
        hasJustEnded = false
        nowPlaying = nil
    }

    private func startPlayback(_ pattern: HapticPattern, entryID: LogEntry.ID?) {
        let engine = engine
        playbackQueue.async { engine.play(pattern) }

        // The engine doesn't report when a pattern finishes, so clear it once its duration has passed.
        // A new tap replaces the one before it.
        let playback = Playback(pattern: pattern, entryID: entryID)
        nowPlaying = playback
        lastPlayed = pattern
        hasJustEnded = false
        playbackEndTask?.cancel()
        playbackEndTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(playback.displayDuration))
            guard !Task.isCancelled else { return }
            self?.nowPlaying = nil
            guard playback.isStoppable else { return }
            self?.hasJustEnded = true
            try? await Task.sleep(for: .seconds(Playback.lateStopGrace))
            guard !Task.isCancelled else { return }
            self?.hasJustEnded = false
        }
        AccessibilityNotification.Announcement("Playing \(pattern.title)").post()
    }

    func deleteEntry(_ entry: LogEntry) {
        log.removeAll { $0.id == entry.id }
        regroupLog()
        activity.delete(entry.id)
        refreshRecentPatterns()
    }

    func clearLog() {
        log.removeAll()
        logDays.removeAll()
        // Cleared means cleared, even if what was saved is still on its way.
        isLogLoaded = true
        activity.deleteAll()
        refreshRecentPatterns()
    }
}
