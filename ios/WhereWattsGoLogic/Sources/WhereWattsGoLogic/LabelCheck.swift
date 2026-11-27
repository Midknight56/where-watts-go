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

private let numberPattern = #"[+-]?(?:(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.[0-9]+)?|\.[0-9]+)"#
private let quotedNumber = try! NSRegularExpression(pattern: numberPattern)
private let decimalComma = #"[+-]?[0-9]+,[0-9]{2}"#
private let quotedMoney = try! NSRegularExpression(pattern: #"(?<![\d.,])"# + decimalComma + #"(?!\d|[.,]\d)|"# + numberPattern)
private let spaceNumberPattern = #"[0-9]{1,3}(?:[ \u00a0\u202f][0-9]{3})+(?:\.[0-9]+)?(?!\d|[.,]\d)"#
let leadingSpaceNumber = try! NSRegularExpression(pattern: #"^[+-]?\$?[+-]?("# + spaceNumberPattern + ")")
private let spaceNumber = try! NSRegularExpression(pattern: #"(?<![\d.,])[+-]?"# + spaceNumberPattern)
private let readingLabel = try! NSRegularExpression(
    pattern: #"(?:\p{Sc}|\b(?:total(?:[ \t]+(?:kwh|amount|due))?|amount(?:[ \t]+due)?|balance(?:[ \t]+due)?|montant|fixed[ \t]+charges|(?:previous|current)[ \t]+reading|kwh|watts|volts|amps))[ \t]*:?[ \t]*$"#,
    options: .caseInsensitive
)
private let currencyAfter = try! NSRegularExpression(pattern: #"^[ \t\u00a0\u202f]*\p{Sc}"#)
private let unitGap = try! NSRegularExpression(pattern: #"[0-9]( ?)(kWh|kW|Hz|mA|W|V|A)"#, options: .caseInsensitive)

func spaceNumberRanges(in text: String) -> [NSRange] {
    let full = NSRange(text.startIndex..., in: text)
    return spaceNumber.matches(in: text, range: full).map(\.range).filter { range in
        let before = NSRange(location: 0, length: range.location)
        let after = NSRange(location: NSMaxRange(range), length: full.length - NSMaxRange(range))
        return readingLabel.firstMatch(in: text, range: before) != nil
            || currencyAfter.firstMatch(in: text, range: after) != nil
    }
}

func removeGroupingSpaces(_ digits: String) -> String {
    digits.replacingOccurrences(of: #"[ \u00a0\u202f]"#, with: "", options: .regularExpression)
}

private let labelNumber = try! NSRegularExpression(
    pattern: #"([+-]?(?:[0-9]+|\.[0-9]+)(?:[.,][0-9]+)*)(?:[ \t]*(kWh|kW|W|V|A)(?![A-Za-z]))?"#,
    options: .caseInsensitive
)

private func labelQuoteWithDifferentUnitSpace(_ quote: String) -> NSRegularExpression? {
    let source = quote as NSString
    let full = NSRange(location: 0, length: source.length)
    let alternatives = unitGap.matches(in: quote, range: full).map { match in
        let gap = match.range(at: 1)
        let unit = match.range(at: 2)
        let prefix = NSRegularExpression.escapedPattern(for: source.substring(to: gap.location))
        let symbol = NSRegularExpression.escapedPattern(for: source.substring(with: unit))
        let suffix = NSRegularExpression.escapedPattern(for: source.substring(from: NSMaxRange(unit)))
        return prefix + (gap.length == 0 ? " " : "") + symbol + #"(?![\p{L}\p{M}\p{N}_])"# + suffix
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
    guard let (match, writtenQuote) = matchQuote(in: source, quote: quote, allowUnitSpace: true, check: { found in
        let phrase = trimmed(source.substring(with: found))
        let number = numbers.first {
            NSIntersectionRange(found, $0.range) == $0.range
                && source.substring(with: $0.range).utf8.elementsEqual(phrase.utf8)
        }
        return number.map { ($0, source.substring(with: found)) }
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
    return Quoted(value: value, quote: writtenQuote)
}

public func quotesNumber(_ text: String, fact: Quoted<Double>) -> Bool {
    quotesNumber(text, fact: fact, money: false)
}

func quotesNumber(_ text: String, fact: Quoted<Double>, money: Bool) -> Bool {
    numberQuote(text, fact: fact, pattern: money ? quotedMoney : quotedNumber) { source, match in
        let written = source.substring(with: match.range)
        let separator = money && written.wholeMatch(of: #/[+-]?[0-9]+,[0-9]{2}/#) != nil ? "." : ""
        return Double(written.replacingOccurrences(of: ",", with: separator)) == fact.value ? match.range : nil
    } != nil
}

private func labelNumberQuote(_ text: String, fact: Quoted<Double>, field: LabelAnswer.CodingKeys) -> String? {
    numberQuote(text, fact: fact, pattern: labelNumber, allowUnitSpace: true) { source, match in
        let suffix = match.range(at: 2)
        let kilowatts = field == .watts && suffix.location != NSNotFound
            && source.substring(with: suffix).lowercased() == "kw"
        guard labelValue(source, match: match, kilowatts: kilowatts) == fact.value else { return nil }
        return kilowatts ? match.range : match.range(at: 1)
    }
}

private func numberQuote(
    _ text: String, fact: Quoted<Double>, pattern: NSRegularExpression, allowUnitSpace: Bool = false,
    matchingRange: (NSString, NSTextCheckingResult) -> NSRange?
) -> String? {
    guard fact.value.isFinite, !trimmed(fact.quote).isEmpty else { return nil }
    let source = text as NSString
    let full = NSRange(location: 0, length: source.length)
    let grouped = spaceNumberRanges(in: text)
    let numbers = grouped.filter { Double(removeGroupingSpaces(source.substring(with: $0))) == fact.value }
        + pattern.matches(in: text, range: full).compactMap { match in
            guard !grouped.contains(where: { NSLocationInRange(match.range.location, $0) }) else { return nil }
            return matchingRange(source, match)
        }
    guard !numbers.isEmpty else { return nil }

    return matchQuote(in: source, quote: fact.quote, allowUnitSpace: allowUnitSpace) { found in
        numbers.contains { NSIntersectionRange(found, $0) == $0 } ? source.substring(with: found) : nil
    }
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
        guard inRange(fact.value), let quote = labelNumberQuote(text, fact: fact, field: key) else {
            refused.append(key.rawValue)
            return nil
        }
        return Quoted(value: fact.value, quote: quote)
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
