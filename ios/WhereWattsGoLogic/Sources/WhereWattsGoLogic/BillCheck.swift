import Foundation

public struct BillAnswer: Decodable, Sendable {
    public var periodStart: Quoted<String>?
    public var periodEnd: Quoted<String>?
    public var kwhBilled: Quoted<Double>?
    public var totalAmount: Quoted<Double>?
    public var fixedCharges: Quoted<Double>?
    public var readingKind: Quoted<ReadingKind>?
    public var previousReading: Quoted<Double>?
    public var currentReading: Quoted<Double>?

    public init(
        periodStart: Quoted<String>? = nil, periodEnd: Quoted<String>? = nil,
        kwhBilled: Quoted<Double>? = nil, totalAmount: Quoted<Double>? = nil, fixedCharges: Quoted<Double>? = nil,
        readingKind: Quoted<ReadingKind>? = nil, previousReading: Quoted<Double>? = nil, currentReading: Quoted<Double>? = nil
    ) {
        self.periodStart = periodStart
        self.periodEnd = periodEnd
        self.kwhBilled = kwhBilled
        self.totalAmount = totalAmount
        self.fixedCharges = fixedCharges
        self.readingKind = readingKind
        self.previousReading = previousReading
        self.currentReading = currentReading
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case periodStart = "period_start"
        case periodEnd = "period_end"
        case kwhBilled = "kwh_billed"
        case totalAmount = "total_amount"
        case fixedCharges = "fixed_charges"
        case readingKind = "reading_kind"
        case previousReading = "prev_reading"
        case currentReading = "curr_reading"
    }
}

public struct BillFields: Codable, Equatable, Sendable {
    public let use: BillUse
    public let fixedCharges: Int?
    public let readingKind: ReadingKind
    public let previousReading: Double?
    public let currentReading: Double?
    public let quotes: [String: String]

    public init(
        use: BillUse, fixedCharges: Int? = nil, readingKind: ReadingKind = .unknown,
        previousReading: Double? = nil, currentReading: Double? = nil, quotes: [String: String] = [:]
    ) {
        self.use = use
        self.fixedCharges = fixedCharges
        self.readingKind = readingKind
        self.previousReading = previousReading
        self.currentReading = currentReading
        self.quotes = quotes
    }

    enum CodingKeys: String, CodingKey {
        case quotes
        case fixedCharges = "fixed_charges"
        case readingKind = "reading_kind"
        case previousReading = "prev_reading"
        case currentReading = "curr_reading"
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        use = try BillUse(from: decoder)
        fixedCharges = try values.decodeIfPresent(Int.self, forKey: .fixedCharges)
        readingKind = try values.decode(ReadingKind.self, forKey: .readingKind)
        previousReading = try values.decodeIfPresent(Double.self, forKey: .previousReading)
        currentReading = try values.decodeIfPresent(Double.self, forKey: .currentReading)
        quotes = try values.decode([String: String].self, forKey: .quotes)
    }

    public func encode(to encoder: any Encoder) throws {
        try use.encode(to: encoder)
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(fixedCharges, forKey: .fixedCharges)
        try values.encode(readingKind, forKey: .readingKind)
        try values.encode(previousReading, forKey: .previousReading)
        try values.encode(currentReading, forKey: .currentReading)
        try values.encode(quotes, forKey: .quotes)
    }
}

public struct PartialBill: Decodable, Equatable, Sendable {
    public fileprivate(set) var periodStart: String?
    public fileprivate(set) var periodEnd: String?
    public let kwhBilled: Double?
    public let totalAmount: Int?
    public let fixedCharges: Int?
    public let readingKind: ReadingKind
    public fileprivate(set) var previousReading: Double?
    public fileprivate(set) var currentReading: Double?
    public fileprivate(set) var quotes: [String: String]

    enum CodingKeys: String, CodingKey {
        case periodStart = "period_start"
        case periodEnd = "period_end"
        case kwhBilled = "kwh_billed"
        case totalAmount = "total_amount"
        case fixedCharges = "fixed_charges"
        case readingKind = "reading_kind"
        case previousReading = "prev_reading"
        case currentReading = "curr_reading"
        case quotes
    }
}

extension PartialBill {
    public init(_ bill: BillFields) {
        self.init(periodStart: bill.use.periodStart, periodEnd: bill.use.periodEnd, kwhBilled: bill.use.kwhBilled,
                  totalAmount: bill.use.totalAmount, fixedCharges: bill.fixedCharges, readingKind: bill.readingKind,
                  previousReading: bill.previousReading, currentReading: bill.currentReading, quotes: bill.quotes)
    }
}

