import Foundation

public struct Quoted<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    public let value: Value
    public let quote: String

    public init(value: Value, quote: String) {
        self.value = value
        self.quote = quote
    }
}

// ECMAScript trim removes these spaces and line terminators.
let scriptWhitespacePattern = #"[\u0009-\u000D\u0020\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF]"#
private let scriptWhitespace = CharacterSet(charactersIn:
    "\u{0009}\u{000A}\u{000B}\u{000C}\u{000D}\u{0020}\u{00A0}\u{1680}\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}\u{FEFF}"
).union(CharacterSet(charactersIn: Unicode.Scalar(0x2000)!...Unicode.Scalar(0x200A)!))

func trimmed(_ value: String) -> String {
    value.trimmingCharacters(in: scriptWhitespace)
}

public func exactQuote(_ text: String, quote: String) -> Bool {
    !trimmed(quote).isEmpty && text.range(of: quote, options: .literal) != nil
}

private let quotedNumber = try! NSRegularExpression(
    pattern: #"[+-]?(?:(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.[0-9]+)?|\.[0-9]+)"#
)

private let labelNumber = try! NSRegularExpression(
    pattern: #"([+-]?(?:[0-9]+|\.[0-9]+)(?:[.,][0-9]+)*)(?:[ \t]*(kWh|kW|W|V|A)(?![A-Za-z]))?"#,
    options: .caseInsensitive
)

private func labelQuoteWithDifferentUnitSpace(_ quote: String) -> NSRegularExpression? {
    let source = quote as NSString
    let full = NSRange(location: 0, length: source.length)
    let alternatives = labelNumber.matches(in: quote, range: full).compactMap { number -> String? in
        let unit = number.range(at: 2)
        guard unit.location != NSNotFound else { return nil }
        let numberEnd = NSMaxRange(number.range(at: 1))
        let gap = source.substring(with: NSRange(location: numberEnd, length: unit.location - numberEnd))
        guard gap.isEmpty || gap == " " else { return nil }

        let prefix = NSRegularExpression.escapedPattern(for: source.substring(to: numberEnd))
        let symbol = NSRegularExpression.escapedPattern(for: source.substring(with: unit))
        let suffix = NSRegularExpression.escapedPattern(for: source.substring(from: NSMaxRange(unit)))
        // Change one space and require a complete unit symbol at that position in the source.
        return prefix + (gap.isEmpty ? " " : "") + symbol + "(?![A-Za-z])" + suffix
    }
    guard !alternatives.isEmpty else { return nil }
    // Capture the quote in a lookahead so overlapping occurrences can also supply evidence.
    return try? NSRegularExpression(pattern: "(?=(" + alternatives.joined(separator: "|") + "))")
}

private func matchQuote<Value>(
    in source: NSString, quote: String, allowUnitSpace: Bool, check: (NSRange) -> Value?
) -> Value? {
    guard !trimmed(quote).isEmpty else { return nil }
    var start = 0
    while start < source.length {
        let range = NSRange(location: start, length: source.length - start)
        let found = source.range(of: quote, options: .literal, range: range)
        guard found.location != NSNotFound else { break }
        if let value = check(found) { return value }
        start = found.location + 1
    }

    guard allowUnitSpace, let pattern = labelQuoteWithDifferentUnitSpace(quote) else { return nil }
    let full = NSRange(location: 0, length: source.length)
    for found in pattern.matches(in: source as String, range: full) {
        if let value = check(found.range(at: 1)) { return value }
    }
    return nil
}

private let groupedLabelNumber = try! NSRegularExpression(
    pattern: #"\A[+-]?[0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]+)?\z"#
)

private func labelValue(_ source: NSString, match: NSTextCheckingResult, kilowatts: Bool) -> Double? {
    let number = source.substring(with: match.range(at: 1))
    let normalized: String
    if !number.contains(",") {
        normalized = number
    } else if groupedLabelNumber.firstMatch(in: number, range: NSRange(location: 0, length: number.utf16.count)) != nil {
        // A valid thousands grouping takes precedence over a decimal comma.
        normalized = number.replacingOccurrences(of: ",", with: "")
    } else {
        guard number.split(separator: ",").count == 2, !number.contains(".") else { return nil }
        normalized = number.replacingOccurrences(of: ",", with: ".")
    }
    return Double(kilowatts ? normalized + "e3" : normalized)
}

public func labelDecimal(in words: String, field key: String) -> Double? {
    guard let field = LabelAnswer.CodingKeys(rawValue: key) else { return nil }
    let text = trimmed(words)
    let source = text as NSString
    let full = NSRange(location: 0, length: source.length)
    guard let match = labelNumber.firstMatch(in: text, range: full), match.range == full else { return nil }
    let suffix = match.range(at: 2)
    if suffix.location == NSNotFound { return labelValue(source, match: match, kilowatts: false) }
    let unit = source.substring(with: suffix).lowercased()
    switch (field, unit) {
    case (.watts, "w"), (.volts, "v"), (.amps, "a"), (.kwhPerYear, "kwh"):
        return labelValue(source, match: match, kilowatts: false)
    default:
        return nil
    }
}

