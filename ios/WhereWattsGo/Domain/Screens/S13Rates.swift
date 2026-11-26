import PDFKit
import SwiftUI
import UniformTypeIdentifiers

struct WattsRates: View {
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav
  @State private var add = false
  @State private var schedule = ""
  @State private var source = ""
  @State private var importer = false
  @State private var busy = false
  @State private var warning: String?

  private var jobs: [CloudJobState] {
    app.jobs.filter { $0.feature == WattsFeature.rates.rawValue }.map {
      if $0.isLive { return .queued }
      if $0.status == .failed || $0.status == .blocked { return .failed }
      return .finished
    }
  }

  private enum CloudJobState { case queued, failed, finished }

  var body: some View {
    WattsPage(title: S.t("rates_title"), id: "S13", close: nav.back) {
      if add {
        WattsMessage(key: "rate_public")
        WattsEditor(key: "rates_paste", id: "S13.schedule", text: $schedule)
        if !source.isEmpty { Text(source).font(T.small) }
        WattsButtonRow {
          WattsAction(key: "rates_file", id: "S13.file") { importer = true }
          WattsAction(key: app.online ? "read_schedule" : "queue_schedule", id: "S13.save", style: .main, held: schedule.isEmpty || busy) {
            wattsDismissKeyboard()
            Task { await save() }
          }
        }
      } else {
        WattsAction(key: "rates_add", id: "S13.add", style: .main) { add = true }
      }
      let credentialWait = app.wattsCredentialWait(for: .rates)
      if let credentialWait { ReadingMark(word: credentialWait) }
      else if busy { ReadingMark(word: S.t("common.reading")) }
      if let warning { WattsMessage(key: warning, warning: true) }
      if jobs.contains(.queued) {
        if credentialWait == nil {
          WattsMessage(key: !app.online ? "rates_queued"
            : app.wattsCloudBlock("") != nil ? "cloud_actions" : "rates_waiting_cloud")
        }
      } else if jobs.contains(.failed) {
        WattsMessage(key: "rate_failed", warning: true)
      }
      if app.wattsCards.isEmpty && !add && !jobs.contains(.queued) {
        WattsMessage(key: jobs.contains(.finished) ? "rate_no_cards" : "rates_empty")
      }
      let sides = app.wattsRateSides
      ForEach(app.wattsCards) { card in
        WattsCard {
          Text(S.t(topicKey(card.topic))).font(T.bodyBold)
          if let side = sides[card.id] { SourceChip(side: side) }
          Text(card.quote).font(T.body)
          Text(card.sourceName).font(T.small).foregroundStyle(T.p.secondText)
        }
      }
    }
    .fileImporter(isPresented: $importer, allowedContentTypes: [.plainText, .pdf]) { result in
      if let url = try? result.get() { importSchedule(url) }
      else { warning = "rate_file_error" }
    }
  }

  private func save() async {
    let text = schedule.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    if let block = app.wattsRatesInputBlock(text) {
      warning = block == S.t("up.personal") ? "up.personal" : "cloud_actions"
      return
    }
    busy = true
    defer { busy = false }
    let payload = WattsRateSchedule(text: text, source: source.isEmpty ? S.t("rate_source") : source)
    switch await app.queueRates(payload) {
    case true?:
      add = false
      warning = nil
      schedule = ""
      source = ""
    case false?: warning = "rate_failed"
    case nil: warning = nil
    }
  }

  private func importSchedule(_ url: URL) {
    let accessed = url.startAccessingSecurityScopedResource()
    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
    let words = url.pathExtension.lowercased() == "pdf" ? PDFDocument(url: url)?.string : try? String(contentsOf: url, encoding: .utf8)
    if let words, !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      schedule = words
      source = url.lastPathComponent
      warning = nil
    } else { warning = "rate_file_error" }
  }

  private func topicKey(_ topic: String) -> String {
    switch topic {
    case "energy_rate": "rates_energy_rate"
    case "fixed_charge": "rates_fixed_charge"
    case "tier": "rates_tier"
    case "time_of_use": "rates_time_of_use"
    case "tax": "rates_tax"
    default: "rates_other"
    }
  }
}