public struct BillCheck: Decodable, Equatable, Sendable {
    public enum Reason: String, Decodable, Sendable {
        case fields, period
        case readingOrder = "reading_order"
    }

    public let ok: Bool
    public let bill: BillFields?
    public let partial: PartialBill?
    public let reason: Reason?
    public let refused: [String]
    public let flag: String?
}

/// Prepare the written value for the unit reader. The bill check still verifies the original quote.
public func billNumberWords(_ words: String, money: Bool, quote: String = "") -> String {
    var value = trimmed(words)
    if money {
        value = value.replacingOccurrences(of: #"^([+-]?)(?:CA|US|C)(?=\$)"#, with: "$1",
                                           options: [.regularExpression, .caseInsensitive])
        value = value.replacingOccurrences(of: #"^([+-]?\$?[+-]?[0-9]+),([0-9]{2})(?!\d|[.,]\d)"#,
                                           with: "$1.$2", options: .regularExpression)
    }
    if let match = leadingSpaceNumber.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)),
       let group = Range(match.range(at: 1), in: value) {
        let digits = value[group]
        let labelled = [value, quote].contains { text in
            let source = text as NSString
            return spaceNumberRanges(in: text).contains { range in
                let written = source.substring(with: range)
                return written.drop(while: { $0 == "+" || $0 == "-" }) == digits
            }
        }
        if labelled {
            value.replaceSubrange(group, with: removeGroupingSpaces(String(digits)))
        }
    }
    return value
}

private let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
private let wordStart = #"(?<![a-zA-Z0-9_])"#
private let wordEnd = #"(?![a-zA-Z0-9_])"#
private let numericDate = try! NSRegularExpression(
    pattern: wordStart + #"([0-9]{1,4})[./-]([0-9]{1,2})[./-]([0-9]{1,4})"# + wordEnd
)

private func quotedDate(_ text: String, _ fact: Quoted<String>) -> Bool {
    guard let (year, month, day) = billDateParts(fact.value), exactQuote(text, quote: fact.quote) else { return false }

    let quote = fact.quote.lowercased()
    let source = quote as NSString
    for match in numericDate.matches(in: quote, range: NSRange(location: 0, length: source.length)) {
        let first = source.substring(with: match.range(at: 1))
        let third = source.substring(with: match.range(at: 3))
        let a = Int(first)
        let b = Int(source.substring(with: match.range(at: 2)))
        let c = Int(third)
        if first.count == 4, a == year, b == month, c == day { return true }
        let matchesYear = (third.count == 4 && c == year) || (third.count == 2 && c == year % 100)
        if matchesYear, (a == month && b == day) || (a == day && b == month) { return true }
    }

    let name = months[month - 1] + "[a-z]*"
    let dayWithSuffix = "0?\(day)(?:st|nd|rd|th)?"
    let spaces = scriptWhitespacePattern + "+"
    let namedDate = wordStart + "(?:\(name)\(spaces)\(dayWithSuffix)|\(dayWithSuffix)\(spaces)\(name))[ ,]+\(year)" + wordEnd
    return quote.range(of: namedDate, options: .regularExpression) != nil
        || datedByRange(text, quote: fact.quote, year: year, month: month, day: day)
}

private func billDateParts(_ date: String) -> (year: Int, month: Int, day: Int)? {
    guard isCalendarDate(date), let year = Int(date.prefix(4)),
          let month = Int(date.dropFirst(5).prefix(2)), let day = Int(date.suffix(2)) else { return nil }
    return (year, month, day)
}

public func billRangeHasDate(_ text: String, _ date: String) -> Bool {
    guard let (year, month, day) = billDateParts(date) else { return false }
    return datedByRange(text, quote: text, year: year, month: month, day: day)
}

private let billDateRanges: [NSRegularExpression] = {
    let month = "(?:\(months.joined(separator: "|")))[a-z]*\\.?"
    let day = #"[0-9]{1,2}(?:st|nd|rd|th)?"#
    let to = #"\s*(?:-|–|—|\bto\b|\bthrough\b|\bthru\b|\buntil\b)\s*"#
    let year = #"(?:,\s*|\s+)([0-9]{4})"#
    return [
        "\\b(\(month)\\s+\(day))(?:\(year))?\(to)((?:\(month)\\s+)?\(day))\(year)\\b",
        "\\b(\(day)(?:\\s+\(month))?)(?:\(year))?\(to)(\(day)\\s+\(month))\(year)\\b",
    ].map { try! NSRegularExpression(pattern: $0, options: .caseInsensitive) }
}()

