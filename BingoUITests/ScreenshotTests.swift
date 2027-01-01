import XCTest

/// Walks the main screens with the made-up demo family and saves screenshots
/// (for App Store listings and design review). Run with the Screenshots scheme.
final class ScreenshotTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    func testLight() { walk(appearance: "light") }
    func testDark() { walk(appearance: "dark") }

    private func walk(appearance: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-appearance", appearance]
        app.launch()
        pause()
        snap("\(appearance)-1-home")

        app.swipeUp()
        pause()
        snap("\(appearance)-2-home-scrolled")
        app.swipeUp()
        app.swipeUp()
        pause()
        snap("\(appearance)-2b-home-bottom")

        app.tabBars.buttons["My Card"].tap()
        pause()
        snap("\(appearance)-3-card")

        let square = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Run a 5K'")).firstMatch
        if square.waitForExistence(timeout: 3) {
            square.tap()
            pause()
            snap("\(appearance)-4-goal")
            addProgress(app, appearance)
            let done = app.navigationBars.buttons["Done"]
            if done.exists { done.tap() } else { app.swipeDown(velocity: .fast) }
            pause()
        }

        app.tabBars.buttons["Family"].tap()
        pause()
        snap("\(appearance)-5-family")

        app.tabBars.buttons["Settings"].tap()
        pause()
        snap("\(appearance)-6-settings")
    }

    /// Opens Add progress from a goal. The simulator has no camera, so Take photo
    /// shows the "not available" alert there.
    private func addProgress(_ app: XCUIApplication, _ appearance: String) {
        let add = app.buttons["Add progress or photos"]
        for _ in 0..<4 where !add.isHittable { app.swipeUp() }
        guard add.isHittable else { return XCTFail("No Add progress button") }
        add.tap()
        pause()
        snap("\(appearance)-4b-add-progress")
        XCTAssertTrue(app.buttons["Choose from library"].exists)
        app.buttons["Take photo"].tap()
        let ok = app.alerts.buttons["OK"]
        XCTAssertTrue(ok.waitForExistence(timeout: 5))
        if ok.exists { ok.tap() }
        app.navigationBars.buttons["Cancel"].firstMatch.tap()
        pause()
    }

    private func pause() { Thread.sleep(forTimeInterval: 1.5) }

    private func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
