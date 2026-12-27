//
// HapticDemoModelTests.swift
// HapticEngineDemoTests
//

import Foundation
import HapticEngine
import Testing
@testable import HapticEngineDemo

@MainActor
@Suite("Demo model")
struct HapticDemoModelTests {
    private let engine = SpyEngine()
    private let defaults = makeDefaults()
    private let queue = DispatchQueue(label: "HapticDemoModelTests.playback")

    private func makeModel() -> HapticDemoModel {
        HapticDemoModel(engine: engine, preferences: Preferences(defaults: defaults), playbackQueue: queue)
    }

    /// What the engine was asked to play, once the playback queue has caught up.
    private var plays: [HapticPattern] {
        queue.sync {}
        return engine.plays
    }

    // MARK: Recent

    @Test func recentListsEachPlayedPatternOnceNewestFirst() {
        let model = makeModel()
        #expect(model.recentPatterns.isEmpty)
        for pattern in [HapticPattern.tick, .coin, .tick, .rain] { model.play(pattern) }
        #expect(model.recentPatterns == [.rain, .tick, .coin])
    }

    @Test func recentHoldsStillWhileShowingAndCatchesUpWhenChosenAgain() {
        let model = makeModel()
        model.play(.tick)
        model.play(.coin)
        model.filter = .recent
        #expect(model.recentPatterns == [.coin, .tick])

        // Playing from Recent leaves its order alone, so nothing moves under the finger.
        model.play(.tick)
        model.play(.rain)
        #expect(model.recentPatterns == [.coin, .tick])

        model.filter = .recent
        #expect(model.recentPatterns == [.rain, .tick, .coin])
    }

    @Test func recentFollowsTheLogElsewhere() {
        let model = makeModel()
        model.play(.tick)
        model.play(.coin)
        #expect(model.recentPatterns == [.coin, .tick])
    }

    @Test func removingActivityUpdatesRecentAtOnce() throws {
        let model = makeModel()
        model.play(.tick)
        model.play(.coin)
        model.filter = .recent
        let coin = try #require(model.log.first)
        model.deleteEntry(coin)
        #expect(model.recentPatterns == [.tick])
        model.clearLog()
        #expect(model.recentPatterns.isEmpty)
    }

    @Test func recentIsCountedAndShownByTheCatalog() {
        let recents: [HapticPattern] = [.rain, .tick]
        #expect(PatternCatalog.count(of: .recent, favorites: [], recents: recents) == 2)
        let sections = PatternCatalog.sections(filter: .recent, search: PatternSearch(""), favorites: [], recents: recents)
        #expect(sections.flatMap(\.patterns) == recents)
        #expect(PatternCatalog.sections(filter: .recent, search: PatternSearch(""), favorites: [], recents: []).isEmpty)
    }

    // MARK: Playing

    @Test func playsOnTheEngineInOrder() {
        let model = makeModel()
        model.play(.tick)
        model.play(.coin)
        model.play(.coin)
        #expect(plays == [.tick, .coin, .coin])
    }

    @Test func showsWhatsPlaying() throws {
        let model = makeModel()
        model.play(.thunder)
        let playback = try #require(model.nowPlaying)
        #expect(playback.pattern == .thunder)
        #expect(playback.entryID == model.log.first?.id)
        #expect(model.lastPlayed == .thunder)
    }

    @Test func aShortPatternShowsLongEnoughToNotice() {
        let model = makeModel()
        model.play(.tick)
        #expect(model.nowPlaying?.displayDuration == HapticDemoModel.Playback.minimumDisplayDuration)
    }

    @Test func playbackEndsAfterThePattern() async throws {
        let model = makeModel()
        model.play(.tick)
        let deadline = Date().addingTimeInterval(HapticDemoModel.Playback.minimumDisplayDuration + 2)
        while model.nowPlaying != nil, Date() < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(model.nowPlaying == nil)
        // Kept, so its description can still be read and it can be played again.
        #expect(model.lastPlayed == .tick)
    }

