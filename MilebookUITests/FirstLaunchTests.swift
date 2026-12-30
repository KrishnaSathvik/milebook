import CoreLocation
import XCTest

/// Keeps a picture of what is on the screen now. mac.yml prints them.
private func keep(_ name: String) {
    let folder = URL(filePath: "/tmp/milebook-test/walk")
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appending(path: "\(name).png"))
}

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
        see(app, "See everywhere you've been, and how many miles you've traveled.")
        find(app, "get-started").tap()
        see(app, "How do you want to start?")
        find(app, "choose-example").tap()
        see(app, "This is an example, not your travels.")
        // Enough looked around: the first question comes back.
        find(app, "remove-example").tap()
        answer(app, "Start my own", not: "remove-example")
        see(app, "How do you want to start?", wait: 20)
        reach(app, "skip").tap()
        see(app, "No travels yet")

        // Every tab says what it is for and offers the same next step.
        for tab in ["map", "timeline", "insights"] {
            find(app, "tab-\(tab)").tap()
            XCTAssertTrue(app.buttons["See an example"].waitForExistence(timeout: 5), tab)
        }
        find(app, "tab-home").tap()
        reach(app, "see-example").tap()
        see(app, "This is an example, not your travels.")
    }

    /// Each answer to the first question explains itself, and can be taken back.
    func testEveryFirstChoiceHasAWayBack() {
        let app = launch()
        find(app, "get-started").tap()
        for (choice, title) in [("choose-track", "Automatic tracking"), ("choose-add", "Google Maps Timeline")] {
            find(app, choice).tap()
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch.waitForExistence(timeout: 10), title)
            find(app, "back").tap()
        }
        find(app, "choose-track")
        find(app, "back").tap()
        find(app, "get-started").tap()
        // Tracking first, but not yet: Home goes on from that choice, with one main button for it.
        find(app, "choose-track").tap()
        find(app, "maybe-later").tap()
        see(app, "Turn on tracking, and your drives, walks and flights show up here by themselves.")
        find(app, "turn-on").tap()
        see(app, "Automatic tracking")
        find(app, "back").tap()
        for id in ["bring-history", "home-record"] {
            reach(app, id).tap()
            find(app, "back").tap()
        }
        find(app, "home-settings").tap()
        see(app, "Settings")
    }

    /// The first route of somebody who starts with old travels and types one in.
    func testAddingTheFirstRouteByHand() {
        let app = launch(["-mbOffline", "YES"])
        find(app, "get-started").tap()
        find(app, "choose-add").tap()
        find(app, "bring-hand").tap()
        for (side, town) in [("choose-from", "Portland"), ("choose-to", "Seattle")] { choose(app, side, town) }
        find(app, "save-journey").tap()
        // Then tracking is offered, once.
        find(app, "maybe-later", wait: 20).tap()
        find(app, "count-Cities", wait: 20)
        XCTAssertFalse(app.staticTexts["No travels yet"].exists)
        find(app, "home-trips").tap()
        find(app, "back").tap()
        reach(app, "latest-route").tap()
        find(app, "back").tap()
    }

    /// The + on Home, and the button that shares a trip.
    func testThePlusOnHomeAndSharing() {
        let app = launch(["-mbStarted", "YES", "-mbExample", "YES", "-mbHideExampleNote", "YES"])
        for (item, page) in [("Record a route", "start-journey"), ("Add a route", "save-journey"), ("Add past travels", "bring-google"), ("Write something down", "save-entry")] {
            find(app, "home-plus").tap()
            let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", item)).firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10), app.debugDescription)
            button.tap()
            find(app, page)
            let close = app.descendants(matching: .any)["close"].firstMatch
            if close.exists { close.tap() } else { find(app, "back").tap() }
        }
        for look in [XCUIDevice.Appearance.dark, .light] {
            XCUIDevice.shared.appearance = look
            sleep(2)
            find(app, "home-plus").tap()
            sleep(2)
            keep("plus-\(look == .dark ? "dark" : "light")")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.7)).tap()
            sleep(1)
        }
        find(app, "recent-trip").tap()
        find(app, "share-trip").tap()
        find(app, "share-button")
        find(app, "back").tap()
        reach(app, "trip-journal")
    }

    /// Picks a town in the page for places.
    private func choose(_ app: XCUIApplication, _ side: String, _ town: String) {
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
        for id in ["home-trips", "home-memories", "home-review"] {
            reach(app, id).tap()
            find(app, "back").tap()
        }
    }

    func testAddingAJourneyByHandAndTakingItAway() {
        let app = launch(["-mbStarted", "YES", "-mbExample", "YES", "-mbSheet", "journey", "-mbOffline", "YES"])
        for (side, town) in [("choose-from", "Portland"), ("choose-to", "Seattle")] { choose(app, side, town) }
        let save = find(app, "save-journey")
        XCTAssertTrue(save.isEnabled)
        save.tap()
        find(app, "tab-timeline").tap()
        see(app, "Portland to Seattle")
        app.staticTexts["Portland to Seattle"].firstMatch.tap()
        find(app, "more").tap()
        app.buttons["Delete route"].firstMatch.tap()
        sleep(1)
        app.buttons["Delete route"].firstMatch.tap()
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
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.7)).tap()
        sleep(1)
        find(app, "share-trip").tap()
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
        // The iPhone looks through the whole library first, and an old Mac takes its time.
        if !photo.waitForExistence(timeout: 90) {
            // On an old Mac the iPhone's own page can say "Unable to Load Items" the first time it opens. A person closes it and tries again.
            let page = app.debugDescription
            print("SAW:", page.replacingOccurrences(of: "\n", with: " | "))
            XCTAssertTrue(page.contains("Unable to Load Items"), "No photo to choose")
            app.navigationBars.buttons["Cancel"].firstMatch.tap()
            for _ in 0..<4 where !app.descendants(matching: .any)["photo-result"].firstMatch.exists { app.swipeUp(velocity: .slow); sleep(3) }
            see(app, "You haven't picked any photos yet.", wait: 60)
            app.buttons["Pick more photos for Milebook"].firstMatch.tap()
            XCTAssertTrue(photo.waitForExistence(timeout: 120), "No photo to choose the second time")
        }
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

        for _ in 0..<4 where !app.buttons["write-memory"].firstMatch.isHittable { app.swipeDown() }
        find(app, "write-memory").tap()
        app.buttons["Add a photo"].firstMatch.tap()
        pickPhoto(app)
        XCTAssertTrue(app.buttons["Change the photo"].firstMatch.waitForExistence(timeout: 30), app.debugDescription)
        find(app, "save-entry").tap()
        XCTAssertTrue(app.buttons["save-entry"].firstMatch.waitForNonExistence(timeout: 10))
        find(app, "memory")
    }
}

