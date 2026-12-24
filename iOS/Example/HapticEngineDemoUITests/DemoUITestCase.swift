//
// DemoUITestCase.swift
// HapticEngineDemoUITests
//

import XCTest

/// What the end-to-end suites share: launching from a known state, and the elements every screen uses.
///
/// Launch arguments override saved preferences without replacing them, so each launch starts the same
/// whatever an earlier run saved. A suite that checks what's saved launches again without them.
@MainActor
class DemoUITestCase: XCTestCase {
    var app: XCUIApplication!

    /// Every pattern, as a list, no favorites, haptics mocked, activity kept in memory.
    static let cleanState = [
        "-MockHaptics", "YES", "-ActivityInMemory", "YES",
        "-patternFilter", "all",
        "-patternLayout", "list",
        "-favorites", "()",
    ]

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    /// Launches, first ending any earlier launch.
    func launch(_ arguments: [String] = DemoUITestCase.cleanState) {
        app.terminate()
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(appMenu.waitForExistence(timeout: 5), "The home screen appears")
    }

    // MARK: Elements

    var appMenu: XCUIElement { app.buttons["appMenu"] }
    var filterButton: XCUIElement { app.buttons["filterButton"] }
    var searchButton: XCUIElement { app.buttons["searchButton"] }
    var searchField: XCUIElement { app.textFields["searchField"] }
    var clearFilterToken: XCUIElement { app.buttons["clearFilter"] }
    var nowPlaying: XCUIElement { app.descendants(matching: .any)["nowPlaying"] }
    var menuBack: XCUIElement { app.buttons["menu.done"] }
    var menuActivity: XCUIElement { app.buttons["menu.activity"] }

    func pattern(_ rawValue: String) -> XCUIElement { app.buttons["pattern.\(rawValue)"] }

    /// A row of the menu page. Links read as links, not buttons, so match either.
    func menuRow(_ title: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(
            format: "label BEGINSWITH %@ AND (elementType == %d OR elementType == %d)",
            title, XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.link.rawValue
        )).firstMatch
    }

    /// A row of the activity log, which reads as the pattern's name, then the time.
    func activityRow(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(title),")).firstMatch
    }

    var activityRows: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label MATCHES %@", "^[A-Z][A-Za-z ]+, .*[0-9].*"))
    }

    // MARK: Actions

    /// Scrolls the patterns until one is on screen: they're drawn lazily, so those further down don't
    /// exist until scrolled to. Scrolls from near the top, clear of the now-playing bar and the keyboard.
    @discardableResult
    func reveal(_ rawValue: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let button = pattern(rawValue)
        // Up the list, then down: at the top the first scroll finds the edge, when a scroll no longer changes
        // which patterns are laid out. Only for patterns within a few screens: four thousand are too many to
        // cross, so tests use the first ones in Feedback, the top group, or filter to the group they need.
        let patterns = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pattern.'"))
        func laidOut() -> [String] { patterns.allElementsBoundByIndex.map(\.identifier) }
        for distance: CGFloat in [220, -220] {
            var scrolls = 0
            while !(button.exists && button.isHittable) && scrolls < 15 {
                let before = laidOut()
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: distance < 0 ? 0.45 : 0.25))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: .fast, thenHoldForDuration: 0.1)
                scrolls += 1
                if !button.exists, laidOut() == before { break }
            }
        }
        XCTAssertTrue(button.isHittable, "pattern.\(rawValue) scrolled into view", file: file, line: line)
        return button
    }

    /// Plays a pattern on the home screen, and waits for the bar to name it: the bar alone shows only
    /// that something played.
    func play(_ rawValue: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = reveal(rawValue, file: file, line: line)
        // The list reads the name, then the description: the name is what the bar shows.
        let name = String(button.label.split(separator: ",").first ?? "")
        button.tap()
        let named = NSPredicate(format: "label CONTAINS %@", name)
        XCTAssertEqual(
            XCTWaiter.wait(for: [expectation(for: named, evaluatedWith: nowPlaying)], timeout: 3), .completed,
            "The bar shows \(name), not \(nowPlaying.label)", file: file, line: line
        )
    }

    /// Scrolls the open bar's details until `element` is well inside them.
    func revealInDetails(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let bottom = app.windows.firstMatch.frame.maxY - 30
        for _ in 0..<8 where !element.isHittable || element.frame.maxY > bottom {
            let start = nowPlaying.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 0, dy: 110))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -80)), withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(element.isHittable && element.frame.maxY <= bottom, "In reach: \(element.frame)", file: file, line: line)
    }

    /// Deletes an activity row with a long, fast swipe across it, as a person deletes in one move.
    func swipeToDelete(_ row: XCUIElement) {
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        let end = row.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
    }

    /// Picks a filter from the panel beside search.
    func chooseInFilterMenu(_ title: String) {
        filterButton.tap()
        let item = app.buttons[title].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 2), "\(title) is in the filter menu")
        item.tap()
        // Picking closes the panel.
        let closed = NSPredicate(format: "exists == false OR hittable == false")
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: closed, evaluatedWith: item)], timeout: 2), .completed,
                       "The filter menu closes after picking \(title)")
    }

    /// Sets the home screen's layout from the menu page, which closes as it's chosen.
    func chooseLayout(_ title: String) {
        openMenu()
        let layout = app.buttons["menu.layout"]
        XCTAssertTrue(layout.waitForExistence(timeout: 2))
        layout.tap()
        let item = app.buttons[title].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 2), "\(title) is a layout to choose")
        item.tap()
        XCTAssertTrue(menuBack.waitForNonExistence(timeout: 2), "Choosing a layout goes back to the patterns")
    }

    /// Stars a pattern from its context menu.
    func toggleFavoriteFromContextMenu(_ rawValue: String, expecting title: String = "Add to Favorites") {
        reveal(rawValue).press(forDuration: 1.0)
        let item = app.buttons[title]
        XCTAssertTrue(item.waitForExistence(timeout: 3), "The context menu offers \(title)")
        item.tap()
        XCTAssertTrue(item.waitForNonExistence(timeout: 3))
    }

    func openMenu() {
        appMenu.tap()
        XCTAssertTrue(menuBack.waitForExistence(timeout: 3), "The menu page opens")
    }

    func openActivity() {
        openMenu()
        XCTAssertTrue(menuActivity.waitForExistence(timeout: 2))
        menuActivity.tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 3), "History opens")
    }

    func leaveActivity() {
        app.navigationBars["History"].buttons.firstMatch.tap()
        XCTAssertTrue(appMenu.waitForExistence(timeout: 3))
    }

    /// Empties the log through the screen, as a person would: for suites using the log saved on disk.
    func clearActivityIfAny() {
        openActivity()
        let clear = app.navigationBars["History"].buttons["Clear"]
        if clear.isEnabled {
            clear.tap()
            let confirm = app.buttons["Clear History"]
            XCTAssertTrue(confirm.waitForExistence(timeout: 2))
            confirm.tap()
            XCTAssertTrue(app.staticTexts["No History Yet"].waitForExistence(timeout: 3))
        }
        leaveActivity()
    }

    func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension XCUIElement {
    /// Taps the element's middle. For the now-playing bar: `tap()` now and then chose the corner of its frame
    /// instead, which is outside the bar's rounded shape, and played the pattern there.
    func tapMiddle() {
        coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }
}
