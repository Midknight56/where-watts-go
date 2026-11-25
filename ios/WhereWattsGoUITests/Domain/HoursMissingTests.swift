import XCTest

/// "All day" is 24 hours whatever the model read, and a thing the line names that got no hours ("fan all night") is
/// shown and asked for until its slider moves, never silently left out (shared/fixtures/logic/hours_all_day.json).
@MainActor
final class HoursMissingTests: WattsWalk {
  private let asked = "No hours read. Set them below."

  private func read(_ line: String) -> XCUIApplication {
    let app = launch("S06.missing", "-offline")
    enter(app, "S06.line", line)
    press(app, "S06.read")
    XCTAssertTrue(app.buttons["S06.confirm.0"].waitForExistence(timeout: 5), "no hours read from \(line)")
    return app
  }

  func testANamedThingWithNoHoursIsAskedUntilItsSliderMoves() {
    let app = read("Fan all night, A/C 8 hours")
    if let d = ProcessInfo.processInfo.environment["PICS"], !d.isEmpty { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: d).appending(path: "hours.png")) }
    XCTAssertTrue(app.staticTexts[asked].waitForExistence(timeout: 4))
    XCTAssertTrue(app.staticTexts["S06.unread.Fan"].exists)
    picture("S06-hours-missing")
    let slider = app.sliders["S06.slider.thing-fan"]
    reveal(app, slider)
    slider.adjust(toNormalizedSliderPosition: 0.5)
    XCTAssertTrue(app.staticTexts[asked].waitForNonExistence(timeout: 4), "the ask stays after the Fan slider moved")
  }

  func testNothingIsAskedWhenEveryNamedThingHasHours() {
    let app = read("A/C 8 hours")
    XCTAssertFalse(app.staticTexts[asked].exists)
  }

  func testAllDayIsTwentyFourHoursWhateverTheModelRead() {
    let app = read("A/C runs all day")
    XCTAssertTrue(app.staticTexts["24 h"].waitForExistence(timeout: 4), "the model's 8 h was kept for all day")
  }
}
