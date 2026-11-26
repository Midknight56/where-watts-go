import XCTest
import Vision

@MainActor
class WattsWalk: XCTestCase {
  private var currentApp: XCUIApplication?

  func launch(_ state: String, _ flags: String...) -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-AppleLocale", "en_US", "-watts", state] + flags
    if let position = flags.firstIndex(of: "-wattsTypical"), flags.indices.contains(position + 1),
       let data = FileManager.default.contents(atPath: flags[position + 1]) {
      app.launchEnvironment["WATTS_TEST_TYPICAL"] = data.base64EncodedString()
    }
    // The largest text walk: TEST_RUNNER_LARGEST_TEXT=1 on xcodebuild.
    if ProcessInfo.processInfo.environment["LARGEST_TEXT"] == "1" {
      app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    }
    app.launch()
    currentApp = app
    checkScreenDates(app)
    return app
  }

  func see(_ app: XCUIApplication, _ id: String, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(app.staticTexts[id].waitForExistence(timeout: 4), id, file: file, line: line)
    checkScreenDates(app, file: file, line: line)
  }

  /// The send sheet shows before a feature's first cloud send (and before a schedule is queued): press Send on it.
  func sendOnSheet(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
    let send = app.buttons["up.send"]
    XCTAssertTrue(send.waitForExistence(timeout: 4), "up.send", file: file, line: line)
    send.tap()
  }

  func press(_ app: XCUIApplication, _ id: String, file: StaticString = #filePath, line: UInt = #line) {
    let button = app.buttons[id].firstMatch
    XCTAssertTrue(button.waitForExistence(timeout: 4), id, file: file, line: line)
    for _ in 0..<4 where !button.isHittable {
      app.swipeUp()
    }
    checkScreenDates(app, file: file, line: line)
    button.tap()
  }

  func enter(_ app: XCUIApplication, _ id: String, _ value: String, file: StaticString = #filePath, line: UInt = #line) {
    let field = app.descendants(matching: .any).matching(identifier: id).firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: 4), id, file: file, line: line)
    // Scroll as a person would: until the field is on screen and clear of an open keyboard.
    for _ in 0..<4 where !field.isHittable || underKeyboard(app, field) {
      app.swipeUp()
    }
    checkScreenDates(app, file: file, line: line)
    field.tap()
    field.typeText(value)
  }

  /// Small drags toward the element until it shows whole in the list area. A long list loads lazily, so a big swipe
  /// can carry the element past the top and unload it.
  func reveal(_ app: XCUIApplication, _ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
    let area = app.scrollViews.firstMatch
    for _ in 0..<20 where element.exists && !area.frame.contains(element.frame) {
      let down = element.frame.minY < area.frame.minY
      let from = area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.4 : 0.6))
      // A slow drag held at the end leaves no glide, so the list stops where the finger stops.
      from.press(forDuration: 0.05, thenDragTo: area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.6 : 0.4)),
                 withVelocity: .slow, thenHoldForDuration: 0.3)
    }
    XCTAssertTrue(element.isHittable, element.identifier, file: file, line: line)
  }

  private func underKeyboard(_ app: XCUIApplication, _ field: XCUIElement) -> Bool {
    let keyboard = app.keyboards.firstMatch
    return keyboard.exists && field.frame.maxY > keyboard.frame.minY
  }

  func picture(_ name: String) {
    if let currentApp { checkScreenDates(currentApp) }
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}

@MainActor
final class WattsScreensTests: WattsWalk {
  func testS02FirstRun() {
    let app = launch("S02")
    see(app, "S02.title")
    XCTAssertTrue(app.buttons["S02.currency"].exists)
    XCTAssertTrue(app.buttons["setup.start"].exists)
    picture("S02-first-run")
  }

  func testS03HomeWithoutAndWithBill() {
    let app = launch("S03")
    see(app, "home_no_bill")
    XCTAssertFalse(app.staticTexts["bill_share"].exists)
    picture("S03-no-bill")
    app.terminate()

    let billed = launch("S03.bill")
    see(billed, "The A/C is $61 of your $150.")
    see(billed, "estimate_notice")
    picture("S03-with-bill")
  }

