import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import WhereWattsGo

/// Delete my data removes the local files and settings.
@MainActor
struct DeleteLeavesNothingTests {
  func files(in folder: URL) -> [String] {
    let all = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey])?.allObjects as? [URL] ?? []
    return all.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }.map(\.lastPathComponent)
  }

  @Test func deleteMyDataLeavesNoFileAndNoKey() async throws {
    let suite = "hw-delete-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    let folder = FileManager.default.temporaryDirectory.appending(path: suite)
    let app = AppModel(shared: Rig.sharedURL, folder: folder, defaults: defaults, backend: FakeBackend([]), online: true, now: { "2026-11-17" })
    #expect(app.startTestWorkspace(name: "Studio"))
    let archive = try #require(app.makeArchive(), "Save a copy is made")
    try Data("damaged".utf8).write(to: folder.appending(path: "workspace.json.damaged"))
    try Data("damaged".utf8).write(to: folder.appending(path: "jobs.json.damaged"))
    try FileManager.default.createDirectory(at: app.archiveFolder, withIntermediateDirectories: true)
    try Data("{}".utf8).write(to: app.archiveFolder.appending(path: "list-1.json"))
    #expect(!files(in: folder).isEmpty)

    await app.deleteAllData()

    #expect(files(in: folder).isEmpty, "files left: \(files(in: folder))")
    #expect(!FileManager.default.fileExists(atPath: archive.path), "left: \(archive.lastPathComponent)")
    #expect((defaults.persistentDomain(forName: suite) ?? [:]).isEmpty, "keys left: \(defaults.persistentDomain(forName: suite)?.keys.sorted() ?? [])")
  }

  /// HW-IOS-GAPS 7.2: the first step names older workspaces kept on this device, only when there are any.
  @Test func theFirstDeleteStepNamesOlderWorkspacesOnlyWhenThereAreAny() throws {
    let r = Rig()
    #expect(!r.app.deleteScopeWords().contains("older"))
    let copy = try #require(r.app.copyJSON())
    try #require(r.app.keepOlder(copy) != nil)
    try #require(r.app.keepOlder(copy) != nil)
    #expect(r.app.deleteScopeWords().contains("2 older workspaces kept on this device."), "\(r.app.deleteScopeWords())")
  }
}
