import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import WhereWattsGo

final class RecordingAccount: AccountRemote, @unchecked Sendable {
  struct Op { var path: String; var op: String; var data: JSONValue? }
  let inner = FakeAccountRemote(uid: "uid-test")
  private let lock = NSLock()
  private var opsValue: [Op] = []
  var ops: [Op] { lock.withLock { opsValue } }
  private func note(_ op: Op) { lock.withLock { opsValue.append(op) } }

  func signInQuietly() async -> AccountSignIn { await inner.signInQuietly() }
  func write(_ path: String, _ data: JSONValue) async -> RemoteWrite {
    let r = await inner.write(path, data)
    if r == .ok { note(Op(path: path, op: "set", data: data)) }
    return r
  }
  func delete(_ path: String) async -> RemoteWrite {
    let r = await inner.delete(path)
    if r == .ok { note(Op(path: path, op: "delete", data: nil)) }
    return r
  }
  func read(_ path: String) async throws -> JSONValue? { try await inner.read(path) }
  func documents(_ collection: String) async throws -> [RemoteDocument] { try await inner.documents(collection) }
  func markDeletion(_ path: String) async -> RemoteWrite {
    let r = await inner.markDeletion(path)
    if r == .ok { note(Op(path: path, op: "set", data: .object(["schema_version": .number(1), "started_at": .object(["$serverTimestamp": .bool(true)])]))) }
    return r
  }
  func refreshSession() async { await inner.refreshSession() }
  func deleteUser() async -> Bool { await inner.deleteUser() }
}

@MainActor
struct SyncWire {
  let account = RecordingAccount()
  let fixture = WorkspaceFixture()
  let app: AppModel
  var fake: FakeAccountRemote { account.inner }
  static let workspacePath = "users/uid-test/workspaces/\(AppModel.workspaceId)"

  init(syncOn: Bool = true, workspace: Bool = true) {
    app = fixture.makeApp(account: account)
    if syncOn { app.setSync(true) }
    if workspace { #expect(app.startWorkspace(name: "Studio")) }
  }

  @discardableResult
  func rename(_ name: String) -> Workspace {
    var next = app.workspace!
    next.name = name
    next.revision += 1
    next.updatedAt = Dates.stamp()
    #expect(app.commit([("workspace", next.id, next)]))
    return next
  }
}

@MainActor
struct AccountSyncWireTests {
  @Test func withSyncOnTheWorkspaceReachesTheAccount() async throws {
    let wire = SyncWire()
    defer { wire.fixture.cleanUp() }
    await wire.app.syncAccount()
    let record = try #require(wire.fake.stored[SyncWire.workspacePath])
    #expect(record["name"] == .string("Studio"))
    #expect(record["id"] == .string(AppModel.workspaceId))
    #expect(wire.app.signedIn)
    #expect(wire.app.pendingSync == 0)
    #expect(wire.app.syncWords == S.t("chip.synced"))
  }

  @Test func withSyncOffNothingGoesUpUntilItIsTurnedOn() async {
    let wire = SyncWire(syncOn: false)
    defer { wire.fixture.cleanUp() }
    await wire.app.syncAccount()
    #expect(wire.account.ops.isEmpty)
    #expect(wire.app.syncWords == S.t("chip.saved_here"))
    wire.app.setSync(true)
    await wire.app.syncAccount()
    #expect(wire.fake.stored[SyncWire.workspacePath]?["name"] == .string("Studio"))
  }

  @Test func eachRecordGoesUpCutToItsSchema() async throws {
    let wire = SyncWire()
    defer { wire.fixture.cleanUp() }
    await wire.app.syncAccount()
    let record = try #require(wire.fake.stored[SyncWire.workspacePath])
    let fields = try #require(record.objectValue)
    #expect(Set(fields.keys) == ["id", "name", "schema_version", "revision", "created_at", "updated_at"])
    #expect(wire.app.store.passes("workspace.schema.json", record))
  }