  func testS04EmptyTableAndRefusedLabel() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("typical.json")
    try Data(#"{"rows":[]}"#.utf8).write(to: file)
    let app = launch("S04", "-modelMissing", "-wattsTypical", file.path)
    see(app, "S04.title")
    XCTAssertTrue(app.buttons["S04.type"].exists)
    XCTAssertFalse(app.buttons["S04.typical"].exists)
    picture("S04-type-only")
    app.terminate()

    let refused = launch("S04.refused")
    see(refused, "S04.title")
    press(refused, "S04.type")
    enter(refused, "S04.label", "Fan 60 W")
    press(refused, "S04.read")
    sendOnSheet(refused)
    see(refused, "label_value_refused")
    picture("S04-value-refused")
  }

  func testS04PhotoShowsOnTheSendSheetAndWaitsForTheTick() {
    let app = launch("S04.photo")
    see(app, "S04.title")
    // With cloud help and the real typical table, Add a thing offers all 3 ways, as on web and Android.
    XCTAssertTrue(app.buttons["S04.photo"].exists)
    XCTAssertTrue(app.buttons["S04.type"].exists)
    XCTAssertTrue(app.buttons["S04.typical"].exists)
    picture("S04-all-ways")
    press(app, "S04.photo")
    // The picture shows on the send sheet itself, and Send waits for the image tick.
    XCTAssertTrue(app.images["up.image"].waitForExistence(timeout: 4))
    let send = app.buttons["up.send"]
    XCTAssertFalse(send.isEnabled)
    picture("S04-photo-send")
    press(app, "Not now")
    XCTAssertTrue(app.textFields["S04.watts"].waitForExistence(timeout: 4))
    XCTAssertFalse((app.textViews["S04.label"].value as? String ?? "").contains("1,350"))
    checkScreenDates(app)
    app.terminate()

    let sent = launch("S04.photo")
    press(sent, "S04.photo")
    XCTAssertTrue(sent.images["up.image"].waitForExistence(timeout: 4))
    let tick = sent.switches["up.image_tick"]
    XCTAssertTrue(tick.waitForExistence(timeout: 4))
    tick.switches.firstMatch.tap()
    XCTAssertTrue(sent.buttons["up.send"].isEnabled)
    press(sent, "up.send")
    let label = sent.textViews["S04.label"]
    XCTAssertTrue(label.waitForExistence(timeout: 6))
    XCTAssertTrue((label.value as? String ?? "").contains("A/C 1,350 W"))
    picture("S04-photo-read")
  }

  func testS05LabelTypedAndTypicalValues() {
    let app = launch("S05.label")
    see(app, "source_label")
    see(app, "1,350 W")
    picture("S05-label-value")
    app.terminate()

    let typed = launch("S05.typed")
    see(typed, "source_typed")
    picture("S05-typed-value")
    typed.terminate()

    let typical = launch("S04", "-modelMissing")
    press(typical, "S04.typical")
    let grill = typical.buttons["S04.typical.barbecue_grill"]
    XCTAssertTrue(grill.waitForExistence(timeout: 4))
    XCTAssertTrue(grill.label.contains("Barbecue grill"))
    let sourceLinks = typical.buttons.matching(NSPredicate(format: "label == %@", "Source"))
    XCTAssertEqual(sourceLinks.count, 1)
    let topSource = typical.buttons["S04.source.main"]
    XCTAssertTrue(topSource.exists)
    // The Source link is its own row under the top line, at the line's leading edge, with a full tap frame.
    let topLine = typical.staticTexts["S04.source.header"]
    XCTAssertTrue(topLine.exists)
    XCTAssertEqual(topLine.label, "Typical values from the U.S. Department of Energy")
    XCTAssertEqual(topSource.frame.minX, topLine.frame.minX, accuracy: 1)
    XCTAssertGreaterThanOrEqual(topSource.frame.minY, topLine.frame.maxY - 1)
    XCTAssertGreaterThanOrEqual(topSource.frame.height.rounded(), 44)
    XCTAssertTrue(typical.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Typical values from the U.S. Department of Energy")).firstMatch.exists)
    picture("S05-typical-list")
    let cards = typical.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "S04.typical."))
    let viewport = typical.scrollViews.firstMatch.frame
    // Eight whole cards show at normal text.
    let largest = ProcessInfo.processInfo.environment["LARGEST_TEXT"] == "1"
    // At the largest text the header leaves a short list area: each card must still fit in it whole once scrolled to.
    if largest {
      let all = cards.allElementsBoundByIndex
      XCTAssertFalse(all.isEmpty)
      for card in all { XCTAssertLessThanOrEqual(card.frame.height, viewport.height, card.identifier) }
    }
    XCTAssertGreaterThanOrEqual(cards.allElementsBoundByIndex.filter {
      $0.isHittable && !$0.frame.isEmpty && viewport.contains($0.frame)
    }.count, largest ? 0 : 8)
    XCTAssertTrue(grill.label.contains("1350 W"))
    XCTAssertTrue(grill.label.contains("5 to 10 hours a month"))
    XCTAssertFalse(grill.label.contains("From"))
    picture("S04-typical-picker")

