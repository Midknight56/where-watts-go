import Foundation

public struct ThingUse: Decodable, Equatable, Sendable {
    public let name: String
    public let watts: Double?
    public let volts: Double?
    public let amps: Double?
    public let kwhPerYear: Double?
    public let hoursPerDay: Double
    public let dutyPercent: Double

    public init(
        name: String, watts: Double? = nil, volts: Double? = nil, amps: Double? = nil,
        kwhPerYear: Double? = nil, hoursPerDay: Double, dutyPercent: Double
    ) {
        self.name = name
        self.watts = watts
        self.volts = volts
        self.amps = amps
        self.kwhPerYear = kwhPerYear
        self.hoursPerDay = hoursPerDay
        self.dutyPercent = dutyPercent
    }

    enum CodingKeys: String, CodingKey {
        case name, watts, volts, amps
        case kwhPerYear = "kwh_per_year"
        case hoursPerDay = "hours_per_day"
        case dutyPercent = "duty_percent"
    }
}

public struct BillUse: Codable, Equatable, Sendable {
    public let periodStart: String
    public let periodEnd: String
    public let kwhBilled: Double
    public let totalAmount: Int

    public init(periodStart: String, periodEnd: String, kwhBilled: Double, totalAmount: Int) {
        self.periodStart = periodStart
        self.periodEnd = periodEnd
        self.kwhBilled = kwhBilled
        self.totalAmount = totalAmount
    }

    enum CodingKeys: String, CodingKey {
        case periodStart = "period_start"
        case periodEnd = "period_end"
        case kwhBilled = "kwh_billed"
        case totalAmount = "total_amount"
    }
}

public struct Reading: Codable, Equatable, Sendable {
    public let at: String
    public let value: Double

    public init(at: String, value: Double) {
        self.at = at
        self.value = value
    }
}

public enum ReadingKind: String, Codable, Sendable {
    case read, estimated, unknown
}

public struct EnergyUse: Equatable, Sendable {
    public enum Source: String, Sendable {
        case watts
        case labelMaximum = "label_maximum"
        case kwhPerYear = "kwh_per_year"
        case unknown
    }

    public let source: Source
    public let watts: Double?
    public let kwh: Double?

    public init(source: Source, watts: Double?, kwh: Double?) {
        self.source = source
        self.watts = watts
        self.kwh = kwh
    }
}

private func kwhForWatts(_ watts: Double, hours: Double, duty: Double) -> Double {
    watts * hours * duty / 100_000
}

public func energyPerDay(_ thing: ThingUse) -> EnergyUse {
    if let watts = thing.watts {
        return EnergyUse(source: .watts, watts: watts, kwh: kwhForWatts(watts, hours: thing.hoursPerDay, duty: thing.dutyPercent))
    }
    if let volts = thing.volts, let amps = thing.amps {
        let maximum = volts * amps
        return EnergyUse(
            source: .labelMaximum, watts: maximum, kwh: kwhForWatts(maximum, hours: thing.hoursPerDay, duty: thing.dutyPercent)
        )
    }
    if let yearly = thing.kwhPerYear {
        return EnergyUse(source: .kwhPerYear, watts: nil, kwh: yearly / 365)
    }
    return EnergyUse(source: .unknown, watts: nil, kwh: nil)
}

private func calendarDay(_ date: String) -> Int? {
    // ISO dates use the proleptic Gregorian calendar, including year zero.
    guard date.wholeMatch(of: #/[0-9]{4}-[0-9]{2}-[0-9]{2}/#) != nil,
          let year = Int(date.prefix(4)),
          let month = Int(date.dropFirst(5).prefix(2)),
          let day = Int(date.suffix(2)),
          (1...12).contains(month) else { return nil }

    let leap = year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400))
    let months = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    guard (1...months[month - 1]).contains(day) else { return nil }

    let previousLeapDays = (year + 3) / 4 - (year + 99) / 100 + (year + 399) / 400
    return year * 365 + previousLeapDays + months.prefix(month - 1).reduce(0, +) + day
}

public func isCalendarDate(_ date: String) -> Bool {
    calendarDay(date) != nil
}

public func periodDays(_ start: String, _ end: String) -> Int? {
    guard let first = calendarDay(start), let last = calendarDay(end), first < last else { return nil }
    return last - first
}

public struct AllInRate: Equatable, Sendable {
    public let totalCents: Int
    public let kwh: Double

    public init(totalCents: Int, kwh: Double) {
        self.totalCents = totalCents
        self.kwh = kwh
    }
}

public struct BillCost: Codable, Equatable, Sendable {
    public let totalCents: Int
    public let kwh: Double
    public let shareKwh: Double

    public init(totalCents: Int, kwh: Double, shareKwh: Double) {
        self.totalCents = totalCents
        self.kwh = kwh
        self.shareKwh = shareKwh
    }

