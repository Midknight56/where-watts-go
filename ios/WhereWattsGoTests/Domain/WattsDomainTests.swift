import Foundation
import HybridKit
import HybridKitTesting
import Testing
import WhereWattsGoLogic
@testable import WhereWattsGo

@MainActor
struct ThingStoreTests {
  @Test func theThingRouteShowsTheSavedFridge() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let app = rig.app
    let nav = WattsNavigation()
    nav.open(.addThing)
    let earlierThings = app.wattsThings
    var form = WattsThingInput()
    form.name = "Fridge"
    form.watts = "100"
    form.hours = "24"
    form.duty = "100"
    let record = try #require(form.record(rules: app.wattsRules))
    try #require(app.saveWattsThing(record))
    nav.replace(.thing(record.id))
    let route = try #require(nav.path.last)
    guard case let .thing(id) = route else { Issue.record("Expected the thing route"); return }
    let shown = try #require(app.wattsThings.first { $0.id == id })
    #expect(earlierThings.isEmpty)
    #expect(shown.name == "Fridge")
    #expect(shown.watts == 100)
    #expect(shown.hoursPerDay == 24)
    #expect(shown.dutyPercent == 100)
    #expect(energyPerDay(shown.use).kwh == 2.4)
    nav.back()
    #expect(nav.path.isEmpty)
    #expect(app.wattsThings == [record])
  }

  @Test(arguments: ["things", "bills", "readings", "cards"])
  func recordPathsReachTheWorkspaceJournal(_ kind: String) {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let id = "test-record"
    #expect(rig.app.cloudPath(kind: kind, id: id) == "workspaces/\(AppModel.workspaceId)/\(kind)/\(id)")
  }

  @Test func savesEditsAndDeletesAcrossReloadsAndJournalsEveryChange() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let account = RecordingAccount()
    let app = fixture.makeApp(account: account)
    #expect(app.startTestWorkspace(name: "Studio"))
    let source = try Data(contentsOf: app.shared.appending(path: "fixtures/logic/domain_records.json"))
    let cases = try #require(JSONValue(data: source)["cases"]?.arrayValue)
    for kind in ["thing", "bill", "reading"] {
      let sample = try #require(cases.first { $0["schema"] == .string("\(kind).schema.json") }?["record"])
      let id = try #require(sample["id"]?.stringValue)
      let schemaKind = kind
      let kind = "\(schemaKind)s"
      try app.store.put(json: sample, kind: kind, id: id)
      app.journalSync(put: [(kind, id)], remove: [])
      #expect(fixture.makeApp().store.records["\(kind)/\(id)"] == sample)
      var update = try #require(sample.objectValue)
      let field = ["thing": "watts", "bill": "total_amount", "reading": "value"][schemaKind]!
      update[field] = .number(900)
      try app.store.put(json: .object(update), kind: kind, id: id)
      app.journalSync(put: [(kind, id)], remove: [])
      #expect(fixture.makeApp().store.records["\(kind)/\(id)"]?[field] == .number(900))
      #expect(app.commit(remove: [(kind, id)]))
      #expect(fixture.makeApp().store.records["\(kind)/\(id)"] == nil)
    }
    await app.syncChain?.value
    let journal = try #require(app.syncJournal)
    let changes = try await journal.all().filter { $0.kind != "workspace" }
    #expect(changes.map(\.kind) == ["things", "things", "things", "bills", "bills", "bills", "readings", "readings", "readings"])
    #expect(changes.filter { $0.after == nil }.count == 3)
  }
}

@MainActor
struct PrivateFieldsTests {
  @Test func billAndPictureFieldsAreExcludedFromSync() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let privateFields = ["account_number", "customer_name", "service_address", "bill_text", "photo_local_id"]
    let sample = JSONValue.object(Dictionary(uniqueKeysWithValues: privateFields.map { ($0, .string("private")) }))
    for kind in ["bill", "thing", "reading"] {
      let shaped = rig.app.cloudShape(path: "workspaces/\(AppModel.workspaceId)/\(kind)s/x", sample)
      for field in privateFields { #expect(shaped[field] == nil) }
    }
  }

