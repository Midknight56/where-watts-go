import Foundation
import Observation

/// The one cloud ask on screen. A text feature's first cloud send waits here until the person presses Send or Not now
/// on the send sheet; Send keeps the feature's yes, so later sends of that feature go up without the sheet.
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
  /// True when this send may go up. A photo shows on the send sheet every time and waits for the image tick. Text asks
  /// the first time per feature. The sheet's Send logs the payload itself.
  func askBeforeCloud(_ request: SendRequest, hasFiles: Bool) async -> Bool {
    if hasFiles { return await WattsAsk.shared.ask(request) }
    if consent.textFeatures.contains(request.feature) { return recordSend(request) }
    guard await WattsAsk.shared.ask(request) else { return false }
    consent.textFeatures.append(request.feature)
    return saveConsent()
  }

  /// Before a job is queued: the person sees the exact text on the send sheet unless the feature has a saved yes.
  /// The queued job then runs without a sheet, so it never waits for a person in the background.
  func askBeforeQueue(_ request: SendRequest) async -> Bool {
    if consent.textFeatures.contains(request.feature) { return true }
    guard await WattsAsk.shared.ask(request, queued: true) else { return false }
    consent.textFeatures.append(request.feature)
    return saveConsent()
  }

  /// The send sheet already logged this exact text for this feature.
  func alreadyLogged(_ request: SendRequest) -> Bool {
    payloads.contains { $0.feature == request.feature && $0.payloadSha256 == Self.sha(request.text) }
  }
}
