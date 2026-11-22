import Foundation
import Testing
@testable import WhereWattsGo

/// The shell reads its words from shared/tables/strings.en.json only, the same file web and Android read.
@MainActor
struct ShellStringsTests {
  private func sharedTable() throws -> [String: String] {
    let url = AppInfo.sharedURL.appending(path: "tables/strings.en.json")
    return try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
  }

  @Test func theAppCarriesNoWordsFileOfItsOwn() {
    #expect(Bundle.main.url(forResource: "shell-strings", withExtension: "json") == nil)
  }

  @Test func everySharedKeyReadsExactlyAsTheSharedTable() throws {
    let shared = try sharedTable()
    let differ = shared.keys.sorted().filter { S.table.table[$0] != shared[$0] }
    #expect(differ.isEmpty, "keys that differ from the shared table: \(differ)")
  }

  @Test func theChangedLinesFillTheirPlaceholders() {
    #expect(S.t("more.older_row", ["date": "Nov 2, 2026", "n": 1]) == "Nov 2, 2026, 1 record")
    #expect(S.t("restore.ready", ["date": "Nov 2, 2026", "n": 1]) == "A copy from Nov 2, 2026 with 1 record is ready.")
    #expect(S.t("up.sync_what") == "Workspace details and job status")
    #expect(S.t("chip.offline") == "Offline")
    #expect(S.t("setup.name_too_long") == "Use 60 characters or fewer.")
  }

  /// A copy of shared/ that names another app, the way an app repo's shared/ does.
  private func appShared() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "shared-\(UUID().uuidString)")
    try FileManager.default.copyItem(at: AppInfo.sharedURL, to: folder)
    let app = folder.appending(path: "tables/app.json")
    try? FileManager.default.removeItem(at: app)
    try Data(#"{"app_id": "com.example.otherapp", "app_name": "Other app"}"#.utf8).write(to: app)
    return folder
  }

  @Test func anAppReadsEverySharedKeyExactlyAsTheSharedTable() throws {
    let folder = try appShared()
    defer { try? FileManager.default.removeItem(at: folder) }
    let shared = try sharedTable()
    let words = try S.load(shared: folder).table
    let differ = shared.keys.sorted().filter { words[$0] != shared[$0] }
    #expect(differ.isEmpty, "keys that differ from the shared table: \(differ)")
  }

  @Test func anAppStopsAWorkspaceNameAtSixtyCharacters() throws {
    let folder = try appShared()
    defer { try? FileManager.default.removeItem(at: folder) }
    let schema = try #require(Schemas.load(shared: folder)["workspace.schema.json"]).schema
    #expect(schema["properties"]?["name"]?["maxLength"] == .number(60))
  }

  @Test func aWorkspaceNameStopsAtSixtyCharacters() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    #expect(app.startTestWorkspace(name: String(repeating: "a", count: 61)) == false)
    #expect(app.startTestWorkspace(name: String(repeating: "a", count: 60)))
  }
}
