import Foundation
import Observation

/// The one cloud ask on screen. A text feature's first cloud send waits here until the person presses Send or Not now
/// on the send sheet; Send keeps the feature's yes, so later sends of that feature go up without the sheet.
@MainActor @Observable
final class WattsAsk {
  static let shared = WattsAsk()
  var request: AppModel.SendRequest?
  private var answer: CheckedContinuation<Bool, Never>?

  func ask(_ request: AppModel.SendRequest) async -> Bool {
    answer?.resume(returning: false)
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
  /// True when this send may go up. A photo was already shown on its own review sheet, so it is only logged. Text asks
  /// the first time per feature; the sheet's Send logs the payload itself.
  func askBeforeCloud(_ request: SendRequest, hasFiles: Bool) async -> Bool {
    if hasFiles || consent.textFeatures.contains(request.feature) { return recordSend(request) }
    guard await WattsAsk.shared.ask(request) else { return false }
    consent.textFeatures.append(request.feature)
    return saveConsent()
  }
}
