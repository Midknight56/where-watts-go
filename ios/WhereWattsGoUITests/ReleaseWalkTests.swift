import XCTest

@MainActor
final class ReleaseWalkTests: XCTestCase {
  func testTourSetupHomeAndMore() throws {
    let app = XCUIApplication()
    continueAfterFailure = false
    app.launch()

    // Reset data when running the walk on an existing simulator install.
    let more = app.buttons["tab.more"]
    if more.exists {
      more.tap()
      app.buttons["Delete my data"].tap()
      let next = app.alerts.buttons["Next"]
      XCTAssertTrue(next.waitForExistence(timeout: 5))
      next.tap()
      let delete = app.alerts.buttons["Delete"]
      XCTAssertTrue(delete.waitForExistence(timeout: 5))
      delete.tap()
    }

    let skip = app.buttons["Skip"]
    if skip.waitForExistence(timeout: 5) { skip.tap() }

    let name = app.textFields["setup.name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    name.tap()
    name.typeText("Walkthrough studio")

    let start = app.buttons["setup.start"]
    if !start.isHittable { app.swipeUp() }
    start.tap()
    XCTAssertTrue(app.staticTexts["Walkthrough studio"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["tab.home"].exists)

    more.tap()
    XCTAssertTrue(app.staticTexts["more.title"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Link Google"].exists)
  }
}
