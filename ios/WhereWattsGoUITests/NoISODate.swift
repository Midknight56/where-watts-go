import XCTest

@MainActor
func checkScreenDates(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
  // Labels include rendered copy and button text. The editable value and placeholder
  // belong to the input control and may contain a date in the entry format.
  let rawDate = NSPredicate(format: "label MATCHES %@", #"(?s).*[0-9]{4}-[0-9]{2}-[0-9]{2}.*"#)
  let matches = app.descendants(matching: .any).matching(rawDate).allElementsBoundByIndex
  XCTAssertTrue(matches.isEmpty, "ISO date in screen text: \(matches.map(\.label))", file: file, line: line)
}
