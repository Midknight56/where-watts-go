import UIKit
import XCTest

@MainActor
final class IPadTopScreenTests: XCTestCase {
  func testHome() throws {
    let app = try launch("-screen", "S3")
    try checkTab("Home", title: "S03.title", in: app)
  }

  func testBills() throws {
    let app = try launch()
    app.buttons["tab.bills"].tap()
    try checkTab("Bills", title: "S07.title", in: app)
  }

  func testMeter() throws {
    let app = try launch()
    app.buttons["tab.meter"].tap()
    try checkTab("Meter", title: "S10.title", in: app)
  }

  func testMore() throws {
    let app = try launch("-screen", "S19")
    try checkTab("More", title: "more.title", in: app)
  }

  func testLedgerSheet() throws {
    let app = try launch("-screen", "S22")
    try checkScreen("Ledger", elements: [app.buttons["Back"]], in: app)
  }

  func testSyncSheet() throws {
    let app = try launch("-screen", "S19")
    let sync = app.buttons["Sync my data"]
    XCTAssertTrue(sync.waitForExistence(timeout: 5))
    if !sync.isHittable { app.scrollViews["more.scroll"].swipeUp() }
    sync.tap()
    try checkScreen("Sync my data", elements: [app.buttons["Cancel"]], in: app)
  }

  private func launch(_ flags: String...) throws -> XCUIApplication {
    #if targetEnvironment(simulator)
    // The app uses the phone idiom in compatibility mode on iPad.
    let isPad = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"]?.hasPrefix("iPad") == true
      || UIDevice.current.userInterfaceIdiom == .pad
    #else
    let isPad = UIDevice.current.userInterfaceIdiom == .pad
    #endif
    try XCTSkipUnless(isPad, "Window controls are tested on iPad.")
    continueAfterFailure = false

    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-offline", "-seed", "-AppleLanguages", "(en)"] + flags
    app.launch()
    return app
  }

  private func checkTab(_ screen: String, title: String, in app: XCUIApplication) throws {
    try checkScreen(screen, elements: [app.staticTexts["bar.title"], app.staticTexts[title]], in: app)
  }

  private func checkScreen(_ screen: String, elements: [XCUIElement], in app: XCUIApplication) throws {
    for element in elements {
      XCTAssertTrue(element.waitForExistence(timeout: 5), "\(screen): missing \(element).")
    }
    let window = app.windows.firstMatch
    XCTAssertTrue(window.exists)
    let windowFrame = window.frame
    XCTAssertFalse(windowFrame.isEmpty)
    try attachWindowScreenshot(screen, of: app, to: self)
    let controls = CGRect(x: windowFrame.minX, y: windowFrame.minY, width: 72, height: 84)
    let overlaps = elements.compactMap { element -> String? in
      let frame = element.frame
      XCTAssertFalse(frame.isEmpty, "\(screen): empty frame for \(element.identifier).")
      XCTAssertTrue(windowFrame.contains(frame), "\(screen): \(element.identifier) frame \(frame) is outside \(windowFrame).")
      return frame.intersects(controls) ? "\(element.identifier) frame \(frame)" : nil
    }
    XCTAssertTrue(overlaps.isEmpty, "\(screen): \(overlaps.joined(separator: ", ")) overlaps window controls \(controls).")
  }
}
