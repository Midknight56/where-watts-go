import XCTest

/// The device model can turn ready after the first screen is drawn (offline, the phone's first check still running).
/// Each read screen must redraw then: on the iPhone 16 Plus, offline Hours never showed its line box in 20 s.
/// `-modelLate` makes the scripted model ready 2 s after launch.
@MainActor
final class LateModelTests: XCTestCase {
  override func setUp() { continueAfterFailure = false }

  private func launch(_ screen: String) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-offline", "-modelLate", "-AppleLocale", "en_US", "-watts", screen]
    app.launch()
    return app
  }

  func testHoursShowsTheLineBoxOnceTheModelIsReady() {
    let app = launch("S06")
    XCTAssertTrue(app.textFields["S06.line"].waitForExistence(timeout: 10) || app.textViews["S06.line"].exists,
                  "no hours line box after the model turned ready")
  }

  func testBillsOffersPasteOnceTheModelIsReady() {
    let app = launch("S07")
    XCTAssertTrue(app.buttons["S07.paste"].waitForExistence(timeout: 10), "no Paste after the model turned ready")
    XCTAssertFalse(app.staticTexts["no_model_bill"].exists, "the no model words stay")
  }

  func testAddThingDropsTheNoModelWordsOnceTheModelIsReady() {
    let app = launch("S04")
    let words = app.staticTexts.matching(NSPredicate(format: "identifier IN %@", ["label_no_model", "label_type_only"])).firstMatch
    XCTAssertTrue(words.waitForNonExistence(timeout: 10), "the no model words stay after the model turned ready")
  }
}
