import Foundation

nonisolated struct Workspace: Codable, Equatable, Sendable {
  let id: String
  var name: String
  var schemaVersion = 1
  var revision = 1
  var createdAt: String
  var updatedAt: String
  var currency: String?

  enum CodingKeys: String, CodingKey {
    case id, name, revision, currency
    case schemaVersion = "schema_version"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
  }
}

nonisolated struct AppliedJob: Codable {
  let id: String
}

struct Prefs: Codable, Equatable {
  var schemaVersion = 1
  var deviceId: String
  var tourDone = false
  /// yes, no or unknown, as web and Android write it; the shared prefs schema requires it.
  var privateDevice = "unknown"

  enum CodingKeys: String, CodingKey {
    case schemaVersion = "schema_version"
    case deviceId = "device_id"
    case tourDone = "tour_done"
    case privateDevice = "private_device"
  }

  init(schemaVersion: Int = 1, deviceId: String, tourDone: Bool = false, privateDevice: String = "unknown") {
    self.schemaVersion = schemaVersion
    self.deviceId = deviceId
    self.tourDone = tourDone
    self.privateDevice = privateDevice
  }

  /// Prefs saved before private_device existed still load, as unknown.
  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
    deviceId = try c.decode(String.self, forKey: .deviceId)
    tourDone = try c.decodeIfPresent(Bool.self, forKey: .tourDone) ?? false
    privateDevice = try c.decodeIfPresent(String.self, forKey: .privateDevice) ?? "unknown"
  }
}

struct Consent: Codable, Equatable {
  struct FileGrant: Codable, Equatable {
    var workId: String
    var payloadSha256: String
    var promptVersion: Int
    var grantedAt: String

    enum CodingKeys: String, CodingKey {
      case workId = "work_id"
      case payloadSha256 = "payload_sha256"
      case promptVersion = "prompt_version"
      case grantedAt = "granted_at"
    }
  }

  var schemaVersion = 1
  var ownerKey: String
  var syncOn = false
  var cloudHelpOn = false
  var adult = "unknown"
  var currentCountry: String?
  var textFeatures: [String] = []
  var fileGrants: [FileGrant] = []
  var updatedAt: String

  enum CodingKeys: String, CodingKey {
    case schemaVersion = "schema_version"
    case ownerKey = "owner_key"
    case syncOn = "sync_on"
    case cloudHelpOn = "cloud_help_on"
    case adult
    case currentCountry = "current_country"
    case textFeatures = "text_features"
    case fileGrants = "file_grants"
    case updatedAt = "updated_at"
  }
}

/// The details shown in What goes up.
struct PayloadLogRec: Codable, Equatable, Identifiable {
  var schemaVersion = 1
  var attemptId: String
  var feature: String
  var at: String
  var promptVersion = 1
  var payloadSha256: String
  var contentBytes: Int
  var displayText: String

  var id: String { attemptId }

  enum CodingKeys: String, CodingKey {
    case schemaVersion = "schema_version"
    case attemptId = "attempt_id"
    case feature, at
    case promptVersion = "prompt_version"
    case payloadSha256 = "payload_sha256"
    case contentBytes = "content_bytes"
    case displayText = "display_text"
  }
}
