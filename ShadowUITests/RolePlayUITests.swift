import XCTest

final class RolePlayUITests: UITestCase {
    private func openScene() { tap("Role-play Is anyone sitting here?"); see(button("Play Emma")) }
    private var chat: XCUIElementQuery { app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Your line'")) }
    private func text(_ start: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }

    /// The main path: choose a part, my lines on the right, wait, continue, finish, change the part.
    func testPlayASceneFromHome() {
        openScene()
        tap("Play Emma"); see(button("Start as Emma"))
        let wait = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Wait for me'")).firstMatch; see(wait); wait.switches.firstMatch.exists ? wait.switches.firstMatch.tap() : wait.tap()
        tap("Start as Emma")
        see(text("Tom speaks")); see(text("You are Emma"))
        let mine = see(chat.firstMatch), his = see(text("Line of Tom"))
        XCTAssertGreaterThan(word("ahead.").frame.minX, app.frame.width * 0.3); XCTAssertGreaterThan(mine.frame.maxX, app.frame.width - 40)
        XCTAssertLessThan(his.frame.minX, 60)
        see(button("I said it. Continue"), 15).tap(); see(text("Tom speaks"))
        for _ in 0..<8 where !text("Scene finished").exists { tap("Next turn") }
        see(text("Scene finished")); see(text("She wants to talk more with him.")); tap("Be Tom"); see(text("You are Tom")); see(text("Your turn"))
        tap("Close role-play"); see(button("Import clips"))
    }

    func testToolsInTheChat() {
        openScene(); tap("Play Tom"); tap("Start as Tom"); tap("Next turn"); tap("Pause")
        see(word("ahead.")); tap("Hide my words"); see(word("a_________")); XCTAssertFalse(word("absolutely").exists)
        word("a_________").tap(); see(word("absolutely")); tap("Hide my words")
        tap("Show how each line sounds"); see(text("Sounds like"))
        see(text("“Please sit down.”")); tap("Show tone and meaning"); wait("the notes close") { !text("“Please sit down.”").exists }
        text("On my lines").tap(); tap("Listen first"); see(text("On my lines: Listen first"))
        wait("the menu closes") { !button("Together").exists }
        tap("Next turn"); see(text("Listen to your line")); tap("Pause")
        word("packed").press(forDuration: 0.8); see(app.staticTexts["Synonyms"])
    }

    /// The information sheet tells the story, the people, and what each line means.
    func testInformationAndEntryFromThePlayer() {
        openPlayer("Is anyone sitting here?")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Accent:'")).firstMatch.tap()
        see(app.staticTexts["What happened before"]); app.swipeUp()
        XCTAssertTrue(reach(app.staticTexts["The people"]).exists); XCTAssertTrue(reach(app.staticTexts["What they really mean"]).exists)
        let title = app.staticTexts["What happened before"]   // the sheet closes in steps: top of the text, half height, closed
        for _ in 0..<8 where title.exists { app.swipeDown(velocity: .fast) }
        wait("the sheet closes") { !title.exists }
        choose("Practice", "Role-play"); see(button("Play Tom")); tap("Close role-play")
        see(button("Import clips")); XCTAssertFalse(button("Close player").exists, "A way out of the role-play never stops at the player")
    }

    /// Every way out goes to the Home screen, from both ways in.
    func testExitAndHoldMenu() {
        button("Role-play Is anyone sitting here?").press(forDuration: 1); tap("Role-play"); see(button("Play Tom"))
        let strip = see(app.descendants(matching: .any)["Pictures of the scene"].firstMatch); XCTAssertEqual(strip.value as? String, "1 of 3")
        strip.swipeLeft(); wait("the next picture") { strip.value as? String == "2 of 3" }; strip.swipeRight(); wait("the first picture") { strip.value as? String == "1 of 3" }
        tap("Exit role-play"); see(button("Import clips")); wait("closed") { !button("Exit role-play").exists }
        openPlayer("Is anyone sitting here?"); choose("Practice", "Role-play"); tap("Start as Tom"); see(text("You are Tom"))
        tap("Exit role-play"); wait("home") { button("Import clips").isHittable }; XCTAssertFalse(button("Close player").exists)
        openScene(); let from = button("Speed 1×").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 350))); wait("the swipe closes it") { button("Import clips").isHittable }
    }

    /// Hold a face to see it large. A tap on the face still chooses the part.
    func testHoldAFace() {
        openScene(); let card = reach(button("Play Emma")), large = app.buttons["Large picture of Emma"].firstMatch
        let face = card.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 37, dy: 37))
        face.press(forDuration: 0.7); see(large); XCTAssertGreaterThan(large.frame.width, app.frame.width * 0.7)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; shot.name = "face"; add(shot)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); wait("it closes") { !large.exists }
        XCTAssertFalse(see(card).isSelected, "A hold does not choose the part")
        face.tap(); see(button("Start as Emma")); XCTAssertFalse(large.exists)
        tap("About this scene"); app.swipeUp(); _ = reach(app.staticTexts["The people"])
    }

    /// Settings are two steps away: information, then Settings. The part can change there too.
    func testSettingsAndPartThroughTheInformation() {
        openScene(); tap("Start as Tom"); see(button("About this scene"))
        // Other screens stay loaded behind this one, so count only a button that a finger can reach.
        func reachable(_ label: String) -> XCUIElement? { app.buttons.matching(identifier: label).allElementsBoundByIndex.first { $0.isHittable } }
        wait("no settings button on this screen") { reachable("Settings") == nil }
        tap("About this scene"); wait("settings in the information") { reachable("Settings") != nil }
        reachable("Settings")?.tap(); see(app.navigationBars["Settings"])
        // From a role-play, its own shortcuts are the first ones in the list.
        let press = reach(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'double press'")).firstMatch)
        press.tap(); wait("the list opens") { reachable("Hear this line") != nil }
        reachable("Hear this line")?.tap(); wait("the shortcut changes") { (press.value as? String ?? "").contains("Hear") || press.label.contains("Hear") }
        tap("Done"); see(app.staticTexts["What happened before"])
        reach(button("Be Emma")).tap(); see(text("You are Emma"), 12)
    }

    func testLargeText() {
        relaunch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        reach(button("Role-play Is anyone sitting here?")).tap(); tap("Start as Tom"); tap("Pause")
        for label in ["Play", "Next turn", "Back one turn", "Hear this line", "Hide my words", "Wait for me after my lines"] { XCTAssertTrue(see(button(label)).isHittable, label) }
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; shot.name = "role-large"; add(shot)
    }
}