  @Test func billTextStaysOnDeviceAndRoutesThatCouldSendItStayOnDevice() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let account = RecordingAccount()
    let response = #"{"period_start":{"value":"2026-10-01","quote":"2026-10-01"},"period_end":{"value":"2026-10-31","quote":"2026-10-31"},"kwh_billed":{"value":400,"quote":"400 kWh"},"total_amount":{"value":150,"quote":"Account ZZ-74; Tavi Example; 1 Copper Lane; Total 150.00"},"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}"#
    let app = fixture.makeApp(steps: [.answer(response, source: .onDevice)], account: account)
    #expect(app.startWorkspace(name: "Studio", currency: "USD"))
    openCloud(app)
    let backend = try #require(app.ai.backend as? FakeBackend)
    let text = "2026-10-01 to 2026-10-31; 400 kWh\nAccount ZZ-74; Tavi Example; 1 Copper Lane; Total 150.00"
    let bill = try #require(await app.readWattsBill(text)?.value.bill)
    #expect(backend.requests.count == 1)
    #expect(backend.requests.first?.route == .device)
    #expect(backend.requests.first?.prompt.contains(text) == true)
    #expect(app.saveWattsBill(id: "local-bill", bill: bill, details: WattsBillPrivate(
      billText: text, accountNumber: "ZZ-74", customerName: "Tavi Example", serviceAddress: "1 Copper Lane"
    )))
    app.setSync(true)
    await app.syncAccount()
    let body = try #require(account.ops.first { $0.path.hasSuffix("/bills/local-bill") }?.data?.serialized())
    #expect(body.contains("kwh_billed"))
    for privateText in ["ZZ-74", "Tavi Example", "1 Copper Lane", "bill_text", "account_number", "customer_name", "service_address"] {
      #expect(!body.contains(privateText))
    }
    #expect(fixture.makeApp().wattsBillPrivate("local-bill").billText == text)
    backend.push(.answer(#"{"watts":null,"volts":null,"amps":null,"kwh_per_year":null}"#, source: .onDevice))
    _ = await app.readWattsLabel(text)
    #expect(backend.requests.last?.route == .device)
    #expect(backend.requests.allSatisfy { $0.route.cloudModel == nil })
  }

  @Test func bothPhotoFeaturesShowTheBytesOnTheSheetAndSendOnlyAfterSend() async throws {
    let rig = Rig(steps: [
      .answer(#"{"text":"Fan 60 W"}"#, source: .inCloud),
      .answer(#"{"digits":"1000"}"#, source: .inCloud),
    ])
    defer { rig.fixture.cleanUp() }
    openCloud(rig.app)
    let backend = try #require(rig.app.ai.backend as? FakeBackend)
    let label = Data([0xff, 0xd8, 0xff, 0xd9])
    let meter = Data([0xff, 0xd8, 0x01, 0xff, 0xd9])
    let app = rig.app

    let declined = Task { await app.readWattsPhoto(WattsLabelPhotoAnswer.self, purpose: .label, bytes: label) }
    let shown = await sheetRequest()
    #expect(shown?.files.map(\.data) == [label])
    WattsAsk.shared.finish(false)
    guard case let .failure(error) = await declined.value else { Issue.record("Not now still read the photo"); return }
    #expect(error.detail == WattsAsk.notNow)
    #expect(backend.requests.isEmpty)

    for (purpose, bytes) in [(WattsPhotoPurpose.label, label), (.meter, meter)] {
      let read = Task { () -> String? in
        switch purpose {
        case .label: try? await app.readWattsPhoto(WattsLabelPhotoAnswer.self, purpose: .label, bytes: bytes).get().value.text
        case .meter: try? await app.readWattsPhoto(MeterPhotoAnswer.self, purpose: .meter, bytes: bytes).get().value.digits
        }
      }
      // Every photo shows on the sheet: a Send never becomes a saved yes for pictures.
      let request = try #require(await sheetRequest())
      #expect(request.files.map(\.data) == [bytes])
      #expect(app.recordSend(request))
      WattsAsk.shared.finish(true)
      #expect(await read.value == (purpose == .label ? "Fan 60 W" : "1000"))
    }
    #expect(backend.requests.map { $0.files.first?.data } == [label, meter])
    #expect(backend.requests.allSatisfy { !$0.route.startsOnDevice })
    #expect(app.payloads.prefix(2).map(\.contentBytes).sorted() == [label.count, meter.count].map {
      $0 + app.payloads[0].displayText.utf8.count
    }.sorted())
  }

  private func sheetRequest() async -> AppModel.SendRequest? {
    for _ in 0..<200 {
      if let request = WattsAsk.shared.request { return request }
      await Task.yield()
      try? await Task.sleep(for: .milliseconds(10))
    }
    return nil
  }

  private func openCloud(_ app: AppModel) {
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: "US")
    app.setCloudHelp(true)
  }
}

