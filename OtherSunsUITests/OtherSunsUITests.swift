import XCTest

/// Real taps on the real screen: the paths a person takes from the sky to a system's facts.
final class OtherSunsUITests: XCTestCase {
    private let flight: TimeInterval = 3 // a flight takes two seconds

    /// With no position given, starts in free roam 70 from the Sun; the app by itself opens the solar system.
    private func launch(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        let placed = ["-star", "-focus", "-pose", "-dist"].contains(where: arguments.contains)
        app.launchArguments = placed ? arguments : arguments + ["-dist", "70"]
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

    func testTappingTapToOpenOpensTheSystem() {
        let app = launch("-focus", "TRAPPIST-1")
        let open = app.buttons["open-system"]
        XCTAssertTrue(open.waitForExistence(timeout: flight + 2)) // it appears once the flight arrives
        XCTAssertEqual(open.label, "Open TRAPPIST-1")
        XCTAssertGreaterThanOrEqual(open.frame.width, 44)
        XCTAssertGreaterThanOrEqual(open.frame.height, 44)
        XCTAssertFalse(trappistFacts(app).exists)
        open.tap()
        XCTAssertTrue(trappistFacts(app).waitForExistence(timeout: 5))
    }

    func testSearchFliesToAStarAndASecondTapOpensIt() {
        let app = launch()
        app.buttons["Search"].tap()
        app.searchFields.firstMatch.typeText("trappist")
        app.buttons["Warp TRAPPIST-1"].tap()
        sleep(UInt32(flight))
        tapCentre(app)
        XCTAssertTrue(trappistFacts(app).waitForExistence(timeout: 5))
    }

    func testSearchFindsAPlanetAndAMoonAndWarpsOrFliesThere() {
        let app = launch("-forget")
        app.buttons["Search"].tap()
        app.searchFields.firstMatch.typeText("europa")
        XCTAssertTrue(app.staticTexts["Moon of Jupiter"].waitForExistence(timeout: 5))
        app.buttons["Warp Europa, moon of Jupiter"].tap()
        sleep(UInt32(flight))
        XCTAssertTrue(app.staticTexts["Europa"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Jupiter"].exists)
        app.buttons["Search"].tap()
        app.searchFields.firstMatch.typeText("earth")
        XCTAssertTrue(app.staticTexts["Planet of Sun"].waitForExistence(timeout: 5))
        app.buttons["Fly to Earth"].tap()
        XCTAssertTrue(app.buttons["Save Earth"].waitForExistence(timeout: 15), "it lands on Earth")
    }

    private func waitFor(_ ruler: XCUIElement, toStartWith text: String) -> Bool {
        let shown = expectation(for: NSPredicate(format: "label BEGINSWITH %@", text), evaluatedWith: ruler)
        return XCTWaiter().wait(for: [shown], timeout: 5) == .completed
    }

    func testTrueScaleIsTheDefaultAndPreferencesSwitchesToCompressedAndBack() {
        let app = launch("-focus", "Sun", "-dist", "70")
        let ruler = app.staticTexts["ruler"]
        XCTAssertTrue(ruler.waitForExistence(timeout: 5))
        XCTAssertTrue(ruler.label.hasPrefix("1 inch ≈"), ruler.label)
        flipTrueScale(app)
        XCTAssertTrue(waitFor(ruler, toStartWith: "First inch from the Sun ≈"), ruler.label)
        flipTrueScale(app) // leave it on, as it was found; the setting persists on the device
        XCTAssertTrue(waitFor(ruler, toStartWith: "1 inch ≈"), ruler.label)
    }

    private func flipTrueScale(_ app: XCUIApplication) {
        app.buttons["Preferences"].tap()
        let toggle = app.switches["True scale"]
        XCTAssertTrue(scroll(app, to: toggle))
        let was = toggle.value as? String
        toggle.switches.firstMatch.tap()
        XCTAssertTrue(waitFor(toggle, value: was == "1" ? "0" : "1"))
        app.buttons["Done"].tap()
        XCTAssertTrue(toggle.waitForNonExistence(timeout: 5))
    }

    func testSwitchingScaleBesideAStarKeepsItsOrbitsInView() {
        let app = launch("-focus", "TRAPPIST-1")
        let ruler = app.staticTexts["ruler"]
        sleep(UInt32(flight))
        XCTAssertTrue(ruler.label.hasSuffix(" AU"), ruler.label) // its orbits span AU, not light years
        flipTrueScale(app)
        XCTAssertTrue(waitFor(ruler, toStartWith: "First inch from the Sun ≈"), ruler.label)
        flipTrueScale(app)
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
        let back = app.buttons["Back to the galaxy"]
        XCTAssertTrue(back.isHittable)
        XCTAssertGreaterThan(back.frame.width, back.frame.height) // the labeled Galaxy segment, not a round chevron (#30)
        XCTAssertTrue(app.buttons["TRAPPIST-1"].isSelected) // ( Galaxy | TRAPPIST-1 ), filled where you are (#57)
        XCTAssertTrue(app.buttons["Search"].isHittable) // the switch does not push the menu off the screen
        back.tap()
        XCTAssertTrue(trappistFacts(app).waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.buttons["viewing"].label, "TRAPPIST-1")
        XCTAssertTrue(app.buttons["Roam"].exists)
    }

    func testTheDistanceFromHomeCountsUpAsTheEyeMovesAway() {
        let app = launch("-forget")
        let fromHome = app.staticTexts["from-home"]
        XCTAssertTrue(fromHome.waitForExistence(timeout: 5))
        let before = fromHome.label
        app.buttons["Full speed forward"].tap()
        sleep(2)
        XCTAssertNotEqual(fromHome.label, before)
        XCTAssertTrue(fromHome.label.hasSuffix("from home"))
    }

    func testRecentsListsWhereYouWentAndFlyGoesThere() {
        let app = launch("-focus", "TRAPPIST-1", "-forget")
        sleep(UInt32(flight))
        app.buttons["Roam"].tap()
        app.buttons["Recent locations"].tap()
        XCTAssertTrue(app.buttons["Save TRAPPIST-1"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Warp TRAPPIST-1"].exists)
        app.buttons["Fly to TRAPPIST-1"].tap()
        // Already there, so the trip ends as it starts, back on the star.
        XCTAssertTrue(app.buttons["viewing"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["viewing"].label, "TRAPPIST-1")
    }

    func testAndromedaStaysAtTrueScaleAndItsCardLinksToWikipedia() {
        let app = launch("-focus", "Sun", "-scale", "compressed")
        XCTAssertTrue(app.staticTexts["ruler"].waitForExistence(timeout: 5))
        app.buttons["Search"].tap()
        app.searchFields.firstMatch.typeText("androm")
        app.buttons["Warp Andromeda"].tap()
        sleep(UInt32(flight))
        XCTAssertEqual(app.staticTexts["ruler"].label.contains("First inch"), false) // the compressed ruler's words
        XCTAssertTrue(app.links["Wikipedia"].exists || app.buttons["Wikipedia"].exists)
    }

    func testAndromedaCanBeSavedAfterFindingItInSearch() {
        let app = launch("-forget")
        app.buttons["Search"].tap()
        app.searchFields.firstMatch.typeText("androm")
        app.buttons["Warp Andromeda"].tap()
        sleep(UInt32(flight))
        // Two hearts: one beside the name in the sky, one on the card below it. The sky's rides a view redrawn
        // every frame, which XCUITest taps unreliably, so this taps the card's.
        let hearts = app.buttons.matching(identifier: "Save Andromeda")
        XCTAssertTrue(hearts.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(hearts.count, 2)
        let save = hearts.allElementsBoundByIndex.max { $0.frame.minY < $1.frame.minY }!
        save.tap()
        XCTAssertEqual(save.value as? String, "saved")
        app.buttons["Saved locations"].tap()
        XCTAssertTrue(app.buttons["Warp Andromeda"].waitForExistence(timeout: 5))
    }

    func testM110IsFoundAsNGC205AndCanBeSavedWithWarpAndFly() {
        let app = launch("-forget")
        app.buttons["Search"].tap()
        app.searchFields.firstMatch.typeText("NGC 205")
        app.buttons["Warp M110"].tap()
        sleep(UInt32(flight))
        // Its card, like Andromeda's: a Wikipedia link and two hearts, sky and card.
        XCTAssertTrue(app.links["Wikipedia"].exists || app.buttons["Wikipedia"].exists)
        let hearts = app.buttons.matching(identifier: "Save M110")
        XCTAssertTrue(hearts.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(hearts.count, 2)
        let save = hearts.allElementsBoundByIndex.max { $0.frame.minY < $1.frame.minY }!
        save.tap()
        XCTAssertEqual(save.value as? String, "saved")
        app.buttons["Saved locations"].tap()
        XCTAssertTrue(app.buttons["Warp M110"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Fly to M110"].exists)
    }

    func testLookingAroundMovesWhatIsCircledAndOrbitCentresItAgain() {
        let app = launch("-star", "Andromeda")
        let orbit = app.buttons["Orbit view"], look = app.buttons["Look around"]
        XCTAssertTrue(orbit.waitForExistence(timeout: 5))
        XCTAssertTrue(orbit.isSelected)
        let heart = app.buttons.matching(identifier: "Save Andromeda")
        let onSky = { heart.allElementsBoundByIndex.map { $0.frame }.min { $0.minY < $1.minY }! }
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.6))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        sleep(UInt32(flight))
        let centred = onSky()
        from.press(forDuration: 0.05, thenDragTo: to)
        XCTAssertEqual(onSky().midX, centred.midX, accuracy: 3)
        look.tap()
        XCTAssertTrue(look.isSelected)
        from.press(forDuration: 0.05, thenDragTo: to)
        XCTAssertGreaterThan(onSky().midX, centred.midX + 40)
        from.press(forDuration: 0.05, thenDragTo: to)
        // Moved well off the middle, so both fingers of a twist land on the sky, and the twist carries it round.
        let aside = onSky()
        app.rotate(.pi / 2, withVelocity: 1)
        let turned = onSky()
        // Screen y runs down, so a clockwise twist raises the angle round the middle. A pinch alone would not.
        let angle = { (f: CGRect) in atan2(f.midY - app.frame.midY, f.midX - app.frame.midX) }
        XCTAssertEqual(remainder(angle(turned) - angle(aside), 2 * .pi), .pi / 2, accuracy: 0.5)
        orbit.tap()
        XCTAssertEqual(onSky().midX, centred.midX, accuracy: 3)
    }

    func testLookingAroundSlidesAnOpenSystem() {
        let app = launch("-star", "TRAPPIST-1")
        let look = app.buttons["Look around"]
        XCTAssertTrue(look.waitForExistence(timeout: 5))
        sleep(UInt32(flight))
        look.tap()
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.4)))
    }

    func testTheDrawerAndItsPanelShareAWidthAndTheArrowOpensIt() {
        let app = launch("-star", "Andromeda")
        let more = app.buttons["Show more"], zoom = app.sliders["Zoom"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        sleep(UInt32(flight))
        // The panel is centred as the drawer is.
        XCTAssertEqual(zoom.frame.midX, app.frame.midX, accuracy: 4)
        let before = app.links["Wikipedia"].frame.minY
        XCTAssertTrue(app.buttons["Saved locations"].exists)
        more.tap()
        XCTAssertTrue(more.waitForNonExistence(timeout: 5))
        XCTAssertLessThan(app.links["Wikipedia"].frame.minY, before - 100)
        XCTAssertFalse(app.buttons["Saved locations"].exists) // out of the lifted panel's way
    }

    func testThePanelKeepsItsWidthAfterTheDrawerCloses() {
        let app = launch("-star", "TRAPPIST-1")
        let back = app.buttons["Back to the galaxy"], zoom = app.sliders["Zoom"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        sleep(UInt32(flight))
        back.tap() // a circled star has no drawer
        XCTAssertTrue(zoom.waitForExistence(timeout: 5))
        sleep(2)
        XCTAssertGreaterThan(zoom.frame.width, app.frame.width * 0.6)
    }

    func testAStarWithNoPlanetsHasNoTimeBar() {
        let app = launch("-star", "Sirius")
        XCTAssertTrue(app.buttons["Back to the galaxy"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.sliders["Speed of time"].exists)
        XCTAssertFalse(app.buttons["Pause"].exists)
    }

    func testTheSystemViewShowsTheTimeBarAndTodayBringsTheDateBack() {
        let app = launch("-star", "TRAPPIST-1")
        let slider = app.sliders["Speed of time"], rate = app.staticTexts["rate"], date = app.staticTexts["date"]
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5)) // playing, as a system opens
        XCTAssertTrue(app.buttons["Today"].exists)
        XCTAssertTrue(slider.exists)
        XCTAssertTrue(rate.exists)
        XCTAssertTrue(date.exists)
        let today = Date.now.formatted(.dateTime.day().month(.abbreviated).year())
        slider.adjust(toNormalizedSliderPosition: 1) // 10,000 days a second
        XCTAssertTrue(waitFor(rate, label: "27.4 years a second"), rate.label)
        app.buttons["Slowest"].tap()
        XCTAssertTrue(waitFor(rate, label: "1.4 minutes a second"), rate.label)
        app.buttons["A little faster"].tap()
        XCTAssertTrue(waitFor(rate, label: "1.8 minutes a second"), rate.label)
        app.buttons["A little slower"].tap()
        XCTAssertTrue(waitFor(rate, label: "1.4 minutes a second"), rate.label)
        app.buttons["Fastest"].tap()
        XCTAssertTrue(waitFor(rate, label: "27.4 years a second"), rate.label)
        // The date races away from today; then pause, and Today brings it back and it stays.
        let raced = expectation(for: NSPredicate(format: "label != %@", today), evaluatedWith: date)
        XCTAssertEqual(XCTWaiter().wait(for: [raced], timeout: 5), .completed, date.label)
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.buttons["Play"].exists)
        app.buttons["Today"].tap()
        XCTAssertTrue(waitFor(date, label: today), date.label)
    }

    func testTodayIsNotOfferedWhereThePlanetsPlacesAreGuesses() {
        let app = launch("-star", "tau Cet")
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Today"].exists)
    }

    private func waitFor(_ element: XCUIElement, label: String) -> Bool {
        let shown = expectation(for: NSPredicate(format: "label == %@", label), evaluatedWith: element)
        return XCTWaiter().wait(for: [shown], timeout: 5) == .completed
    }

    func testTheSolarSystemOpensWithItsPlanetNames() {
        // The labels are canvas text, exposed as the star map's accessibility value; this checks the
        // system view still opens and names its planets, without depending on the label colors (#37).
        assertShowsTheSolarSystem(launch("-star", "Sun"))
    }

    func testAPlanetOpensCloseUpAndZoomsOutToItsMoons() {
        let app = launch("-forget", "-star", "Sun", "-planet", "Jupiter", "-close")
        XCTAssertTrue(app.buttons["Back to the Sun system"].waitForExistence(timeout: 10))
        let moonFacts = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'It circles Jupiter every'")).firstMatch
        let map = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Star map'")).firstMatch
        // Close up, Jupiter covers the middle of the sky: a tap there finds no moon.
        let beside = map.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.44))
        beside.tap()
        XCTAssertFalse(moonFacts.waitForExistence(timeout: 1))
        for _ in 0..<5 { app.buttons["Zoom out"].tap() }
        // Zoomed out, the same spot is among the moons' orbits.
        beside.tap()
        XCTAssertTrue(moonFacts.waitForExistence(timeout: 5))
        app.buttons["Back to the Sun system"].tap()
        assertShowsTheSolarSystem(app)
    }

    func testALaunchWithNoPositionShowsTheSolarSystem() {
        let app = XCUIApplication() // not launch(), which adds a free roam start
        app.launchArguments = ["-forget"]
        app.launch()
        assertShowsTheSolarSystem(app)
        XCTAssertTrue(app.buttons["Pause"].exists) // the planets are moving
        app.buttons["Recent locations"].tap() // nobody went anywhere yet
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Warp Sun"].exists)
    }

    private func assertShowsTheSolarSystem(_ app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["Sun"].waitForExistence(timeout: 5))
        let map = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Star map'")).firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: 5))
        let names = map.value as? String ?? ""
        XCTAssertTrue(names.contains("Mercury"), names)
        XCTAssertTrue(names.contains("Neptune"), names)
    }

    // MARK: Free roam

    private func zoomBar(_ app: XCUIApplication) -> [XCUIElement] {
        [app.sliders["Zoom"], app.staticTexts["ruler"]]
    }

    /// The `-debug` readout: x, y, z in parsecs from the Sun, then yaw and pitch in degrees.
    private func pose(_ app: XCUIApplication) -> [Double] {
        let readout = app.staticTexts["pose"]
        XCTAssertTrue(readout.waitForExistence(timeout: 5))
        return readout.label.dropFirst("-pose ".count).split(separator: ",").compactMap { Double($0) }
    }

    func testFreeRoamHasNoZoomSlider() {
        let app = launch()
        XCTAssertTrue(app.buttons["Search"].waitForExistence(timeout: 5))
        for control in zoomBar(app) + [app.buttons["Roam"], app.buttons["viewing"]] { XCTAssertFalse(control.exists) }
    }

    func testTappingAStarFliesThereAndLocksTheView() {
        let app = launch()
        XCTAssertTrue(app.buttons["Search"].waitForExistence(timeout: 5))
        tapCentre(app) // the Sun, which free roam starts out looking at
        XCTAssertTrue(app.buttons["Roam"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["viewing"].label, "Sun")
        for control in zoomBar(app) { XCTAssertTrue(control.exists) }
    }

    /// Pin where you are, go elsewhere, rename the pin, and Warp puts you back just as you were; removing it asks first.
    func testAPinKeepsWhereYouAreAndCanBeRenamedAndRemoved() throws {
        let app = launch("-forget", "-debug", "-viewpoint", #"{"anchor":{"star":"TRAPPIST-1"},"daysPerSecond":0.5,"jd":2461265.25,"offsetKm":[0,0,-3000000000],"pitch":0.25,"playing":false,"roll":0.5,"version":1,"yaw":-0.25}"#)
        let readout = app.staticTexts["viewpoint"], pin = app.buttons["pin"]
        XCTAssertTrue(pin.waitForExistence(timeout: 10))
        let was = readout.label
        pin.tap()
        XCTAssertTrue(waitFor(pin, value: "saved"))
        app.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["Roam"].waitForExistence(timeout: 5))
        openSaved(app)
        app.buttons["More for Near TRAPPIST-1"].tap()
        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 5))
        app.buttons["Rename"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText(" at dusk")
        app.alerts.buttons["Save"].tap()
        let warp = app.buttons["Warp Near TRAPPIST-1 at dusk"]
        XCTAssertTrue(warp.waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        warp.tap()
        XCTAssertTrue(pin.waitForExistence(timeout: 5)) // free roam again
        let read = { (text: String) in try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]) }
        let before = try read(was), after = try read(readout.label)
        for key in ["jd", "yaw", "pitch", "roll"] {
            XCTAssertEqual(try XCTUnwrap(after[key] as? Double), try XCTUnwrap(before[key] as? Double), accuracy: 1e-9, key)
        }
        for (a, b) in zip(try XCTUnwrap(after["offsetKm"] as? [Double]), try XCTUnwrap(before["offsetKm"] as? [Double])) {
            XCTAssertEqual(a, b, accuracy: 0.001)
        }
        openSaved(app)
        app.buttons["More for Near TRAPPIST-1 at dusk"].tap()
        app.buttons["Remove"].tap()
        app.alerts.buttons["Remove"].tap()
        XCTAssertTrue(warp.waitForNonExistence(timeout: 5))
    }

    /// Share, in a pin's menu, opens the system's share sheet.
    func testAPinOpensTheShareSheet() {
        let app = launch("-forget", "-viewpoint", #"{"anchor":{"star":"TRAPPIST-1"},"daysPerSecond":0.5,"jd":2461265.25,"offsetKm":[0,0,-3000000000],"pitch":0.25,"playing":false,"roll":0.5,"version":1,"yaw":-0.25}"#)
        XCTAssertTrue(app.buttons["pin"].waitForExistence(timeout: 10))
        app.buttons["pin"].tap()
        openSaved(app)
        app.buttons["More for Near TRAPPIST-1"].tap()
        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        app.buttons["Share"].tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 10))
    }

