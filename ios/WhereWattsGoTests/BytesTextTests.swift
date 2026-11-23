import Foundation
import HybridKit
import Testing
@testable import WhereWattsGo

/// shared/fixtures/logic/bytes_text.json: the byte sizes web and Android show, word for word on iOS.
@MainActor
struct BytesTextTests {
  @Test func everyCaseReadsAsTheSharedFixture() throws {
    let url = AppInfo.sharedURL.appending(path: "fixtures/logic/bytes_text.json")
    let cases = try #require(JSONValue(data: Data(contentsOf: url))["cases"]?.arrayValue)
    #expect(!cases.isEmpty)
    for c in cases {
      let input = try #require(c["input"]?.numberValue)
      #expect(Bytes.text(Int(input)) == c["expect"]?.stringValue, "\(c["name"]?.stringValue ?? "")")
    }
  }
}