    let sourceURL = typical.descendants(matching: .any)["typical.citation.url"]
    topSource.tap()
    XCTAssertTrue(typical.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Standard Appliance Energy Consumption")).firstMatch.exists)
    see(typical, "Nov 22, 2026")
    XCTAssertEqual(sourceURL.label, "https://www1.eere.energy.gov/education/pdfs/efficiency_energyinhome.pdf")
    press(typical, "S04.source.back")

    reveal(typical, grill)
    let grillMiddle = grill.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    grillMiddle.tap()
    XCTAssertTrue(typical.textFields["S04.watts"].waitForExistence(timeout: 4))
    XCTAssertEqual(typical.textFields["S04.watts"].value as? String, "1350")
    typical.terminate()

    let tvApp = launch("S04", "-modelMissing")
    press(tvApp, "S04.typical")
    let tv = tvApp.buttons["S04.typical.television"]
    for _ in 0..<14 where !tv.isHittable {
      tvApp.swipeUp()
      checkScreenDates(tvApp)
    }
    XCTAssertTrue(tv.isHittable)
    XCTAssertTrue(tv.label.contains("5.8 hours a day"))
    XCTAssertEqual(tvApp.buttons.matching(NSPredicate(format: "label == %@", "Source")).count, 1)
    let fromLink = tvApp.buttons["S04.source.television"]
    XCTAssertTrue(fromLink.waitForExistence(timeout: 4))
    XCTAssertEqual(tvApp.buttons.matching(NSPredicate(format: "identifier == %@", "S04.source.television")).count, 1)
    XCTAssertTrue(fromLink.label.contains("Fraunhofer USA"))
    XCTAssertGreaterThanOrEqual(fromLink.frame.height, 44)
    // The source words start where the card name starts (the card's 12 pt inset), right under the hours line.
    XCTAssertEqual(fromLink.frame.minX, tv.frame.minX + 12, accuracy: 1)
    XCTAssertEqual(fromLink.frame.minY, tv.frame.maxY, accuracy: 1)
    let washer = tvApp.buttons["S04.typical.washer"]
    XCTAssertTrue(washer.exists)
    XCTAssertLessThan(tv.frame.height, washer.frame.height)
    picture("S04-typical-tv-source")
    fromLink.tap()
    see(tvApp, "81 W active mode; 5.8 hours/day per TV")
    see(tvApp, "Nov 22, 2026")
    XCTAssertTrue(tvApp.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Display Energy Use in Homes, Fraunhofer USA")).firstMatch.exists)
    let tvSourceURL = tvApp.descendants(matching: .any)["typical.citation.url"]
    XCTAssertEqual(tvSourceURL.label, "https://www.energy.gov/sites/default/files/2022-02/ssl-rd22_urban_display.pdf")
    press(tvApp, "S04.source.back")
    XCTAssertTrue(tvApp.buttons["S04.typical.television"].exists)
    XCTAssertFalse(tvApp.textFields["S04.watts"].exists)
    let grillAgain = tvApp.buttons["S04.typical.barbecue_grill"]
    // The list is long at the largest text: keep going back up until the grill shows.
    for _ in 0..<60 where !grillAgain.exists {
      tvApp.scrollViews.firstMatch.swipeDown()
      checkScreenDates(tvApp)
    }
    reveal(tvApp, grillAgain)
    press(tvApp, "S04.typical.barbecue_grill")
    press(tvApp, "S04.save")
    see(tvApp, "source_typical")
    XCTAssertEqual(tvApp.staticTexts["source_typical"].label, "Typical, not yours")
    see(tvApp, "Barbecue Grill 1350 5-10 7-14 $.70-$1.40")
    XCTAssertTrue(tvApp.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Standard Appliance Energy Consumption")).firstMatch.exists)
    see(tvApp, "Nov 22, 2026")
    XCTAssertEqual(sourceURL.label, "https://www1.eere.energy.gov/education/pdfs/efficiency_energyinhome.pdf")
    picture("S05-typical-value")
  }

  func testS06SlidersAndConfirmation() throws {
    let app = launch("S06", "-modelMissing")
    see(app, "hours_typed_fallback")
    XCTAssertTrue(app.sliders.firstMatch.exists)
    picture("S06-sliders")
    app.terminate()

    let model = launch("S06")
    see(model, "S06.title")
    enter(model, "S06.line", "A/C for 8 hours")
    press(model, "S06.read")
    sendOnSheet(model)
    let chip = model.buttons["S06.confirm.0"]
    XCTAssertTrue(chip.waitForExistence(timeout: 4))
    // A task screen has no tab bar. Scroll as a person would until the chip is clear of the screen's bottom edge.
    XCTAssertFalse(model.buttons["tab.home"].exists)
    let tabTop = model.windows.firstMatch.frame.maxY
    for _ in 0..<10 where chip.frame.maxY > tabTop {
      let area = model.scrollViews.firstMatch
      let start = area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
      start.press(forDuration: 0.05, thenDragTo: area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)))
    }
    let frame = chip.frame
    let screenWidth = model.frame.width
    checkScreenDates(model)
    try checkChip("Confirm", in: XCUIScreen.main.screenshot(), frame: frame, screenWidth: screenWidth)
    chip.tap()
    try checkChip("Done", in: XCUIScreen.main.screenshot(), frame: frame, screenWidth: screenWidth)
    XCTAssertEqual(chip.label, "Done")
    XCTAssertFalse(chip.isEnabled)
    picture("S06-confirmed-hours")
  }

