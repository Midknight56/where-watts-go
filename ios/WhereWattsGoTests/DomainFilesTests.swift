import Foundation
import HybridKit
import Testing
@testable import WhereWattsGo

@MainActor
struct DomainFilesTests {
  @Test func emptyDomainFilesLeaveShellTablesUnchanged() throws {
    try withShared { shared in
      // Missing domain files act like empty files, so the shell can load before an app adds them.
      let words = try S.load(shared: shared)
      let events = try EventTable(url: shared.appending(path: "tables/events.json"))
      let schema = try workspaceSchema(shared)
      #expect(words.text("setup.title") == "Set up")
      #expect(events.names == ["setup_start"])
      #expect(schema["properties"]?["name"] == .object(["type": .string("string")]))

      try writeDomainFiles(in: shared)
      #expect(try S.load(shared: shared).table == words.table)
      #expect(try EventTable(url: shared.appending(path: "tables/events.json")).names == events.names)
      #expect(try workspaceSchema(shared) == schema)
    }
  }

  @Test func newDomainEntriesAreReadable() throws {
    try withShared { shared in
      try writeDomainFiles(
        in: shared,
        strings: #"{"domain.title":"Domain title"}"#,
        events: #"{"domain_open":{"count":"int"}}"#,
        fields: #"{"color":{"type":"string"}}"#
      )
      let words = try S.load(shared: shared)
      let events = try EventTable(url: shared.appending(path: "tables/events.json"))
      let schema = try workspaceSchema(shared)
      #expect(words.text("domain.title") == "Domain title")
      #expect(words.text("setup.title") == "Set up")
      #expect(events.allows("domain_open", ["count": .number(1)]))
      #expect(events.knows("setup_start"))
      #expect(schema["properties"]?["color"] == .object(["type": .string("string")]))
      #expect(schema["properties"]?["name"] == .object(["type": .string("string")]))
    }
  }

  @Test func duplicateStringNamesTheClashingKey() throws {
    try withShared { shared in
      try writeDomainFiles(in: shared, strings: #"{"setup.title":"Override"}"#)
      #expect {
        _ = try S.load(shared: shared)
      } throws: { error in
        error.localizedDescription.contains("setup.title")
      }
    }
  }

  @Test func theAppBundlesDomainStringsOnlyInShared() throws {
    let app = try #require(Bundle.main.resourceURL)
    let enumerator = try #require(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil))
    let wordFiles = enumerator.compactMap { $0 as? URL }.filter {
      $0.lastPathComponent == "watts-strings.json" || $0.lastPathComponent == "strings.domain.en.json"
    }
    #expect(wordFiles == [app.appending(path: "shared/tables/strings.domain.en.json")])
  }

  @Test func duplicateEventNamesTheClashingKey() throws {
    try withShared { shared in
      try writeDomainFiles(in: shared, events: #"{"setup_start":{}}"#)
      #expect {
        _ = try EventTable(url: shared.appending(path: "tables/events.json"))
      } throws: { error in
        error.localizedDescription.contains("setup_start")
      }
    }
  }

  @Test func duplicateWorkspaceFieldNamesTheClashingKey() throws {
    try withShared { shared in
      try writeDomainFiles(in: shared, fields: #"{"name":{"type":"integer"}}"#)
      #expect {
        _ = try workspaceSchema(shared)
      } throws: { error in
        error.localizedDescription.contains("name")
      }
    }
  }

  private func workspaceSchema(_ shared: URL) throws -> JSONValue {
    try #require(Schemas.load(shared: shared)["workspace.schema.json"]).schema
  }

  private func withShared(_ run: (URL) throws -> Void) throws {
    let shared = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: shared) }
    for directory in ["tables", "schemas"] {
      try FileManager.default.createDirectory(at: shared.appending(path: directory), withIntermediateDirectories: true)
    }
    try write(#"{"app_id":"com.midknightltd.wherewattsgo","strings":{"setup.title":"Set up"}}"#,
              to: "tables/app.json", in: shared)
    try write(#"{"setup_start":{}}"#, to: "tables/events.json", in: shared)
    try write(#"{"type":"object","additionalProperties":false,"properties":{"name":{"type":"string"}}}"#,
              to: "schemas/workspace.schema.json", in: shared)
    try run(shared)
  }

  private func writeDomainFiles(in shared: URL, strings: String = "{}", events: String = "{}", fields: String = "{}") throws {
    try write(strings, to: "tables/strings.domain.en.json", in: shared)
    try write(events, to: "tables/events.domain.json", in: shared)
    try write(#"{"type":"object","properties":\#(fields)}"#, to: "schemas/workspace_fields.schema.json", in: shared)
  }

  private func write(_ json: String, to path: String, in shared: URL) throws {
    try Data(json.utf8).write(to: shared.appending(path: path))
  }
}
