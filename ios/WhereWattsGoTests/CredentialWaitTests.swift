import HybridKit
import HybridKitTesting
import Testing
import WhereWattsGoLogic
@testable import WhereWattsGo

@MainActor
struct CredentialWaitTests {
  @Test func withoutUIDShowsSignInWaitUntilTheAnswer() async throws {
    try await checkWait(uid: nil, retry: .answer(#"{"digits":"1000"}"#, source: .inCloud),
                        words: "Still waiting for sign in.")
  }

  @Test func withUIDShowsCloudWaitUntilTheFailure() async throws {
    try await checkWait(uid: "signed-in-test-user", retry: .fail(.appCheck), words: "Waiting for the cloud.")
  }

  private func checkWait(uid: String?, retry: FakeBackend.Step, words: String) async throws {
    let (refresh, release) = AsyncStream<Void>.makeStream()
    let backend = FakeBackend([.fail(.appCheck), retry]) {
      for await _ in refresh {}
    }
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(backend: backend, credentialClock: FakeClock())
    let linker = WorkspaceLinker()
    linker.currentUID = uid
    app.linker = linker
    try #require(app.startTestWorkspace(name: "Studio"))
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: "US")
    app.setCloudHelp(true)
    #expect(app.wattsCredentialWait(for: .meter) == nil)

    let call = Task {
      await app.wattsAnswer(AppModel.wattsSpec(.meter), MeterPhotoAnswer.self, approved: true)
    }
    for _ in 0..<100 {
      if app.wattsCredentialWait(for: .meter) != nil { break }
      try? await Task.sleep(for: .milliseconds(10))
    }
    #expect(app.wattsCredentialWait(for: .meter) == words)
    #expect(app.wattsCredentialWait(for: .label) == nil)

    release.finish()
    let result = await call.value
    #expect(app.wattsCredentialWait(for: .meter) == nil)
    #expect(backend.refreshCount == 1)
    #expect(backend.requests.count == 2)
    switch result {
    case .success(let answer):
      #expect(uid == nil)
      #expect(answer.value.digits == "1000")
    case .failure(let error):
      #expect(uid != nil)
      #expect(error.kind == .appCheck)
    }
  }
}
