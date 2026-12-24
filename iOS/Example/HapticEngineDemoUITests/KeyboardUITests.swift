//
// KeyboardUITests.swift
// HapticEngineDemoUITests
//

import XCTest

/// The shortcuts for a hardware keyboard: see `HomeCommands`.
final class KeyboardUITests: DemoUITestCase {
    func testShortcutsSearchStopAndPlayAgain() {
        launchForKeys()
        press("f")
        XCTAssertTrue(searchField.waitForExistence(timeout: 3), "Command-F opens search")
        // Long enough to stop.
        searchField.typeText("complex")
        play("complex")
        let button = app.buttons["playButton"]
        XCTAssertTrue(button.wait(for: \.label, toEqual: "Stop", timeout: 3))
        press("p")
        XCTAssertTrue(button.wait(for: \.label, toEqual: "Play Again", timeout: 3), "Command-P stops it")
        press("p")
        XCTAssertTrue(button.wait(for: \.label, toEqual: "Stop", timeout: 3), "And plays it again")

        press("[")
        XCTAssertTrue(searchField.waitForNonExistence(timeout: 3), "Command-[ closes search")
    }

    /// Covered by the menu or History, the patterns leave the keyboard to them.
    func testBackClosesWhatsInFrontAndSearchWaitsBeneathIt() {
        launchForKeys()
        appMenu.tap()
        XCTAssertTrue(menuActivity.waitForExistence(timeout: 3))
        press("f")
        XCTAssertFalse(searchField.waitForExistence(timeout: 1), "Search stays closed beneath the menu")
        press("[")
        XCTAssertTrue(menuActivity.waitForNonExistence(timeout: 3), "Command-[ closes the menu")

        appMenu.tap()
        XCTAssertTrue(menuActivity.waitForExistence(timeout: 3))
        menuActivity.tap()
        let history = app.navigationBars["History"]
        XCTAssertTrue(history.waitForExistence(timeout: 3))
        press("[")
        XCTAssertTrue(history.waitForNonExistence(timeout: 3), "And History")
    }

    /// The first key XCTest types after a launch is lost, in any app, so one with no meaning goes first.
    private func launchForKeys() {
        launch()
        press("g")
        Thread.sleep(forTimeInterval: 1)
    }

    private func press(_ key: String) {
        app.typeKey(key, modifierFlags: .command)
    }
}
