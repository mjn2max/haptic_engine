//
// NowPlayingBarUITests.swift
// HapticEngineDemoUITests
//

import XCTest

/// Drives the now-playing bar through its three sizes, by tap, swipe and button. Runs in the Simulator
/// with `-MockHaptics YES`, so patterns can be played without haptic hardware.
@MainActor
final class NowPlayingBarUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-MockHaptics", "YES", "-ActivityInMemory", "YES",
            "-patternFilter", "all",
            "-patternLayout", "list",
            "-favorites", "()",
        ]
        app.launch()
        app.buttons["pattern.error"].tap()
        XCTAssertTrue(header.waitForExistence(timeout: 2))
    }

    func testTapOpensTheSummaryAndTapsAgainToClose() {
        let collapsedTop = header.frame.minY
        header.tapMiddle()
        XCTAssertTrue(toggleFull.waitForExistence(timeout: 2))
        settle()
        attachScreenshot("summary")
        XCTAssertLessThan(header.frame.minY, collapsedTop - 100)
        XCTAssertEqual(toggleFull.label, "More Details")

        header.tapMiddle()
        settle()
        XCTAssertEqual(header.frame.minY, collapsedTop, accuracy: 2)
        XCTAssertTrue(app.buttons["pattern.tick"].isHittable)
    }

    func testStopEndsALongPatternAndOffersToPlayItAgain() throws {
        app.terminate()
        // The longest, at 6 seconds, so it's still playing however slowly the test runs.
        app.launchArguments += ["-patternFilter", "favorites", "-favorites", "(complex)"]
        app.launch()
        let play = app.buttons["playButton"]
        let long = app.buttons["pattern.complex"]
        XCTAssertTrue(long.waitForExistence(timeout: 5))
        long.tap()
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 2))
        play.tap()
        XCTAssertEqual(play.label, "Play Again")
        XCTAssertNotEqual(header.value as? String, "Playing")
    }

    func testSurpriseMePlaysAnotherPatternAndKeepsTheBarOpen() {
        header.tapMiddle()
        let surprise = app.buttons["surpriseMe"]
        XCTAssertTrue(surprise.waitForExistence(timeout: 2))
        settle()
        let before = header.label
        surprise.tap()
        let changed = NSPredicate(format: "label != %@", before)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: changed, evaluatedWith: header)], timeout: 10), .completed)
        settle()
        attachScreenshot("surprise")
        XCTAssertTrue(surprise.isHittable, "Ready to tap again")
        XCTAssertEqual(toggleFull.label, "More Details")
    }

    func testCopyCodeConfirmsTheCopy() {
        header.tapMiddle()
        settle()
        toggleFull.tap()
        settle()
        let copy = app.buttons["copyCode"]
        XCTAssertEqual(copy.value as? String, "engine.play(.error)")
        copy.tap()
        let copied = NSPredicate(format: "value == 'Copied'")
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: copied, evaluatedWith: copy)], timeout: 3), .completed)
        attachScreenshot("copied")
    }

    func testMoreDetailsOpensTheFullSizeBelowTheNavigationBar() {
        header.tapMiddle()
        settle()
        let summaryTop = header.frame.minY
        toggleFull.tap()
        settle()
        attachScreenshot("full")
        XCTAssertLessThan(header.frame.minY, summaryTop - 100)
        XCTAssertEqual(toggleFull.label, "Fewer Details")
        // The navigation bar stays in sight and in reach.
        XCTAssertTrue(app.buttons["appMenu"].isHittable)
        XCTAssertGreaterThan(header.frame.minY, app.buttons["appMenu"].frame.maxY)
        XCTAssertTrue(app.staticTexts["Events"].exists)
        let room = header.frame.minY - app.buttons["appMenu"].frame.maxY
        if room < 200 {
            // No room is left for the patterns, so they fade out rather than showing as a strip under the
            // status bar, and can't be tapped by accident.
            XCTAssertFalse(app.buttons["pattern.tick"].isHittable)
        } else {
            // On an iPad the full size stops at about a phone's height: the patterns above stay in use.
            XCTAssertTrue(app.buttons["pattern.tick"].isHittable, "\(room) points of patterns above the bar")
        }

        toggleFull.tap()
        settle()
        XCTAssertEqual(header.frame.minY, summaryTop, accuracy: 2)
    }

    func testSwipesStepThroughTheSizes() {
        let collapsedTop = header.frame.minY
        drag(header, by: -140)
        settle()
        let summaryTop = header.frame.minY
        XCTAssertLessThan(summaryTop, collapsedTop - 100)
        attachScreenshot("swiped to summary")

        // Up to just below the navigation bar, wherever that is: a fixed distance falls short on an iPad.
        drag(header, by: app.buttons["appMenu"].frame.maxY + 40 - summaryTop)
        settle()
        XCTAssertLessThan(header.frame.minY, summaryTop - 100)
        attachScreenshot("swiped to full")

        // A slow drag down from full settles on the summary, the nearest size.
        drag(header, by: summaryTop - header.frame.minY)
        settle()
        XCTAssertEqual(header.frame.minY, summaryTop, accuracy: 4)

        drag(header, by: collapsedTop - summaryTop)
        settle()
        XCTAssertEqual(header.frame.minY, collapsedTop, accuracy: 4)
    }

    func testFullDetailsScrollWithoutResizing() {
        header.tapMiddle()
        settle()
        toggleFull.tap()
        settle()
        let fullTop = header.frame.minY
        let similar = app.staticTexts["More in Feedback"]
        drag(app.staticTexts["Events"].firstMatch, by: -300)
        settle()
        attachScreenshot("full scrolled")
        XCTAssertEqual(header.frame.minY, fullTop, accuracy: 2)
        XCTAssertTrue(similar.exists)
    }

    func testPlayingSimilarPatternsKeepsTheFullSizeAndRowInPlace() {
        header.tapMiddle()
        settle()
        toggleFull.tap()
        settle()
        let fullTop = header.frame.minY
        let rowTop = app.staticTexts["More in Feedback"].frame.minY
        // Patterns of two and three events: the bar and the row stay put for each.
        for name in ["success", "warning", "error"] {
            let chip = app.buttons["similar.\(name)"]
            XCTAssertTrue(chip.isHittable, name)
            chip.tap()
            settle()
            XCTAssertEqual(header.frame.minY, fullTop, accuracy: 1, name)
            XCTAssertEqual(app.staticTexts["More in Feedback"].frame.minY, rowTop, accuracy: 1, name)
            XCTAssertTrue(chip.isSelected, name)
        }
        attachScreenshot("full after trying similar patterns")
    }

    func testShrinkingFromScrolledFullShowsTheWholeSummary() {
        relaunch(filter: "category.nature")
        app.buttons["pattern.rain"].tap()
        settle()
        let collapsed = header.frame.minY
        header.tapMiddle()
        settle()
        let summaryToggleTop = toggleFull.frame.minY
        let summaryTop = header.frame.minY
        for flick in [false, true] {
            toggleFull.tap()
            settle()
            scrollDetails(by: -260, fast: flick)
            // At once, while a flick still carries the details. Down to the summary's place, which on an
            // iPad is further than on an iPhone.
            drag(header, by: summaryTop - header.frame.minY, pause: flick ? 0 : 0.05)
            settle()
            XCTAssertEqual(toggleFull.label, "More Details")
            XCTAssertEqual(toggleFull.frame.minY, summaryToggleTop, accuracy: 1, flick ? "flick" : "scroll")
            XCTAssertLessThan(header.frame.minY, collapsed)
        }
        attachScreenshot("summary after shrinking")
    }

    func testPlayingSimilarPatternsAtTheEndStaysAtTheEnd() throws {
        relaunch(filter: "category.nature")
        app.buttons["pattern.rain"].tap()
        header.tapMiddle()
        settle()
        toggleFull.tap()
        settle()
        let unscrolledToggleTop = toggleFull.frame.minY
        for _ in 1...3 { scrollDetails(by: -400, fast: true) }
        settle()
        try XCTSkipIf(toggleFull.frame.minY > unscrolledToggleTop - 40, "The details fit without scrolling on this screen")
        // Shorter patterns, then a longer one again.
        for name in ["thunder", "earthquake", "rain"] {
            app.buttons["similar.\(name)"].tap()
            settle()
            // Still scrolled to the end, rather than back to the top. How far that is depends on the
            // pattern and the screen: on an iPad a short pattern's end is only a little way down.
            XCTAssertLessThan(toggleFull.frame.minY, unscrolledToggleTop - 4, name)
        }
        attachScreenshot("end after trying similar patterns")
        // Smaller, they show from the top again.
        drag(header, by: 330)
        settle()
        XCTAssertTrue(toggleFull.isHittable)
    }

    func testOpeningAndClosingLeavesAFilteredListInPlace() {
        app.terminate()
        app.launchArguments = ["-MockHaptics", "YES", "-ActivityInMemory", "YES", "-patternFilter", "category.game", "-patternLayout", "grid", "-favorites", "()"]
        app.launch()
        let first = app.buttons["pattern.coin"]
        XCTAssertTrue(first.waitForExistence(timeout: 2))
        first.tap()
        settle()
        let top = first.frame.minY
        // By tap and button.
        for _ in 1...3 {
            header.tapMiddle()
            settle()
            toggleFull.tap()
            settle()
            header.tapMiddle()
            settle()
            XCTAssertEqual(first.frame.minY, top, accuracy: 1)
        }
        // By dragging, up past the full size and back down past the collapsed one.
        let collapsedTop = header.frame.minY
        for _ in 1...3 {
            drag(header, by: -600)
            settle()
            drag(header, by: collapsedTop - header.frame.minY + 80)
            settle()
            XCTAssertEqual(header.frame.minY, collapsedTop, accuracy: 4)
            XCTAssertEqual(first.frame.minY, top, accuracy: 1)
        }
        attachScreenshot("filtered after resizing")
        XCTAssertTrue(first.isHittable)
    }

    func testTheListScrollsClearOfTheSummary() {
        relaunchWithAShortList()
        app.buttons["pattern.coin"].tap()
        header.tapMiddle()
        settle()
        // Above the bar, which covers the middle of the screen.
        for _ in 1...4 { scrollList(by: -250) }
        settle()
        attachScreenshot("scrolled to the end under the summary")
        let showAll = app.buttons["showAll"]
        XCTAssertTrue(showAll.isHittable)
        XCTAssertLessThan(showAll.frame.maxY, header.frame.minY)
    }

    func testTheListRisesWithTheBarWhenScrolledToTheEnd() {
        relaunchWithAShortList()
        app.buttons["pattern.coin"].tap()
        for _ in 1...4 { scrollList(by: -250) }
        settle()
        let showAll = app.buttons["showAll"]
        XCTAssertTrue(showAll.isHittable)
        header.tapMiddle()
        settle()
        attachScreenshot("opened while scrolled to the end")
        XCTAssertTrue(showAll.isHittable)
        XCTAssertLessThan(showAll.frame.maxY, header.frame.minY)
    }

    func testTheListSettlesBackWhenTheBarCollapsesAtTheEnd() {
        relaunchWithAShortList()
        app.buttons["pattern.coin"].tap()
        for _ in 1...4 { scrollList(by: -250) }
        settle()
        let showAll = app.buttons["showAll"]
        let endBottom = showAll.frame.maxY
        // Up past the summary to the full size and back, then from the summary alone.
        for open in [{ self.header.tapMiddle(); self.settle(); self.toggleFull.tap() }, { self.header.tapMiddle() }] {
            open()
            settle()
            header.tapMiddle()
            settle()
            attachScreenshot("collapsed at the end")
            // Back where it was, against the collapsed bar, not floating above a gap.
            XCTAssertEqual(showAll.frame.maxY, endBottom, accuracy: 2)
        }
    }

    /// Opened to the full size and collapsed again, a short list is back where it was: not left scrolled
    /// up over a gap.
    func testAShortListReturnsAfterOpeningFullAndCollapsing() {
        for layout in ["grid", "list"] {
            relaunch(filter: "category.mechanical", layout: layout)
            let first = app.buttons["pattern.typewriter"]
            XCTAssertTrue(first.waitForExistence(timeout: 2))
            let top = first.frame.minY
            first.tap()
            header.tapMiddle()
            settle()
            toggleFull.tap()
            settle()
            header.tapMiddle()
            settle()
            attachScreenshot("\(layout) collapsed after full")
            XCTAssertEqual(first.frame.minY, top, accuracy: 2, layout)

            // Dragged all the way up and back down, as well as tapped.
            drag(header, by: -600)
            settle()
            drag(header, by: 700)
            settle()
            attachScreenshot("\(layout) dragged full and back")
            XCTAssertEqual(first.frame.minY, top, accuracy: 2, "\(layout), dragged")
        }
    }

    /// At the full size there's no room for the patterns, so picking a filter steps the bar down to the
    /// summary, showing the filter's patterns above it.
    func testPickingAFilterAtTheFullSizeShowsTheSummary() {
        relaunch(filter: "category.game")
        app.buttons["pattern.coin"].tap()
        header.tapMiddle()
        settle()
        let summaryTop = header.frame.minY
        toggleFull.tap()
        settle()
        XCTAssertEqual(toggleFull.label, "Fewer Details")

        app.buttons["filterButton"].tap()
        let nature = app.buttons["Nature"].firstMatch
        XCTAssertTrue(nature.waitForExistence(timeout: 2))
        nature.tap()
        settle()
        attachScreenshot("filter picked at full size")
        XCTAssertEqual(toggleFull.label, "More Details")
        XCTAssertEqual(header.frame.minY, summaryTop, accuracy: 2)
        // The new filter's patterns show, from the top, and can be tapped.
        XCTAssertTrue(app.buttons["pattern.raindrop"].isHittable)
    }

    /// Search needs the room too: at the full size its results stayed hidden.
    func testSearchingAtTheFullSizeShowsTheResults() {
        header.tapMiddle()
        settle()
        toggleFull.tap()
        settle()
        app.buttons["searchButton"].tap()
        let field = app.textFields["searchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 2))
        // Typed before the keyboard is up, the text is lost.
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        field.typeText("rain")
        // On a busy Mac the last letters show a moment after they're typed, and each look takes seconds.
        let typed = expectation(for: NSPredicate(format: "value == 'rain'"), evaluatedWith: field)
        XCTAssertEqual(XCTWaiter.wait(for: [typed], timeout: 15), .completed, "Typed: \(field.value ?? "")")
        let result = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pattern.' AND label CONTAINS 'Rain'")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        settle()
        attachScreenshot("searching from full size")
        XCTAssertTrue(result.isHittable, "The results show, and can be tapped")
    }

    /// Pulled down on its details rather than its header, the full size shrinks to the summary, which
    /// shows from its top: the description and timeline in full, the button that opens the rest below.
    func testPullingTheFullDetailsDownShowsTheWholeSummary() {
        relaunch(filter: "category.nature")
        app.buttons["pattern.rain"].tap()
        header.tapMiddle()
        settle()
        let summaryToggleTop = toggleFull.frame.minY
        for (scrolled, fast) in [(false, false), (false, true), (true, false), (true, true)] {
            toggleFull.tap()
            settle()
            if scrolled {
                scrollDetails(by: -200, fast: false)
                settle()
            }
            // Down on the details, past their top.
            scrollDetails(by: scrolled ? 420 : 260, fast: fast)
            settle()
            let name = "\(scrolled ? "scrolled" : "at top"), \(fast ? "fast" : "slow")"
            attachScreenshot(name)
            XCTAssertEqual(toggleFull.label, "More Details", name)
            XCTAssertEqual(toggleFull.frame.minY, summaryToggleTop, accuracy: 1, name)
        }
    }

    // MARK: Helpers

    private var header: XCUIElement { app.descendants(matching: .any)["nowPlaying"] }
    private var toggleFull: XCUIElement { app.buttons["toggleFullDetails"] }

    /// A slow drag, so the bar settles on the size nearest where it's let go, not where a flick goes.
    private func drag(_ element: XCUIElement, by distance: CGFloat, pause: TimeInterval = 0.05) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        let end = start.withOffset(CGVector(dx: 0, dy: distance))
        start.press(forDuration: pause, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    /// Scrolls the full details from the middle of the screen, which they cover. A fast one is a flick
    /// that leaves them coasting.
    private func scrollDetails(by distance: CGFloat, fast: Bool) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: fast ? .fast : .slow, thenHoldForDuration: 0)
    }

    /// Scrolls the patterns from near the top of the screen, clear of the bar however far it's open.
    private func scrollList(by distance: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: .fast, thenHoldForDuration: 0)
    }

    /// A dozen patterns, few enough to scroll to the end of: every group has fifty or more.
    private func relaunchWithAShortList() {
        relaunch(filter: "favorites", favorites: "(coin, powerUp, levelUp, jump, landing, hit, criticalHit, explosion, laser, shield, gameOver, victory)")
    }

    private func relaunch(filter: String, layout: String = "list", favorites: String = "()") {
        app.terminate()
        app.launchArguments = ["-MockHaptics", "YES", "-ActivityInMemory", "YES", "-patternFilter", filter, "-patternLayout", layout, "-favorites", favorites]
        app.launch()
        // The bar slides in at launch. Until it has, a tap meant for it lands on the pattern behind.
        settle()
    }

    private func settle() {
        Thread.sleep(forTimeInterval: 0.8)
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