    /// A friend's link opens their view, and keeps it only when Save is tapped. A damaged one says so and moves nothing.
    func testAFriendsLinkOpensTheirViewAndSavesOnlyWhenAsked() throws {
        let app = launch("-forget", "-debug", "-star", "Sun")
        XCTAssertTrue(app.buttons["Saved locations"].waitForExistence(timeout: 10))
        app.open(try XCTUnwrap(URL(string: "othersuns://open#broken")))
        XCTAssertTrue(app.staticTexts["This link can’t be opened, It may be cut short, or need a newer Other Suns."].waitForExistence(timeout: 10))
        app.buttons["Dismiss"].tap()
        app.open(try XCTUnwrap(URL(string: "othersuns://open#eyJuYW1lIjoiQ2Fmw6kgYXQgZHVzayDwn4ySIiwidmlldyI6eyJhbmNob3IiOnsic3RhciI6IlRSQVBQSVNULTEifSwiZGF5c1BlclNlY29uZCI6MC41LCJqZCI6MjQ2MTI2NS4yNSwib2Zmc2V0S20iOlswLDAsLTMwMDAwMDAwMDBdLCJwaXRjaCI6MC4yNSwicGxheWluZyI6ZmFsc2UsInJvbGwiOjAuNSwidmVyc2lvbiI6MSwieWF3IjotMC4yNX19")))
        let save = app.buttons["Save shared location"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["viewpoint"].label.contains(#""pitch":0.25,"#))
        XCTAssertTrue(app.staticTexts["viewpoint"].label.contains(#""star":"TRAPPIST-1""#))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        openSaved(app)
        XCTAssertFalse(app.buttons["Warp Café at dusk 🌒"].waitForExistence(timeout: 2))
        app.buttons["Done"].tap()
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        openSaved(app)
        XCTAssertTrue(app.buttons["Warp Café at dusk 🌒"].waitForExistence(timeout: 5))
    }

    /// A shared heart opens its object, and Save keeps it as a heart.
    func testAFriendsHeartOpensItsPlanetAndCanBeSaved() throws {
        let app = launch("-forget", "-focus", "TRAPPIST-1")
        XCTAssertTrue(app.buttons["Saved locations"].waitForExistence(timeout: 10))
        app.open(try XCTUnwrap(URL(string: "othersuns://open#eyJoZWFydCI6eyJwbGFuZXQiOnsibmFtZSI6IlNhdHVybiIsInN0YXIiOiJTdW4iLCJ0aWx0IjowLjUsInpvb20iOjF9fSwibmFtZSI6IlNhdHVybiIsInNjYWxlIjoicmVhbCIsInNwaW4iOjAuMjV9")))
        let save = app.buttons["Save shared location"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        sleep(UInt32(flight) + 1)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertTrue(waitFor(heart(app), label: "Save Saturn"))
        save.tap()
        XCTAssertTrue(waitFor(heart(app), value: "saved"))
        XCTAssertFalse(save.exists)
    }

    /// The link that starts the app waits for the catalogs, then opens.
    func testAFriendsLinkStartsTheApp() throws {
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["-forget", "-debug"]
        app.open(try XCTUnwrap(URL(string: "othersuns://open#eyJuYW1lIjoiQ2Fmw6kgYXQgZHVzayDwn4ySIiwidmlldyI6eyJhbmNob3IiOnsic3RhciI6IlRSQVBQSVNULTEifSwiZGF5c1BlclNlY29uZCI6MC41LCJqZCI6MjQ2MTI2NS4yNSwib2Zmc2V0S20iOlswLDAsLTMwMDAwMDAwMDBdLCJwaXRjaCI6MC4yNSwicGxheWluZyI6ZmFsc2UsInJvbGwiOjAuNSwidmVyc2lvbiI6MSwieWF3IjotMC4yNX19")))
        XCTAssertTrue(app.buttons["Save shared location"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["viewpoint"].label.contains(#""star":"TRAPPIST-1""#))
    }

    /// Fly goes to a pin through space and ends on the view that was kept.
    func testFlyingToAPinEndsOnItsView() throws {
        let app = launch("-forget", "-debug", "-viewpoint", #"{"anchor":{"star":"TRAPPIST-1"},"daysPerSecond":0.5,"jd":2461265.25,"offsetKm":[0,0,-3000000000],"pitch":0.25,"playing":false,"roll":0.5,"version":1,"yaw":-0.25}"#)
        XCTAssertTrue(app.buttons["pin"].waitForExistence(timeout: 10))
        app.buttons["pin"].tap()
        app.buttons["Home"].tap()
        sleep(UInt32(flight))
        openSaved(app)
        app.buttons["Fly to Near TRAPPIST-1"].tap()
        // About 20 seconds there, then a slowdown and a turn.
        let readout = app.staticTexts["viewpoint"]
        let there = expectation(for: NSPredicate(format: "label CONTAINS '\"pitch\":0.25,' AND label CONTAINS '\"star\":\"TRAPPIST-1\"' AND label CONTAINS '\"jd\":2461265.25,'"), evaluatedWith: readout)
        XCTAssertEqual(XCTWaiter().wait(for: [there], timeout: 45), .completed, readout.label)
    }

    /// A viewpoint opens free roam at its place and date, and reads back as the same one.
    func testAViewpointOpensAsItWasWrittenDown() throws {
        let sent = #"{"anchor":{"star":"TRAPPIST-1"},"daysPerSecond":0.5,"jd":2461265.25,"offsetKm":[0,0,-30000000],"pitch":0.25,"playing":false,"roll":0.5,"version":1,"yaw":-0.25}"#
        let app = launch("-forget", "-debug", "-viewpoint", sent)
        let readout = app.staticTexts["viewpoint"]
        XCTAssertTrue(readout.waitForExistence(timeout: 10))
        let read = { (text: String) in try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]) }
        let want = try read(sent), got = try read(readout.label)
        XCTAssertEqual(got["anchor"] as? [String: String], ["star": "TRAPPIST-1"])
        XCTAssertEqual(got["playing"] as? Bool, false)
        for key in ["jd", "daysPerSecond", "yaw", "pitch", "roll"] {
            XCTAssertEqual(try XCTUnwrap(got[key] as? Double), try XCTUnwrap(want[key] as? Double), accuracy: 1e-9, key)
        }
        for (a, b) in zip(try XCTUnwrap(got["offsetKm"] as? [Double]), try XCTUnwrap(want["offsetKm"] as? [Double])) {
            XCTAssertEqual(a, b, accuracy: 0.001) // a metre, 40 light years off
        }
    }

    func testRoamLeavesTheLockedViewWhereItIs() {
        let app = launch("-focus", "TRAPPIST-1", "-debug")
        XCTAssertTrue(app.buttons["Roam"].waitForExistence(timeout: 5))
        sleep(UInt32(flight))
        app.buttons["Roam"].tap()
        XCTAssertTrue(app.buttons["viewing"].waitForNonExistence(timeout: 5))
        for control in zoomBar(app) + [app.buttons["Roam"]] { XCTAssertFalse(control.exists) }
        let left = pose(app), distance = sqrt(left.prefix(3).map { $0 * $0 }.reduce(0, +))
        XCTAssertEqual(distance, 12.4, accuracy: 0.1, "\(left)") // still beside TRAPPIST-1, 12.4 parsecs out
        sleep(2)
        XCTAssertEqual(pose(app), left) // and free roam stays still
    }

    func testALongStarNameKeepsRoamWholeAndRoamStillLeavesForFreeRoam() {
        let name = "WISEP J121756.91+162640.2 A" // the longest name in the catalog
        let app = launch("-focus", name)
        let roam = app.buttons["Roam"], viewing = app.buttons["viewing"]
        XCTAssertTrue(roam.waitForExistence(timeout: 5))
        XCTAssertEqual(viewing.label, name) // the whole name for VoiceOver, even when the screen cuts it short
        XCTAssertTrue(viewing.isSelected) // the filled segment is where you are (#57)
        XCTAssertFalse(roam.isSelected)
        XCTAssertGreaterThanOrEqual(roam.frame.height, 44)
        XCTAssertGreaterThanOrEqual(viewing.frame.height, 44)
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

    // The picked object's heart, "Save <name>"; the menu rail's heart icon also answers to "heart".
    private func heart(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == 'heart' AND label BEGINSWITH 'Save '")).element
    }

    private func openSaved(_ app: XCUIApplication) {
        app.buttons["Saved locations"].tap() // the heart in the menu rail, one tap
    }

    private func waitFor(_ element: XCUIElement, value: String) -> Bool {
        let shown = expectation(for: NSPredicate(format: "value == %@", value), evaluatedWith: element)
        return XCTWaiter().wait(for: [shown], timeout: 5) == .completed
    }

    func testTheMenuBarIsThereInFreeRoamAndHomeFliesToTheSun() {
        let app = launch("-forget", "-pose", "0,0,-20,0,0")
        XCTAssertTrue(app.buttons["Saved locations"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Menu"].exists) // no hamburger; the gear is where it was headed
        XCTAssertTrue(app.buttons["Preferences"].exists) // the gear, between Home and Navigate
        XCTAssertTrue(lever(app).exists) // Navigate is open on entering free roam
        XCTAssertFalse(heart(app).exists) // nothing is picked in free roam
        app.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["viewing"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["viewing"].label, "Sun")
    }

    func testTheGearOpensPreferencesWithTheSkyOptions() {
        let app = launch("-forget")
        XCTAssertTrue(app.buttons["Preferences"].waitForExistence(timeout: 5))
        app.buttons["Preferences"].tap()
        XCTAssertTrue(app.navigationBars["Preferences"].waitForExistence(timeout: 5))
        // The choice persists on the device, so note what was chosen and put it back.
        let options = ["All stars", "With planets", "No known planets"]
        XCTAssertTrue(scroll(app, to: app.buttons[options[2]]))
        let was = options.first { app.buttons[$0].isSelected } ?? "All stars"
        app.buttons["With planets"].tap()
        XCTAssertTrue(app.buttons["With planets"].isSelected)
        app.buttons[was].tap()
        XCTAssertTrue(app.buttons[was].isSelected)
        let tint = app.switches["Color by planets"]
        XCTAssertTrue(scroll(app, to: tint))
        let tintWas = tint.value as? String
        let knob = tint.switches.firstMatch // a tap on the row's centre lands on its label, which does not flip it
        knob.tap()
        if tintWas == "1" {
            XCTAssertTrue(app.staticTexts["has planets"].waitForNonExistence(timeout: 5)) // legend follows the switch
            knob.tap()
        }
        XCTAssertTrue(app.staticTexts["has planets"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["none known"].exists)
        knob.tap() // leave it as it was found
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Preferences"].waitForExistence(timeout: 5))
    }

    func testCalmAndPartySetTheirSwitchesAndASwitchMakesAMix() {
        let app = launch("-forget")
        app.buttons["Preferences"].tap()
        let names = ["Confetti colors", "Twinkling stars", "Flares and sparkles", "Big, glowing planets"]
        let calm = app.buttons["Calm"], party = app.buttons["Party"], flares = app.switches[names[2]]
        XCTAssertTrue(calm.waitForExistence(timeout: 5))
        party.tap()
        for name in names { XCTAssertTrue(waitFor(app.switches[name], value: "1"), name) }
        flares.switches.firstMatch.press(forDuration: 0.1) // an instant tap this near the sheet's top is sometimes lost; a finger's is not
        XCTAssertTrue(waitFor(flares, value: "0"))
        XCTAssertTrue(app.staticTexts["Your own mix."].waitForExistence(timeout: 5))
        XCTAssertFalse(calm.isSelected || party.isSelected, "neither: a mix")
        flares.switches.firstMatch.press(forDuration: 0.1)
        XCTAssertTrue(waitFor(flares, value: "1"))
        XCTAssertTrue(party.isSelected, "all four on is Party")
        calm.tap()
        for name in names { XCTAssertTrue(waitFor(app.switches[name], value: "0"), name) }
        XCTAssertTrue(calm.isSelected)
    }

    /// How far the most colorful pixel in the middle of an element is from gray, 0 to 255. Its corners show the sky, and a
    /// bar lets 15% of a star through, up to 32.
    private func colorfulness(_ element: XCUIElement) -> Int {
        let image = element.screenshot().image.cgImage!, w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var most = 0
        for y in h / 4..<h * 3 / 4 {
            for x in w / 10..<w * 9 / 10 {
                let rgb = bytes[(y * w + x) * 4..<(y * w + x) * 4 + 3]
                most = max(most, Int(rgb.max()!) - Int(rgb.min()!))
            }
        }
        return most
    }

    func testMonoTakesTheColorOutOfTheControlsLeavesTheSkyAloneAndIsKept() {
        var app = launch("-forget")
        app.buttons["Preferences"].tap()
        let midnight = app.buttons["Midnight"], mono = app.buttons["Mono"], party = app.buttons["Party"]
        XCTAssertTrue(mono.waitForExistence(timeout: 5))
        midnight.tap()
        party.tap()
        let confetti = app.switches["Confetti colors"]
        XCTAssertTrue(waitFor(confetti, value: "1"))
        XCTAssertGreaterThan(colorfulness(confetti), 100, "pink when on")
        mono.tap()
        XCTAssertTrue(mono.isSelected)
        XCTAssertTrue(party.isSelected, "the sky is its own choice")
        XCTAssertLessThan(colorfulness(confetti), 40)
        flip(confetti)
        XCTAssertTrue(waitFor(confetti, value: "0"), "the black and white switch works")
        flip(confetti)
        XCTAssertTrue(waitFor(confetti, value: "1"))
        app.terminate()

        app = launch("-forget")
        let gear = app.buttons["Preferences"]
        XCTAssertTrue(gear.waitForExistence(timeout: 5))
        XCTAssertLessThan(colorfulness(app.descendants(matching: .any)["navigate-panel"].firstMatch), 40, "kept")
        gear.tap()
        XCTAssertTrue(app.buttons["Mono"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Mono"].isSelected && app.buttons["Party"].isSelected)
        app.buttons["Calm"].tap()
        XCTAssertTrue(app.buttons["Mono"].isSelected, "and the other way round")
        app.buttons["Midnight"].tap()
    }

    /// Scrolls Preferences to a row, clear of the screen's foot, and lets it settle, as a tap on a moving list only stops it.
    /// A row below the fold does not exist yet.
    private func scroll(_ app: XCUIApplication, to row: XCUIElement) -> Bool {
        _ = app.navigationBars["Preferences"].waitForExistence(timeout: 5)
        for _ in 0..<4 where !(row.exists && row.isHittable && row.frame.maxY < app.frame.maxY - 80) {
            app.swipeUp(velocity: .slow)
            sleep(1)
        }
        return row.waitForExistence(timeout: 5)
    }

    /// Opens Preferences with the gear and returns the Realism switch.
    private func openRealism(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["Preferences"].tap()
        let realism = app.switches["Realism"]
        XCTAssertTrue(scroll(app, to: realism))
        return realism
    }

    /// A tap on the switch itself: the middle of the row is its label, which does not flip it.
    private func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).press(forDuration: 0.1) // an instant tap is sometimes lost
    }

    func testRealismIsInPreferencesFromTheLockedViewAndFreeRoamAndPersists() {
        let locked = launch("-forget", "-focus", "Sun", "-dist", "70")
        XCTAssertTrue(locked.buttons["Roam"].waitForExistence(timeout: 5))
        XCTAssertTrue(openRealism(locked).exists)
        locked.terminate()

        let app = launch("-forget")
        XCTAssertTrue(app.buttons["Navigate"].waitForExistence(timeout: 5)) // free roam
        let realism = openRealism(app)
        let was = realism.value as? String, flipped = was == "1" ? "0" : "1"
        flip(realism)
        XCTAssertTrue(waitFor(realism, value: flipped))
        app.buttons["Done"].tap()
        XCTAssertTrue(realism.waitForNonExistence(timeout: 5))
        app.terminate()

        let again = launch("-forget")
        XCTAssertTrue(again.buttons["Preferences"].waitForExistence(timeout: 5))
        let saved = openRealism(again)
        XCTAssertEqual(saved.value as? String, flipped) // kept on the device
        flip(saved) // leave it as it was found
        XCTAssertTrue(waitFor(saved, value: was ?? "0"))
    }

    func testTheHeartBesideTheLockedStarStartsEmptyAndATapFillsIt() {
        let app = launch("-forget", "-focus", "TRAPPIST-1")
        XCTAssertTrue(heart(app).waitForExistence(timeout: 5))
        sleep(UInt32(flight))
        XCTAssertEqual(heart(app).label, "Save TRAPPIST-1") // left of the star's name on the sky (#55)
        XCTAssertGreaterThanOrEqual(heart(app).frame.width, 44)
        XCTAssertGreaterThanOrEqual(heart(app).frame.height, 44)
        XCTAssertEqual(heart(app).value as? String, "not saved")
        heart(app).tap()
        XCTAssertTrue(waitFor(heart(app), value: "saved"))
        XCTAssertFalse(trappistFacts(app).exists) // the heart's tap does not also open the star
        tapCentre(app) // the heart leaves the star its own tap
        XCTAssertTrue(trappistFacts(app).waitForExistence(timeout: 5))
        XCTAssertEqual(heart(app).value as? String, "saved") // now by the panel title, the same save
    }

    func testFromFarAwayTheLockedStarHasNoHeartUntilYouFlyIn() {
        let app = launch("-forget", "-focus", "Sun", "-dist", "70") // the Sun a speck in the star cloud
        XCTAssertTrue(app.buttons["viewing"].waitForExistence(timeout: 5))
        sleep(UInt32(flight))
        XCTAssertFalse(heart(app).exists)
        tapCentre(app) // from afar, a tap on the circled star flies in to it
        XCTAssertTrue(heart(app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Roam"].isHittable)
        app.buttons["Roam"].tap()
        XCTAssertTrue(app.buttons["viewing"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(heart(app).exists)
    }

    func testTheListShowsASaveAndItsHeartRemovesIt() {
        let app = launch("-forget", "-focus", "TRAPPIST-1")
        sleep(UInt32(flight))
        heart(app).tap()
        openSaved(app)
        // From you (circling it, so AU) and from home, 41 light years.
        let row = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '41 ly from home'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), row.label)
        XCTAssertTrue(app.staticTexts["TRAPPIST-1"].exists)
        XCTAssertTrue(app.buttons["Warp TRAPPIST-1"].exists)
        app.buttons["More for TRAPPIST-1"].tap()
        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Rename"].exists) // a star keeps its own name
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.buttons["Warp TRAPPIST-1"].waitForNonExistence(timeout: 5))
        app.buttons["Done"].tap()
        heart(app).tap()
        openSaved(app)
        app.collectionViews.buttons["Save TRAPPIST-1"].tap() // its row's heart
        XCTAssertTrue(app.staticTexts["Tap the heart beside a star, a planet or a moon to keep it here. In free roam, tap Save to pin where you are."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Warp TRAPPIST-1"].exists)
        app.buttons["Done"].tap()
        XCTAssertTrue(waitFor(heart(app), value: "not saved"))
    }

    func testWarpFromFreeRoamLandsInTheLockedView() {
        let app = launch("-forget", "-focus", "TRAPPIST-1")
        sleep(UInt32(flight))
        heart(app).tap()
        app.buttons["Roam"].tap()
        XCTAssertTrue(app.buttons["viewing"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(heart(app).exists)
        app.swipeLeft() // look away first
        openSaved(app)
        app.buttons["Warp TRAPPIST-1"].tap()
        XCTAssertTrue(app.buttons["viewing"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["viewing"].label, "TRAPPIST-1")
        sleep(UInt32(flight))
        XCTAssertEqual(heart(app).value as? String, "saved")
        tapCentre(app) // and it ends circling the star, close enough to open it
        XCTAssertTrue(trappistFacts(app).waitForExistence(timeout: 5))
    }

    func testAPickedPlanetHasAHeartAndWarpOpensItsSystemOnIt() {
        let app = launch("-forget", "-star", "TRAPPIST-1", "-planet", "TRAPPIST-1 e")
        XCTAssertTrue(heart(app).waitForExistence(timeout: 5))
        XCTAssertEqual(heart(app).label, "Save TRAPPIST-1 e") // left of the panel title (#55)
        let title = app.staticTexts["TRAPPIST-1 e"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(heart(app).frame.minX, title.frame.minX + 1) // at the title's left
        XCTAssertEqual(heart(app).frame.midY, title.frame.midY, accuracy: 2)
        XCTAssertGreaterThanOrEqual(heart(app).frame.width, 44)
        XCTAssertGreaterThanOrEqual(heart(app).frame.height, 44)
        XCTAssertEqual(heart(app).value as? String, "not saved")
        heart(app).tap()
        XCTAssertTrue(waitFor(heart(app), value: "saved"))
        app.buttons["Back to the galaxy"].tap()
        app.buttons["Roam"].tap()
        XCTAssertTrue(app.buttons["viewing"].waitForNonExistence(timeout: 5))
        openSaved(app)
        let row = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '41 ly from home'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), row.label)
        app.buttons["Warp TRAPPIST-1 e"].tap()
        let facts = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'A year there lasts 6.1 days'")).firstMatch
        XCTAssertTrue(facts.waitForExistence(timeout: 5))
        XCTAssertEqual(heart(app).value as? String, "saved")
    }

    func testAStarAsThePanelTitleHasAHeartAndWarpReturnsToItsSystem() {
        let app = launch("-forget", "-star", "TRAPPIST-1") // its system, no planet picked (#55)
        XCTAssertTrue(heart(app).waitForExistence(timeout: 5))
        XCTAssertEqual(heart(app).label, "Save TRAPPIST-1")
        XCTAssertEqual(heart(app).value as? String, "not saved")
        heart(app).tap()
        XCTAssertTrue(waitFor(heart(app), value: "saved"))
        app.buttons["Back to the galaxy"].tap()
        app.buttons["Roam"].tap()
        XCTAssertTrue(app.buttons["viewing"].waitForNonExistence(timeout: 5))
        openSaved(app)
        XCTAssertTrue(app.buttons["Warp TRAPPIST-1"].waitForExistence(timeout: 5))
        app.buttons["Warp TRAPPIST-1"].tap()
        XCTAssertTrue(trappistFacts(app).waitForExistence(timeout: flight + 3)) // back in its system
        XCTAssertEqual(heart(app).label, "Save TRAPPIST-1")
        XCTAssertEqual(heart(app).value as? String, "saved")
    }

    func testANonStarsPanelTitleHasTheHeart() {
        let app = launch("-forget", "-focus", "NGC 2808") // a globular cluster: facts, no system to open
        XCTAssertTrue(heart(app).waitForExistence(timeout: flight + 2))
        XCTAssertEqual(heart(app).label, "Save NGC 2808")
        XCTAssertEqual(heart(app).value as? String, "not saved")
        heart(app).tap()
        XCTAssertTrue(waitFor(heart(app), value: "saved"))
    }

    // MARK: Navigate: the speed lever, trips to saved locations, Stop here, Resume and Cancel.

    private func lever(_ app: XCUIApplication) -> XCUIElement { app.sliders["Speed"] }

    /// How far apart two `-debug` readouts put the eye, in parsecs.
    private func moved(_ a: [Double], _ b: [Double]) -> Double { sqrt(zip(a.prefix(3), b.prefix(3)).map { ($0 - $1) * ($0 - $1) }.reduce(0, +)) }

    /// TRAPPIST-1 saved with the heart, then home to the Sun and free roam there, 41 light years from it.
    private func trappistSavedRoamingAtTheSun() -> XCUIApplication {
        let app = launch("-forget", "-debug", "-focus", "TRAPPIST-1")
        sleep(UInt32(flight))
        heart(app).tap()
        XCTAssertTrue(waitFor(heart(app), value: "saved"))
        app.buttons["Home"].tap()
        sleep(UInt32(flight))
        app.buttons["Roam"].tap()
        XCTAssertTrue(app.buttons["Navigate"].waitForExistence(timeout: 5))
        return app
    }

    /// Navigate open with TRAPPIST-1 chosen, the lever still at center zero. The panel opens by itself on
    /// entering free roam, so there is no Navigate tap here.
    /// Fly picks the destination and sets off at once.
    private func headForTrappist(_ app: XCUIApplication) {
        openSaved(app)
        app.buttons["Fly to TRAPPIST-1"].tap()
        XCTAssertTrue(app.staticTexts["destination"].waitForExistence(timeout: 5))
    }

    private func trappistChosen() -> XCUIApplication {
        let app = trappistSavedRoamingAtTheSun()
        XCTAssertTrue(lever(app).waitForExistence(timeout: 5))
        headForTrappist(app)
        return app
    }

    func testNavigateIsOpenOnEnteringFreeRoamAndTheButtonHidesIt() {
        let app = launch("-forget")
        XCTAssertTrue(app.buttons["Navigate"].waitForExistence(timeout: 5))
        XCTAssertTrue(lever(app).waitForExistence(timeout: 5)) // open by itself, no tap
        XCTAssertEqual(lever(app).value as? String, "Stopped")
        XCTAssertFalse(app.buttons["Lock position"].exists)
        app.buttons["Navigate"].tap()
        XCTAssertTrue(lever(app).waitForNonExistence(timeout: 5))
        app.buttons["Navigate"].tap()
        XCTAssertTrue(lever(app).waitForExistence(timeout: 5))
    }

    func testTheEndButtonsJumpTheLeverToFullSpeedEitherWay() {
        let app = launch("-forget")
        XCTAssertTrue(lever(app).waitForExistence(timeout: 5))
        app.buttons["Full speed forward"].tap()
        XCTAssertTrue(waitFor(lever(app), value: "40 light years per second"), "\(lever(app).value ?? "")")
        app.buttons["Full speed back"].tap()
        XCTAssertTrue(waitFor(lever(app), value: "40 light years per second, backwards"), "\(lever(app).value ?? "")")
    }

    /// The whole menu rail, all four buttons, on screen and tappable, on iPhone and iPad alike.
    private func assertMenuBarOnScreen(_ app: XCUIApplication, _ state: String = "", short: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        let window = app.windows.firstMatch.frame
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = state
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertTrue(app.buttons["Search"].isHittable, "Search not hittable: \(state)", file: file, line: line)
        // Top to bottom, so a short screen's menu only ever needs scrolling one way; then back to the top.
        let scroll = app.scrollViews["menu"]
        defer { for _ in 0..<3 where !app.buttons["Search"].isHittable { short ? scroll.swipeRight() : scroll.swipeDown() } }
        for name in ["Navigate", "Home", "Saved locations", "Preferences"] {
            let button = app.buttons[name]
            XCTAssertTrue(button.waitForExistence(timeout: 5), "\(name) missing: \(state)", file: file, line: line)
            for _ in 0..<3 where !button.isHittable { short ? scroll.swipeLeft() : scroll.swipeUp(velocity: .slow) }
            XCTAssertTrue(button.isHittable, "\(name) not hittable: \(state)", file: file, line: line)
            XCTAssertTrue(window.contains(button.frame), "\(name) at \(button.frame) outside \(window): \(state)", file: file, line: line)
        }
        // The panel holds its own content, and keeps clear of the menu rail beside it.
        let panel = app.otherElements["navigate-panel"]
        guard panel.exists else { return }
        for part in [app.staticTexts["trip"], lever(app)] {
            XCTAssertTrue(panel.frame.contains(part.frame), "\(part.frame) outside the panel \(panel.frame): \(state)", file: file, line: line)
        }
        XCTAssertFalse(panel.frame.intersects(scroll.frame), "panel \(panel.frame) over the menu \(scroll.frame): \(state)", file: file, line: line)
        // Nor does it cover the center cross or the star tag under it.
        XCTAssertFalse(panel.frame.contains(CGPoint(x: window.midX, y: window.midY)), "panel \(panel.frame) over the cross: \(state)", file: file, line: line)
        let tag = app.staticTexts["star-tag"]
        if tag.exists {
            XCTAssertFalse(panel.frame.intersects(tag.frame), "panel \(panel.frame) over the tag \(tag.frame): \(state)", file: file, line: line)
        }
        if short {
            XCTAssertLessThan(panel.frame.height, window.height * 0.45, "panel \(panel.frame) in \(window): \(state)", file: file, line: line)
        }
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    /// Turns the device and waits for the window to finish turning: mid-turn, its frame is neither shape.
    private func turn(_ app: XCUIApplication, to orientation: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = orientation
        let turned = NSPredicate { _, _ in
            let frame = app.windows.firstMatch.frame
            return frame.origin == .zero && (frame.width > frame.height) == orientation.isLandscape
        }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: turned, object: nil)], timeout: 10), .completed)
    }

    /// Free roam's menu rail must always be there: every Navigate and trip state, the panel open and closed, in
    /// `orientation` and at `textSize`, and turned the other way in the middle of a trip.
    private func walkFreeRoam(_ orientation: UIDeviceOrientation, textSize: String? = nil) {
        XCUIDevice.shared.orientation = orientation
        let size = textSize.map { ["-UIPreferredContentSizeCategoryName", $0] } ?? []
        let at = { (state: String) in "\(state); orientation \(orientation.rawValue), text \(textSize ?? "default")" }

        let empty = XCUIApplication()
        empty.launchArguments = ["-forget", "-pose", "0,0,-20,0,0"] + size
        empty.launch()
        XCTAssertTrue(lever(empty).waitForExistence(timeout: 5))
        assertMenuBarOnScreen(empty, at("Navigate open, nothing saved"), short: textSize == nil)
        empty.buttons["Search"].tap() // still reachable when the panel fills the screen and scrolls
        XCTAssertTrue(empty.searchFields.firstMatch.waitForExistence(timeout: 5), at("Search over Navigate"))
        empty.terminate()

        // Saved in portrait, then turned: the walk itself is about free roam's menu rail.
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-forget", "-debug", "-focus", "TRAPPIST-1"] + size // -debug: the pose readout too
        app.launch()
        sleep(UInt32(flight))
        heart(app).tap()
        XCTAssertTrue(waitFor(heart(app), value: "saved"))
        if orientation != .portrait { turn(app, to: orientation) }
        app.buttons["Home"].tap()
        sleep(UInt32(flight))
        app.buttons["Roam"].tap()
        XCTAssertTrue(lever(app).waitForExistence(timeout: 5))
        // The state of the report: stopped, Navigate open, and the cross's star tag drawn over the sky (the Sun here).
        XCTAssertTrue(app.staticTexts["star-tag"].exists)
        assertMenuBarOnScreen(app, at("Navigate open, no destination, star tag shown"), short: textSize == nil)
        headForTrappist(app)
        // Slowed to 1,000 AU a second by button, or the trip arrives before the checks are done.
        for _ in 0..<3 { app.buttons["Next notch back"].tap() }
        XCTAssertTrue(app.buttons["Stop here"].waitForExistence(timeout: 5))
        assertMenuBarOnScreen(app, at("traveling, panel open"), short: textSize == nil)
        turn(app, to: orientation.isPortrait ? .landscapeLeft : .portrait)
        assertMenuBarOnScreen(app, at("traveling, panel open, turned"), short: textSize == nil)
        turn(app, to: orientation)
        assertMenuBarOnScreen(app, at("traveling, panel open, turned back"), short: textSize == nil)
        app.buttons["Navigate"].tap()
        assertMenuBarOnScreen(app, at("traveling, panel closed"), short: textSize == nil)
        app.buttons["Stop here"].tap()
        XCTAssertTrue(app.buttons["Resume trip"].waitForExistence(timeout: 5))
        assertMenuBarOnScreen(app, at("stopped on a trip, panel closed"), short: textSize == nil)
        app.buttons["Navigate"].tap()
        assertMenuBarOnScreen(app, at("stopped on a trip, panel open"), short: textSize == nil)
        app.buttons["Navigate"].tap()
        app.buttons["Cancel trip"].tap() // reopens the panel
        XCTAssertTrue(lever(app).waitForExistence(timeout: 5))
        assertMenuBarOnScreen(app, at("trip cancelled, panel reopened"), short: textSize == nil)
    }

    func testTheMenuBarStaysOnScreenUnderTheNavigatePanel() { walkFreeRoam(.portrait) }
    func testTheMenuBarStaysOnScreenInLandscape() { walkFreeRoam(.landscapeLeft) }
    func testTheMenuBarStaysOnScreenAtLargeText() { walkFreeRoam(.portrait, textSize: "UICTContentSizeCategoryXXXL") }
    func testTheMenuBarStaysOnScreenAtTheLargestText() { walkFreeRoam(.portrait, textSize: "UICTContentSizeCategoryAccessibilityXXXL") }
    func testTheMenuBarStaysOnScreenInLandscapeAtLargeText() { walkFreeRoam(.landscapeLeft, textSize: "UICTContentSizeCategoryXXXL") }
    func testTheMenuBarStaysOnScreenInLandscapeAtTheLargestText() {
        walkFreeRoam(.landscapeLeft, textSize: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    func testStopResumeAndCancelLiveInThePanelWithoutChangingItsHeight() {
        let app = trappistChosen()
        app.buttons["Stop here"].tap() // Fly set off already; halt before the trip arrives
        let panel = app.otherElements["navigate-panel"]
        let resume = app.buttons["Resume trip"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        let halted = panel.frame
        XCTAssertTrue(halted.contains(app.buttons["Cancel trip"].frame))
        assertMenuBarOnScreen(app)
        resume.tap()
        let stop = app.buttons["Stop here"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        XCTAssertEqual(panel.frame, halted) // nothing grows or moves as the trip starts
        XCTAssertTrue(halted.contains(stop.frame), "\(stop.frame) outside \(halted)")
        stop.tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        XCTAssertEqual(panel.frame, halted)
    }

    func testNavigateIsFreeRoamOnly() {
        let app = launch("-forget", "-focus", "Sun", "-dist", "70")
        XCTAssertTrue(app.buttons["Roam"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Navigate"].exists)
        app.buttons["Roam"].tap()
        XCTAssertTrue(app.buttons["Navigate"].waitForExistence(timeout: 5))
        XCTAssertTrue(lever(app).waitForExistence(timeout: 5)) // and the panel opens again on coming back
    }

    func testTheLeverAloneMovesTheEyeTheWayItFaces() {
        let app = launch("-forget", "-debug", "-pose", "0,0,-20,0,0")
        lever(app).adjust(toNormalizedSliderPosition: 1)
        XCTAssertEqual(lever(app).value as? String, "40 light years per second")
        XCTAssertTrue(app.buttons["Stop here"].waitForExistence(timeout: 5)) // moving, though there is no trip
        sleep(1)
        let going = pose(app)
        XCTAssertGreaterThan(going[2], -19, "\(going)") // toward the Sun, which it faces
        XCTAssertEqual(going[0], 0, accuracy: 1e-9)
        lever(app).adjust(toNormalizedSliderPosition: 0.5) // center zero
        XCTAssertEqual(lever(app).value as? String, "Stopped")
        XCTAssertTrue(app.buttons["Stop here"].waitForNonExistence(timeout: 5))
        let stopped = pose(app)
        sleep(1)
        XCTAssertEqual(pose(app), stopped)
    }

    func testBelowCenterTheLeverBacksUpAndStopHereHaltsWithNothingToResume() {
        let app = launch("-forget", "-debug", "-pose", "0,0,-20,0,0")
        lever(app).adjust(toNormalizedSliderPosition: 0) // full backwards
        XCTAssertEqual(lever(app).value as? String, "40 light years per second, backwards")
        XCTAssertTrue(app.buttons["Stop here"].waitForExistence(timeout: 5))
        sleep(1)
        XCTAssertLessThan(pose(app)[2], -21, "\(pose(app))") // away from the Sun it faces
        app.buttons["Stop here"].tap()
        XCTAssertTrue(waitFor(lever(app), value: "Stopped")) // the lever slid back to center zero
        XCTAssertFalse(app.buttons["Resume trip"].exists) // no destination, nothing to resume or cancel
        XCTAssertFalse(app.buttons["Cancel trip"].exists)
        XCTAssertFalse(app.buttons["Stop here"].exists)
        let stopped = pose(app)
        sleep(1)
        XCTAssertEqual(pose(app), stopped)
    }

    func testFlyingToASavedPlaceStartsATripThere() {
        let app = trappistChosen()
        XCTAssertTrue(app.buttons["Stop here"].waitForExistence(timeout: 5))
        XCTAssertNotEqual(lever(app).value as? String, "Stopped")
        let start = pose(app)
        sleep(1)
        XCTAssertGreaterThan(moved(pose(app), start), 1e-4, "\(pose(app))")
    }

    func testStopHereHaltsAndOffersResumeAndCancel() {
        let app = trappistChosen()
        app.buttons["Stop here"].tap()
        XCTAssertTrue(app.buttons["Resume trip"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Cancel trip"].exists)
        XCTAssertFalse(app.buttons["Stop here"].exists)
        XCTAssertTrue(waitFor(lever(app), value: "Stopped")) // the lever slid to center zero
        sleep(1)
        let stopped = pose(app)
        sleep(1)
        XCTAssertEqual(moved(pose(app), stopped), 0)
        app.buttons["Resume trip"].tap()
        XCTAssertTrue(app.buttons["Stop here"].waitForExistence(timeout: 5))
        XCTAssertNotEqual(lever(app).value as? String, "Stopped") // back at the speed it had
        sleep(1)
        XCTAssertGreaterThan(moved(pose(app), stopped), 1e-4)
        app.buttons["Stop here"].tap()
        app.buttons["Cancel trip"].tap()
        XCTAssertTrue(app.buttons["Resume trip"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Stop here"].exists)
        XCTAssertFalse(app.staticTexts["destination"].exists)
        let cancelled = pose(app)
        sleep(1)
        XCTAssertEqual(moved(pose(app), cancelled), 0) // free roam, right where it stopped
    }

    func testMovingTheLeverAfterStoppingCancelsTheTrip() {
        let app = trappistChosen()
        app.buttons["Stop here"].tap()
        XCTAssertTrue(app.buttons["Resume trip"].waitForExistence(timeout: 5))
        lever(app).adjust(toNormalizedSliderPosition: 0.65)
        XCTAssertTrue(app.buttons["Resume trip"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Stop here"].exists) // cruising now, and Stop here shows whenever you move
        XCTAssertFalse(app.staticTexts["destination"].exists)
        XCTAssertNotEqual(lever(app).value as? String, "Stopped") // and the lever moves the eye the way it faces
    }

    func testATripArrivesInTheLockedViewOfTheSavedStar() {
        let app = trappistChosen()
        lever(app).adjust(toNormalizedSliderPosition: 1) // 41 light years at 40 a second, then slowing to arrive
        let viewing = app.buttons["viewing"]
        XCTAssertTrue(viewing.waitForExistence(timeout: 20))
        XCTAssertEqual(viewing.label, "TRAPPIST-1")
        XCTAssertTrue(app.buttons["Roam"].exists)
        XCTAssertFalse(app.buttons["Navigate"].exists)
        sleep(UInt32(flight))
        XCTAssertEqual(heart(app).value as? String, "saved")
        tapCentre(app) // it ends circling the star at the saved view, close enough to open it
        XCTAssertTrue(trappistFacts(app).waitForExistence(timeout: 5))
    }

    func testTheMenuFoldsAwayAndComesBack() {
        let app = launch()
        let hide = app.buttons["Hide menu"], show = app.buttons["Show menu"]
        XCTAssertTrue(hide.waitForExistence(timeout: 5))
        hide.tap()
        XCTAssertTrue(app.buttons["Search"].waitForNonExistence(timeout: 5))
        show.tap() // leave it as it was found; the choice persists on the device
        XCTAssertTrue(app.buttons["Search"].waitForExistence(timeout: 5))
    }

    // MARK: Preferences

    func testPreferencesHasARealismSwitchThatFlipsAndFlipsBack() {
        let app = launch()
        XCTAssertTrue(app.buttons["Preferences"].waitForExistence(timeout: 5))
        app.buttons["Preferences"].tap() // the gear
        let realism = app.switches["Realism"]
        XCTAssertTrue(scroll(app, to: realism))
        let was = realism.value as? String
        flip(realism)
        XCTAssertTrue(waitFor(realism, value: was == "1" ? "0" : "1"))
        flip(realism) // leave it as it was found; the setting persists on the device
        XCTAssertTrue(waitFor(realism, value: was ?? "0"))
        app.buttons["Done"].tap()
        XCTAssertTrue(realism.waitForNonExistence(timeout: 5))
    }

    /// The Cockpit HUD and Center cross switches decide what marks the middle of free roam: the cross, the HUD's
    /// flight path marker while the HUD is on, or nothing with the cross off. `-debug` shows the mark.
    func testTheCockpitHUDSwitchAndTheCenterCrossDecideTheCenterMark() {
        var app = launch("-forget", "-debug", "-head", "TRAPPIST-1") // a destination, so the travel readout shows
        XCTAssertTrue(app.staticTexts["destination"].waitForExistence(timeout: 5))
        let mark = { app.descendants(matching: .any)["center-mark"] }
        let hud = { app.buttons["cockpit-hud"] }, cross = { app.switches["Center cross"] }
        let setHUD = { (on: Bool) in
            if hud().isSelected != on { hud().tap() }
            XCTAssertEqual(hud().isSelected, on)
        }
        let setCross = { (value: String) in
            app.buttons["Preferences"].tap()
            XCTAssertTrue(self.scroll(app, to: cross()))
            if cross().value as? String != value { cross().switches.firstMatch.press(forDuration: 0.1) } // the knob: the row's middle is its label
            XCTAssertTrue(self.waitFor(cross(), value: value))
            app.buttons["Done"].tap()
        }
        XCTAssertTrue(hud().waitForExistence(timeout: 5))
        let was = hud().isSelected // persists; put it back
        // Cockpit HUD, Center cross, and what marks the middle with a trip under way.
        for (on, drawn, shown) in [(false, "1", "cross"), (false, "0", nil), (true, "1", "flight path"), (true, "0", nil)] {
            setCross(drawn)
            setHUD(on)
            if let shown {
                XCTAssertTrue(mark().waitForExistence(timeout: 5), "HUD \(on), cross \(drawn)")
                XCTAssertEqual(mark().label, shown, "HUD \(on), cross \(drawn)")
            } else {
                XCTAssertTrue(mark().waitForNonExistence(timeout: 5), "HUD \(on), cross \(drawn)")
            }
        }
        setCross("1")
        // The HUD shows floating idle too, with no travel readout.
        app.terminate()
        app = launch("-forget", "-debug")
        XCTAssertTrue(hud().waitForExistence(timeout: 5))
        setHUD(true)
        XCTAssertEqual(mark().label, "flight path")
        XCTAssertFalse(app.staticTexts["destination"].exists)
        setHUD(false)
        XCTAssertEqual(mark().label, "cross")
        setHUD(was)
    }

    func testTheCockpitHUDKeepsAPhoneUprightInFreeRoamOnly() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "an iPad still turns")
        defer { XCUIDevice.shared.orientation = .portrait }
        for (arguments, upright) in [([String](), true), (["-focus", "TRAPPIST-1"], false)] {
            XCUIDevice.shared.orientation = .portrait
            let app = XCUIApplication()
            app.launchArguments = ["-forget", "-cockpit", "YES"] + (upright ? ["-dist", "70"] : arguments)
            app.launch()
            XCTAssertTrue(app.buttons["Search"].waitForExistence(timeout: 5))
            XCUIDevice.shared.orientation = .landscapeLeft
            sleep(2) // long enough to turn, or not to
            let frame = app.windows.firstMatch.frame
            XCTAssertEqual(frame.width < frame.height, upright, "\(arguments)")
        }
    }

    /// A heading that is not a number once crashed the cockpit's heading tape (Sentry OTHER-SUNS-IOS-3).
    func testAHeadingThatIsNotANumberDoesNotCrashTheCockpit() {
        let app = launch("-forget", "-cockpit", "YES", "-pose", "0,0,0,nan,0")
        sleep(2) // long enough to draw the cockpit
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(app.buttons["cockpit-hud"].exists)
    }

    /// A pinch that turned too little to be a twist used to leave every later drag and pinch dead.
    func testTheSkyStillTurnsAndZoomsAfterAPinchThatNeverTwists() {
        for galaxy in ["Andromeda", "M32", "M110"] {
            let app = launch("-focus", galaxy, "-forget", "-debug")
            sleep(UInt32(flight))
            let ruler = app.staticTexts["ruler"], start = ruler.label
            // The readout is wide, in open sky and lets touches through, so both fingers land on the sky and stay level.
            // XCUITest's outward pinch starts with the fingers together, which reads as a twist.
            app.staticTexts["pose"].pinch(withScale: 0.7, velocity: -1)
            let pinched = ruler.label, before = pose(app)
            XCTAssertNotEqual(pinched, start, galaxy)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3))
                .press(forDuration: 0, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.45)))
            XCTAssertGreaterThan(abs(pose(app)[4] - before[4]), 10, galaxy) // pitch, which drift leaves alone
            app.pinch(withScale: 2, velocity: 2)
            XCTAssertNotEqual(ruler.label, pinched, galaxy)
        }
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

    // MARK: First launch

    private func firstLaunch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-forget", "-welcome", "-debug"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Pick your sky"].waitForExistence(timeout: 20))
        return app
    }

    func testAFirstLaunchPicksASkyThenTheGuideWalksThroughToFreeRoam() {
        let app = firstLaunch()
        XCTAssertFalse(app.buttons["Search"].exists, "nothing but the choice")
        XCTAssertTrue(app.buttons["Party"].isSelected)
        app.buttons["Calm"].tap()
        XCTAssertTrue(app.buttons["Calm"].isSelected)
        app.buttons["Use this sky"].tap()
        let card = app.descendants(matching: .any)["guide-card"].firstMatch
        for title in ["Look around", "Fly", "Go somewhere", "Speed up time", "Change your view", "Keep your favorites"] {
            XCTAssertTrue(card.waitForExistence(timeout: 5))
            XCTAssertTrue(card.label.hasPrefix(title), "\(card.label)")
            switch title {
            case "Fly": XCTAssertTrue(app.descendants(matching: .any)["navigate-panel"].firstMatch.exists)
            case "Speed up time": XCTAssertTrue(app.sliders["Speed of time"].waitForExistence(timeout: 3))
            case "Change your view": XCTAssertTrue(app.buttons["Reset view"].isHittable && app.buttons["Look around"].isHittable)
            case "Keep your favorites":
                let heart = app.buttons["Save Sun"].firstMatch
                XCTAssertTrue(heart.waitForExistence(timeout: 3), "the heart the card is about")
            default: break
            }
            app.buttons[title == "Keep your favorites" ? "Explore" : "Next"].tap()
        }
        XCTAssertTrue(card.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.descendants(matching: .any)["navigate-panel"].firstMatch.exists, "back in free roam")
        XCTAssertFalse(app.staticTexts["No problem!"].exists)
    }

    func testTheFirstLaunchPicksTheControlsTooAndShowsThemAtOnce() {
        let app = firstLaunch()
        let use = app.buttons["Use this sky"]
        XCTAssertTrue(app.buttons["Midnight"].isSelected)
        XCTAssertGreaterThan(colorfulness(use), 100)
        app.buttons["Mono"].tap()
        XCTAssertTrue(app.buttons["Mono"].isSelected && app.buttons["Party"].isSelected)
        XCTAssertLessThan(colorfulness(use), 40)
        app.buttons["Midnight"].tap()
    }

    func testTheGuideGoesBackACardAndToTheChoiceOfSky() {
        let app = firstLaunch()
        app.buttons["Calm"].tap()
        app.buttons["Use this sky"].tap()
        let card = app.descendants(matching: .any)["guide-card"].firstMatch
        for _ in 0..<5 { app.buttons["Next"].tap() }
        for title in ["Change your view", "Speed up time", "Go somewhere", "Fly", "Look around"] {
            app.buttons["Back"].tap()
            XCTAssertTrue(card.label.hasPrefix(title), "\(card.label)")
        }
        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons["Calm"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Calm"].isSelected, "the sky already chosen")
        app.buttons["Party"].tap()
        app.buttons["Use this sky"].tap()
        XCTAssertTrue(card.waitForExistence(timeout: 3))
        XCTAssertTrue(card.label.hasPrefix("Look around"))
    }

    func testSkippingTheGuideSaysWhereItIsUntilPutAway() {
        let app = firstLaunch()
        app.buttons["Use this sky"].tap()
        app.buttons["Skip this"].tap()
        let note = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'No problem!'")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Guide"].isHittable, "the menu has scrolled to it")
        app.buttons["Dismiss"].tap()
        XCTAssertTrue(note.waitForNonExistence(timeout: 3))
    }

    func testTheGuideFromTheMenuGoesBackToWhereYouWere() {
        let app = launch("-focus", "TRAPPIST-1", "-debug")
        XCTAssertTrue(app.buttons["viewing"].waitForExistence(timeout: 20))
        sleep(3)
        for _ in 0..<4 where !app.buttons["Guide"].isHittable { app.buttons["More menu items"].tap() }
        app.buttons["Guide"].tap()
        for _ in 0..<3 { app.buttons["Next"].tap() }
        app.buttons["Skip this"].tap()
        XCTAssertTrue(app.buttons["viewing"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["viewing"].label, "TRAPPIST-1")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'No problem!'")).firstMatch.exists)
    }

    func testAFarStarIsAskedAboutBeforeGoing() {
        let app = launch("-pose", "0,0,-3000,0,0") // thousands of light years out, the stars crowded in the middle
        let ask = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Go to '")).firstMatch
        XCTAssertTrue(app.descendants(matching: .any)["navigate-panel"].firstMatch.waitForExistence(timeout: 20))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
        XCTAssertTrue(ask.waitForExistence(timeout: 5))
        app.buttons["Dismiss"].tap()
        XCTAssertTrue(ask.waitForNonExistence(timeout: 3))
        XCTAssertFalse(app.buttons["viewing"].exists, "stayed put")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
        XCTAssertTrue(ask.waitForExistence(timeout: 5))
        app.buttons["Go"].tap()
        XCTAssertTrue(app.buttons["viewing"].waitForExistence(timeout: 5))
    }

    func testTheFirstLaunchFitsASidewaysPhone() {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = firstLaunch()
        XCTAssertTrue(app.staticTexts["Pick your sky"].isHittable)
        app.buttons["Use this sky"].tap()
        for card in 0..<6 {
            let on = app.buttons[card == 5 ? "Explore" : "Next"]
            XCTAssertTrue(on.waitForExistence(timeout: 5) && on.isHittable, "card \(card + 1)")
            XCTAssertTrue(app.frame.contains(on.frame))
            on.tap()
        }
    }

    func testTheWelcomeLinkShowsTheFirstLaunchAgain() {
        let app = launch("-focus", "TRAPPIST-1")
        XCTAssertTrue(app.buttons["viewing"].waitForExistence(timeout: 20))
        app.open(URL(string: "othersuns://welcome")!)
        XCTAssertTrue(app.staticTexts["Pick your sky"].waitForExistence(timeout: 20))
    }
}
