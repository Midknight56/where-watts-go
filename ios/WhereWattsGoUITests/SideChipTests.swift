import XCTest

@MainActor
final class SideChipTests: WattsWalk {
  func testLabelTextShowsDeviceChip() {
    let app = launch("S04", "-offline")
    press(app, "S04.type")
    assertNoChip(app)
    enter(app, "S04.label", "A/C 1,350 W")
    press(app, "S04.read")
    let watts = app.textFields["S04.watts"]
    expectValue(watts, "1350")
    expectChip(app, "On this device", after: "reading the label text")
  }

  func testLabelPhotoShowsCloudChip() {
    let app = launch("S04.photo")
    sendPhoto(app, button: "S04.photo")
    let label = app.textViews["S04.label"]
    expectValue(label, "A/C 1,350 W")
    expectChip(app, "In the cloud", after: "reading the label photo")
  }

  func testBillShowsDeviceChip() {
    let app = launch("S07")
    press(app, "S07.paste")
    assertNoChip(app)
    enter(app, "S07.text", "2026-10-01 to 2026-10-31; 400 kWh; Total 150.00")
    press(app, "S07.read")
    expectValue(app.textFields["S07.energy"], "400")
    expectChip(app, "On this device", after: "reading the bill")
  }

  func testHoursShowDeviceChip() {
    let app = launch("S06", "-offline")
    assertNoChip(app)
    enter(app, "S06.line", "A/C for 8 hours")
    press(app, "S06.read")
    XCTAssertTrue(app.buttons["S06.confirm.0"].waitForExistence(timeout: 5))
    expectChip(app, "On this device", after: "reading the hours")
  }

  func testCutListShowsCloudChip() {
    let app = launch("S09.chip")
    see(app, "Run it 7 hours a day instead of 8 to save about 20.25 kWh and $8 a month.")
    assertNoChip(app)
    press(app, "S09.write")
    sendOnSheet(app)
    see(app, "Start with the A/C.")
    see(app, "Run it 7 hours a day instead of 8 to save about 20.25 kWh and $8 a month.")
    expectChip(app, "In the cloud", after: "writing the cut list")
  }

  func testMeterShowsCloudChipUntilReadingIsEdited() {
    let app = launch("S10.photo")
    sendPhoto(app, button: "S10.photo")
    expectValue(app.textFields["S10.value"], "1000")
    expectChip(app, "In the cloud", after: "reading the meter photo")
    enter(app, "S10.value", "1")
    XCTAssertTrue(app.staticTexts["In the cloud"].waitForNonExistence(timeout: 5))
  }

  func testNoteShowsCloudChip() {
    let app = launch("S12.ready.chip")
    see(app, "Please check my power bill")
    assertNoChip(app)
    press(app, "S12.write")
    sendOnSheet(app)
    expectChip(app, "In the cloud", after: "writing the provider note")
    see(app, "Please check my power bill")
    XCTAssertFalse(app.staticTexts["Please review this bill"].exists)
    let body = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@",
      "Could you please check the estimated reading on my bill?")).firstMatch
    XCTAssertTrue(body.exists)
    XCTAssertTrue(body.label.contains("My account is 12345. My bill is dated Oct 31, 2026."))
    XCTAssertTrue(body.label.contains("Oct 31 · 1000"))
    XCTAssertTrue(body.label.contains("Alex Lee"))
  }

  func testRateCardShowsCloudChip() {
    let app = launch("S13")
    press(app, "S13.add")
    enter(app, "S13.schedule", "Energy is 12 cents per kWh.")
    press(app, "S13.save")
    sendOnSheet(app)
    see(app, "Energy is 12 cents per kWh.")
    expectChip(app, "In the cloud", after: "reading the rate schedule")
  }

  private func sendPhoto(_ app: XCUIApplication, button: String) {
    press(app, button)
    let tick = app.switches["up.image_tick"]
    XCTAssertTrue(tick.waitForExistence(timeout: 5))
    tick.switches.firstMatch.tap()
    sendOnSheet(app)
  }

  private func expectChip(_ app: XCUIApplication, _ word: String, after action: String,
                          file: StaticString = #filePath, line: UInt = #line) {
    let chip = app.staticTexts.matching(NSPredicate(format: "identifier == 'source.chip' AND label == %@", word)).firstMatch
    let found = chip.waitForExistence(timeout: 5)
    // With PICS set (the picture runs), each read's screen is saved, chip or not, so before and after can be compared.
    if let dir = ProcessInfo.processInfo.environment["PICS"], !dir.isEmpty {
      try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appending(path: "\(name.split(separator: " ").last?.dropLast() ?? "chip").png"))
    }
    XCTAssertTrue(found, "Expected ‘\(word)’ after \(action)", file: file, line: line)
  }

  private func expectValue(_ element: XCUIElement, _ value: String,
                           file: StaticString = #filePath, line: UInt = #line) {
    let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
    XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed, value, file: file, line: line)
  }

  private func assertNoChip(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
    for word in ["On this device", "In the cloud", "Source not reported"] {
      XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "identifier == 'source.chip' AND label == %@", word)).firstMatch.exists,
                     word, file: file, line: line)
    }
  }
}