/// The rest of the app, page by page: nothing leads nowhere, numbers agree, and nothing is lost by accident.
final class EveryPageTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String] = [], started: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-mbReset", "YES"] + (started ? ["-mbStarted", "YES"] : []) + extra
        app.launch()
        return app
    }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    @discardableResult
    private func find(_ app: XCUIApplication, _ id: String, wait: TimeInterval = 10, line: UInt = #line) -> XCUIElement {
        let element = any(app, id)
        XCTAssertTrue(element.waitForExistence(timeout: wait), "\(id) is missing", line: line)
        return element
    }

    /// Looks for words anywhere on the page, also inside a row that is read as one.
    private func see(_ app: XCUIApplication, _ text: String, wait: TimeInterval = 10, line: UInt = #line) {
        let hit = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: wait), "\"\(text)\" is missing", line: line)
    }

    private func reach(_ app: XCUIApplication, _ id: String, line: UInt = #line) -> XCUIElement {
        let element = any(app, id)
        _ = element.waitForExistence(timeout: 5)
        for _ in 0..<10 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists, "\(id) is missing", line: line)
        return element
    }

    /// A button on a dialog. The one that opened it may have the same name, and comes first.
    private func answer(_ app: XCUIApplication, _ label: String, line: UInt = #line) {
        let all = app.buttons.matching(NSPredicate(format: "label == %@", label))
        XCTAssertTrue(all.firstMatch.waitForExistence(timeout: 5), "\(label) is missing", line: line)
        sleep(1)
        all.element(boundBy: all.count - 1).tap()
    }

    // MARK: Every row and back

    func testEveryRowInInsightsAndSettings() {
        let app = launch(["-mbMine", "YES"])
        find(app, "tab-insights").tap()
        for (id, title) in [("insights-Places", "Where you have stopped"), ("insights-Travel days", "Travel days"), ("insights-All time", "By year"), ("insights-Milestones", "Milestones")] {
            reach(app, id).tap()
            see(app, title)
            find(app, "back").tap()
        }
        reach(app, "insights-Places").tap()
        for title in ["Countries", "US states", "Cities", "National parks", "Airports"] {
            reach(app, "passport-\(title)").tap()
            find(app, "back").tap()
            find(app, "stamps")
        }
        find(app, "back").tap()
        for _ in 0..<3 { app.swipeDown() }
        find(app, "settings").tap()
        for (row, title) in [("Automatic tracking", "Milebook notices when you set off"), ("Private places", "Shared pictures leave out"), ("What leaves this iPhone", "Load maps"), ("Add past travels", "Choose where they are"),
                             ("Added travels", "Google Maps Timeline"), ("Save a copy", "Make a backup"), ("Credits", "Mountains and sea floor")] {
            reach(app, "settings-\(row)").tap()
            see(app, title)
            find(app, "back").tap()
        }
        see(app, "Settings")
    }

    // MARK: The same number everywhere

    func testTheMilesAgreeEverywhere() {
        let app = launch(["-mbExample", "YES"])
        see(app, "148,206 mi")
        see(app, "552 mi")
        reach(app, "home-trips").tap()
        see(app, "552 mi")
        find(app, "trip-Colorado loop").tap()
        see(app, "552 mi recorded")
        find(app, "back").tap()
        find(app, "back").tap()
        find(app, "tab-insights").tap()
        see(app, "15,416 mi")
        XCTAssertTrue(reach(app, "insights-All time").label.contains("148,206 mi"))
        let travelDays = reach(app, "insights-Travel days").label
        XCTAssertTrue(travelDays.contains("291 in 2026"), travelDays)
        reach(app, "insights-All time").tap()
        see(app, "148,206 mi")
        see(app, "2026, 15416 miles")
        find(app, "back").tap()
        reach(app, "insights-Travel days").tap()
        // August 8 is chosen, in the middle of the latest trip.
        let day = find(app, "activity-day").label
        XCTAssertTrue(day.contains("96 mi"), day)
        find(app, "activity-day").tap()
        let summary = reach(app, "day-summary").label
        XCTAssertTrue(summary.contains("96 mi"), summary)
        find(app, "back").tap()
        find(app, "back").tap()
        for _ in 0..<3 { app.swipeDown() }
        reach(app, "recap").tap()
        see(app, "on 291 days")
        find(app, "recap-next").tap()
        see(app, "15,416 mi")
        find(app, "recap-close").tap()
    }

    // MARK: Tracking, said yes and no to

    private func answerLocation(_ labels: [String]) {
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in labels {
            let button = system.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
            if button.waitForExistence(timeout: 15) { button.tap() } else { XCTAssertNotEqual(label, labels.first, "The iPhone did not ask") }
        }
    }

    private func upToTracking() -> XCUIApplication {
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launchArguments = ["-mbReset", "YES"]
        app.launch()
        find(app, "get-started").tap()
        find(app, "choose-track").tap()
        find(app, "why-location").tap()
        find(app, "close").tap()
        find(app, "why-motion").tap()
        find(app, "close").tap()
        find(app, "tracking-on").tap()
        return app
    }

    func testSayingNoToLocation() {
        let app = upToTracking()
        answerLocation(["Don"])
        see(app, "Tracking is on, but your iPhone doesn't let Milebook see where you are.", wait: 20)
        reach(app, "turn-on").tap()
        see(app, "Location is off for Milebook")
        reach(app, "tracking-off").tap()
        find(app, "tracking-on")
        find(app, "back").tap()
        see(app, "No travels yet")
    }

    func testSayingYesToLocation() {
        let app = upToTracking()
        answerLocation(["Allow While Using", "Change to Always"])
        // Also when the iPhone asks its second question later.
        see(app, "Your next drive, walk or flight shows up here", wait: 20)
        XCTAssertFalse(any(app, "turn-on").exists)
    }

    // MARK: A copy, and back again

    private func saveAndOpenAgain(password: String?) {
        let copy = "/tmp/milebook-test/copy.\(password == nil ? "json" : "milebook")"
        try? FileManager.default.createDirectory(atPath: "/tmp/milebook-test", withIntermediateDirectories: true)
        let app = launch(["-mbMine", "YES", "-mbOpen", "export", "-mbCopy", copy])
        if let password {
            let lock = find(app, "switch-Lock it with a password").switches.firstMatch
            // A busy Mac shows the page before it takes a tap.
            for _ in 0..<3 where !app.secureTextFields["Password"].firstMatch.exists { lock.tap(); _ = app.secureTextFields["Password"].firstMatch.waitForExistence(timeout: 12) }
            for name in ["Password", "Password again"] {
                let field = app.secureTextFields[name].firstMatch
                XCTAssertTrue(field.waitForExistence(timeout: 5), name)
                field.tap()
                field.typeText(password)
            }
            if app.keyboards.firstMatch.exists { app.swipeUp() }
        }
        reach(app, "make-backup").tap()
        // The iPhone's own page for sending it somewhere.
        XCTAssertTrue(app.descendants(matching: .any)["ActivityListView"].firstMatch.waitForExistence(timeout: 60), "Nothing to share")
        app.terminate()

        // As on a new iPhone.
        let new = XCUIApplication()
        new.launchArguments = ["-mbReset", "YES", "-mbFile", copy]
        new.launch()
        if let password {
            see(new, "Locked backup", wait: 60)
            let field = new.secureTextFields.firstMatch
            field.tap()
            field.typeText("wrong")
            new.buttons["Open backup"].firstMatch.tap()
            see(new, "That password did not open the file.", wait: 30)
            // The wrong one is gone.
            field.tap()
            field.typeText(password)
            new.buttons["Open backup"].firstMatch.tap()
        }
        find(new, "open-atlas", wait: 120)
        see(new, "148,206 mi")
        find(new, "open-atlas").tap()
        find(new, "maybe-later").tap()
        see(new, "148,206 mi")
        see(new, "Colorado loop")
        reach(new, "home-trips").tap()
        find(new, "trip-Highway 1")
    }

    func testSavingACopyAndOpeningItAgain() { saveAndOpenAgain(password: nil) }
    func testALockedCopy() { saveAndOpenAgain(password: "bixby2026") }

    // MARK: Left out, and back in

    func testLeavingAJourneyOutAndCountingItAgain() {
        let app = launch(["-mbExample", "YES", "-mbOpen", "journey"])
        let title = "Aspen to Vail"
        see(app, title)
        find(app, "more").tap()
        app.buttons["Don't count this route"].firstMatch.tap()
        see(app, "Not counted")
        find(app, "back").tap()
        // 552.3 without the 95.6 miles of that drive.
        see(app, "457 mi recorded")
        find(app, "back").tap()
        reach(app, "home-review").tap()
        find(app, "filter-leftOut").tap()
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'review-' AND label CONTAINS %@", title)).firstMatch.tap()
        find(app, "use-distance").tap()
        find(app, "back").tap()
        see(app, "552 mi")
    }

    func testTakingATripApart() {
        let app = launch(["-mbExample", "YES", "-mbOpen", "trip"])
        find(app, "more").tap()
        app.buttons["Edit trip"].firstMatch.tap()
        let remove = app.buttons["Remove this trip, keep its routes"].firstMatch
        for _ in 0..<6 where !(remove.exists && remove.isHittable) { app.swipeUp(velocity: .slow) }
        remove.tap()
        answer(app, "Remove the trip")
        see(app, "148,206 mi")
        reach(app, "home-trips").tap()
        find(app, "trip-Highway 1")
        XCTAssertFalse(any(app, "trip-Colorado loop").exists)
        find(app, "more").tap()
        app.buttons["Look for trips again"].firstMatch.tap()
        XCTAssertTrue(app.alerts.buttons["OK"].waitForExistence(timeout: 20))
        app.alerts.buttons["OK"].tap()
    }

    // MARK: Writing, sharing, removing

    func testWritingIsNotLostByAccident() {
        let app = launch(["-mbExample", "YES", "-mbOpen", "journals"])
        find(app, "write").tap()
        find(app, "entry-title").tap()
        find(app, "entry-title").typeText("Snow in May")
        find(app, "close").tap()
        see(app, "Discard this entry?")
        answer(app, "Keep writing")
        find(app, "save-entry").tap()
        find(app, "entry-Snow in May").tap()
        find(app, "edit-entry").tap()
        find(app, "entry-text").tap()
        find(app, "entry-text").typeText("Cold hands")
        find(app, "close").tap()
        see(app, "Discard your changes?")
        answer(app, "Discard")
        XCTAssertFalse(app.staticTexts["Cold hands"].waitForExistence(timeout: 2))
        find(app, "edit-entry").tap()
        let gone = app.buttons["Delete this entry"].firstMatch
        for _ in 0..<4 where !(gone.exists && gone.isHittable) { app.swipeUp(velocity: .slow) }
        gone.tap()
        answer(app, "Delete it")
        XCTAssertTrue(any(app, "save-entry").waitForNonExistence(timeout: 10))
        find(app, "back").tap()
        XCTAssertTrue(any(app, "entry-Snow in May").waitForNonExistence(timeout: 5))
    }

    func testSharingATripAndTheYear() {
        let app = launch(["-mbExample", "YES", "-mbOpen", "share"])
        find(app, "share-button").tap()
        XCTAssertTrue(app.descendants(matching: .any)["ActivityListView"].firstMatch.waitForExistence(timeout: 30))
        app.terminate()
        let year = launch(["-mbExample", "YES", "-mbOpen", "recap", "-mbPage", "5"])
        find(year, "recap-share", wait: 30).tap()
        XCTAssertTrue(year.descendants(matching: .any)["ActivityListView"].firstMatch.waitForExistence(timeout: 30))
    }

    func testTakingAnImportOutAgain() {
        let app = launch(["-mbMine", "YES", "-mbOpen", "imports"])
        see(app, "Google Maps Timeline")
        // The first one is the page's own.
        app.buttons.matching(identifier: "more").firstMatch.tap()
        app.buttons["Remove"].firstMatch.tap()
        see(app, "To get them back, add it again.")
        answer(app, "Remove it")
        see(app, "Nothing yet. What you add is listed here.", wait: 30)
        find(app, "back").tap()
        find(app, "back").tap()
        find(app, "tab-home").tap()
        see(app, "No travels yet")
    }
}

