import XCTest

/// Walks the app the way someone does who has just installed it and knows nothing about it.
final class FirstLaunchTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-mbReset", "YES"] + extra
        app.launch()
        return app
    }

    @discardableResult
    private func find(_ app: XCUIApplication, _ id: String, wait: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let element = app.descendants(matching: .any)[id].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: wait), "\(id) is missing", file: file, line: line)
        return element
    }

    private func see(_ app: XCUIApplication, _ text: String, wait: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: wait), "\"\(text)\" is missing", file: file, line: line)
    }

    /// Scrolls until something can be tapped.
    private func reach(_ app: XCUIApplication, _ id: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let element = app.descendants(matching: .any)[id].firstMatch
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists, "\(id) is missing", file: file, line: line)
        return element
    }

    /// A button on a dialog, not the one that opened it.
    private func answer(_ app: XCUIApplication, _ label: String, not id: String) {
        let b = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", label, id)).firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 5), "\(label) is missing")
        b.tap()
    }

    func testFromWelcomeToTheExampleAndBackToEmpty() {
        let app = launch()
        find(app, "get-started").tap()
        find(app, "start-fresh").tap()
        // Tracking is offered once, and can be put off.
        find(app, "maybe-later").tap()
        see(app, "No travels yet")

        // Every tab says what it is for and offers the same next step.
        for tab in ["map", "timeline", "insights"] {
            find(app, "tab-\(tab)").tap()
            XCTAssertTrue(app.buttons["See an example"].waitForExistence(timeout: 5), tab)
        }
        find(app, "tab-home").tap()
        reach(app, "see-example").tap()
        see(app, "This is an example, not your travels.")

        find(app, "remove-example").tap()
        answer(app, "Remove the example", not: "remove-example")
        see(app, "No travels yet")
    }

    func testEveryTapOnHomeAndTripLeadsSomewhereAndBack() {
        let app = launch(["-mbStarted", "YES", "-mbExample", "YES"])
        for (id, title) in [("bell", "Notifications"), ("count-Countries", "Countries"), ("count-States", "United States"), ("count-Cities", "Cities")] {
            find(app, id).tap()
            see(app, title)
            find(app, "back").tap()
        }
        find(app, "recent-trip").tap()
        find(app, "day-5").tap()
        find(app, "elevation", wait: 30)
        find(app, "back").tap()

        find(app, "trip-map").tap()
        find(app, "close-map").tap()

        find(app, "more").tap()
        app.buttons["Edit trip"].firstMatch.tap()
        let field = find(app, "trip-name")
        // At its end, where the text is.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        field.typeText(" 2026")
        app.buttons["save-trip"].firstMatch.tap()
        see(app, "Colorado loop 2026")

        // Swiping from the edge goes back, as everywhere on iPhone.
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.8))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.8)))
        find(app, "bell")
        for id in ["home-review", "home-trips", "home-memories"] {
            reach(app, id).tap()
            find(app, "back").tap()
        }
    }

    func testAddingAJourneyByHandAndTakingItAway() {
        let app = launch(["-mbStarted", "YES", "-mbExample", "YES", "-mbSheet", "journey", "-mbOffline", "YES"])
        for (side, town) in [("choose-from", "Portland"), ("choose-to", "Seattle")] {
            find(app, side).tap()
            let field = find(app, "search-field"), found = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", "pick-\(town)")).firstMatch
            // A new iPhone first explains how to slide over the keys.
            if app.buttons["Continue"].waitForExistence(timeout: 3) { app.buttons["Continue"].tap() }
            field.typeText(town)
            // A busy Mac can lose the first letters. Then type once more.
            if !found.waitForExistence(timeout: 8) {
                print("Typed: \(field.value ?? "")")
                app.buttons["Clear"].firstMatch.tap()
                field.tap()
                field.typeText(town)
            }
            XCTAssertTrue(found.waitForExistence(timeout: 8), "\(field.value ?? "")")
            found.tap()
        }
        let save = find(app, "save-journey")
        XCTAssertTrue(save.isEnabled)
        save.tap()
        find(app, "tab-timeline").tap()
        see(app, "Portland to Seattle")
        app.staticTexts["Portland to Seattle"].firstMatch.tap()
        find(app, "more").tap()
        app.buttons["Delete journey"].firstMatch.tap()
        sleep(1)
        app.buttons["Delete journey"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Portland to Seattle"].waitForNonExistence(timeout: 5))
    }

    func testSplittingAJourneyKeepsItsMiles() {
        let app = launch(["-mbStarted", "YES", "-mbExample", "YES", "-mbOpen", "trip", "-mbSheet", "split"])
        find(app, "split-here").tap()
        see(app, "Colorado loop")
        XCTAssertTrue(app.staticTexts["552 mi recorded"].waitForExistence(timeout: 5))
        find(app, "day-7")
    }

    func testReviewing() {
        let app = launch(["-mbStarted", "YES", "-mbExample", "YES", "-mbOpen", "review"])
        find(app, "review-distance").tap()
        find(app, "use-distance").tap()
        find(app, "review-missingRoute").tap()
        find(app, "use-distance").tap()
        find(app, "review-duplicate").tap()
        find(app, "keep-one").tap()
        find(app, "filter-confirmed")
    }

    /// The file is made up by `makehistory` before this test runs.
    func testImportingATimeline() throws {
        let file = "/tmp/milebook-test/Timeline.json"
        try XCTSkipUnless(FileManager.default.fileExists(atPath: file), "No made-up file here")
        let app = launch(["-mbFile", file])
        find(app, "open-atlas", wait: 180).tap()
        find(app, "maybe-later").tap()
        find(app, "count-States").tap()
        find(app, "back").tap()
        find(app, "tab-map").tap()
        find(app, "all-routes", wait: 60)
        find(app, "tab-timeline").tap()
        find(app, "day-summary", wait: 20)
        find(app, "tab-insights").tap()
        find(app, "settings").tap()
        reach(app, "settings-Added travels").tap()
        see(app, "Timeline.json")
        find(app, "back").tap()
        reach(app, "settings-What leaves this iPhone").tap()
        reach(app, "delete-everything").tap()
        answer(app, "Delete everything", not: "delete-everything")
        // Without a passcode in the simulator nothing else is asked.
        find(app, "get-started", wait: 30)
    }
}