    init(rate: AllInRate, shareKwh: Double) {
        self.init(totalCents: rate.totalCents, kwh: rate.kwh, shareKwh: shareKwh)
    }

    enum CodingKeys: String, CodingKey {
        case kwh
        case totalCents = "total_cents"
        case shareKwh = "share_kwh"
    }
}

public func allInRate(totalAmount: Int, kwhBilled: Double) -> AllInRate? {
    if kwhBilled <= 0 { return nil }
    return AllInRate(totalCents: totalAmount, kwh: kwhBilled)
}

public func allInRate(_ bill: BillUse) -> AllInRate? {
    allInRate(totalAmount: bill.totalAmount, kwhBilled: bill.kwhBilled)
}

public func formatWholeCost(_ cost: BillCost, currency: String, locale: String = "en-US") -> String {
    let amount = (Double(cost.totalCents) / 100) * (cost.shareKwh / cost.kwh)
    // Intl.NumberFormat uses halfExpand for display.
    let format = FloatingPointFormatStyle<Double>.Currency(code: currency, locale: Locale(identifier: locale))
        .precision(.fractionLength(0))
        .rounded(rule: .toNearestOrAwayFromZero)
    return amount.formatted(format)
}

public func formatBillShare(
    _ cost: BillCost, currency: String, locale: String = "en-US", strings: DomainStrings
) -> String {
    let share = formatWholeCost(cost, currency: currency, locale: locale)
    let full = BillCost(totalCents: cost.totalCents, kwh: cost.kwh, shareKwh: cost.kwh)
    let total = formatWholeCost(full, currency: currency, locale: locale)
    return strings.billShare.replacingFirst("{share}", with: share).replacingFirst("{total}", with: total)
}

extension String {
    func replacingFirst(_ placeholder: String, with value: String) -> String {
        guard let position = range(of: placeholder, options: .literal) else { return self }
        return replacingCharacters(in: position, with: value)
    }
}

public struct BillSlice: Codable, Equatable, Sendable {
    public let name: String
    public let kwh: Double
    public let cost: BillCost?

    public init(name: String, kwh: Double, cost: BillCost?) {
        self.name = name
        self.kwh = kwh
        self.cost = cost
    }

    enum CodingKeys: CodingKey { case name, kwh, cost }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(name, forKey: .name)
        try values.encode(kwh, forKey: .kwh)
        try values.encode(cost, forKey: .cost)
    }
}

public struct BillSplit: Codable, Equatable, Sendable {
    public enum State: String, Codable, Sendable {
        case noBill = "no_bill"
        case under, exact, over
    }

    public let state: State
    public let explainedKwh: Double
    public let billedKwh: Double?
    public let unexplainedKwh: Double?
    public let messageKey: String?
    public let slices: [BillSlice]

    enum CodingKeys: String, CodingKey {
        case state, slices
        case explainedKwh = "explained_kwh"
        case billedKwh = "billed_kwh"
        case unexplainedKwh = "unexplained_kwh"
        case messageKey = "message_key"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(state, forKey: .state)
        try values.encode(slices, forKey: .slices)
        try values.encode(explainedKwh, forKey: .explainedKwh)
        try values.encode(billedKwh, forKey: .billedKwh)
        try values.encode(unexplainedKwh, forKey: .unexplainedKwh)
        try values.encode(messageKey, forKey: .messageKey)
    }
}

public enum BillPeriodError: Error {
    case invalidPeriod
}

public func splitBill(_ things: [ThingUse], bill: BillUse?) throws -> BillSplit {
    let days: Int
    if let bill {
        guard let period = periodDays(bill.periodStart, bill.periodEnd) else { throw BillPeriodError.invalidPeriod }
        days = period
    } else {
        days = 1
    }

    let rate = bill.flatMap(allInRate)
    let slices = things.compactMap { thing -> BillSlice? in
        guard let daily = energyPerDay(thing).kwh else { return nil }
        let kwh = daily * Double(days)
        return BillSlice(name: thing.name, kwh: kwh, cost: rate.map { BillCost(rate: $0, shareKwh: kwh) })
    }
    let explained = slices.reduce(0) { $0 + $1.kwh }
    let billed = bill?.kwhBilled
    let difference = billed.map { $0 - explained } ?? 0
    let tolerance = Double.ulpOfOne * max(explained, billed ?? 0) * Double(max(1, slices.count))
    let over = difference < -tolerance
    let under = difference > tolerance

    let state: BillSplit.State
    if bill == nil { state = .noBill }
    else if over { state = .over }
    else if under { state = .under }
    else { state = .exact }
    return BillSplit(
        state: state, explainedKwh: explained, billedKwh: billed, unexplainedKwh: under ? difference : nil,
        messageKey: over ? "split_over" : nil, slices: slices
    )
}