private func datedByRange(_ text: String, quote: String, year: Int, month: Int, day: Int) -> Bool {
    let source = text as NSString

    func parts(_ words: String) -> (month: Int?, day: Int)? {
        let namedMonth = months.firstIndex { prefix in
            words.range(of: "\\b\(prefix)", options: [.regularExpression, .caseInsensitive]) != nil
        }.map { $0 + 1 }
        guard let range = words.range(of: #"[0-9]{1,2}"#, options: .regularExpression),
              let day = Int(words[range]) else { return nil }
        return (namedMonth, day)
    }

    func covered(_ end: NSRange) -> Bool {
        var from = 0
        while from <= end.location {
            let found = source.range(of: quote, options: .literal, range: NSRange(location: from, length: source.length - from))
            if found.location == NSNotFound || found.location > end.location { return false }
            if NSMaxRange(found) >= NSMaxRange(end) { return true }
            from = found.location + 1
        }
        return false
    }

    for pattern in billDateRanges {
        for range in pattern.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            let first = range.range(at: 1)
            let firstYear = range.range(at: 2)
            let last = range.range(at: 3)
            guard let start = parts(source.substring(with: first)), let end = parts(source.substring(with: last)),
                  let startMonth = start.month ?? end.month, let endMonth = end.month ?? start.month,
                  let endYear = Int(source.substring(with: range.range(at: 4))) else { continue }
            let inferredYear = startMonth * 100 + start.day <= endMonth * 100 + end.day ? endYear : endYear - 1
            let startYear = firstYear.location == NSNotFound ? inferredYear : Int(source.substring(with: firstYear))
            if (startYear == year && startMonth == month && start.day == day && covered(first))
                || (endYear == year && endMonth == month && end.day == day && covered(last)) { return true }
        }
    }
    return false
}

private func billQuoteAsWritten(_ quote: String, in text: String) -> String {
    if text.range(of: quote, options: .literal) != nil { return quote }
    let source = text as NSString
    let lower = text.lowercased() as NSString
    let loweredQuote = quote.lowercased() as NSString
    guard lower.length == source.length, loweredQuote.length == (quote as NSString).length else { return quote }
    let range = lower.range(of: loweredQuote as String, options: .literal)
    return range.location == NSNotFound ? quote : source.substring(with: range)
}

private func toCents(_ value: Double) -> Int? {
    // Convert the shortest decimal spelling without rounding added fractional digits.
    let parts = String(abs(value)).split(separator: ".", omittingEmptySubsequences: false)
    guard let whole = Int(parts[0]), whole <= maximumSafeInteger / 100 else { return nil }
    let fraction = parts.count == 2 ? parts[1] : "0"
    guard (1...2).contains(fraction.count), let fractionValue = Int(fraction) else { return nil }
    let cents = whole * 100 + fractionValue * (fraction.count == 1 ? 10 : 1)
    guard cents <= maximumSafeInteger else { return nil }
    return value < 0 ? -cents : cents
}

