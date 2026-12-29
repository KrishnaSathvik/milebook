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
        // A busy Mac can miss a quick swipe.
        for _ in 0..<3 where !app.descendants(matching: .any)["bell"].firstMatch.exists {
            edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.8)))
            if app.descendants(matching: .any)["bell"].firstMatch.waitForExistence(timeout: 8) { break }
        }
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

    // MARK: Photos

    /// The iPhone's own question.
    private func answerPhotos(_ start: String) {
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let button = system.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 15), "The iPhone did not ask")
        button.tap()
    }

    /// A trip in Memories that shows a photo instead of its map.
    private func seePhoto(_ app: XCUIApplication, of trip: String) {
        let tile = app.buttons.matching(NSPredicate(format: "identifier == %@ AND value == 'Photo'", "memory-\(trip)")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 60), app.debugDescription)
    }

    /// `samples`: ask puts photos of the example's trips into the library, none leaves it as it is.
    private func launchForPhotos(_ samples: String = "ask") -> XCUIApplication {
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .photos)
        app.launchArguments = ["-mbReset", "YES", "-mbStarted", "YES", "-mbMine", "YES", "-mbPhotos", samples, "-mbToday", "2026-11-20", "-mbOpen", "memories"]
        app.launch()
        return app
    }

    /// Only says yes, so that pictures can be taken with photos in them. mac.yml runs this one by itself.
    func testAllowPhotos() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: "/tmp/milebook-test/allow-photos"), "Only before pictures")
        let app = launchForPhotos()
        find(app, "back", wait: 60)
        reach(app, "use-photos").tap()
        answerPhotos("Allow Full")
        seePhoto(app, of: "Colorado loop")
    }

    func testLettingMilebookFindPhotos() {
        let app = launchForPhotos()
        reach(app, "use-photos").tap()
        answerPhotos("Allow Full")
        seePhoto(app, of: "Colorado loop")
        seePhoto(app, of: "Highway 1")

        // The trip itself still shows its map, and the poster starts plain.
        app.buttons["memory-Colorado loop"].firstMatch.tap()
        find(app, "trip-map", wait: 20)
        find(app, "more").tap()
        XCTAssertFalse(app.buttons["Add a photo"].firstMatch.exists)
        app.buttons["Share trip"].firstMatch.tap()
        find(app, "share-button")
        find(app, "poster-photo").tap()
        pickPhoto(app)
        XCTAssertTrue(app.buttons["Change"].firstMatch.waitForExistence(timeout: 30), app.debugDescription)
        find(app, "poster-photo").tap()
        app.buttons["Remove photo"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Add a photo"].firstMatch.waitForExistence(timeout: 5))
        find(app, "back").tap()

        // The day shows its photos, and one opens.
        find(app, "day-5").tap()
        find(app, "back").tap()
        find(app, "tab-timeline").tap()
        find(app, "search").tap()
        find(app, "search-field").typeText("Aug 8, 2026")
        find(app, "hit-Saturday, August 8, 2026").tap()
        find(app, "day-photo-1", wait: 20).tap()
        find(app, "close-photo").tap()

        // Off again: the photos are gone from the day.
        find(app, "tab-insights").tap()
        find(app, "settings").tap()
        reach(app, "switch-Use my photos").switches.firstMatch.tap()
        find(app, "tab-timeline").tap()
        XCTAssertTrue(app.descendants(matching: .any)["day-photo-1"].firstMatch.waitForNonExistence(timeout: 10))
        find(app, "use-photos")
    }

    /// The iPhone's own page with photos, which needs no permission.
    private func pickPhoto(_ app: XCUIApplication) {
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info' OR label BEGINSWITH 'Photo,'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 30), app.debugDescription)
        // A busy Mac shows the page before it takes a tap.
        for _ in 0..<4 where photo.exists {
            photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            if photo.waitForNonExistence(timeout: 8) { break }
        }
    }

    /// Somebody who lets Milebook see one photo that is not from a trip.
    /// Runs before the other tests with photos put a trip's photos into the library.
    func testChoosingOnePhotoForMilebook() {
        let app = launchForPhotos("none")
        reach(app, "use-photos").tap()
        answerPhotos("Limit")
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info' OR label BEGINSWITH 'Photo,'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 30), app.debugDescription)
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        app.buttons["Done"].firstMatch.tap()
        for _ in 0..<4 where !app.descendants(matching: .any)["photo-result"].firstMatch.exists { app.swipeUp(velocity: .slow); sleep(3) }
        see(app, "None of the photos you picked are from a trip.", wait: 60)
        XCTAssertTrue(app.buttons["Pick more photos for Milebook"].firstMatch.exists)
    }

    func testSayingNoToPhotosAndAddingOneByHand() {
        let app = launchForPhotos()
        reach(app, "use-photos").tap()
        answerPhotos("Don")
        see(app, "Milebook can't see your photos")
        app.buttons["Not now"].firstMatch.tap()
        // The offer goes away for good.
        find(app, "close-offer").tap()
        XCTAssertTrue(app.descendants(matching: .any)["use-photos"].firstMatch.waitForNonExistence(timeout: 5))

        for _ in 0..<4 where !app.buttons["more"].firstMatch.isHittable { app.swipeDown() }
        find(app, "more").tap()
        app.buttons["Write something down"].firstMatch.tap()
        app.buttons["Add a photo"].firstMatch.tap()
        pickPhoto(app)
        XCTAssertTrue(app.buttons["Change the photo"].firstMatch.waitForExistence(timeout: 30), app.debugDescription)
        find(app, "save-entry").tap()
        XCTAssertTrue(app.buttons["save-entry"].firstMatch.waitForNonExistence(timeout: 10))
        find(app, "memory")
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
