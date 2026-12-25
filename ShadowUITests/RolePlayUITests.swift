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
        choose("Practice", "Role-play"); see(button("Play Tom")); tap("Close role-play"); see(button("Close player"))
    }

    func testLargeText() {
        relaunch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        reach(button("Role-play Is anyone sitting here?")).tap(); tap("Start as Tom"); tap("Pause")
        for label in ["Play", "Next turn", "Back one turn", "Hear this line", "Hide my words", "Wait for me after my lines"] { XCTAssertTrue(see(button(label)).isHittable, label) }
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; shot.name = "role-large"; add(shot)
    }
}