private func recoverLabelFact(text: String, quote: String, field: LabelAnswer.CodingKeys) -> Quoted<Double>? {
    let source = text as NSString
    let full = NSRange(location: 0, length: source.length)
    let numbers = labelNumber.matches(in: text, range: full)
    // Require a complete number and unit from the source, so "20 W" cannot be cut out of "20 Wh".
    guard let match = matchQuote(in: source, quote: quote, allowUnitSpace: true, check: { found in
        let phrase = trimmed(source.substring(with: found))
        return numbers.first {
            NSIntersectionRange(found, $0.range) == $0.range
                && source.substring(with: $0.range).utf8.elementsEqual(phrase.utf8)
        }
    }) else { return nil }
    let suffix = match.range(at: 2)
    guard suffix.location != NSNotFound else { return nil }

    let exponent: String
    switch (field, source.substring(with: suffix).lowercased()) {
    case (.watts, "kw"):
        exponent = "e3"
    case (.watts, "w"), (.volts, "v"), (.amps, "a"), (.kwhPerYear, "kwh"):
        exponent = ""
    default:
        return nil
    }

    let written = source.substring(with: match.range(at: 1))
    let parts = written.split(separator: ",")
    let normalized: String
    switch parts.count {
    case 1:
        normalized = written
    case 2 where !written.contains("."):
        normalized = parts.joined(separator: parts[1].count == 3 ? "" : ".")
    default:
        return nil
    }
    guard let value = Double(normalized + exponent), value.isFinite else { return nil }
    return Quoted(value: value, quote: quote)
}

public func quotesNumber(_ text: String, fact: Quoted<Double>) -> Bool {
    quotesNumber(text, fact: fact, pattern: quotedNumber) { source, match in
        let number = source.substring(with: match.range).replacingOccurrences(of: ",", with: "")
        return Double(number) == fact.value ? match.range : nil
    }
}

private func quotesLabelNumber(_ text: String, fact: Quoted<Double>, field: LabelAnswer.CodingKeys) -> Bool {
    quotesNumber(text, fact: fact, pattern: labelNumber, allowUnitSpace: true) { source, match in
        let suffix = match.range(at: 2)
        let kilowatts = field == .watts && suffix.location != NSNotFound
            && source.substring(with: suffix).lowercased() == "kw"
        guard labelValue(source, match: match, kilowatts: kilowatts) == fact.value else { return nil }
        return kilowatts ? match.range : match.range(at: 1)
    }
}

private func quotesNumber(
    _ text: String, fact: Quoted<Double>, pattern: NSRegularExpression, allowUnitSpace: Bool = false,
    matchingRange: (NSString, NSTextCheckingResult) -> NSRange?
) -> Bool {
    guard fact.value.isFinite, !trimmed(fact.quote).isEmpty else { return false }
    let source = text as NSString
    let full = NSRange(location: 0, length: source.length)
    let numbers = pattern.matches(in: text, range: full).compactMap { matchingRange(source, $0) }
    guard !numbers.isEmpty else { return false }

    return matchQuote(in: source, quote: fact.quote, allowUnitSpace: allowUnitSpace) { found in
        numbers.first { NSIntersectionRange(found, $0) == $0 }
    } != nil
}

public struct LabelAnswer: Decodable, Equatable, Sendable {
    public var watts: Quoted<Double>?
    public var volts: Quoted<Double>?
    public var amps: Quoted<Double>?
    public var kwhPerYear: Quoted<Double>?

    public init(
        watts: Quoted<Double>? = nil, volts: Quoted<Double>? = nil,
        amps: Quoted<Double>? = nil, kwhPerYear: Quoted<Double>? = nil
    ) {
        self.watts = watts
        self.volts = volts
        self.amps = amps
        self.kwhPerYear = kwhPerYear
    }

    enum CodingKeys: String, CodingKey {
        case watts, volts, amps
        case kwhPerYear = "kwh_per_year"
    }
}

public struct LabelCheck: Decodable, Equatable, Sendable {
    public let facts: LabelAnswer
    public let refused: [String]
    public let flag: String?
}

public func checkLabel(
    text: String, answer: LabelAnswer, limits: WattLimits, omittedFields: [String] = [],
    nullValueQuotes: [String: String] = [:]
) -> LabelCheck {
    var facts = LabelAnswer()
    var refused: [String] = []
    var remainingOmissions = omittedFields.filter { LabelAnswer.CodingKeys(rawValue: $0) != nil }

    func read(_ key: LabelAnswer.CodingKeys, _ fact: Quoted<Double>?, inRange: (Double) -> Bool) -> Quoted<Double>? {
        if fact == nil, let quote = nullValueQuotes[key.rawValue],
           let recovered = recoverLabelFact(text: text, quote: quote, field: key), inRange(recovered.value) {
            remainingOmissions.removeAll { $0 == key.rawValue }
            return recovered
        }
        guard let fact else { return nil }
        guard inRange(fact.value), quotesLabelNumber(text, fact: fact, field: key) else {
            refused.append(key.rawValue)
            return nil
        }
        return fact
    }

    facts.watts = read(.watts, answer.watts) { $0 >= limits.minimum && $0 <= limits.maximum }
    facts.volts = read(.volts, answer.volts) { $0 > 0 }
    facts.amps = read(.amps, answer.amps) { $0 > 0 }
    facts.kwhPerYear = read(.kwhPerYear, answer.kwhPerYear) { $0 >= 0 }

    var flag: String?
    if let watts = facts.watts?.value, let volts = facts.volts?.value, let amps = facts.amps?.value {
        let maximum = volts * amps
        if !maximum.isFinite || abs(watts - maximum) > maximum * (0.15 + Double.ulpOfOne) {
            flag = "check the label"
        }
    }
    refused += remainingOmissions
    return LabelCheck(facts: facts, refused: refused, flag: flag)
}

public func checkLabelText(_ text: String, confirmed: Bool) -> String? {
    confirmed && !trimmed(text).isEmpty ? text : nil
}

public func cloudLabelPhotoBody(image: String, consent: Bool) -> [String: String]? {
    consent && !trimmed(image).isEmpty ? ["image": image] : nil
}

public func cloudLabelTextBody(_ text: String) -> [String: String] {
    ["text": text]
}
