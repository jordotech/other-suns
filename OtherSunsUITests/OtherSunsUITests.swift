import XCTest

/// Real taps on the real screen: the paths a person takes from the sky to a system's facts.
final class OtherSunsUITests: XCTestCase {
    private let flight: TimeInterval = 3 // a flight takes two seconds

    private func launch(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func trappistFacts(_ app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '41 light years away. Its light left in'")).firstMatch
    }

    private func tapCentre(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    func testTappingTheStarYouArrivedAtOpensItsFacts() {
        let app = launch("-focus", "TRAPPIST-1")
        sleep(UInt32(flight))
        XCTAssertFalse(trappistFacts(app).exists)
        tapCentre(app) // the camera circles the star it flew to, so the star sits in the middle
        XCTAssertTrue(trappistFacts(app).waitForExistence(timeout: 5))
    }

    func testSearchFliesToAStarAndASecondTapOpensIt() {
        let app = launch()
        app.buttons["Search"].tap()
        app.searchFields.firstMatch.typeText("trappist")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'TRAPPIST-1'")).firstMatch.tap()
        sleep(UInt32(flight))
        tapCentre(app)
        XCTAssertTrue(trappistFacts(app).waitForExistence(timeout: 5))
    }

    private func waitFor(_ ruler: XCUIElement, toStartWith text: String) -> Bool {
        let shown = expectation(for: NSPredicate(format: "label BEGINSWITH %@", text), evaluatedWith: ruler)
        return XCTWaiter().wait(for: [shown], timeout: 5) == .completed
    }

    func testTrueScaleIsTheDefaultAndOneTapSwitchesToCompressedAndBack() {
        let app = launch("-focus", "Sun", "-dist", "70")
        let ruler = app.staticTexts["ruler"], trueScale = app.buttons["True scale"]
        XCTAssertTrue(ruler.waitForExistence(timeout: 5))
        XCTAssertTrue(ruler.label.hasPrefix("1 inch ≈"), ruler.label)
        XCTAssertTrue(trueScale.isSelected)
        trueScale.tap()
        XCTAssertTrue(waitFor(ruler, toStartWith: "First inch from the Sun ≈"), ruler.label)
        XCTAssertFalse(trueScale.isSelected)
        trueScale.tap()
        XCTAssertTrue(waitFor(ruler, toStartWith: "1 inch ≈"), ruler.label)
        XCTAssertTrue(trueScale.isSelected)
    }

    func testSwitchingScaleBesideAStarKeepsItsOrbitsInView() {
        let app = launch("-focus", "TRAPPIST-1")
        let ruler = app.staticTexts["ruler"], trueScale = app.buttons["True scale"]
        sleep(UInt32(flight))
        XCTAssertTrue(ruler.label.hasSuffix(" AU"), ruler.label) // its orbits span AU, not light years
        trueScale.tap()
        XCTAssertTrue(waitFor(ruler, toStartWith: "First inch from the Sun ≈"), ruler.label)
        trueScale.tap()
        XCTAssertTrue(waitFor(ruler, toStartWith: "1 inch ≈"), ruler.label)
        XCTAssertTrue(ruler.label.hasSuffix(" AU"), ruler.label)
        tapCentre(app) // still circling the star, close enough to open it
        XCTAssertTrue(trappistFacts(app).waitForExistence(timeout: 5))
    }

    func testTheZoomSliderCrossesFromLightYearsToAU() {
        let app = launch("-focus", "Sun", "-dist", "70")
        let ruler = app.staticTexts["ruler"], slider = app.sliders["Zoom"]
        XCTAssertTrue(ruler.waitForExistence(timeout: 5))
        XCTAssertTrue(ruler.label.hasSuffix("light years"), ruler.label)
        slider.adjust(toNormalizedSliderPosition: 1) // nearest
        XCTAssertTrue(ruler.label.hasSuffix(" AU"), ruler.label)
        slider.adjust(toNormalizedSliderPosition: 0) // farthest
        XCTAssertTrue(ruler.label.hasSuffix("light years"), ruler.label)
    }

    func testBackLeavesTheSystemForTheLockedViewOfItsStar() {
        let app = launch("-star", "TRAPPIST-1")
        XCTAssertTrue(trappistFacts(app).waitForExistence(timeout: 5))
        app.buttons["Back to the galaxy"].tap()
        XCTAssertTrue(trappistFacts(app).waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["viewing"].label, "Viewing TRAPPIST-1")
        XCTAssertTrue(app.buttons["Roam"].exists)
    }

    // MARK: Free roam

    private func zoomBar(_ app: XCUIApplication) -> [XCUIElement] {
        [app.sliders["Zoom"], app.buttons["True scale"], app.staticTexts["ruler"]]
    }

    /// The `-debug` readout: x, y, z in parsecs from the Sun, then yaw and pitch in degrees.
    private func pose(_ app: XCUIApplication) -> [Double] {
        let readout = app.staticTexts["pose"]
        XCTAssertTrue(readout.waitForExistence(timeout: 5))
        return readout.label.dropFirst("-pose ".count).split(separator: ",").compactMap { Double($0) }
    }

    func testFreeRoamIsWhereItStartsAndHasNoZoomSlider() {
        let app = launch()
        XCTAssertTrue(app.buttons["Search"].waitForExistence(timeout: 5))
        for control in zoomBar(app) + [app.buttons["Roam"], app.staticTexts["viewing"]] { XCTAssertFalse(control.exists) }
    }

    func testTappingAStarFliesThereAndLocksTheView() {
        let app = launch()
        XCTAssertTrue(app.buttons["Search"].waitForExistence(timeout: 5))
        tapCentre(app) // the Sun, which free roam starts out looking at
        XCTAssertTrue(app.buttons["Roam"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["viewing"].label, "Viewing Sun")
        for control in zoomBar(app) { XCTAssertTrue(control.exists) }
    }

    func testRoamLeavesTheLockedViewWhereItIs() {
        let app = launch("-focus", "TRAPPIST-1", "-debug")
        XCTAssertTrue(app.buttons["Roam"].waitForExistence(timeout: 5))
        sleep(UInt32(flight))
        app.buttons["Roam"].tap()
        XCTAssertTrue(app.staticTexts["viewing"].waitForNonExistence(timeout: 5))
        for control in zoomBar(app) + [app.buttons["Roam"]] { XCTAssertFalse(control.exists) }
        let left = pose(app), distance = sqrt(left.prefix(3).map { $0 * $0 }.reduce(0, +))
        XCTAssertEqual(distance, 12.4, accuracy: 0.1, "\(left)") // still beside TRAPPIST-1, 12.4 parsecs out
        sleep(2)
        XCTAssertEqual(pose(app), left) // and free roam stays still
    }

    func testALongStarNameKeepsRoamWholeAndRoamStillLeavesForFreeRoam() {
        let name = "WISEP J121756.91+162640.2 A" // the longest name in the catalog
        let app = launch("-focus", name)
        let roam = app.buttons["Roam"], viewing = app.staticTexts["viewing"]
        XCTAssertTrue(roam.waitForExistence(timeout: 5))
        XCTAssertEqual(viewing.label, "Viewing \(name)") // the whole name for VoiceOver, even when the screen cuts it short
        XCTAssertTrue(roam.isHittable)
        XCTAssertTrue(app.frame.contains(roam.frame), "\(roam.frame)")
        XCTAssertTrue(app.frame.contains(viewing.frame), "\(viewing.frame)")
        roam.tap()
        XCTAssertTrue(viewing.waitForNonExistence(timeout: 5))
        for control in zoomBar(app) + [roam] { XCTAssertFalse(control.exists) }
    }

    func testADragTurnsTheViewWhereItStands() {
        let app = launch("-debug")
        let before = pose(app)
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7))
        from.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.7)))
        let after = pose(app)
        XCTAssertEqual(Array(after.prefix(3)), Array(before.prefix(3)))
        XCTAssertLessThan(after[3], before[3] - 10, "\(before) \(after)") // a drag to the right turns the view left
    }

    // MARK: Saved locations. Each launch passes -forget, so it starts with none saved and leaves none behind.

    private func heart(_ app: XCUIApplication) -> XCUIElement { app.buttons["heart"] }

    private func openSaved(_ app: XCUIApplication) {
        app.buttons["Menu"].tap()
        app.buttons["Saved locations"].tap()
    }

    private func waitFor(_ element: XCUIElement, value: String) -> Bool {
        let shown = expectation(for: NSPredicate(format: "value == %@", value), evaluatedWith: element)
        return XCTWaiter().wait(for: [shown], timeout: 5) == .completed
    }

    func testTheMenuBarIsThereInFreeRoamAndHomeFliesToTheSun() {
        let app = launch("-forget", "-pose", "0,0,-20,0,0")
        XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 5))
        XCTAssertFalse(heart(app).exists) // nothing is picked in free roam
        app.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["viewing"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["viewing"].label, "Viewing Sun")
    }

    func testTheHeartBesideTheLockedStarStartsEmptyAndATapFillsIt() {
        let app = launch("-forget", "-focus", "TRAPPIST-1")
        XCTAssertTrue(heart(app).waitForExistence(timeout: 5))
        sleep(UInt32(flight))
        XCTAssertEqual(heart(app).value as? String, "not saved")
        heart(app).tap()
        XCTAssertTrue(waitFor(heart(app), value: "saved"))
        tapCentre(app) // the heart leaves the star its own tap
        XCTAssertTrue(trappistFacts(app).waitForExistence(timeout: 5))
    }

    func testFromFarAwayTheLockedStarHasNoHeartUntilYouFlyIn() {
        let app = launch("-forget", "-focus", "Sun", "-dist", "70") // the Sun a speck in the star cloud
        XCTAssertTrue(app.staticTexts["viewing"].waitForExistence(timeout: 5))
        sleep(UInt32(flight))
        XCTAssertFalse(heart(app).exists)
        tapCentre(app) // from afar, a tap on the circled star flies in to it
        XCTAssertTrue(heart(app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Roam"].isHittable)
        app.buttons["Roam"].tap()
        XCTAssertTrue(app.staticTexts["viewing"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(heart(app).exists)
    }

    func testTheListShowsASaveWithFlyToAndRemoveAndRemoveEmptiesIt() {
        let app = launch("-forget", "-focus", "TRAPPIST-1")
        sleep(UInt32(flight))
        heart(app).tap()
        openSaved(app)
        XCTAssertTrue(app.staticTexts["41 light years away"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["TRAPPIST-1"].exists)
        XCTAssertTrue(app.buttons["Fly to TRAPPIST-1"].exists)
        app.buttons["Remove TRAPPIST-1"].tap()
        XCTAssertTrue(app.staticTexts["Tap the heart beside a star or a planet to keep it here."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Fly to TRAPPIST-1"].exists)
        app.buttons["Done"].tap()
        XCTAssertTrue(waitFor(heart(app), value: "not saved"))
    }

    func testFlyToFromFreeRoamLandsInTheLockedView() {
        let app = launch("-forget", "-focus", "TRAPPIST-1")
        sleep(UInt32(flight))
        heart(app).tap()
        app.buttons["Roam"].tap()
        XCTAssertTrue(app.staticTexts["viewing"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(heart(app).exists)
        app.swipeLeft() // look away first
        openSaved(app)
        app.buttons["Fly to TRAPPIST-1"].tap()
        XCTAssertTrue(app.staticTexts["viewing"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["viewing"].label, "Viewing TRAPPIST-1")
        sleep(UInt32(flight))
        XCTAssertEqual(heart(app).value as? String, "saved")
        tapCentre(app) // and it ends circling the star, close enough to open it
        XCTAssertTrue(trappistFacts(app).waitForExistence(timeout: 5))
    }

    func testAPickedPlanetHasAHeartAndFlyToOpensItsSystemOnIt() {
        let app = launch("-forget", "-star", "TRAPPIST-1", "-planet", "TRAPPIST-1 e")
        XCTAssertTrue(heart(app).waitForExistence(timeout: 5))
        app.buttons["Pause"].tap() // the heart moves with the planet
        XCTAssertEqual(heart(app).value as? String, "not saved")
        heart(app).tap()
        XCTAssertTrue(waitFor(heart(app), value: "saved"))
        app.buttons["Back to the galaxy"].tap()
        app.buttons["Roam"].tap()
        XCTAssertTrue(app.staticTexts["viewing"].waitForNonExistence(timeout: 5))
        openSaved(app)
        XCTAssertTrue(app.staticTexts["TRAPPIST-1 · 41 light years away"].waitForExistence(timeout: 5))
        app.buttons["Fly to TRAPPIST-1 e"].tap()
        let facts = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'A year there lasts 6.1 days'")).firstMatch
        XCTAssertTrue(facts.waitForExistence(timeout: 5))
        XCTAssertEqual(heart(app).value as? String, "saved")
    }

    func testASpreadWalksForwardAndAPinchWalksBack() {
        let app = launch("-debug", "-pose", "0,0,-20,0,0") // 20 parsecs from the Sun, facing it
        XCTAssertEqual(pose(app), [0, 0, -20, 0, 0])
        app.pinch(withScale: 2, velocity: 1)
        let forward = pose(app)
        XCTAssertGreaterThan(forward[2], -19, "\(forward)")
        XCTAssertEqual(Array(forward[0...1] + forward[3...4]), [0, 0, 0, 0])
        app.pinch(withScale: 0.5, velocity: -1)
        XCTAssertLessThan(pose(app)[2], forward[2] - 1)
    }
}
