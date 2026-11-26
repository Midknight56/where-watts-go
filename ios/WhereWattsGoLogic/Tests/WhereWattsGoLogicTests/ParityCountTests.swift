import Foundation
import Testing

struct ParityCountTests {
    private static let coverage = [
        labelFixtures.coverage, hoursFixtures.coverage, billFixtures.coverage, meterFixtures.coverage,
        rateFixtures.coverage, cutFixtures.coverage, noteFixtures.coverage, savingsFixtures.coverage,
        recordFixtures.coverage, cardIdFixtures.coverage, allDayFixtures.coverage,
    ]

    /// Shared files the app test target replays through the kit.
    /// personal_scan.json: the kit's send scan, replayed by WhereWattsGoTests/PersonalScanTests (all 41 cases).
    /// device-answer-sweep.json: all 16 cases, replayed by WhereWattsGoTests/Domain/PhoneAnswerRepairTests.
    /// logic/phone_bills.json: all four cases, replayed by WhereWattsGoTests/Domain/PhoneBillTests.
    private static let replayedByTheApp = ["logic/personal_scan.json", "device-answer-sweep.json", "logic/phone_bills.json"]

    private static let phoneMeterReplays = ["meter-phone-recount.json", "meter-serial-sweep.json"]
    private static let deviceReadFixtures = ["logic/device_reads.json"]

    /// The recorded raw answers run through the browser request pipeline in web/tests/unit/app/phone-bank.test.ts.
    private static let browserPhoneBank = ["bill", "billphoto", "cuts", "hours", "label", "labelphoto", "meter", "note"]
        .map { "phone-bank/\($0).json" }

    @Test func everyFixtureFileHasAReplay() throws {
        let root = try sharedURL().appending(path: "fixtures")
        let files = try fixturePaths(under: root)
        let replayed = Self.coverage.map(\.path) + Self.replayedByTheApp + Self.phoneMeterReplays
            + Self.deviceReadFixtures + Self.browserPhoneBank
        #expect(replayed.sorted() == files)
    }

    @Test func discoversUnreplayedFilesRegardlessOfFolderOrShape() throws {
        let fs = FileManager.default
        let root = fs.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? fs.removeItem(at: root) }
        for folder in ["ai", "logic", "logic/nested", "new", "local/nested", "sync-payloads/nested"] {
            try fs.createDirectory(at: root.appending(path: folder), withIntermediateDirectories: true)
        }
        let files = [
            "root.json": #"{"source":"example"}"#,
            "ai/no-cases.json": "[]",
            "logic/nested/sample.json": #"{"cases":[]}"#,
            "new/raw.txt": "raw",
            "local/nested/ignored.json": "{}",
            "sync-payloads/nested/ignored.json": "{}",
        ]
        for (path, contents) in files {
            try Data(contents.utf8).write(to: root.appending(path: path))
        }
        let discovered = try fixturePaths(under: root)
        #expect(discovered == ["ai/no-cases.json", "logic/nested/sample.json", "new/raw.txt", "root.json"])
    }

    private func fixturePaths(under root: URL) throws -> [String] {
        func walk(_ directory: URL, prefix: String) throws -> [String] {
            let entries = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey])
            return try entries.flatMap { url -> [String] in
                let name = url.lastPathComponent
                let path = prefix + name
                if try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
                    if prefix.isEmpty && (name == "sync-payloads" || name == "local") { return [] }
                    return try walk(url, prefix: path + "/")
                }
                return [path]
            }
        }

        // Shell fixtures come with the kit shell and are replayed by the shell's own tests, not by this package.
        let shellFixtures: Set<String> = ["logic/bytes_text.json", "workspace-fields.ts", "workspace_fields.sample.json"]
        return try walk(root, prefix: "").filter { !shellFixtures.contains($0) }.sorted()
    }

    @Test(arguments: coverage)
    func countsEveryCaseReplayed(_ fixture: FixtureCoverage) throws {
        let url = try sharedURL().appending(path: "fixtures/\(fixture.path)")
        let json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let rawCases = try #require(json["cases"] as? [[String: Any]])
        // A case is known by its name, or by its id when the file has no names (logic/card_ids.json).
        let names = try rawCases.map { try #require(($0["name"] ?? $0["id"]) as? String) }
        let replayed = try fixture.argumentNames()
        #expect(replayed.count == rawCases.count, "\(fixture.path)")
        #expect(Set(replayed).count == rawCases.count, "\(fixture.path)")
        #expect(replayed.sorted() == names.sorted(), "\(fixture.path)")
    }
}
