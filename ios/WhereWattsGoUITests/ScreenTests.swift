import XCTest

@MainActor
final class ScreenTests: XCTestCase {
  func testMoreRendersTheCancelledGoogleLinkLine() {
    let app = launch("-seed", "-screen", "S19", "-uiTest", "cancelledLink")
    app.buttons["more.link_google"].tap()

    let error = app.staticTexts["more.link_cancelled"]
    XCTAssertTrue(error.waitForExistence(timeout: 5))
    XCTAssertEqual(error.label, "Google sign in did not finish. Try again.")
  }

  func testTheGoogleLinkErrorLineRendersThePopupInstructions() {
    let app = launch("-seed", "-screen", "S19", "-uiTest", "blockedLink")
    app.buttons["more.link_google"].tap()

    let error = app.staticTexts["more.link_blocked"]
    XCTAssertTrue(error.waitForExistence(timeout: 5))
    XCTAssertEqual(error.label, "Your browser closed the Google window. Allow popups for this site, then try again.")
  }

  func testASavedWorkspaceOpensHomeEvenWhenTheTourIsUnfinished() {
    let app = launch("-offline", "-uiTest", "savedWorkspace")

    assertHome(app, workspace: "Studio")
    XCTAssertFalse(app.buttons["Skip"].exists)
    XCTAssertFalse(app.staticTexts["Your workspace"].exists)
  }

  func testFinishingTheTourWithAWorkspaceShowsHome() {
    let app = launch("-offline", "-uiTest", "finishTour")
    XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 5))
    app.buttons["test.finish-tour"].tap()

    assertHome(app, workspace: "Studio")
    XCTAssertFalse(app.staticTexts["Your workspace"].exists)
  }

  func testBothWorkspacesAndTheChoiceNotesFitInOrderOnA320PointScreen() {
    let app = launch("-offline", "-uiTest", "clashCard", "-AppleLocale", "en_US")
    let viewport = app.descendants(matching: .any)["test.clash.viewport"]
    XCTAssertTrue(viewport.waitForExistence(timeout: 5))
    let bounds = viewport.frame
    XCTAssertEqual(bounds.width, 320, accuracy: 1)
    XCTAssertEqual(bounds.height, 568, accuracy: 1)

    let expected = [
      "This Google account already has a workspace.",
      "This device",
      "120 records, saved Nov 20, 2026",
      "Your account",
      "4321 records, saved Nov 18, 2026",
      "Use account workspace",
      "Save this device's workspace to Older workspaces, then open the account workspace.",
      "Keep this workspace",
      "Keep this device's workspace here and stay signed in as you are.",
    ]
    var bottom = bounds.minY
    for label in expected {
      let element = viewport.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
      XCTAssertTrue(element.exists, label)
      let frame = element.frame
      XCTAssertFalse(frame.isEmpty, label)
      XCTAssertTrue(bounds.insetBy(dx: -1, dy: -1).contains(frame), "\(label): \(frame) must fit in \(bounds)")
      XCTAssertGreaterThanOrEqual(frame.minY, bottom - 1, "\(label) follows the previous row")
      bottom = frame.maxY
    }
  }

  func testTheArchivedWorkspaceOpensFromOlderWorkspacesAfterSwitchingAccounts() {
    let app = launch("-screen", "S19", "-uiTest", "accountWorkspace")
    app.buttons["more.link_google"].tap()
    let useAccount = app.buttons.matching(NSPredicate(format: "label == %@", "Use account workspace")).firstMatch
    XCTAssertTrue(useAccount.waitForExistence(timeout: 5))
    useAccount.tap()
    XCTAssertTrue(useAccount.waitForNonExistence(timeout: 5))
    app.buttons["tab.home"].tap()
    assertHome(app, workspace: "Account studio")

    app.buttons["tab.more"].tap()
    app.buttons["Older workspaces"].tap()
    let title = app.staticTexts["Older workspaces"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "older.")).firstMatch
    XCTAssertTrue(row.exists)
    XCTAssertTrue(row.label.contains("This device's studio"))
    row.tap()
    app.buttons["restore.open"].tap()

    assertHome(app, workspace: "This device's studio")
    XCTAssertTrue(title.waitForNonExistence(timeout: 5))
  }

  func testAnUnreportedAnswerShowsOnlyTheUnknownChip() {
    let app = launch("-offline", "-seed", "-screen", "S20", "-uiTest", "unknownSource")
    runModelProbe(app)

    XCTAssertTrue(app.staticTexts["Source not reported"].exists)
    XCTAssertFalse(app.staticTexts["On this device"].exists)
    XCTAssertFalse(app.staticTexts["In the cloud"].exists)
  }

  func testAReportedSideStillShowsItsOwnChip() {
    for (scenario, words) in [("deviceSource", "On this device"), ("cloudSource", "In the cloud")] {
      let app = launch("-offline", "-seed", "-screen", "S20", "-uiTest", scenario)
      runModelProbe(app)
      XCTAssertTrue(app.staticTexts[words].exists, words)
      app.terminate()
    }
  }

  func testTheLocalPrivacyPageRendersItsTitleAndExplanation() {
    let app = launch("-offline", "-seed", "-screen", "privacy")
    XCTAssertTrue(app.staticTexts["Privacy"].waitForExistence(timeout: 5))
    let explanation = "Your workspace stays on this device unless you enable sync. You can review model sends in What goes up and remove your data from More."
    let body = app.staticTexts.matching(NSPredicate(format: "label == %@", explanation)).firstMatch
    XCTAssertTrue(body.exists)
  }

  private func launch(_ flags: String...) -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel"] + flags
    app.launch()
    return app
  }

  private func assertHome(_ app: XCUIApplication, workspace: String, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(app.staticTexts[workspace].waitForExistence(timeout: 5), file: file, line: line)
    let home = app.buttons["tab.home"]
    XCTAssertEqual(home.label, "Home", file: file, line: line)
    XCTAssertTrue(home.isSelected, file: file, line: line)
  }

  private func runModelProbe(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
    let probe = app.buttons["gate.try"]
    XCTAssertTrue(probe.waitForExistence(timeout: 5), file: file, line: line)
    probe.tap()
    let answer = app.staticTexts["gate.result"]
    XCTAssertTrue(answer.waitForExistence(timeout: 5), file: file, line: line)
    XCTAssertEqual(answer.label, "A short answer from the model.", file: file, line: line)
  }
}
