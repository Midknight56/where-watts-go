import XCTest

@MainActor
final class ReleaseWalkTests: XCTestCase {
  func testTourSetupHomeAndMore() throws {
    let app = XCUIApplication()
    continueAfterFailure = false
    // A fresh data folder each run, so the walk starts at the tour on a used simulator too.
    app.launchArguments = ["-fresh"]
    app.launch()
    checkScreenDates(app)
    let more = app.buttons["tab.more"]

    let skip = app.buttons["Skip"]
    if skip.waitForExistence(timeout: 5) { skip.tap() }

    let name = app.textFields["setup.name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    checkScreenDates(app)
    type("Walkthrough studio", into: name)

    let start = app.buttons["setup.start"]
    if !start.isHittable { app.swipeUp() }
    start.tap()
    XCTAssertTrue(app.staticTexts["Walkthrough studio"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["tab.home"].exists)
    checkScreenDates(app)

    // A reinstall keeps the keychain, not the app's files: the last install's sign in must not raise a sync clash over
    // this new setup (there is no account version to take).
    XCTAssertFalse(app.descendants(matching: .any)["conflict.sheet"].firstMatch.waitForExistence(timeout: 15), "a sync clash sheet after a fresh setup")

    more.tap()
    XCTAssertTrue(app.staticTexts["more.title"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Link Google"].exists)

    // Link Google opens Google's sign in. A build with no return address for it stops the app right here.
    app.buttons["Link Google"].tap()
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let cancel = springboard.buttons["Cancel"]
    if cancel.waitForExistence(timeout: 5) { cancel.tap() }
    sleep(1)
    XCTAssertNotEqual(app.state, .notRunning, "the app stopped at Link Google")
    XCTAssertTrue(app.buttons["tab.more"].waitForExistence(timeout: 5))
    checkScreenDates(app)
  }

  /// Types only once the field holds the keyboard, then reads the field back and tries once more if the text did not
  /// land (a busy simulator can drop keys typed too early).
  private func type(_ text: String, into field: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
    for _ in 0..<2 {
      field.tap()
      let focused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: field)
      guard XCTWaiter().wait(for: [focused], timeout: 5) == .completed else { continue }
      let before = field.value as? String ?? ""
      if !before.isEmpty, before != field.placeholderValue {
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: before.count))
      }
      field.typeText(text)
      if (field.value as? String)?.contains(text) == true { return }
    }
    XCTFail("typed \"\(text)\" but the field reads \"\(field.value as? String ?? "")\"", file: file, line: line)
  }
}
