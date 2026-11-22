import Foundation

nonisolated enum S {
  static let table = DomainFiles.loadForLaunch { try load(shared: AppInfo.sharedURL) }

  static func load(shared: URL) throws -> WordTable {
    let tables = shared.appending(path: "tables")
    let common = WordTable(url: tables.appending(path: "strings.en.json")).table
    let defaults = Bundle.main.url(forResource: "shell-strings", withExtension: "json").map { WordTable(url: $0).table } ?? [:]
    let app = AppInfo.read(shared: shared)
    let base = common.merging(defaults) { shared, shell in AppInfo.isShell(shared: app) ? shared : shell }
    let appWords = WordTable(url: tables.appending(path: "app.json")).table.filter { $0.key.contains(".") }
    let inline = appWords.merging(app.strings ?? [:]) { _, nested in nested }
    let useInline = AppInfo.isShell(shared: app) || app.appId == nil
    let shell = base.merging(useInline ? inline : [:]) { _, app in app }
    let url = tables.appending(path: "strings.domain.en.json")
    let domain = try DomainFiles.read(url) { try JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
    return WordTable(table: try DomainFiles.merge(shell, domain, from: url))
  }

  static func t(_ key: String, _ vars: [String: Any] = [:]) -> String {
    table.text(key, vars.mapValues { "\($0)" })
  }
}

nonisolated enum AppInfo {
  static let sharedURL = Bundle.main.url(forResource: "shared", withExtension: nil) ?? Bundle.main.bundleURL.appending(path: "shared")
  private static let values = read(shared: sharedURL)
  private static let useShared = isShell(shared: values)

  struct Settings: Decodable, Sendable {
    var appId: String?
    var name: String?
    var shortName: String?
    var version: String?
    var privacyURL: String?
    var strings: [String: String]?

    enum CodingKeys: String, CodingKey {
      case appId = "app_id"
      case name = "app_name"
      case shortName = "short_name"
      case version, strings
      case privacyURL = "privacy_url"
    }
  }

  static func read(shared: URL) -> Settings {
    let url = shared.appending(path: "tables/app.json")
    let data = try? Data(contentsOf: url)
    return data.flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
  }

  static func isShell(shared: URL) -> Bool { isShell(shared: read(shared: shared)) }

  static func isShell(shared: Settings) -> Bool {
    shared.appId == "com.midknightltd.wherewattsgo"
  }

  static var name: String { (useShared ? values.name : nil) ?? S.t("app.name") }
  static var shortName: String { (useShared ? values.shortName : nil) ?? name }
  static var version: String { (useShared ? values.version : nil) ?? Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1" }
  static var privacyURL: URL? {
    privacyURL(shared: sharedURL)
  }

  static func privacyURL(shared: URL) -> URL? {
    let app = read(shared: shared)
    guard isShell(shared: app), let configured = app.privacyURL else { return nil }
    return URL(string: configured)
  }
}
