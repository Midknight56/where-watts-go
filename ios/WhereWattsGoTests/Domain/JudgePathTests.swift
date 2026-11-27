import Foundation
import HybridKit
import HybridKitTesting
import Testing
import WhereWattsGoLogic
@testable import WhereWattsGo

@MainActor
struct JudgePathTests {
  @Test func ledgerShowsFeatureAndJobTitles() throws {
    let screen = try source("Screens/S22Ledger.swift")
    #expect(!screen.contains("S.t(\"ledger.probe\") : id"))
    #expect(!screen.contains("Text(j.kind)"))
    #expect(WattsFeature.title(for: "f6_rates") == "Rate schedule")
    #expect(WattsFeature.title(for: "old_job_type") == "Task")
  }

  @Test func sendHistoryShowsFeatureTitles() throws {
    let screen = try source("Screens/S21WhatGoesUp.swift")
    #expect(!screen.contains("Text(payload.feature)"))
  }

  @Test func ledgerShowsPlainWordsForFailures() throws {
    let screen = try source("Screens/S22Ledger.swift")
    #expect(!screen.contains("e.rawValue"))
    #expect(LedgerScreen.failureWords(.rateLimited) == "Try again later.")
    #expect(LedgerScreen.failureWords(.serverBusy) == "Try again later.")
    for kind in FailureKind.allCases {
      let words = LedgerScreen.failureWords(kind)
      #expect(!words.isEmpty && words != kind.rawValue)
    }
  }

  @Test func cuttingAnHourRequiresIntermittentUse() throws {
    let screen = try source("Domain/Screens/S09Cuts.swift")
    #expect(screen.contains("if let saved = Self.hourCut(for: thing, days: Double(days), rate: rate)"))
    let rate = try #require(allInRate(totalAmount: 15000, kwhBilled: 400))
    let fridge = WattsThing(name: "Fridge", watts: 100, hoursPerDay: 24)
    let cyclingFridge = WattsThing(name: "Fridge", watts: 100, hoursPerDay: 24, dutyPercent: 50)
    let tv = WattsThing(name: "TV", watts: 200, hoursPerDay: 4)
    #expect(WattsCuts.hourCut(for: fridge, days: 30, rate: rate) == nil)
    #expect(WattsCuts.hourCut(for: cyclingFridge, days: 30, rate: rate) == nil)
    #expect(WattsCuts.hourCut(for: tv, days: 30, rate: rate)?.kwh == 6)
  }

  @Test func aSecondLabelReadWaitsForItsOwnSend() async throws {
    let answer = #"{"watts":{"value":60,"quote":"60 W"},"volts":null,"amps":null,"kwh_per_year":null}"#
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let backend = FakeBackend([.answer(answer, source: .inCloud), .answer(answer, source: .inCloud)],
                              availability: .appleIntelligenceNotEnabled)
    let app = fixture.makeApp(backend: backend)
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: "US")
    app.setCloudHelp(true)

    let first = Task { await app.readWattsLabel("Fan 60 W") }
    let request = await sheet(containing: "Fan 60 W")
    if let request { #expect(app.recordSend(request)) }
    WattsAsk.shared.finish(request != nil)
    #expect(await first.value?.side == .cloud)

    let second = Task { await app.readWattsLabel("Desk fan 60 W") }
    let preview = await sheet(containing: "Desk fan 60 W")
    #expect(preview?.feature == "f2_label")
    #expect(backend.requests.filter { $0.route.cloudModel != nil }.count == 1)
    WattsAsk.shared.finish(false)
    _ = await second.value
    #expect(backend.requests.filter { $0.route.cloudModel != nil }.count == 1)
    #expect(app.payloads.count == 1)

    let third = Task { await app.readWattsLabel("Desk fan 60 W") }
    let ownRequest = await sheet(containing: "Desk fan 60 W")
    if let ownRequest { #expect(app.recordSend(ownRequest)) }
    WattsAsk.shared.finish(ownRequest != nil)
    #expect(await third.value?.side == .cloud)
    #expect(backend.requests.filter { $0.route.cloudModel != nil }.count == 2)
    #expect(app.payloads.count == 2)
  }

  @Test func aSecondScheduleWaitsForItsOwnSend() async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(online: false)
    #expect(app.startTestWorkspace(name: "Studio"))

    let first = Task { await app.queueRates(.init(text: "Energy costs 12 cents per kWh.", source: "Schedule")) }
    let request = await sheet(containing: "12 cents")
    WattsAsk.shared.finish(request != nil)
    #expect(await first.value == true)

    let second = Task { await app.queueRates(.init(text: "Energy costs 15 cents per kWh.", source: "Schedule")) }
    let preview = await sheet(containing: "15 cents")
    #expect(preview?.feature == "f6_rates")
    WattsAsk.shared.finish(false)
    #expect(await second.value == nil)
    #expect(app.jobs.count == 1)
  }

