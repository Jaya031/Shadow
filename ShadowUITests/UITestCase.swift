import XCTest

/// Starts the app with an empty test folder and default settings. The real clips are never used.
@MainActor class UITestCase: XCTestCase {
    let app = XCUIApplication()
    private let folder = "ui-\(UUID().uuidString)"

    override func setUp() async throws {
        continueAfterFailure = false
        app.launchEnvironment = ["SHADOW_TEST_FOLDER": folder, "SHADOW_TEST_FRESH": "1"]
        app.launch()
        XCTAssertTrue(app.staticTexts["My first week in London"].firstMatch.waitForExistence(timeout: 20), "The example clip must be there")
    }

    override func tearDown() async throws { app.terminate() }

    /// Closes the app and opens it again with the same data.
    func relaunch(_ arguments: [String] = []) {
        app.terminate()
        app.launchEnvironment["SHADOW_TEST_FRESH"] = nil
        app.launchArguments = arguments
        app.launch()
    }

    func button(_ label: String) -> XCUIElement { app.buttons[label].firstMatch }

    @discardableResult
    func see(_ e: XCUIElement, _ seconds: Double = 8, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        XCTAssertTrue(e.waitForExistence(timeout: seconds), "Not on the screen: \(e)", file: file, line: line)
        return e
    }

    func tap(_ label: String, file: StaticString = #filePath, line: UInt = #line) { see(button(label), file: file, line: line).tap() }

    func wait(_ what: String, _ seconds: Double = 10, file: StaticString = #filePath, line: UInt = #line, _ test: () -> Bool) {
        let end = Date.now.addingTimeInterval(seconds)
        while !test() {
            if .now > end { return XCTFail("Not reached: \(what)", file: file, line: line) }
            RunLoop.current.run(until: .now + 0.1)
        }
    }

    func openPlayer(_ title: String = "My first week in London") {
        see(button("More for \(title)"))
        // The mini player can cover the row, and large text can put the row below the screen: scroll the row clear first.
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        aboveMiniPlayer(row).tap()
        see(button("Close player"))
    }

    /// Scrolls until the mini player does not cover an element.
    func aboveMiniPlayer(_ e: XCUIElement) -> XCUIElement {
        let bar = app.buttons.matching(NSPredicate(format: "label == 'Not playing' OR label BEGINSWITH 'Open player'")).firstMatch
        for _ in 0..<6 where !e.exists || e.frame.midY > see(bar).frame.minY - 20 { app.swipeUp(velocity: .slow) }
        return e
    }

    /// Opens one of the two dropdowns below the title and taps an item.
    func choose(_ menu: String, _ item: String, file: StaticString = #filePath, line: UInt = #line) {
        tap(menu, file: file, line: line); tap(item, file: file, line: line)
        wait("the dropdown closes", file: file, line: line) { !button(item).exists }
    }

    /// Position in seconds, from the text that VoiceOver reads.
    var position: Double {
        let parts = (app.descendants(matching: .any)["Position"].firstMatch.value as? String ?? "").split(separator: " ").first?.split(separator: ":").compactMap { Double($0) } ?? []
        return parts.count == 2 ? parts[0] * 60 + parts[1] : -1
    }

    func word(_ text: String) -> XCUIElement { app.staticTexts[text].firstMatch }

    /// Scrolls a form or list until a control can be tapped.
    func reach(_ e: XCUIElement, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        for _ in 0..<8 where !(e.exists && e.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(e.isHittable, "Cannot reach \(e)", file: file, line: line)
        return e
    }
}
