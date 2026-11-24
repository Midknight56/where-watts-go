import XCTest

/// Home's meter card: one copper wire runs from the meter ring down past each thing to Unexplained, with no gap.
@MainActor
final class WireTests: WattsWalk {
  func testOneWireFromTheMeterToUnexplained() {
    let app = launch("S03.bill", "-wireProbe")
    let trunk = app.descendants(matching: .any)["wire.trunk"]
    let meter = app.descendants(matching: .any)["wire.meter"]
    let unexplained = app.staticTexts["Unexplained"]
    XCTAssertTrue(trunk.waitForExistence(timeout: 4), "the wire is one line")
    XCTAssertTrue(meter.exists)
    XCTAssertTrue(unexplained.exists)
    XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "wire.trunk").count, 1)
    XCTAssertLessThanOrEqual(trunk.frame.minY, meter.frame.maxY + 1, "the wire starts at the meter ring")
    XCTAssertGreaterThanOrEqual(trunk.frame.minY, meter.frame.midY - 1)
    XCTAssertGreaterThanOrEqual(trunk.frame.maxY, unexplained.frame.midY - 1, "the wire reaches Unexplained")
    XCTAssertLessThanOrEqual(trunk.frame.maxY, unexplained.frame.maxY)
    XCTAssertEqual(trunk.frame.midX, meter.frame.midX, accuracy: 1, "the wire runs straight down from the ring")
  }
}