func formatReviewNumber(_ value: Double, locale: String) -> String {
    let format = FloatingPointFormatStyle<Double>(locale: Locale(identifier: locale))
        .precision(.fractionLength(0...2))
        .rounded(rule: .toNearestOrAwayFromZero)
    return value.formatted(format)
}

public func splitLine(_ split: BillSplit, locale: String = "en-US", strings: DomainStrings) -> String? {
    guard let billed = split.billedKwh else { return nil }
    let listed = formatReviewNumber(split.explainedKwh, locale: locale)
    let billedText = formatReviewNumber(billed, locale: locale)
    switch split.state {
    case .over:
        return strings.splitOver.replacingFirst("{listed}", with: listed).replacingFirst("{billed}", with: billedText)
    case .under:
        return strings.splitExplains.replacingFirst("{explained}", with: listed).replacingFirst("{billed}", with: billedText)
    case .noBill, .exact:
        return nil
    }
}

public func sliceLine(
    _ split: BillSplit, _ slice: BillSlice, currency: String, locale: String = "en-US", strings: DomainStrings
) -> String {
    let energy = strings.energyKwh.replacingFirst("{kwh}", with: formatReviewNumber(slice.kwh, locale: locale))
    guard let cost = slice.cost else { return energy }
    let share = split.state == .over
        ? strings.billShareOver.replacingFirst("{share}", with: formatWholeCost(cost, currency: currency, locale: locale))
        : formatBillShare(cost, currency: currency, locale: locale, strings: strings)
    return "\(energy) · \(share)"
}

public struct Savings: Decodable, Equatable, Sendable {
    public let kwh: Double
    public let cost: BillCost?
    public let hours: Double
    public let hoursNow: Double

    public init(kwh: Double, cost: BillCost?, hours: Double, hoursNow: Double) {
        self.kwh = kwh
        self.cost = cost
        self.hours = hours
        self.hoursNow = hoursNow
    }

    enum CodingKeys: String, CodingKey {
        case kwh, cost, hours
        case hoursNow = "hours_now"
    }
}

public enum SavingsChange: Sendable {
    case oneHourLess
    case lowerWatts(Double)
}

let maximumSafeInteger = 9_007_199_254_740_991

public func savings(_ thing: ThingUse, change: SavingsChange, days: Double, rate: AllInRate?) -> Savings? {
    guard let current = energyPerDay(thing).watts,
          days > 0, days <= Double(maximumSafeInteger), days.rounded(.towardZero) == days else { return nil }

    let hours: Double
    let watts: Double
    let dailySaved: Double
    switch change {
    case .oneHourLess:
        hours = max(0, thing.hoursPerDay - 1)
        watts = current
        dailySaved = kwhForWatts(watts, hours: thing.hoursPerDay - hours, duty: thing.dutyPercent)
    case let .lowerWatts(replacement):
        hours = thing.hoursPerDay
        watts = replacement
        dailySaved = kwhForWatts(current - watts, hours: hours, duty: thing.dutyPercent)
    }
    guard watts.isFinite, watts > 0, !(watts > current) else { return nil }
    let kwh = dailySaved * days
    return Savings(
        kwh: kwh, cost: rate.map { BillCost(rate: $0, shareKwh: kwh) }, hours: hours, hoursNow: thing.hoursPerDay
    )
}

private func readingDate(_ at: String) -> String {
    String(decoding: at.utf8.prefix(10), as: UTF8.self)
}

public func meterUse(_ reading: Reading, last: Reading?) -> MeterCheck {
    guard reading.value.isFinite, reading.value >= 0 else { return MeterCheck(ok: false, reason: .value) }
    let date = readingDate(reading.at)
    guard isCalendarDate(date) else { return MeterCheck(ok: false, reason: .date) }
    guard let last else { return MeterCheck(ok: true) }
    if reading.value < last.value { return MeterCheck(ok: false, reason: .lower) }
    guard let days = periodDays(readingDate(last.at), date) else { return MeterCheck(ok: false, reason: .date) }

    let kwh = reading.value - last.value
    let perDay = kwh / Double(days)
    return MeterCheck(ok: true, kwh: kwh, perDay: perDay, flag: perDay > 200 ? "check the reading" : nil)
}

public struct EstimatedBillCheck: Equatable, Sendable {
    public let estimated: Bool
    public let stated: Bool
    public let differs: Bool

    public init(estimated: Bool, stated: Bool, differs: Bool) {
        self.estimated = estimated
        self.stated = stated
        self.differs = differs
    }
}

public func checkEstimatedBill(
    periodEnd: String, readingKind: ReadingKind, currentReading: Double?, reading: Reading?
) -> EstimatedBillCheck {
    let stated = readingKind == .estimated
    var differs = false
    if let reading, readingDate(reading.at) == periodEnd, let currentReading {
        let margin = currentReading * 0.02
        differs = reading.value < currentReading - margin || reading.value > currentReading + margin
    }
    return EstimatedBillCheck(estimated: stated || differs, stated: stated, differs: differs)
}
