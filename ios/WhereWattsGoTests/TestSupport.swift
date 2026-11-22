import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import WhereWattsGo

@MainActor
struct Rig {
  let fixture = WorkspaceFixture()
  let app: AppModel

  init(steps: [FakeBackend.Step] = [], workspace: Bool = true, online: Bool = true) {
    app = fixture.makeApp(steps: steps, online: online)
    if workspace { #expect(app.startTestWorkspace(name: "Studio")) }
  }

  static let sharedURL = Bundle.main.url(forResource: "shared", withExtension: nil)!
}

@MainActor
struct WorkspaceFixture {
  private let id = "where-watts-go-tests-\(UUID().uuidString)"
  private var folder: URL { FileManager.default.temporaryDirectory.appending(path: id) }

  func makeApp(steps: [FakeBackend.Step] = [], account: (any AccountRemote)? = nil, online: Bool = true,
               finishedJobHandlers: [String: (CloudJob, Workspace) -> Workspace?] = [:]) -> AppModel {
    AppModel(folder: folder, defaults: UserDefaults(suiteName: id)!,
             backend: FakeBackend(steps), online: online, account: account,
             now: { "2026-11-22" }, finishedJobHandlers: finishedJobHandlers)
  }

  func cleanUp() {
    try? FileManager.default.removeItem(at: folder)
    UserDefaults(suiteName: id)?.removePersistentDomain(forName: id)
  }
}

extension AppModel {
  @discardableResult
  func startTestWorkspace(name: String) -> Bool { startWorkspace(name: name, fields: WorkspaceSample.fields) }
}