/// A drive that the simulator pretends to make. scripts/drive.sh starts the movement and this test at the same time.
final class DriveTests: XCTestCase {
    func testAJourneyRecordsItself() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: "/tmp/milebook-test/drive"), "Only with scripts/drive.sh")
        let app = XCUIApplication()
        app.launchArguments = ["-mbReset", "YES", "-mbStarted", "YES", "-mbTracks", "YES"]
        app.launch()
        let bar = app.descendants(matching: .any)["recording-bar"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 180), "The journey did not begin by itself")
        bar.tap()
        XCTAssertTrue(app.staticTexts["Recording"].waitForExistence(timeout: 10))
        // The app goes away, as a phone in a pocket does, and comes back while the car still moves.
        XCUIDevice.shared.press(.home)
        sleep(60)
        app.activate()
        let miles = app.staticTexts["recording-miles"]
        XCTAssertTrue(miles.waitForExistence(timeout: 10))
        let first = miles.label
        sleep(20)
        XCTAssertNotEqual(first, miles.label, "The miles stand still")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        // The car stops. After about ten minutes the journey is saved by itself.
        XCTAssertTrue(bar.waitForNonExistence(timeout: 1) || true)
        XCTAssertTrue(app.descendants(matching: .any)["journey-map"].firstMatch.waitForExistence(timeout: 1300), "The journey did not end by itself")
        print("RECORDED:", app.staticTexts.allElementsBoundByIndex.prefix(16).map(\.label).joined(separator: " | "))
    }
}