  /// A typed name that is none of the things showed one button "Fridge 10 h", as if the app had chosen Fridge. The row
  /// now names what was typed, asks which thing it is, offers each thing by name and "None of these", which drops it.
  func testS06AnUnknownNameAsksWhichThingItIs() throws {
    let largest = ProcessInfo.processInfo.environment["LARGEST_TEXT"] == "1"
    for choice in ["thing-fridge", "none"] {
      let app = launch("S06.pick")
      see(app, "S06.title")
      enter(app, "S06.line", "desk fan for 10 hours")
      press(app, "S06.read")
      sendOnSheet(app)
      let head = app.staticTexts["S06.pick.0.head"]
      XCTAssertTrue(head.waitForExistence(timeout: 4))
      XCTAssertEqual(head.label, "desk fan, 10 h")
      XCTAssertEqual(app.staticTexts["S06.pick.0.ask"].label, "Which of your things is it?")
      let buttons = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "S06.pick.0."))
      XCTAssertEqual(buttons.allElementsBoundByIndex.map(\.label), ["A/C", "Fridge", "None of these"])
      if largest, choice == "none" {
        // Small drags until the row's header shows under the page header.
        let area = app.scrollViews.firstMatch
        for _ in 0..<12 where head.frame.minY < area.frame.minY || head.frame.minY > area.frame.midY {
          let down = head.frame.minY < area.frame.minY
          let start = area.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: down ? 0.3 : 0.6))
          start.press(forDuration: 0.05, thenDragTo: area.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: down ? 0.5 : 0.4)))
        }
        picture("S06-pick-largest-top")
      }
      for _ in 0..<6 where !app.buttons["S06.pick.0.none"].isHittable { app.swipeUp() }
      if choice == "none" {
        picture(largest ? "S06-pick-largest" : "S06-pick")
        app.buttons["S06.pick.0.none"].tap()
        XCTAssertTrue(head.waitForNonExistence(timeout: 4), "None of these drops the row")
      } else {
        app.buttons["S06.pick.0.\(choice)"].tap()
        let done = app.buttons["S06.confirm.0"]
        XCTAssertTrue(done.waitForExistence(timeout: 4))
        XCTAssertEqual(done.label, "Done")
        XCTAssertFalse(done.isEnabled)
        XCTAssertFalse(app.buttons["S06.pick.0.none"].exists, "the choice is made")
        picture(largest ? "S06-picked-largest" : "S06-picked")
      }
      app.terminate()
    }
  }

  /// At the largest text the watts sat inside a two line name ("Barbecue 1350 W", then "grill"): a name that wraps puts
  /// its watts under it, so no read line holds the first name word and the watts without the last.
  func testATypicalNameThatWrapsKeepsItsWattsUnderIt() throws {
    let app = launch("S04", "-modelMissing", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
    press(app, "S04.typical")
    let grill = app.buttons["S04.typical.barbecue_grill"]
    XCTAssertTrue(grill.waitForExistence(timeout: 4))
    // Small drags until the whole row shows: on a short phone a swipe left half of it under the screen's edge.
    let area = app.scrollViews.firstMatch
    for _ in 0..<12 where !grill.isHittable || grill.frame.maxY > area.frame.maxY || grill.frame.minY < area.frame.minY {
      let up = grill.frame.maxY > area.frame.maxY
      let start = area.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: up ? 0.6 : 0.3))
      start.press(forDuration: 0.05, thenDragTo: area.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: up ? 0.4 : 0.5)))
    }
    let shot = XCUIScreen.main.screenshot()
    let image = try XCTUnwrap(shot.image.cgImage)
    let scale = CGFloat(image.width) / app.frame.width
    let frame = grill.frame
    let crop = try XCTUnwrap(image.cropping(to: CGRect(x: frame.minX * scale, y: frame.minY * scale,
                                                       width: frame.width * scale, height: frame.height * scale).integral))
    let request = VNRecognizeTextRequest()
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(cgImage: crop).perform([request])
    let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    XCTAssertTrue(lines.contains { $0.contains("1350") }, "\(lines)")
    for line in lines where line.contains("1350") {
      XCTAssertFalse(line.contains("Barbecue") && !line.contains("grill"), "the watts sit inside the name: \(lines)")
    }
  }

  private func checkChip(_ word: String, in screenshot: XCUIScreenshot, frame: CGRect, screenWidth: CGFloat) throws {
    let image = try XCTUnwrap(screenshot.image.cgImage)
    let scale = CGFloat(image.width) / screenWidth
    let pixels = CGRect(x: frame.minX * scale, y: frame.minY * scale,
                        width: frame.width * scale, height: frame.height * scale).integral
    let crop = try XCTUnwrap(image.cropping(to: pixels))
    let request = VNRecognizeTextRequest()
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(cgImage: crop).perform([request])
    let lines = request.results ?? []
    XCTAssertEqual(lines.compactMap { $0.topCandidates(1).first?.string }, [word])
    let bounds = try XCTUnwrap(lines.first?.boundingBox)
    XCTAssertGreaterThanOrEqual(bounds.minX * frame.width, 8)
    XCTAssertGreaterThanOrEqual((1 - bounds.maxX) * frame.width, 8)
    XCTAssertGreaterThanOrEqual(bounds.minY * frame.height, 8)
    XCTAssertGreaterThanOrEqual((1 - bounds.maxY) * frame.height, 8)
  }

  func testS07PastedAndTypedBill() {
    let app = launch("S07")
    press(app, "S07.paste")
    see(app, "bill_on_device")
    picture("S07-paste-on-device")
    press(app, "S07.type")
    XCTAssertTrue(app.textFields["S07.energy"].exists)
    XCTAssertEqual(app.textFields["S07.start"].placeholderValue, "YYYY-MM-DD")
    XCTAssertEqual(app.textFields["S07.end"].placeholderValue, "YYYY-MM-DD")
    XCTAssertTrue(app.staticTexts["S07.kind.label"].exists, "the reading kind picker has a label")
    picture("S07-typed-bill")
  }

  func testS07ListsTheFormattedBillPeriod() {
    let app = launch("S03.bill")
    press(app, "tab.bills")
    let period = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Oct 1 to Oct 31")).firstMatch
    XCTAssertTrue(period.waitForExistence(timeout: 4))
    checkScreenDates(app)
  }

  func testS08ShowsUnderAndOverTheBill() {
    let app = launch("S08")
    see(app, "Your list explains 162 of 400 kWh.")
    see(app, "Unexplained")
    picture("S08-under-bill")
    app.terminate()

    let over = launch("S08.over")
    see(over, "Your list adds up to 162 kWh. The bill shows 100 kWh.")
    see(over, "162 kWh · about $243")
    XCTAssertFalse(over.staticTexts["Unexplained"].exists)
    picture("S08-over-bill")
    press(over, "S08.back")
    see(over, "Your list adds up to 162 kWh. The bill shows 100 kWh.")
    let row = over.buttons.containing(NSPredicate(format: "label CONTAINS %@", "162 kWh · about $243")).firstMatch
    XCTAssertTrue(row.exists)
    checkScreenDates(over)
  }

  func testS09OnlyShowsSavingsCalculatedByCode() {
    let app = launch("S09", "-offline")
    press(app, "S09.write")
    see(app, "Run it 7 hours a day instead of 8 to save about 20.25 kWh and $8 a month.")
    XCTAssertTrue(app.buttons["S09.done.0"].exists)
    picture("S09-calculated-cuts")
    press(app, "S09.done.0")
    XCTAssertEqual(app.buttons["S09.done.0"].label, "Mark as not done")
    checkScreenDates(app)
  }

  func testS10FirstAndLowerReading() {
    let app = launch("S10")
    see(app, "meter_first")
    picture("S10-first-reading")
    app.terminate()

    let lower = launch("S10.lower")
    XCTAssertTrue(lower.buttons["Nov 21 · 100"].exists)
    press(lower, "S10.type")
    enter(lower, "S10.value", "99")
    press(lower, "S10.save")
    see(lower, "meter_lower")
    picture("S10-lower-refused")
  }

  func testS11ReadEstimatedAndDifferingReadings() {
    for (state, key) in [("read", "bill_read"), ("estimated", "bill_estimated"), ("differs", "bill_readings_differ")] {
      let app = launch("S11.\(state)")
      see(app, key)
      see(app, "Oct 1 to Oct 31")
      picture("S11-\(state)")
      app.terminate()
    }
  }

  func testS12UnfilledSlotsBlockExport() {
    let app = launch("S12", "-offline")
    press(app, "S12.write")
    see(app, "note_fill_missing")
    XCTAssertFalse(app.buttons["S12.copy"].isEnabled)
    XCTAssertFalse(app.buttons["S12.share"].isEnabled)
    picture("S12-unfilled-slots")
  }

  func testS12RefusedWriteKeepsTheTypedNote() {
    let app = launch("S12.manual", "-offline")
    press(app, "S12.write")
    let body = app.textViews["S12.body"]
    XCTAssertTrue(body.waitForExistence(timeout: 4))
    reveal(app, body)
    body.tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4))
    let typed = "I have the original bill."
    body.typeText(typed)
    XCTAssertEqual(body.value as? String, typed)
    reveal(app, app.buttons["S12.write"])
    press(app, "S12.write")
    XCTAssertEqual(body.value as? String, typed)
    XCTAssertTrue(app.buttons["S12.copy"].isEnabled)
    XCTAssertFalse(app.staticTexts["source.chip"].exists)
  }

  func testS13EmptyAndCards() {
    let app = launch("S13")
    see(app, "rates_empty")
    picture("S13-empty")
    press(app, "S13.add")
    enter(app, "S13.schedule", "Energy is 12 cents per kWh.")
    press(app, "S13.save")
    sendOnSheet(app)
    see(app, "Energy is 12 cents per kWh.")
    picture("S13-cards")
  }
}

