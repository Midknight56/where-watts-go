import Foundation
import Observation

/// The one cloud ask on screen. Each request waits here for Send or Not now.
@MainActor @Observable
final class WattsAsk {
  static let shared = WattsAsk()
  /// The failure detail when the person pressed Not now on a photo send.
  nonisolated static let notNow = "not_now"
  var request: AppModel.SendRequest?
  /// The ask is for a job that waits in the queue: it may be answered offline, and nothing is logged until it sends.
  private(set) var queued = false
  private var answer: CheckedContinuation<Bool, Never>?

  func ask(_ request: AppModel.SendRequest, queued: Bool = false) async -> Bool {
    answer?.resume(returning: false)
    self.queued = queued
    self.request = request
    return await withCheckedContinuation { answer = $0 }
  }

  func finish(_ yes: Bool) {
    request = nil
    answer?.resume(returning: yes)
    answer = nil
  }
}

extension AppModel {
  /// Send logs this request on the sheet. A photo also waits for the image tick.
  func askBeforeCloud(_ request: SendRequest) async -> Bool {
    await WattsAsk.shared.ask(request)
  }

  /// The person sees the exact text before this job is queued, even while offline.
  func askBeforeQueue(_ request: SendRequest) async -> Bool {
    await WattsAsk.shared.ask(request, queued: true)
  }

  /// The send sheet already logged this exact text for this feature.
  func alreadyLogged(_ request: SendRequest) -> Bool {
    payloads.contains { $0.feature == request.feature && $0.payloadSha256 == Self.sha(request.text) }
  }
}
