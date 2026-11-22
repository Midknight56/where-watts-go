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

public struct BillCheck: Decodable, Equatable, Sendable {
    public enum Reason: String, Decodable, Sendable {
        case fields, period
        case readingOrder = "reading_order"
    }

    public let ok: Bool
    public let bill: BillFields?
    public let reason: Reason?
    public let refused: [String]
    public let flag: String?
}

private let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
private let wordStart = #"(?<![a-zA-Z0-9_])"#
private let wordEnd = #"(?![a-zA-Z0-9_])"#
private let numericDate = try! NSRegularExpression(
    pattern: wordStart + #"([0-9]{1,4})[./-]([0-9]{1,2})[./-]([0-9]{1,4})"# + wordEnd
)

private func quotedDate(_ text: String, _ fact: Quoted<String>) -> Bool {
    guard isCalendarDate(fact.value), exactQuote(text, quote: fact.quote),
          let year = Int(fact.value.prefix(4)),
          let month = Int(fact.value.dropFirst(5).prefix(2)),
          let day = Int(fact.value.suffix(2)) else { return false }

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

public func checkBill(text: String, answer: BillAnswer) -> BillCheck {
    var quotes: [String: String] = [:]
    var refused: [String] = []

    func read<Value, Output>(
        _ key: BillAnswer.CodingKeys, _ fact: Quoted<Value>?,
        check: (String, Quoted<Value>) -> Bool, convert: (Value) -> Output?
    ) -> Output? {
        guard let fact else { return nil }
        guard check(text, fact), let value = convert(fact.value) else {
            refused.append(key.rawValue)
            return nil
        }
        quotes[key.rawValue] = fact.quote
        return value
    }

    func nonnegative(_ value: Double) -> Double? { value >= 0 ? value : nil }

    let start = read(.periodStart, answer.periodStart, check: quotedDate) { $0 }
    let end = read(.periodEnd, answer.periodEnd, check: quotedDate) { $0 }
    let kwh = read(.kwhBilled, answer.kwhBilled, check: quotesNumber, convert: nonnegative)
    let total = read(.totalAmount, answer.totalAmount, check: quotesNumber, convert: toCents)
    let fixed = read(.fixedCharges, answer.fixedCharges, check: quotesNumber, convert: toCents)
    let kind = read(.readingKind, answer.readingKind, check: { exactQuote($0, quote: $1.quote) }) { $0 } ?? .unknown
    let previous = read(.previousReading, answer.previousReading, check: quotesNumber, convert: nonnegative)
    let current = read(.currentReading, answer.currentReading, check: quotesNumber, convert: nonnegative)

    func failure(_ reason: BillCheck.Reason) -> BillCheck {
        BillCheck(ok: false, bill: nil, reason: reason, refused: refused, flag: nil)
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
    return BillCheck(ok: true, bill: bill, reason: nil, refused: refused, flag: flag)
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
