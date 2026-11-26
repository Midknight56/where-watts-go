import Foundation

private let cutSlots = ["SAVE_MONEY", "SAVE_KWH", "HOURS", "HOURS_NOW"]
private let noteSlots = ["NAME", "ACCOUNT", "READINGS_TABLE", "BILL_DATE"]
private let slotPattern = try! NSRegularExpression(pattern: #"\{\{([A-Z][A-Z_]*)\}\}"#)
private let bareEnergy = try! NSRegularExpression(
    pattern: #"\{\{SAVE_KWH\}\}(?!\s*(?:kWh|kilowatt))"#, options: .caseInsensitive
)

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

public func builtinNote(_ kind: NoteCase, strings: DomainStrings) -> NoteText {
    let body = kind == .estimated ? strings.noteBodyEstimated : strings.noteBodyReadingsDiffer
    return NoteText(subject: strings.noteSubject, body: body)
}

public struct CloudCutsBody: Encodable, Sendable {
    public let thingNames: [String]
    public let slots: [String]

    enum CodingKeys: String, CodingKey {
        case thingNames = "thing_names"
        case slots
    }
}

public func cloudCutsBody(thingNames: [String]) -> CloudCutsBody {
    CloudCutsBody(thingNames: thingNames, slots: cutSlots.map { "{{\($0)}}" })
}

public func cloudNoteBody(kind: NoteCase) -> [String: String] {
    ["kind": kind.rawValue]
}