  @Test func cloudHelpExplainsWhereItIsAvailableBeforeChoosing() throws {
    let screen = try source("Screens/S19More.swift")
    #expect(screen.contains("Text(app.cloudAvailabilityWords)"))
    #expect(!screen.contains(#"app.consent.adult != "yes" || app.consent.currentCountry == nil"#))
  }

  @Test func thePhoneHasManualPathsWhenCloudHelpIsUnavailable() {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: "GB")
    app.setCloudHelp(true)
    #expect(app.cloudCountries == ["US", "CA", "AU", "NZ", "JM"])
    #expect(app.cloudBlock(text: "") == S.t("more.cloud_reason_country"))
    #expect(!app.cloudEligibilityPasses)
    for code in app.cloudCountries {
      #expect(app.cloudAvailabilityWords.contains(AppModel.countryName(code)))
    }
    #expect(!app.wattsCanUsePhoto)
    #expect(WattsFeature.label.mode == .preferOnDevice)
    #expect(WattsFeature.labelPhoto.mode == .onlyInCloud)
    #expect(WattsFeature.meter.mode == .onlyInCloud)
    #expect(WattsFeature.rates.mode == .onlyInCloud)
  }

  @Test func thePhoneUsesMeterAndBillsAndConfirmsHoursInPlace() throws {
    let tabs = try source("UI/Chrome.swift")
    let bills = try source("Domain/Screens/S07Bills.swift")
    let hours = try source("Domain/Screens/S06Hours.swift")
    #expect(tabs.contains(#"case .meter: S.t("meter_tab")"#))
    #expect(bills.contains(#"id: "S07.rates") { nav.open(.rates) }"#))
    #expect(hours.contains("if app.saveWattsThing(updated) { confirmed.insert(index)"))
    #expect(S.t("meter_tab") == "Meter")
  }

  @Test func retryingARateScheduleWaitsForSend() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(online: false)
    #expect(app.startTestWorkspace(name: "Studio"))
    let rate = WattsRateSchedule(text: "Energy costs 12 cents per kWh.", source: "Schedule")
    let payload = try #require(WattsJSON.text(rate))
    let id = WattsFeature.rates.rawValue
    try await app.enqueue(kind: id, feature: id, payload: payload)
    var job = try #require(app.jobs.first)
    job.status = .failed
    try await app.jobStore.save(job)
    await app.refreshJobs()

    let retry = Task { await app.tryNow(job.id) }
    let preview = await sheet(containing: "12 cents")
    #expect(preview?.feature == id)
    WattsAsk.shared.finish(false)
    await retry.value
    #expect(app.jobs.first?.status == .failed)

    let approvedRetry = Task { await app.tryNow(job.id) }
    let approvedPreview = await sheet(containing: "12 cents")
    #expect(approvedPreview?.feature == id)
    WattsAsk.shared.finish(approvedPreview != nil)
    await approvedRetry.value
    #expect(app.jobs.first?.status == .waiting)
  }

  @Test func tourStartsWithSyncOff() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    #expect(Tour.line(3, model: false).contains("Your things stay on this device."))
    #expect(!rig.app.consent.syncOn)
    #expect(rig.app.cloudBlock(text: "") == S.t("err.cloud_help_off"))
  }

  @Test func billCheckOnlyShowsTheBillCardForAnEnteredReading() throws {
    let screen = try source("Domain/Screens/S11BillCheck.swift")
    #expect(screen.components(separatedBy: "if let current = fields.currentReading,").last?
      .components(separatedBy: "if let personal,").first?.contains("source(S.t(\"from_bill\")") == true)
    #expect(screen.components(separatedBy: "source(S.t(\"from_bill\")").count == 2)
  }

  @Test func exportsDoNotIncludeHybridKitFailures() async throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    var job = CloudJob(id: "failed-rates", kind: "f6_rates", feature: "f6_rates", payload: "{}", deviceId: rig.app.prefs.deviceId, now: .now)
    job.lastError = .serverBusy
    try await rig.app.jobStore.save(job)
    await rig.app.refreshJobs()
    #expect(rig.app.jobs.first?.lastError == .serverBusy)
    let data = try #require(rig.app.copyJSON()).serialized()
    for kind in FailureKind.allCases { #expect(!data.contains("\"\(kind.rawValue)\"")) }
    for file in ["Domain/Screens/S09Cuts.swift", "Domain/Screens/S12Note.swift"] {
      let screen = try source(file)
      #expect(screen.contains("ShareLink(item: text"))
      #expect(!screen.contains("error.kind.rawValue"))
      #expect(!screen.contains("error.detail"))
    }
  }

  private func source(_ path: String) throws -> String {
    try String(contentsOf: StringsOnlyTests.sourceRoot.appending(path: path), encoding: .utf8)
  }

  private func sheet(containing text: String) async -> AppModel.SendRequest? {
    for _ in 0..<100 {
      if let request = WattsAsk.shared.request, request.text.contains(text) { return request }
      try? await Task.sleep(for: .milliseconds(10))
    }
    return nil
  }
}
