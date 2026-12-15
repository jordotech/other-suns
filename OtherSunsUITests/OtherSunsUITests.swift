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
        let app = launch()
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
        let app = launch()
        let ruler = app.staticTexts["ruler"], slider = app.sliders["Zoom"]
        XCTAssertTrue(ruler.waitForExistence(timeout: 5))
        XCTAssertTrue(ruler.label.hasSuffix("light years"), ruler.label)
        slider.adjust(toNormalizedSliderPosition: 1) // nearest
        XCTAssertTrue(ruler.label.hasSuffix(" AU"), ruler.label)
        slider.adjust(toNormalizedSliderPosition: 0) // farthest
        XCTAssertTrue(ruler.label.hasSuffix("light years"), ruler.label)
    }

    func testBackLeavesTheSystemForTheGalaxy() {
        let app = launch("-star", "TRAPPIST-1")
        XCTAssertTrue(trappistFacts(app).waitForExistence(timeout: 5))
        app.buttons["Back to the galaxy"].tap()
        XCTAssertTrue(trappistFacts(app).waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Fly back to the Sun"].exists)
    }
}
