import Foundation

nonisolated enum DomainFiles {
  enum LoadError: LocalizedError {
    case duplicate(key: String, file: String)
    case invalid(file: String, reason: String)

    var errorDescription: String? {
      switch self {
      case let .duplicate(key, file): "\(file): duplicate-key=\(key)"
      case let .invalid(file, reason): "\(file): \(reason)"
      }
    }
  }

  static func read<Value>(_ url: URL, decode: (Data) throws -> Value) throws -> Value? {
    let data: Data
    do {
      data = try Data(contentsOf: url)
    } catch CocoaError.fileReadNoSuchFile {
      // Missing domain files act like empty files so a new app can launch before adding them.
      return nil
    } catch {
      throw LoadError.invalid(file: url.lastPathComponent, reason: error.localizedDescription)
    }
    do {
      return try decode(data)
    } catch {
      throw LoadError.invalid(file: url.lastPathComponent, reason: error.localizedDescription)
    }
  }

  static func merge<Value>(_ shell: [String: Value], _ domain: [String: Value], from url: URL) throws -> [String: Value] {
    if let key = domain.keys.sorted().first(where: { shell[$0] != nil }) {
      throw LoadError.duplicate(key: key, file: url.lastPathComponent)
    }
    return shell.merging(domain) { shell, _ in shell }
  }

  static func loadForLaunch<Value>(_ load: () throws -> Value) -> Value {
    do {
      return try load()
    } catch {
      fatalError(error.localizedDescription)
    }
  }
}