@MainActor
struct WattsStringKeysTests {
  @Test func domainScreenKeysResolve() throws {
    let tables = Rig.sharedURL.appending(path: "tables")
    let common = WordTable(url: tables.appending(path: "strings.en.json")).table
    let domain = WordTable(url: tables.appending(path: "strings.domain.en.json")).table
    let renames = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: tables.appending(path: "ios-key-renames.json")))
    #expect(renames.count == 48)
    for key in renames.values {
      #expect(domain[key] != nil, "\(key)")
    }

    let root = StringsOnlyTests.sourceRoot
    let shellKeys: Set = ["setup.name", "setup.name_hint", "setup.save_failed", "up.personal"]
    let folders = ["Domain/Screens", "UI"]
    let files = try folders.flatMap { folder in
      try FileManager.default.contentsOfDirectory(at: root.appending(path: folder), includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "swift" }
    }
    #expect(!files.isEmpty)
    for file in files {
      let source = try String(contentsOf: file, encoding: .utf8)
      for match in source.matches(of: /(?:\bS\.t\(\s*|\b(?:key|hint):\s*)"([\w.]+)"/) {
        let key = String(match.1)
        if file.deletingLastPathComponent().lastPathComponent != "UI" || renames[key] != nil || key == "meter_tab" {
          #expect(domain[key] != nil || common[key] != nil || shellKeys.contains(key), "\(file.lastPathComponent): \(key)")
          #expect(S.table.table[key] != nil, "\(file.lastPathComponent): \(key)")
        }
      }
      for match in source.matches(of: /"(watts\.[\w_]+)"/) {
        #expect(renames[String(match.1)] == nil, "\(file.lastPathComponent): \(match.1)")
      }
    }
    #expect(S.t("cut_undone") == "Mark as not done")
  }
}

@MainActor
struct SplitTests {
  @Test func copperWirePaletteUsesTheSpecifiedPaperAndInk() {
    #expect(ThemeTests.hex(T.p.background) == 0xF7F5F0)
    #expect(ThemeTests.hex(T.p.text) == 0x1E2422)
  }

  @Test func workedExampleAndOvershoot() throws {
    let ac = ThingUse(name: "A/C", watts: 1350, hoursPerDay: 8, dutyPercent: 50)
    let bill = BillUse(periodStart: "2026-10-01", periodEnd: "2026-10-31", kwhBilled: 400, totalAmount: 15000)
    let strings = try DomainData(shared: Rig.sharedURL).strings
    #expect(energyPerDay(ac).kwh == 5.4)
    let split = try splitBill([ac], bill: bill)
    #expect(split.explainedKwh == 162)
    #expect(split.unexplainedKwh == 238)
    let cost = try #require(split.slices.first?.cost)
    #expect(formatBillShare(cost, currency: "USD", strings: strings) == "$61 of your $150")
    #expect(S.t("split_explains", ["explained": 162, "billed": 400]) == "Your list explains 162 of 400 kWh.")
    let over = try splitBill([ac, ac, ac], bill: bill)
    #expect(over.state == .over)
    #expect(over.unexplainedKwh == nil)
    #expect(over.messageKey == "split_over")
  }
}

@MainActor
struct NoteSlotsTests {
  @Test func exportControlHasTranslatedWords() {
    #expect(S.table.table["export_cut"] != nil)
    #expect(S.t("note_fill_missing") == "Fill in the missing details before you copy or share.")
  }

  @Test func modelDigitsAreRefusedAndMissingValuesBlockBothExports() throws {
    let strings = try DomainData(shared: Rig.sharedURL).strings
    let cut = CutText(thingName: "Fan", text: "Save 900 today.")
    let saving = Savings(kwh: 12, cost: nil, hours: 5, hoursNow: 6)
    #expect(fillCut(cut, names: ["Fan"], saving: saving, currency: "USD").reason == .digits)
    #expect(fillCut(builtinCut(thingName: "Fan", strings: strings), names: ["Fan"], saving: saving, currency: "USD").reason == .slots)
    #expect(fillNote(NoteText(subject: "Item 4", body: ""), values: [:]).reason == .digits)
    let template = builtinNote(.estimated, strings: strings)
    #expect(fillNote(template, values: ["NAME": "Tavi Example"]).reason == .slots)
    let filled = fillNote(template, values: ["NAME": "Tavi Example", "ACCOUNT": "A-74", "BILL_DATE": "2026-10-31",
                                             "READINGS_TABLE": "2026-10-31  1000"])
    #expect(filled.ok)
    #expect(filled.body?.contains("A-74") == true)
  }