public func checkBill(
    text: String, answer: BillAnswer, deviceRules: DeviceReadRules? = nil, omittedFields: [String] = []
) -> BillCheck {
    var quotes: [String: String] = [:]
    var refused: [String] = []

    func read<Value, Output>(
        _ key: BillAnswer.CodingKeys, _ fact: Quoted<Value>?,
        check: (String, Quoted<Value>) -> Bool, convert: (Value) -> Output?
    ) -> Output? {
        guard let fact else { return nil }
        let copied = Quoted(value: fact.value, quote: billQuoteAsWritten(fact.quote, in: text))
        guard check(text, copied), let value = convert(copied.value) else {
            refused.append(key.rawValue)
            return nil
        }
        quotes[key.rawValue] = copied.quote
        return value
    }

    func nonnegative(_ value: Double) -> Double? { value >= 0 ? value : nil }

    func periodDate(_ source: String, _ fact: Quoted<String>) -> Bool {
        if let deviceRules, fact.quote.range(of: deviceRules.nonPeriodDate, options: [.regularExpression, .caseInsensitive]) != nil {
            return false
        }
        return quotedDate(source, fact)
    }
    func money(_ source: String, _ fact: Quoted<Double>) -> Bool {
        quotesNumber(source, fact: fact, money: true)
    }
    func fixedCharge(_ source: String, _ fact: Quoted<Double>) -> Bool {
        if let deviceRules, fact.quote.range(of: deviceRules.otherService, options: [.regularExpression, .caseInsensitive]) != nil {
            return false
        }
        return money(source, fact)
    }
    let start = read(.periodStart, answer.periodStart, check: periodDate) { $0 }
    let end = read(.periodEnd, answer.periodEnd, check: periodDate) { $0 }
    let kwh = read(.kwhBilled, answer.kwhBilled, check: quotesNumber, convert: nonnegative)
    let total = read(.totalAmount, answer.totalAmount, check: money, convert: toCents)
    let fixed = read(.fixedCharges, answer.fixedCharges, check: fixedCharge, convert: toCents)
    let kind = read(.readingKind, answer.readingKind, check: { exactQuote($0, quote: $1.quote) }) { $0 } ?? .unknown
    let previous = read(.previousReading, answer.previousReading, check: quotesNumber, convert: nonnegative)
    let current = read(.currentReading, answer.currentReading, check: quotesNumber, convert: nonnegative)
    refused += omittedFields.filter { BillAnswer.CodingKeys(rawValue: $0) != nil }

    func failure(_ reason: BillCheck.Reason) -> BillCheck {
        var partial = PartialBill(periodStart: start, periodEnd: end, kwhBilled: kwh, totalAmount: total,
                                  fixedCharges: fixed, readingKind: kind, previousReading: previous,
                                  currentReading: current, quotes: quotes)
        switch reason {
        case .fields: break
        case .period:
            partial.periodStart = nil
            partial.periodEnd = nil
            partial.quotes.removeValue(forKey: BillAnswer.CodingKeys.periodStart.rawValue)
            partial.quotes.removeValue(forKey: BillAnswer.CodingKeys.periodEnd.rawValue)
        case .readingOrder:
            partial.previousReading = nil
            partial.currentReading = nil
            partial.quotes.removeValue(forKey: BillAnswer.CodingKeys.previousReading.rawValue)
            partial.quotes.removeValue(forKey: BillAnswer.CodingKeys.currentReading.rawValue)
        }
        return BillCheck(ok: false, bill: nil, partial: partial, reason: reason, refused: refused, flag: nil)
    }

    guard let start, let end, let kwh, let total else { return failure(.fields) }
    guard start < end else { return failure(.period) }
    var flag: String?
    if let previous, let current {
        if current < previous { return failure(.readingOrder) }
        let tolerance = max(current, kwh) * Double.ulpOfOne
        if abs(current - previous - kwh) > tolerance { flag = "bill_kwh_mismatch" }
    }
    let use = BillUse(periodStart: start, periodEnd: end, kwhBilled: kwh, totalAmount: total)
    let bill = BillFields(
        use: use, fixedCharges: fixed, readingKind: kind,
        previousReading: previous, currentReading: current, quotes: quotes
    )
    return BillCheck(ok: true, bill: bill, partial: nil, reason: nil, refused: refused, flag: flag)
}

public struct BillLocalDetails: Sendable {
    public let accountNumber: String?
    public let customerName: String?
    public let serviceAddress: String?

    public init(accountNumber: String? = nil, customerName: String? = nil, serviceAddress: String? = nil) {
        self.accountNumber = accountNumber
        self.customerName = customerName
        self.serviceAddress = serviceAddress
    }
}

public struct BillRecord: Codable, Equatable, Sendable {
    public let id: String
    public let bill: BillFields
    public let split: BillSplit?

    fileprivate init(id: String, bill: BillFields, split: BillSplit?) {
        self.id = id
        self.bill = bill
        self.split = split
    }

    enum CodingKeys: CodingKey { case id, split }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        bill = try BillFields(from: decoder)
        split = try values.decodeIfPresent(BillSplit.self, forKey: .split)
    }

    public func encode(to encoder: any Encoder) throws {
        try bill.encode(to: encoder)
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(split, forKey: .split)
    }
}

public func billSyncRecord(
    id: String, bill: BillFields, split: BillSplit?, localDetails: BillLocalDetails = BillLocalDetails()
) -> BillRecord {
    let local = [localDetails.accountNumber, localDetails.customerName, localDetails.serviceAddress]
        .compactMap { $0.map(trimmed) }
        .filter { !$0.isEmpty }
        .map { $0.lowercased() }
    var quotes: [String: String] = [:]
    for field in BillAnswer.CodingKeys.allCases {
        guard let quote = bill.quotes[field.rawValue] else { continue }
        let lowered = quote.lowercased()
        if !local.contains(where: { lowered.range(of: $0, options: .literal) != nil }) {
            quotes[field.rawValue] = quote
        }
    }
    let allowed = BillFields(
        use: bill.use, fixedCharges: bill.fixedCharges, readingKind: bill.readingKind,
        previousReading: bill.previousReading, currentReading: bill.currentReading, quotes: quotes
    )
    return BillRecord(id: id, bill: allowed, split: split)
}
