import XCTest

/// Bill check pins its next steps under the page, as Open note is pinned on an estimated bill.
@MainActor
final class BillCheckBarTests: WattsWalk {
  func testSplitAndEditArePinnedWhenTheMeterWasRead() {
    let app = launch("S11.read")
    see(app, "bill_read")
    let scroll = app.scrollViews.firstMatch
    for id in ["S11.split", "S11.edit"] {
      let button = app.buttons[id]
      XCTAssertTrue(button.waitForExistence(timeout: 4), id)
      XCTAssertGreaterThanOrEqual(button.frame.minY, scroll.frame.maxY - 1, "\(id) sits in the pinned bar")
      XCTAssertTrue(button.isHittable, id)
    }
    XCTAssertEqual(app.buttons["S11.split"].frame.midY, app.buttons["S11.edit"].frame.midY, accuracy: 1, "side by side")
    XCTAssertFalse(app.buttons["S11.note"].exists)
  }

  func testOpenNoteStaysPinnedOnAnEstimatedBill() {
    let app = launch("S11.estimated")
    see(app, "bill_estimated")
    let note = app.buttons["S11.note"]
    XCTAssertTrue(note.waitForExistence(timeout: 4))
    XCTAssertGreaterThanOrEqual(note.frame.minY, app.scrollViews.firstMatch.frame.maxY - 1)
    XCTAssertTrue(app.buttons["S11.split"].exists)
    XCTAssertTrue(app.buttons["S11.edit"].exists)
  }
}
