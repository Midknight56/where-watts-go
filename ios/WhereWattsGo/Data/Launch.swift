import Foundation

enum Launch {
  #if DEBUG
  private static var args: [String] { ProcessInfo.processInfo.arguments }

  static func value(_ flag: String) -> String? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
  }

  static var screen: String? { value("-screen") }
  static var fresh: Bool { args.contains("-fresh") }
  static var offline: Bool { args.contains("-offline") }
  static var seed: Bool { args.contains("-seed") }
  static var fakeModel: Bool { args.contains("-fakeModel") }
  static var modelMissing: Bool { args.contains("-modelMissing") }
  static var modelDownloading: Bool { args.contains("-modelDownloading") }
  /// The scripted model turns ready 2 s after launch, after the first screen is drawn (as a phone's first check can).
  static var modelLate: Bool { args.contains("-modelLate") }
  static var textScale: Double? { value("-textScale").flatMap(Double.init) }
  #else
  static func value(_ flag: String) -> String? { nil }
  static var screen: String? { nil }
  static var fresh: Bool { false }
  static var offline: Bool { false }
  static var textScale: Double? { nil }
  #endif
}