@MainActor
final class HappyJourneyTests: WattsWalk {
  func testSetupFiveThingsAndAPastedBillLeadToCutList() {
    let app = launch("S02")
    see(app, "S02.title")
    press(app, "setup.start")
    for (name, watts) in [("A/C", "1350"), ("Fan", "60"), ("TV", "100"), ("Lamp", "12"), ("Pump", "80")] {
      press(app, "S03.add-thing")
      press(app, "S04.type")
      enter(app, "S04.name", name)
      enter(app, "S04.watts", watts)
      enter(app, "S04.hours", "8")
      if name == "A/C" { enter(app, "S04.duty", "50") }
      press(app, "S04.save")
      press(app, "S05.back")
    }
    press(app, "S03.add-bill")
    press(app, "S07.paste")
    enter(app, "S07.text", "2026-10-01 to 2026-10-31; 400 kWh; Total 150.00")
    press(app, "S07.read")
    press(app, "S07.save")
    see(app, "The A/C is $61 of your $150.")
    press(app, "S03.split")
    see(app, "Your list explains 222.48 of 400 kWh.")
    press(app, "S08.back")
    press(app, "S03.cuts")
    press(app, "S09.write")
    see(app, "Run it 7 hours a day instead of 8 to save about 20.25 kWh and $8 a month.")
  }
}

