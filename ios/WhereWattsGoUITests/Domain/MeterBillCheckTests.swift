import XCTest

@MainActor
final class MeterBillCheckTests: WattsWalk {
  func testTheLatestBillIsChecked() throws {
    let app = launch("S10.estimated")
    see(app, "S10.title")
    try attachWindowScreenshot("Meter log with saved bills", of: app, to: self)
    let buttons = app.buttons.matching(identifier: "S10.bill-check")
    XCTAssertTrue(buttons.firstMatch.waitForExistence(timeout: 4), "Bill check is offered after a bill is saved")
    XCTAssertEqual(buttons.count, 1)
    XCTAssertEqual(buttons.firstMatch.label, "Bill check")
    press(app, "S10.bill-check")
    see(app, "bill_estimated")
    try attachWindowScreenshot("Bill check for the latest bill", of: app, to: self)
  }

  func testNoBillNoButton() throws {
    let app = launch("S10")
    see(app, "S10.title")
    try attachWindowScreenshot("Meter log before a bill is saved", of: app, to: self)
    XCTAssertFalse(app.buttons["S10.bill-check"].exists)
  }
}
