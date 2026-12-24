//
// LayoutUITests.swift
// HapticEngineDemoUITests
//

import XCTest

/// Where the home screen puts things, on every device the demo runs on: iPhone and iPad, portrait and
/// landscape. iPads have no haptic hardware, so they also show the demo as it is without it.
final class LayoutUITests: DemoUITestCase {
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
        try await super.tearDown()
    }

    func testTheFirstSectionStartsBelowTheNavigationBar() {
        launch()
        assertFirstSectionClearsTheBar()
    }

    func testTheFirstSectionStartsBelowTheNavigationBarInTheGrid() {
        launch(DemoUITestCase.cleanState.map { $0 == "list" ? "grid" : $0 })
        assertFirstSectionClearsTheBar()
    }

    /// As on an iPad, which has no haptic hardware: the patterns are dimmed, and the bar is a warning.
    func testTheFirstSectionStartsBelowTheNavigationBarWithoutHaptics() {
        launch(["-ActivityInMemory", "YES", "-patternFilter", "all", "-patternLayout", "list", "-favorites", "()"])
        assertFirstSectionClearsTheBar()
    }

    func testTheFirstSectionStartsBelowTheNavigationBarInTheGridWithoutHaptics() {
        launch(["-ActivityInMemory", "YES", "-patternFilter", "all", "-patternLayout", "grid", "-favorites", "()"])
        assertFirstSectionClearsTheBar()
    }

    func testLandscapeKeepsTheHeaderAndBar() throws {
        launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        // iPhones without landscape support stay as they are.
        let window = app.windows.firstMatch.frame
        try XCTSkipIf(window.width < window.height, "This device keeps portrait")
        attachScreenshot("landscape")

        XCTAssertTrue(appMenu.isHittable && filterButton.isHittable && searchButton.isHittable)
        XCTAssertTrue(nowPlaying.waitForExistence(timeout: 2) || app.staticTexts["Tap Any Pattern to Feel It"].exists)
        assertFirstSectionClearsTheBar()
        play("tick")
    }

    /// There's no room for the summary there, so the bar opens to the full size, whose details scroll.
    func testTheOpenBarsButtonsAreInReachInLandscape() throws {
        launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        let window = app.windows.firstMatch.frame
        try XCTSkipIf(window.width < window.height, "This device keeps portrait")
        try XCTSkipIf(window.height > 600, "An iPad has room for the summary")
        play("tick")
        nowPlaying.tapMiddle()
        let surprise = app.buttons["surpriseMe"]
        XCTAssertTrue(surprise.waitForExistence(timeout: 2))
        Thread.sleep(forTimeInterval: 0.8)
        revealInDetails(surprise)
        attachScreenshot("landscape, open")
        revealInDetails(app.buttons["copyCode"])

        nowPlaying.tapMiddle()
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertTrue(pattern("tick").isHittable, "Closed again")
    }

    /// So are the menu's and History's, which an iPad stretched from edge to edge.
    func testTheMenuAndHistoryKeepAReadableWidth() throws {
        launch()
        try XCTSkipIf(app.windows.firstMatch.frame.width < 740, "No wider than the limit")
        play("tick")
        appMenu.tap()
        XCTAssertTrue(menuActivity.waitForExistence(timeout: 2))
        attachScreenshot("wide, menu")
        XCTAssertLessThanOrEqual(menuActivity.frame.width, 700)
        XCTAssertEqual(menuActivity.frame.midX, app.windows.firstMatch.frame.midX, accuracy: 30)
        menuActivity.tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Tick'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 2))
        Thread.sleep(forTimeInterval: 0.6)
        attachScreenshot("wide, history")
        XCTAssertLessThanOrEqual(row.frame.width, 700)
    }

    /// Open, the bar is taller than the keyboard on a small iPhone, and would stand over the results.
    func testTheOpenBarStepsAsideForTheKeyboard() throws {
        launch()
        play("tick")
        nowPlaying.tapMiddle()
        XCTAssertTrue(app.buttons["surpriseMe"].waitForExistence(timeout: 3))
        XCTAssertTrue(nowPlaying.isHittable)
        searchButton.tap()
        // It exists even with a hardware keyboard, which some simulators have, but stays below the screen.
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        let bottom = app.windows.firstMatch.frame.maxY
        let deadline = Date(timeIntervalSinceNow: 5)
        while keyboard.frame.minY >= bottom, Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
        try XCTSkipIf(keyboard.frame.minY >= bottom, "A hardware keyboard is connected")
        let aside = expectation(for: NSPredicate(format: "isHittable == false"), evaluatedWith: nowPlaying)
        XCTAssertEqual(XCTWaiter.wait(for: [aside], timeout: 10), .completed)
        attachScreenshot("open bar and keyboard")
    }

    /// A list row is read across: on a wide screen it stops at a readable width rather than spanning it.
    func testTheListKeepsAReadableWidth() {
        launch()
        let tick = pattern("tick")
        XCTAssertTrue(tick.waitForExistence(timeout: 2))
        let window = app.windows.firstMatch.frame
        XCTAssertLessThanOrEqual(tick.frame.width, 700, "Row: \(tick.frame)")
        XCTAssertEqual(tick.frame.midX, window.midX, accuracy: 2, "Centered: \(tick.frame) in \(window)")
        attachScreenshot("list width")
    }

    /// The full size is one height for every pattern, but no taller than its details need on a tall screen.
    func testTheFullSizeLeavesNoLargeGapOnTallScreens() {
        launch()
        play("error")
        nowPlaying.tapMiddle()
        let toggle = app.buttons["Fewer Details"].exists ? app.buttons["Fewer Details"] : app.buttons["More Details"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 3))
        toggle.tap()
        XCTAssertTrue(app.buttons["Fewer Details"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 0.8)
        attachScreenshot("full size")

        let similar = app.buttons["similar.error"]
        XCTAssertTrue(similar.waitForExistence(timeout: 2))
        let top = nowPlaying.frame.minY
        XCTAssertLessThanOrEqual(similar.frame.maxY - top, 840, "The full size stays phone-tall: from \(top) to \(similar.frame.maxY)")
    }

    /// The filter panel opens on Show and the built-in groups, all in sight, with every family a scroll
    /// away, each with its count.
    func testTheFilterPanelShowsEveryChoice() {
        launch()
        filterButton.tap()
        let done = app.buttons["filter.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 2))
        attachScreenshot("filter panel")
        for id in ["all", "favorites", "recent", "feedback", "alerts", "rhythm", "texture", "nature", "mechanical", "game"]
            .map({ ["all", "favorites", "recent"].contains($0) ? $0 : "category.\($0)" }) {
            XCTAssertTrue(app.buttons["filter.\(id)"].isHittable, "\(id) is in sight")
        }
        XCTAssertTrue(app.buttons["filter.all"].isSelected)

        // The last family, at the far end.
        let electronics = app.buttons["filter.category.electronics"]
        // On the panel itself: on iPad it's a popover, away from the middle of the screen.
        let start = done.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 0, dy: 330))
        for _ in 0..<12 where !electronics.isHittable {
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -250)))
        }
        XCTAssertTrue(electronics.isHittable, "The last family can be scrolled to")
        XCTAssertEqual(electronics.value as? String, "50 patterns")
        attachScreenshot("filter panel, families")

        electronics.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 2), "Picking closes the panel")
        XCTAssertTrue(pattern("faintPowerOn").waitForExistence(timeout: 3))
        XCTAssertFalse(pattern("tick").exists)
        XCTAssertEqual(filterButton.value as? String, "Electronics")
        attachScreenshot("electronics")
    }

    private func assertFirstSectionClearsTheBar(file: StaticString = #filePath, line: UInt = #line) {
        let header = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Feedback'")).firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 3), "The first section's header shows", file: file, line: line)
        let barBottom = max(filterButton.frame.maxY, appMenu.frame.maxY)
        let message = "Header \(header.frame), bar buttons end at \(barBottom), list \(app.scrollViews["patternList"].frame), tick \(pattern("tick").frame)"
        print("LAYOUT:", message)
        XCTAssertGreaterThanOrEqual(header.frame.minY, barBottom, message, file: file, line: line)
        XCTAssertGreaterThanOrEqual(pattern("tick").frame.minY, header.frame.maxY, message, file: file, line: line)
        attachScreenshot("top of the list")
    }
}
