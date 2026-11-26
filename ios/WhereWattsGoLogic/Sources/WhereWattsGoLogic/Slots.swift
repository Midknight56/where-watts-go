import Foundation

private let cutSlots = ["SAVE_MONEY", "SAVE_KWH", "HOURS", "HOURS_NOW"]
private let noteSlots = ["NAME", "ACCOUNT", "READINGS_TABLE", "BILL_DATE"]
private let slotPattern = try! NSRegularExpression(pattern: #"\{\{([A-Z][A-Z_]*)\}\}"#)
private let bareEnergy = try! NSRegularExpression(
    pattern: #"\{\{SAVE_KWH\}\}(?!\s*(?:kWh|kilowatt))"#, options: .caseInsensitive
)
private let cutNameWord = try! NSRegularExpression(pattern: #"[\p{L}\p{M}\p{N}]+"#)
private let noteRequestForm = try! NSRegularExpression(pattern: #"\ACould you please [a-z ?.]*[?.]\z"#)

public struct WritingWords: Decodable, Sendable {
    fileprivate let cut: [String]
    fileprivate let note: Set<String>
    fileprivate let numbers: Set<String>
    fileprivate let cutNamePattern: String

    enum CodingKeys: String, CodingKey {
        case cut, note, numbers
        case cutNamePattern = "cut_name_pattern"
    }
}

public struct CutText: Decodable, Equatable, Sendable {
    public let thingName: String
    public let text: String

    public init(thingName: String, text: String) {
        self.thingName = thingName
        self.text = text
    }

    enum CodingKeys: String, CodingKey {
        case thingName = "thing_name"
        case text
    }
}

public struct NoteText: Decodable, Equatable, Sendable {
    public let subject: String
    public let body: String

    public init(subject: String, body: String) {
        self.subject = subject
        self.body = body
    }
}

public enum NoteCase: String, Sendable {
    case estimated
    case readingsDiffer = "readings_differ"
}

public func checkCutTip(_ cut: CutText, names: [String], words: WritingWords) -> Bool {
    guard let first = names.first, cut.thingName.utf8.elementsEqual(first.utf8) else { return false }
    let start = words.cut.joined(separator: " ")
    let expected = "\(start.prefix(1).uppercased())\(start.dropFirst()) \(first)."
    guard cut.text.utf8.elementsEqual(expected.utf8),
          first.range(of: "\\A(?:\(words.cutNamePattern))\\z", options: .regularExpression) != nil,
          cut.text.utf8.split(separator: UInt8(ascii: " "), omittingEmptySubsequences: false).count <= 12 else {
        return false
    }

    let firstWords = cutNameWords(first)
    guard words.numbers.isDisjoint(with: firstWords) else { return false }
    let mentioned = " the \(firstWords.joined(separator: " ")) "
    return names.dropFirst().allSatisfy { name in
        let other = " \(cutNameWords(name).joined(separator: " ")) "
        return mentioned.range(of: other, options: .literal) == nil
    }
}

private func cutNameWords(_ name: String) -> [String] {
    let lower = name.lowercased()
    let source = lower as NSString
    return cutNameWord.matches(in: lower, range: NSRange(location: 0, length: source.length)).map {
        source.substring(with: $0.range)
    }
}

public func checkNoteRequest(_ body: String, kind: NoteCase, words: WritingWords) -> Bool {
    guard noteRequestForm.firstMatch(in: body, range: NSRange(body.startIndex..., in: body)) != nil else { return false }
    let request = body.dropLast().lowercased().split(separator: " ", omittingEmptySubsequences: false).map(String.init)
    let topic = kind == .estimated ? ["estimate", "estimated"] : ["reading", "readings"]
    return request.count <= 25 && words.note.isSuperset(of: request) && topic.contains(where: request.contains)
}

public enum TextRefusal: String, Decodable, Sendable {
    case digits, thing, slots
}

public struct TextCheck: Equatable, Sendable {
    public let ok: Bool
    public let reason: TextRefusal?

    public init(ok: Bool, reason: TextRefusal? = nil) {
        self.ok = ok
        self.reason = reason
    }
}

public struct FilledCut: Decodable, Equatable, Sendable {
    public let ok: Bool
    public let reason: TextRefusal?
    public let text: String?

    public init(ok: Bool, reason: TextRefusal? = nil, text: String? = nil) {
        self.ok = ok
        self.reason = reason
        self.text = text
    }
}

public struct FilledNote: Decodable, Equatable, Sendable {
    public let ok: Bool
    public let reason: TextRefusal?
    public let subject: String?
    public let body: String?

    public init(ok: Bool, reason: TextRefusal? = nil, subject: String? = nil, body: String? = nil) {
        self.ok = ok
        self.reason = reason
        self.subject = subject
        self.body = body
    }
}

private func hasDigit(_ text: String) -> Bool {
    text.unicodeScalars.contains { $0.properties.generalCategory == .decimalNumber }
}

public func checkCutText(_ cut: CutText, names: [String]) -> TextCheck {
    if hasDigit(cut.text) { return TextCheck(ok: false, reason: .digits) }
    guard names.contains(where: { $0.utf8.elementsEqual(cut.thingName.utf8) }) else {
        return TextCheck(ok: false, reason: .thing)
    }
    return TextCheck(ok: true)
}

public func checkNoteText(_ note: NoteText) -> TextCheck {
    if hasDigit(note.subject) || hasDigit(note.body) { return TextCheck(ok: false, reason: .digits) }
    return TextCheck(ok: true)
}

private func fillSlots(_ parts: [String], required: [String], values: [String: String]) -> [String]? {
    let expected = Set(required)
    var found: Set<String> = []
    var filled: [String] = []
    for part in parts {
        let source = part as NSString
        let result = NSMutableString(string: part)
        let matches = slotPattern.matches(in: part, range: NSRange(location: 0, length: source.length))
        for match in matches.reversed() {
            let name = source.substring(with: match.range(at: 1))
            guard expected.contains(name), let value = values[name], !trimmed(value).isEmpty else { return nil }
            found.insert(name)
            result.replaceCharacters(in: match.range, with: value)
        }
        let text = result as String
        guard text.range(of: "{{", options: .literal) == nil,
              text.range(of: "}}", options: .literal) == nil else { return nil }
        filled.append(text)
    }
    return found == expected ? filled : nil
}

public func fillCut(
    _ cut: CutText, names: [String], saving: Savings, currency: String, locale: String = "en-US"
) -> FilledCut {
    let check = checkCutText(cut, names: names)
    guard check.ok else { return FilledCut(ok: false, reason: check.reason) }

    var values = [
        "SAVE_KWH": formatReviewNumber(saving.kwh, locale: locale),
        "HOURS": formatReviewNumber(saving.hours, locale: locale),
        "HOURS_NOW": formatReviewNumber(saving.hoursNow, locale: locale),
    ]
    if let cost = saving.cost {
        values["SAVE_MONEY"] = formatWholeCost(cost, currency: currency, locale: locale)
    }
    let text = bareEnergy.stringByReplacingMatches(
        in: cut.text, range: NSRange(cut.text.startIndex..., in: cut.text), withTemplate: "{{SAVE_KWH}} kWh"
    )
    guard let filled = fillSlots([text], required: cutSlots, values: values) else {
        return FilledCut(ok: false, reason: .slots)
    }
    return FilledCut(ok: true, text: filled[0])
}

public func fillNote(_ note: NoteText, values: [String: String]) -> FilledNote {
    let check = checkNoteText(note)
    guard check.ok else { return FilledNote(ok: false, reason: check.reason) }
    guard let filled = fillSlots([note.subject, note.body], required: noteSlots, values: values) else {
        return FilledNote(ok: false, reason: .slots)
    }
    return FilledNote(ok: true, subject: filled[0], body: filled[1])
}

public func builtinCut(thingName: String, strings: DomainStrings) -> CutText {
    CutText(thingName: thingName, text: strings.cutBuiltin)
}

public func builtinNote(_ kind: NoteCase, request: String? = nil, strings: DomainStrings) -> NoteText {
    let body = request.map { strings.noteBodyRequest.replacingOccurrences(of: "{{REQUEST}}", with: $0) }
        ?? (kind == .estimated ? strings.noteBodyEstimated : strings.noteBodyReadingsDiffer)
    return NoteText(subject: strings.noteSubject, body: body)
}

public struct CloudCutsBody: Encodable, Sendable {
    public let thingNames: [String]

    enum CodingKeys: String, CodingKey {
        case thingNames = "thing_names"
    }
}

public func cloudCutsBody(thingNames: [String]) -> CloudCutsBody {
    CloudCutsBody(thingNames: thingNames)
}

public func cloudNoteBody(kind: NoteCase) -> [String: String] {
    ["kind": kind.rawValue]
}