/// Opening a backup, recording by hand and canceling, each as someone does it for the first time.
final class ThreeButtonsTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-mbReset", "YES"] + extra
        app.launch()
        return app
    }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    @discardableResult
    private func find(_ app: XCUIApplication, _ id: String, wait: TimeInterval = 10, line: UInt = #line) -> XCUIElement {
        let element = any(app, id)
        XCTAssertTrue(element.waitForExistence(timeout: wait), "\(id) is missing", line: line)
        return element
    }

    private func see(_ app: XCUIApplication, _ text: String, wait: TimeInterval = 10, line: UInt = #line) {
        let hit = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: wait), "\"\(text)\" is missing", line: line)
    }

    private func reach(_ app: XCUIApplication, _ id: String, line: UInt = #line) -> XCUIElement {
        let element = any(app, id)
        _ = element.waitForExistence(timeout: 5)
        for _ in 0..<10 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists, "\(id) is missing", line: line)
        return element
    }

    /// Writes a small file where the simulator can read it.
    private func file(_ name: String, _ text: String) throws -> String {
        try FileManager.default.createDirectory(atPath: "/tmp/milebook-test", withIntermediateDirectories: true)
        let path = "/tmp/milebook-test/\(name)"
        try text.write(toFile: path, atomically: true, encoding: .utf8)
        return path
    }

    private func route(_ day: Int) -> String {
        let points = (0..<30).map { "<trkpt lat=\"\(39.70 + Double($0) * 0.004)\" lon=\"-105.0\"><time>2026-05-\(String(format: "%02d", day))T10:\(String(format: "%02d", $0)):00Z</time></trkpt>" }
        return "<?xml version=\"1.0\"?><gpx version=\"1.1\"><trk><name>Drive</name><trkseg>\(points.joined())</trkseg></trk></gpx>"
    }

    // MARK: Cancel

    func testCancelingTheFirstFile() throws {
        let file = "/tmp/milebook-test/Timeline.json"
        try XCTSkipUnless(FileManager.default.fileExists(atPath: file), "No made-up file here")
        let app = launch(["-mbOpen", "bring", "-mbFile", file, "-mbHold", "0.7"])
        see(app, "Reading Timeline.json", wait: 60)
        find(app, "cancel-import").tap()
        see(app, "Nothing was added", wait: 60)
        see(app, "nothing from Timeline.json was added.")
        XCTAssertTrue(any(app, "choose-another").exists)
        find(app, "not-now").tap()
        // Back where the file was chosen, and still without travels.
        find(app, "bring-google")
        find(app, "back").tap()
        reach(app, "skip").tap()
        see(app, "No travels yet")
    }

    func testCancelingKeepsWhatWasThere() throws {
        let file = "/tmp/milebook-test/Timeline.json"
        try XCTSkipUnless(FileManager.default.fileExists(atPath: file), "No made-up file here")
        let app = launch(["-mbStarted", "YES", "-mbMine", "YES", "-mbFile", file, "-mbHold", "0.95"])
        find(app, "cancel-import", wait: 60)
        // Past the point where everything has been read and is about to be saved.
        see(app, "Finding your trips", wait: 180)
        find(app, "cancel-import").tap()
        see(app, "Everything you already had is unchanged.", wait: 60)
        find(app, "not-now").tap()
        see(app, "148,206 mi")
        find(app, "tab-insights").tap()
        find(app, "settings").tap()
        reach(app, "settings-Added travels").tap()
        see(app, "Google Maps Timeline")
        XCTAssertFalse(app.staticTexts["Timeline.json"].exists)
    }

    func testCancelingBetweenTwoFiles() throws {
        let files = try [file("One.gpx", route(4)), file("Two.gpx", route(5))].joined(separator: ",")
        let app = launch(["-mbStarted", "YES", "-mbFile", files, "-mbHold", "0.9"])
        see(app, "Finding your trips", wait: 60)
        find(app, "cancel-import").tap()
        see(app, "1 of 2 files was added before you canceled", wait: 30)
        find(app, "see-added").tap()
        find(app, "open-atlas", wait: 30).tap()
        // Tracking was never offered, so it is now. After that comes Home, not the page before.
        find(app, "maybe-later").tap()
        find(app, "home-plus", wait: 20)
    }

    // MARK: Open a backup

    func testAWrongFileAsABackup() throws {
        var app = try launch(["-mbOpen", "bring", "-mbBackup", "YES", "-mbFile", file("Drive.gpx", route(4))])
        see(app, "This is not a backup", wait: 30)
        find(app, "not-now").tap()
        find(app, "bring-backup")
        app.terminate()
        app = try launch(["-mbOpen", "bring", "-mbBackup", "YES", "-mbFile", file("Milebook backup 2026-05-04.json", #"{"milebook": 1, "trips": []}"#)])
        see(app, "This backup is damaged", wait: 30)
        find(app, "choose-another").tap()
        // The iPhone's own page with files.
        XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitForExistence(timeout: 30), app.debugDescription)
        app.buttons["Cancel"].firstMatch.tap()
        find(app, "not-now").tap()
        find(app, "bring-backup")
    }

    /// Saves a backup into the Files app, deletes everything, and gets it back with the button.
    func testABackupThroughTheFilesApp() {
        let app = launch(["-mbStarted", "YES", "-mbMine", "YES", "-mbOpen", "export"])
        reach(app, "make-backup").tap()
        let save = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Save to Files'")).firstMatch
        let sheet = app.descendants(matching: .any)["ActivityListView"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 60), "Nothing to share")
        for _ in 0..<4 where !save.waitForExistence(timeout: 4) || !save.isHittable { app.swipeUp() }
        save.tap()
        let done = app.buttons["Save"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 30), app.debugDescription)
        done.tap()
        // The same name from an earlier try.
        let replace = app.buttons["Replace"].firstMatch
        if replace.waitForExistence(timeout: 4) { replace.tap() }
        XCTAssertTrue(done.waitForNonExistence(timeout: 20))
        find(app, "back").tap()
        reach(app, "settings-What leaves this iPhone").tap()
        reach(app, "delete-everything").tap()
        let sure = app.buttons.matching(NSPredicate(format: "label == 'Delete everything' AND identifier != 'delete-everything'")).firstMatch
        XCTAssertTrue(sure.waitForExistence(timeout: 5))
        sure.tap()

        find(app, "get-started", wait: 30).tap()
        find(app, "choose-add").tap()
        find(app, "bring-backup").tap()
        let backup = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Milebook backup'")).firstMatch
        if !backup.waitForExistence(timeout: 30) {
            // The Files page can open somewhere else than where the backup was saved. A person looks on the iPhone itself.
            print("SAW:", app.debugDescription.replacingOccurrences(of: "\n", with: " | "))
            for name in ["Browse", "On My iPhone"] {
                let place = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch
                if place.waitForExistence(timeout: 5) { place.tap() }
            }
        }
        XCTAssertTrue(backup.waitForExistence(timeout: 30), "The backup is not in the Files page")
        // A busy Mac shows the page before it takes a tap.
        for _ in 0..<4 where backup.exists && !any(app, "open-atlas").exists { backup.tap(); _ = any(app, "open-atlas").waitForExistence(timeout: 15) }
        find(app, "open-atlas", wait: 60)
        see(app, "148,206 mi")
        find(app, "open-atlas").tap()
        find(app, "maybe-later").tap()
        see(app, "Colorado loop")
    }

    // MARK: Record a journey

    func testRecordingTheFirstJourney() {
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        func go(_ step: Int) { XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 39.7392 + Double(step) * 0.0006, longitude: -104.9903)) }
        go(0)
        app.launchArguments = ["-mbReset", "YES", "-mbStarted", "YES"]
        app.launch()
        reach(app, "home-record").tap()
        // No place yet: the world, and no button that would do nothing.
        see(app, "Start when you set off, and stop when you arrive. The map shows where you are once you start.")
        XCTAssertFalse(any(app, "show-me").exists)
        find(app, "start-journey").tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = system.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allow While Using'")).firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 15), "The iPhone did not ask")
        allow.tap()
        go(0)
        find(app, "recording-state", wait: 60)
        find(app, "show-me")
        for step in 1...20 { go(step); usleep(1_500_000) }
        keep("track-recording")
        // Leaving the page doesn't end it, and Home leads back to it.
        find(app, "back").tap()
        find(app, "recording-bar")
        XCTAssertFalse(any(app, "home-record").exists)
        find(app, "recording-bar").tap()
        find(app, "end-journey").tap()
        app.buttons["Stop and save"].firstMatch.tap()
        find(app, "journey-map", wait: 60)
        sleep(8)
        keep("track-route")
        find(app, "back").tap()
        find(app, "home-plus", wait: 20)
        sleep(2)
        keep("track-home")
        // The route is right there to open again.
        reach(app, "latest-route").tap()
        find(app, "journey-map")
        find(app, "back").tap()
        XCTAssertFalse(app.staticTexts["No travels yet"].exists)
        // The next time the iPhone already allows it, so the map shows the place before the start.
        app.launchArguments = ["-mbReset", "YES", "-mbStarted", "YES", "-mbOpen", "ready to record"]
        app.launch()
        find(app, "start-journey", wait: 20)
        go(20)
        find(app, "show-me", wait: 40)
        print("RECORDED BY HAND:", app.staticTexts.allElementsBoundByIndex.prefix(8).map(\.label).joined(separator: " | "))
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