@MainActor
final class BadJourneyTests: WattsWalk {
  /// Online, a schedule waiting on the cloud says so; "Waiting for a connection." is only for offline.
  func testAScheduleWaitingOnlineSaysItWaitsForTheCloud() {
    let rates = launch("S13.waiting")
    press(rates, "S13.add")
    enter(rates, "S13.schedule", "Energy is 12 cents per kWh.")
    press(rates, "S13.save")
    sendOnSheet(rates)
    see(rates, "rates_waiting_cloud")
    XCTAssertFalse(rates.staticTexts["rates_queued"].exists)
  }

  func testOfflineTypedFallbacksQueueAndBuiltInWriting() {
    let app = launch("S04", "-offline", "-modelMissing")
    press(app, "S04.type")
    XCTAssertTrue(app.textFields["S04.watts"].exists)
    checkScreenDates(app)
    app.terminate()

    let hours = launch("S06", "-offline", "-modelMissing")
    see(hours, "hours_typed_fallback")
    hours.terminate()

    let rates = launch("S13", "-offline")
    press(rates, "S13.add")
    enter(rates, "S13.schedule", "Energy is 12 cents per kWh.")
    press(rates, "S13.save")
    sendOnSheet(rates)
    see(rates, "rates_queued")
    picture("S13-queued")
    rates.terminate()

    let cut = launch("S09", "-offline")
    press(cut, "S09.write")
    see(cut, "Run it 7 hours a day instead of 8 to save about 20.25 kWh and $8 a month.")
    cut.terminate()

    let note = launch("S12.ready", "-offline")
    press(note, "S12.write")
    see(note, "Please check my power bill")
    let body = note.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "dated Oct 31, 2026")).firstMatch
    XCTAssertTrue(body.exists)
    XCTAssertTrue(body.label.contains("Oct 31 · 1000"))
    XCTAssertTrue(note.buttons["S12.copy"].isEnabled)
    picture("S12-filled-note")
    note.terminate()

    let over = launch("S08.over", "-offline")
    see(over, "Your list adds up to 162 kWh. The bill shows 100 kWh.")
    over.terminate()

    let lower = launch("S10.lower", "-offline")
    press(lower, "S10.type")
    enter(lower, "S10.value", "99")
    press(lower, "S10.save")
    see(lower, "meter_lower")
  }
}