    @Test func anotherPlayReplacesTheOneBefore() async throws {
        let model = makeModel()
        model.play(.complex)
        model.play(.tick)
        #expect(model.nowPlaying?.pattern == .tick)
        // The first play's end must not clear the second.
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.nowPlaying?.pattern == .tick)
    }

    // MARK: Stopping

    @Test func stoppingEndsThePlaybackAndKeepsThePatternInTheBar() {
        let model = makeModel()
        model.play(.thunder)
        model.stop()
        #expect(plays == [.thunder])
        #expect(engine.stops == 1)
        #expect(model.nowPlaying == nil)
        #expect(model.lastPlayed == .thunder)
        #expect(model.log.map(\.pattern) == [.thunder])
    }

    @Test func offersStopOnlyForPatternsLongEnoughToReachIt() {
        #expect(HapticPattern.thunder.duration >= 1)
        #expect(HapticDemoModel.Playback(pattern: .thunder).isStoppable)
        #expect(!HapticDemoModel.Playback(pattern: .tick).isStoppable)
    }

    @Test func theBarsButtonStopsThenPlaysAgain() {
        let model = makeModel()
        model.play(.thunder)
        model.stopOrPlayAgain()
        #expect(engineStops == 1)
        // Stopped by hand, so another tap means Play Again, however soon.
        model.stopOrPlayAgain()
        #expect(plays == [.thunder, .thunder])
    }

    @Test func aTapJustAsAPatternEndsDoesNotStartItOver() async throws {
        let model = makeModel()
        model.play(.thunder)
        while model.nowPlaying != nil { try await Task.sleep(for: .milliseconds(5)) }
        model.stopOrPlayAgain()
        #expect(plays == [.thunder])

        try await Task.sleep(for: .seconds(HapticDemoModel.Playback.lateStopGrace + 0.3))
        model.stopOrPlayAgain()
        #expect(plays == [.thunder, .thunder])
    }

    private var engineStops: Int {
        queue.sync {}
        return engine.stops
    }

    // MARK: Surprise Me

    @Test func aRandomPatternComesFromTheFilterAndIsNeverTheLastPlayed() {
        let model = makeModel()
        model.toggleFavorite(.tick)
        model.toggleFavorite(.coin)
        model.filter = .favorites
        model.play(.tick)
        for _ in 0..<6 { model.playRandom() }
        #expect(plays == [.tick, .coin, .tick, .coin, .tick, .coin, .tick])
    }

    @Test func aRandomPatternRepeatsTheOnlyOneShowing() {
        let model = makeModel()
        model.toggleFavorite(.coin)
        model.filter = .favorites
        model.playRandom()
        model.playRandom()
        #expect(plays == [.coin, .coin])
    }

    @Test func aRandomPatternComesFromThemAllWhenTheFilterIsEmpty() {
        let model = makeModel()
        model.filter = .favorites
        model.playRandom()
        #expect(plays.count == 1)
    }

    // MARK: Log

    @Test func logsOnlyChangesOfPattern() {
        let model = makeModel()
        model.play(.tick)
        model.play(.tick)
        model.play(.coin)
        model.play(.tick)
        #expect(model.log.map(\.pattern) == [.tick, .coin, .tick])
    }

    @Test func logKeepsTheNewestUpToItsLimit() {
        let model = makeModel()
        // Alternating, since playing the same pattern again isn't logged.
        let patterns = (0..<HapticDemoModel.logLimit + 5).map { $0.isMultiple(of: 2) ? HapticPattern.tick : .coin }
        patterns.forEach(model.play)
        #expect(model.log.count == HapticDemoModel.logLimit)
        #expect(model.log.first?.pattern == patterns.last)
    }

    /// Waits for the saved log, which loads in the background.
    private func loadLog(_ model: HapticDemoModel) async throws {
        let deadline = Date().addingTimeInterval(5)
        while !model.isLogLoaded, Date() < deadline { try await Task.sleep(for: .milliseconds(5)) }
        #expect(model.isLogLoaded)
    }

    @Test func playsWhileTheLogLoadsStayOnTop() async throws {
        let activity = ActivityStore.inMemory()
        activity.add(HapticDemoModel.LogEntry(date: .now.addingTimeInterval(-60), pattern: .rain))
        let model = HapticDemoModel(engine: engine, preferences: Preferences(defaults: defaults), activity: activity, playbackQueue: queue)
        model.play(.tick)
        try await loadLog(model)
        #expect(model.log.map(\.pattern) == [.tick, .rain])
        #expect(model.logDays.flatMap(\.entries) == model.log)
        #expect(model.recentPatterns == [.tick, .rain])
        #expect(activity.load() == model.log)
    }

    @Test func clearingWhileTheLogLoadsClearsItAll() async throws {
        let activity = ActivityStore.inMemory()
        activity.add(HapticDemoModel.LogEntry(pattern: .rain))
        let model = HapticDemoModel(engine: engine, preferences: Preferences(defaults: defaults), activity: activity, playbackQueue: queue)
        model.clearLog()
        try await Task.sleep(for: .milliseconds(200))
        #expect(model.log.isEmpty)
        #expect(activity.load().isEmpty)
    }

    @Test func logIsSavedBetweenLaunches() async throws {
        let activity = ActivityStore.inMemory()
        let model = HapticDemoModel(engine: engine, preferences: Preferences(defaults: defaults), activity: activity, playbackQueue: queue)
        model.play(.tick)
        model.play(.coin)
        model.play(.rain)
        model.deleteEntry(try #require(model.log.first { $0.pattern == .coin }))

        let relaunched = HapticDemoModel(engine: engine, preferences: Preferences(defaults: defaults), activity: activity, playbackQueue: queue)
        try await loadLog(relaunched)
        #expect(relaunched.log == model.log)
        #expect(relaunched.logDays.flatMap(\.entries) == model.log)
        relaunched.clearLog()
        #expect(activity.load().isEmpty)
    }

    @Test func replayPlaysWithoutLogging() throws {
        let model = makeModel()
        model.play(.tick)
        model.play(.coin)
        let entry = try #require(model.log.last)
        model.replay(entry)
        #expect(model.log.map(\.pattern) == [.coin, .tick])
        #expect(model.nowPlaying?.entryID == entry.id)
        #expect(plays == [.tick, .coin, .tick])
    }

    @Test func deletesAndClearsEntries() throws {
        let model = makeModel()
        model.play(.tick)
        model.play(.coin)
        model.deleteEntry(try #require(model.log.first))
        #expect(model.log.map(\.pattern) == [.tick])
        model.clearLog()
        #expect(model.log.isEmpty)
    }

    // MARK: Saved between launches

    @Test func favoritesAreSaved() {
        let model = makeModel()
        model.toggleFavorite(.rain)
        model.toggleFavorite(.coin)
        model.toggleFavorite(.rain)
        #expect(model.favorites == [.coin])
        #expect(model.isFavorite(.coin))
        #expect(!model.isFavorite(.rain))
        #expect(makeModel().favorites == [.coin])
    }

    @Test func filterAndLayoutAreSaved() {
        let model = makeModel()
        model.filter = .category(.mechanical)
        model.layout = .list
        let reopened = makeModel()
        #expect(reopened.filter == .category(.mechanical))
        #expect(reopened.layout == .list)
    }

    @Test func reportsWhetherHapticsAreSupported() {
        #expect(makeModel().isHapticsSupported)
        let unsupported = HapticDemoModel(engine: SpyEngine(isHapticsSupported: false), preferences: Preferences(defaults: defaults))
        #expect(!unsupported.isHapticsSupported)
    }

    // MARK: Launch ripple

    @Test func claimsTheLaunchRippleOnlyOnTheFirstLaunch() {
        #expect(makeModel().claimLaunchRipple())
        #expect(!makeModel().claimLaunchRipple())
    }

    @Test func neverClaimsTheLaunchRippleWithoutHaptics() {
        let unsupported = HapticDemoModel(engine: SpyEngine(isHapticsSupported: false), preferences: Preferences(defaults: defaults))
        #expect(!unsupported.claimLaunchRipple())
        // Still to come, should haptics play here later.
        #expect(!Preferences(defaults: defaults).hasFeltLaunchRipple)
    }
}
