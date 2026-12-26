import XCTest

final class LibraryUITests: UITestCase {
    private func openShared() {
        app.open(Bundle(for: Self.self).url(forResource: "Shared", withExtension: "shadowclip")!)
        see(button("Open player, Shared clip"), 20)
    }
    private func more(_ clip: String, _ action: String) { see(reach(button("More for \(clip)"))).tap(); tap(action) }

    /// R6: the whole life of a playlist.
    func testPlaylist() {
        openShared()
        app.tabBars.buttons["Library"].tap()
        tap("New Playlist"); see(app.alerts.textFields.firstMatch).typeText("Morning"); app.alerts.buttons["Create"].tap()
        app.cells.containing(.staticText, identifier: "Morning").firstMatch.tap()
        tap("Add a clip"); tap("Shared clip"); see(button("More for Shared clip"))
        tap("Add a clip"); tap("My first week in London"); see(button("More for My first week in London"))
        app.cells.buttons["Play"].firstMatch.tap(); see(button("Close player")); see(app.staticTexts["Shared clip"].firstMatch); tap("Close player")

        tap("Edit"); let handles = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder'"))
        see(handles.element(boundBy: 1)); handles.element(boundBy: 1).press(forDuration: 0.6, thenDragTo: handles.element(boundBy: 0))
        tap("Done")
        wait("new order") { button("More for My first week in London").frame.minY < button("More for Shared clip").frame.minY }
        tap("More"); tap("Rename"); let field = see(app.alerts.textFields.firstMatch); field.tap(); field.typeText(" practice"); app.alerts.buttons["Save"].tap()
        see(app.staticTexts["Morning practice"].firstMatch)
        app.cells.containing(.button, identifier: "More for Shared clip").firstMatch.swipeLeft(); tap("Delete")
        wait("clip leaves the playlist") { !button("More for Shared clip").exists }
        tap("More"); tap("Delete playlist"); app.buttons.matching(identifier: "Delete playlist").allElementsBoundByIndex.last?.tap()
        see(button("More for Shared clip"))                          // the clip is still in the library
        XCTAssertFalse(app.staticTexts["Morning practice"].exists)
    }

    /// R6 and accent information: edit, sort, search, delete.
    func testEditSearchAndDelete() {
        openShared()
        app.tabBars.buttons["Library"].tap()
        more("Shared clip", "Edit details")
        let title = see(app.textFields["Title"]); title.tap(); title.typeText(" two")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Accent'")).firstMatch.tap()
        reach(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Irish'")).firstMatch).tap()
        tap("Save"); see(button("More for Shared clip two")); see(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Irish'")).firstMatch)
        tap("Recently Added"); tap("Title")
        wait("sorted by title") { button("More for My first week in London").frame.minY < button("More for Shared clip two").frame.minY }
        more("Shared clip two", "About this accent"); see(app.staticTexts["Listen for"]); app.swipeDown(velocity: .fast)
        if app.staticTexts["Listen for"].exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap() }

        app.tabBars.buttons["Search"].tap(); let search = see(app.searchFields.firstMatch); search.tap()
        if !app.keyboards.firstMatch.waitForExistence(timeout: 4) { search.tap() }   // a tap during the tab animation is lost
        see(app.keyboards.firstMatch); search.typeText("ireland")
        see(button("More for Shared clip two")); XCTAssertFalse(button("More for My first week in London").exists)
        search.typeText("zzz"); wait("no result") { !button("More for Shared clip two").exists }
        relaunch(); app.tabBars.buttons["Library"].tap()
        more("Shared clip two", "Delete"); tap("Delete clip"); wait("deleted") { !button("More for Shared clip two").exists }
        relaunch(); see(button("More for My first week in London")); XCTAssertFalse(button("More for Shared clip two").exists)
    }

    /// Export opens the share sheet with the file.
    func testExport() {
        app.tabBars.buttons["Library"].tap()
        more("My first week in London", "Export clip with lyrics")
        see(app.otherElements.matching(NSPredicate(format: "label CONTAINS 'My first week in London'")).firstMatch, 15)
        see(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Save to Files' OR label CONTAINS 'Copy'")).firstMatch, 15)
    }

    func testBrowseByAccentAndImportButton() {
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'British' AND label CONTAINS '2 clips'")).firstMatch
        see(aboveMiniPlayer(card)).tap(); see(button("About this accent")); see(button("More for My first week in London"))
        app.navigationBars.buttons.firstMatch.tap()
        tap("Import clips"); see(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Cancel' OR label == 'Recents' OR label == 'Browse'")).firstMatch, 15)
    }

    /// R2 and R10: every setting changes, stays after a restart, and resets.
    func testSettings() {
        let twice = app.steppers["Hear each line, 2 times"].firstMatch
        tap("Settings")
        see(app.segmentedControls.buttons["10 s"]).tap()
        app.steppers.firstMatch.buttons.element(boundBy: 1).tap(); see(twice)
        func choose(_ row: String, _ value: String) {
            reach(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", row)).firstMatch).tap(); tap(value)
        }
        choose("Your turn", "Twice as long"); choose("When a clip ends", "Play the next clip")
        choose("Double press", "Next line")
        choose("Font", "Serif")
        for name in ["Fill words with the voice", "Blur other lines", "Moving background", "Pause when I look up a word"] {
            let toggle = app.switches[name].firstMatch; _ = reach(toggle)
            toggle.switches.firstMatch.tap(); wait("\(name) off", 4) { toggle.value as? String == "0" }
        }
        tap("Done"); see(button("Forward 10 seconds"))
        relaunch(); see(button("Forward 10 seconds")); tap("Settings"); see(twice)
        XCTAssertTrue(app.segmentedControls.buttons["10 s"].isSelected)
        reach(button("Reset all settings")).tap(); tap("Reset"); tap("Done"); see(button("Forward 5 seconds"))
    }

    /// Apple's automatic accessibility check on the main screens.
    func testAccessibilityAudit() throws {
        continueAfterFailure = true
        let types: XCUIAccessibilityAuditType = [.sufficientElementDescription, .hitRegion, .trait, .elementDetection]
        try app.performAccessibilityAudit(for: types)
        openPlayer(); tap("Pause")
        // The check reads "London." with a full stop as a file name. Lyrics are normal text, so that message is ignored.
        try app.performAccessibilityAudit(for: types) { issue in
            issue.auditType == .sufficientElementDescription && issue.element?.elementType == .staticText
        }
    }
}
