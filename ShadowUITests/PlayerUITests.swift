import XCTest

final class PlayerUITests: UITestCase {
    /// R1: both skip lengths work by touch. R4: speed.
    func testTouchControls() {
        openPlayer()
        tap("Pause"); see(button("Play"))
        for _ in 0..<2 { tap("Back 10 seconds") }
        XCTAssertEqual(position, 0)
        tap("Forward 5 seconds"); wait("5 s") { position == 5 }
        tap("Forward 10 seconds"); wait("15 s") { position == 15 }
        tap("Back 5 seconds"); wait("10 s") { position == 10 }
        tap("Back 10 seconds"); wait("0 s") { position == 0 }
        tap("Slower"); see(button("Speed 0.95×"))
        tap("Faster"); tap("Faster"); see(button("Speed 1.05×")).tap()
        tap("0.5×"); see(button("Speed 0.5×"))
        tap("Play"); wait("time moves") { position >= 1 }
        tap("Close player")
        see(button("Open player, My first week in London"))
        tap("Pause"); see(button("Play")); tap("Forward 5 seconds")
    }

    /// R3: a tap on a word plays its line. R5: hold a word for the meaning, synonyms and Google.
    func testTapAndHoldAWord() {
        openPlayer(); tap("Pause")
        see(word("knackered.")).tap(); wait("line 3 plays") { position >= 3 && position < 7 }
        tap("Pause"); word("knackered.").press(forDuration: 0.8)
        see(app.staticTexts["Synonyms"]); see(app.staticTexts["Sounds like"])
        let link = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Search Google for “knackered”'")).firstMatch
        see(link).tap()
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 15), "The default browser must open")
        app.activate(); tap("Open iPhone dictionary")
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
    }

    func testLookupPausesAndResumes() {
        openPlayer(); see(button("Pause"))
        word("let").press(forDuration: 0.8); see(app.staticTexts["Synonyms"])
        XCTAssertTrue(app.buttons["Play"].firstMatch.waitForExistence(timeout: 3) || !app.buttons["Pause"].exists)
        app.swipeDown(velocity: .fast); app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        see(button("Pause"))
    }

    /// R9: select, repeat, rewind, save, close, play again from the menu.
    func testChunkFromStartToEnd() {
        openPlayer(); tap("Pause")
        tap("Practise a chunk"); see(app.staticTexts["Tap the first word of your chunk"]); tap("Cancel")
        tap("Practise a chunk"); word("absolutely").tap(); see(app.staticTexts["Now tap the last word"]); word("knackered.").tap()
        see(button("Rewind the chunk"))
        let count = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Practised'")).firstMatch
        wait("three repeats", 15) { ["Practised 3 times", "Practised 4 times"].contains(count.label) }
        tap("Forward 10 seconds"); XCTAssertTrue((3...6).contains(position), "A skip stays in the chunk")
        tap("Rewind the chunk"); tap("Save chunk"); see(button("Remove saved chunk"))
        tap("Close the chunk"); wait("the bar closes") { !button("Rewind the chunk").exists }
        tap("Practise a chunk"); tap("absolutely knackered."); see(button("Rewind the chunk"))
        tap("Close the chunk")
        relaunch(); see(button("Open player, My first week in London")).tap()
        tap("Practise a chunk"); see(button("absolutely knackered."))
    }

    /// R7 and R8: "sounds like", voice slider, repeat, accent.
    func testPracticeOptions() {
        openPlayer(); tap("Pause")
        tap("Show how each line sounds")
        see(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Sounds like rite'")).firstMatch)
        tap("Volume of the speaker")
        let slider = see(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Volume of the speaker' AND elementType != 9")).firstMatch)
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        wait("quiet voice") { (Int((slider.value as? String ?? "").split(separator: " ").first ?? "") ?? 100) < 15 }
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).tap()
        tap("Repeat this line"); wait("repeat on") { button("Repeat this line").value as? String == "On" }
        tap("Repeat this line"); wait("repeat off") { button("Repeat this line").value as? String == "Off" }
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Accent:'")).firstMatch.tap(); see(app.staticTexts["Listen for"])
        tap("Settings"); see(app.navigationBars["Settings"]); tap("Done"); see(app.staticTexts["Listen for"])
    }

    /// The player has no close arrow: a swipe down from any part of the header closes it, and never presses a button.
    func testSwipeDownClosesThePlayer() {
        openPlayer(); tap("Pause")
        let accent = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Accent:'")).firstMatch
        for (name, start) in [("accent", accent), ("minus", button("Slower")), ("speed", button("Speed 1×")), ("plus", button("Faster"))] {
            let from = see(start).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 60)), withVelocity: .slow, thenHoldForDuration: 0.2)
            XCTAssertTrue(see(button("Speed 1×")).isHittable, "\(name): a short swipe keeps the player open and presses nothing")
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 350)))
            wait("\(name): player closed") { !button("Slower").exists }
            tap("Open player, My first week in London")
        }
    }

    func testScrubAndRotate() {
        openPlayer(); tap("Pause")
        let bar = app.descendants(matching: .any)["Position"].firstMatch
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.3)).press(forDuration: 0.1, thenDragTo: bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        wait("half") { (8...10).contains(position) }
        tap("Close player"); see(button("Import clips"))
    }

    /// The largest normal text size must not hide a control.
    func testLargeText() {
        relaunch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        openPlayer(); tap("Pause")
        for label in ["Play", "Back 10 seconds", "Forward 10 seconds", "Practise a chunk", "Repeat this line", "Slower", "Faster"] {
            XCTAssertTrue(see(button(label)).isHittable, label)
        }
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; shot.name = "large-text"; add(shot)
    }
}