  @Test func theScreensFillAppWordingAndBlockUnfilledSlots() throws {
    let strings = try DomainData(shared: Rig.sharedURL).strings
    let fan = WattsThing(name: "Fan", watts: 60, hoursPerDay: 5)
    let cost = BillCost(totalCents: 15000, kwh: 400, shareKwh: 12)
    let saving = Savings(kwh: 12, cost: cost, hours: 4, hoursNow: fan.hoursPerDay)
    let cut = WattsWording.cut(thing: fan, saving: saving, currency: "USD", strings: strings)
    #expect(cut.text == "Run it 4 hours a day instead of 5 to save about 12 kWh and $5 a month.")
    let noCost = Savings(kwh: 12, cost: nil, hours: 4, hoursNow: fan.hoursPerDay)
    #expect(!WattsWording.cut(thing: fan, saving: noCost, currency: "USD", strings: strings).ok)
    let values = ["NAME": "Tavi Example", "ACCOUNT": "A-74", "BILL_DATE": "2026-10-31", "READINGS_TABLE": "2026-10-31 1000"]
    let note = WattsWording.note(nil, kind: .estimated, values: values, strings: strings)
    #expect(note == fillNote(builtinNote(.estimated, strings: strings), values: values))
    #expect(!WattsWording.note(nil, kind: .estimated, values: [:], strings: strings).ok)
    #expect(!WattsWording.note("Could you please check the estimate?", kind: .estimated,
                               values: ["NAME": "Tavi Example"], strings: strings).ok)
  }
}

@MainActor
struct WattsRateQueueTests {
  @Test func notNowOnTheScheduleSheetQueuesNothing() async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(online: false)
    #expect(app.startTestWorkspace(name: "Studio"))
    let queued = Task { await app.queueRates(WattsRateSchedule(text: "Energy is 12 cents per kWh.", source: "Sample schedule")) }
    while WattsAsk.shared.request == nil { await Task.yield() }
    WattsAsk.shared.finish(false)
    #expect(await queued.value == nil)
    #expect(app.jobs.isEmpty)
    #expect(app.consent.textFeatures.isEmpty)
  }

  @Test func anOfflineScheduleSurvivesReloadAndKeepsOnlyExactQuotes() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let offline = fixture.makeApp(online: false)
    #expect(offline.startTestWorkspace(name: "Studio"))
    let text = "Energy is 12 cents per kWh."
    // The send sheet comes before the job is queued; the queued job never waits for it.
    let queued = Task { await offline.queueRates(WattsRateSchedule(text: text, source: "Sample schedule")) }
    while WattsAsk.shared.request == nil { await Task.yield() }
    #expect(WattsAsk.shared.request?.feature == "f6_rates")
    #expect(WattsAsk.shared.request?.text.contains(text) == true)
    WattsAsk.shared.finish(true)
    #expect(await queued.value == true)
    #expect(offline.consent.textFeatures == ["f6_rates"])
    #expect(offline.jobs.first?.status == .waiting)
    #expect(offline.wattsCards.isEmpty)

    let output = #"{"cards":[{"topic":"energy_rate","quote":"Energy is 12 cents per kWh."},{"topic":"energy_rate","quote":"Energy is 15 cents per kWh."}]}"#
    let resumed = fixture.makeApp(steps: [.answer(output, source: .inCloud)], online: false)
    resumed.remoteFresh = true
    resumed.answerEligibility(adult: true, country: "US")
    resumed.setCloudHelp(true)
    await resumed.registerWattsRates()
    resumed.setOnline(true)
    await resumed.runQueue()
    #expect(resumed.wattsCards.map(\.quote) == [text])
    let card = try #require(resumed.wattsCards.first)
    #expect(resumed.wattsRateSides[card.id] == .cloud)
    #expect(resumed.jobs.first?.status == .done)
    await resumed.runQueue()
    #expect(resumed.wattsCards.count == 1)
    let backend = try #require(resumed.ai.backend as? FakeBackend)
    #expect(backend.requests.count == 1)
    #expect(backend.requests.first?.route.startsOnDevice == false)
  }
}
