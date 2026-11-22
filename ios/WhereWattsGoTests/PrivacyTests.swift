import Foundation
import Testing
@testable import WhereWattsGo

@MainActor
struct PrivacyTests {
  @Test func thePrivacyAddressComesFromAppJson() throws {
    let shared = FileManager.default.temporaryDirectory.appending(path: Dates.newId())
    defer { try? FileManager.default.removeItem(at: shared) }
    let tables = shared.appending(path: "tables")
    try FileManager.default.createDirectory(at: tables, withIntermediateDirectories: true)
    let url = "https://example.com/privacy"
    let settings = ["app_id": "com.midknightltd.wherewattsgo", "privacy_url": url]
    try JSONEncoder().encode(settings).write(to: tables.appending(path: "app.json"))
    #expect(AppInfo.privacyURL(shared: shared) == URL(string: url))
  }

  @Test func theMoreScreenHasThePrivacyRowOpeningThatAddress() throws {
    let url = StringsOnlyTests.sourceRoot.appending(path: "Screens/S19More.swift")
    let more = try String(contentsOf: url, encoding: .utf8)
    #expect(more.contains(#"S.t("more.privacy")"#))
    #expect(more.contains("AppInfo.privacyURL"))
    #expect(more.contains("openURL(url)"))
  }

  @Test func theLocalPrivacyWordsExplainSyncModelSendsAndDeletion() {
    let words = S.t("privacy.local")
    #expect(words.contains("sync") && words.contains("model") && words.contains("remove"))
  }
}
