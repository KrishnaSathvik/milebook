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

    private func find(_ app: XCUIApplication, _ id: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let element = app.descendants(matching: .any)[id].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(id) is missing", file: file, line: line)
        return element
    }

    func testFromWelcomeToTheExampleAndBackToEmpty() {
        let app = launch()
        find(app, "get-started").tap()
        XCTAssertTrue(app.staticTexts["No travels yet"].waitForExistence(timeout: 5))

        // Every tab says what it is for and offers the same next step.
        for tab in ["map", "timeline", "insights"] {
            find(app, "tab-\(tab)").tap()
            XCTAssertTrue(app.buttons["See an example"].waitForExistence(timeout: 5), tab)
        }
        find(app, "tab-home").tap()
        find(app, "see-example").tap()
        XCTAssertTrue(app.staticTexts["This is an example, not your travels."].waitForExistence(timeout: 10))

        find(app, "remove-example").tap()
        let remove = app.buttons.matching(NSPredicate(format: "label == 'Remove the example' AND identifier != 'remove-example'")).firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        XCTAssertTrue(app.staticTexts["No travels yet"].waitForExistence(timeout: 5))
    }

    func testEveryTapOnHomeAndTripLeadsSomewhereAndBack() {
        let app = launch(["-mbStarted", "YES", "-mbExample", "YES"])
        for (id, title) in [("bell", "Notifications"), ("count-Countries", "Countries"), ("count-States", "States"), ("count-Cities", "Cities")] {
            find(app, id).tap()
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5), title)
            find(app, "back").tap()
        }
        find(app, "recent-trip").tap()
        find(app, "day-5").tap()
        XCTAssertTrue(app.staticTexts["Aspen to Vail"].waitForExistence(timeout: 5))
        find(app, "back").tap()

        find(app, "trip-map").tap()
        find(app, "close-map").tap()

        find(app, "more").tap()
        app.buttons["Rename trip"].firstMatch.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText(" 2026")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Colorado loop 2026"].waitForExistence(timeout: 5))

        // Swiping from the edge goes back, as everywhere on iPhone.
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.8))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.8)))
        XCTAssertTrue(find(app, "bell").waitForExistence(timeout: 5))

        find(app, "play").tap()
        find(app, "back").tap()
        for (tab, id) in [("map", "map-trip")] {
            find(app, "tab-\(tab)").tap()
            find(app, id).tap()
            find(app, "back").tap()
        }
    }
}
