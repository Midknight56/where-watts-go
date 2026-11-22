import Foundation
import Testing

func sharedURL(filePath: String = #filePath) throws -> URL {
    var folder = URL(fileURLWithPath: filePath).deletingLastPathComponent()
    while true {
        let shared = folder.appending(path: "shared", directoryHint: .isDirectory)
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: shared.appending(path: "logic").path, isDirectory: &isDirectory),
           isDirectory.boolValue {
            return shared
        }
        let parent = folder.deletingLastPathComponent()
        guard parent.path != folder.path else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "shared/logic"])
        }
        folder = parent
    }
}

protocol FixtureCase: Decodable, Sendable, CustomTestStringConvertible {
    var name: String { get }
}

extension FixtureCase {
    var testDescription: String { name }
}

struct FixtureFile<Sample: FixtureCase>: Sendable {
    let path: String

    private struct Contents: Decodable {
        let cases: [Sample]
    }

    func load() throws -> [Sample] {
        try JSONDecoder().decode(Contents.self, from: data()).cases
    }

    func data() throws -> Data {
        try Data(contentsOf: sharedURL().appending(path: "fixtures/\(path)"))
    }

    var coverage: FixtureCoverage {
        FixtureCoverage(path: path, argumentNames: { try load().map(\.name) })
    }
}

struct FixtureCoverage: Sendable {
    let path: String
    let argumentNames: @Sendable () throws -> [String]
}