  @Test func anUpdateStepsTheRevision() async throws {
    let wire = SyncWire()
    defer { wire.fixture.cleanUp() }
    await wire.app.syncAccount()
    let revision = try #require(wire.fake.stored[SyncWire.workspacePath]?["revision"]?.numberValue)
    wire.rename("New studio")
    await wire.app.syncAccount()
    #expect(wire.fake.stored[SyncWire.workspacePath]?["name"] == .string("New studio"))
    #expect(wire.fake.stored[SyncWire.workspacePath]?["revision"] == .number(revision + 1))
  }

  @Test func anOpenedOlderWorkspaceSyncs() async throws {
    let wire = SyncWire()
    defer { wire.fixture.cleanUp() }
    await wire.app.syncAccount()
    let copy = try #require(wire.app.makeArchive())
    guard case let .ready(key, _, _, _) = wire.app.restore(from: copy) else {
      Issue.record("Workspace copy could not be restored")
      return
    }
    wire.rename("New studio")
    await wire.app.syncAccount()
    try #require(wire.app.openOlderWorkspace(key))
    await wire.app.syncAccount()
    #expect(wire.fake.stored[SyncWire.workspacePath]?["name"] == .string("Studio"))
    #expect(wire.fake.stored[SyncWire.workspacePath]?["revision"] == .number(3))
  }

  @Test func withNoSignalItWaitsAndGoesUpWhenTheSignalComesBack() async {
    let w = SyncWire()
    w.fake.set(online: false)
    await w.app.syncAccount()
    #expect(w.fake.stored.isEmpty)
    #expect(w.app.pendingSync > 0, "the chip counts what waits")
    w.fake.set(online: true)
    await w.app.syncAccount()
    #expect(w.app.pendingSync == 0)
    #expect(w.fake.stored[SyncWire.workspacePath] != nil)
  }

  @Test func withNoSignalASyncedWorkspaceOffersOnlyTheLocalCopy() async {
    let w = SyncWire()
    await w.app.syncAccount()
    #expect(w.app.deleteNeedsSignal == false, "with signal the cloud delete is offered")
    w.app.setOnline(false)
    #expect(w.app.deleteNeedsSignal, "no signal: only Delete local copy")
    #expect(await w.app.deleteMyData() == false, "the cloud delete needs a connection")
    #expect(w.app.lastError == S.t("delete.needs_signal"))
    #expect(await w.app.deleteMyData(withCloud: false))
    #expect(w.app.workspace == nil, "the phone copy went")
    #expect(w.fake.stored[SyncWire.workspacePath] != nil, "the account copy stays")
    #expect(w.fake.userDeleted == false)
  }

  @Test func withSyncOffTheDeleteNeverAsksForSignal() {
    let w = SyncWire(syncOn: false)
    w.app.setOnline(false)
    #expect(w.app.deleteNeedsSignal == false)
  }

  @Test func deleteMyDataEmptiesTheAccountMarkerFirstThenThePhone() async {
    let w = SyncWire()
    await w.app.syncAccount()
    #expect(await w.app.deleteMyData())
    let log = w.fake.log
    #expect(log.first { !$0.hasPrefix("set ") } == "marker users/uid-test/deletion/marker", "the marker before any delete")
    #expect(w.fake.stored.keys.filter { $0.contains("/workspaces/") }.isEmpty, "no workspace record left")
    #expect(w.fake.userDeleted)
    #expect(w.app.workspace == nil, "the phone copy went after")
  }

  @Test func aStoppedAccountDeleteKeepsTheWorkspaceAndSaysSo() async {
    let w = SyncWire()
    await w.app.syncAccount()
    w.fake.refuseMarker(2)
    #expect(await w.app.deleteMyData() == false)
    #expect(w.app.workspace != nil, "the workspace stays")
    #expect(w.app.lastError == S.t("delete.failed"))
    #expect(w.fake.stored[SyncWire.workspacePath] != nil, "nothing in the account was deleted")
    #expect(w.fake.userDeleted == false)
    // Try again finishes.
    #expect(await w.app.deleteMyData())
    #expect(w.app.workspace == nil)
  }

  @Test func withSyncOffDeleteMyDataIsThePhoneOnly() async {
    let w = SyncWire(syncOn: false)
    #expect(await w.app.deleteMyData())
    #expect(w.fake.log.isEmpty, "nothing sent to the account")
    #expect(w.app.workspace == nil)
  }
}
