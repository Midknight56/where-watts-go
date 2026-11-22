public enum DateDisplayError: Error, Equatable {
    case invalidDate(String)
    case invalidTime(String)
}

private let monthAbbreviations = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

private struct DisplayDay {
    let year: Substring
    let month: String
    let day: Int

    init(_ date: String) throws {
        guard let match = date.prefixMatch(of: /([0-9]{4})-([0-9]{2})-([0-9]{2})/),
              let monthNumber = Int(match.2), (1...12).contains(monthNumber), let day = Int(match.3) else {
            throw DateDisplayError.invalidDate(date)
        }
        year = match.1
        month = monthAbbreviations[monthNumber - 1]
        self.day = day
    }

    var short: String { "\(month) \(day)" }
    var withYear: String { "\(short), \(year)" }
}

private func rangeLine(_ start: String, _ end: String, strings: DomainStrings) -> String {
    strings.period.replacingFirst("{start}", with: start).replacingFirst("{end}", with: end)
}

public func formatDay(_ date: String) throws -> String {
    try DisplayDay(date).short
}

public func formatDateRange(_ start: String, _ end: String, strings: DomainStrings) throws -> String {
    let first = try DisplayDay(start)
    if start.utf8.prefix(10).elementsEqual(end.utf8.prefix(10)) { return first.short }
    let last = try DisplayDay(end)
    if first.year != last.year {
        return rangeLine(first.withYear, last.withYear, strings: strings)
    }
    return rangeLine(first.short, last.short, strings: strings)
}

/// Uses the wall time on the stamp, including during a clock change.
public func formatTime(_ stamp: String) throws -> String {
    guard let match = stamp.firstMatch(of: /T([0-9]{2}):([0-9]{2})/), let hour = Int(match.1) else {
        throw DateDisplayError.invalidTime(stamp)
    }
    let half = hour < 12 ? "AM" : "PM"
    let twelve = hour % 12 == 0 ? 12 : hour % 12
    return "\(twelve):\(match.2) \(half)"
}

public func formatTimeRange(_ start: String, _ end: String, strings: DomainStrings) throws -> String {
    try rangeLine(formatTime(start), formatTime(end), strings: strings)
}

public func formatBillPeriod(_ bill: BillUse, strings: DomainStrings) throws -> String {
    try formatDateRange(bill.periodStart, bill.periodEnd, strings: strings)
}

public func formatBillDate(periodEnd: String) throws -> String {
    try DisplayDay(periodEnd).withYear
}

public func formatReadingsTable(
    _ readings: [Reading], billDate: String? = nil, strings: DomainStrings
) throws -> String {
    let dates = try readings.map { try DisplayDay($0.at) }
    var years = Set(dates.map(\.year))
    if let billDate { years.insert(try DisplayDay(billDate).year) }
    let withYear = years.count > 1

    return zip(dates, readings).map { date, reading in
        strings.meterCompare
            .replacingFirst("{date}", with: withYear ? date.withYear : date.short)
            .replacingFirst("{reading}", with: displayNumber(reading.value))
    }.joined(separator: "\n")
}

/// The shortest decimal spelling, with the same exponent cutoffs as JavaScript String(number).
func displayNumber(_ value: Double) -> String {
    if value == 0 { return "0" }
    if value.isNaN { return "NaN" }
    if value.isInfinite { return value < 0 ? "-Infinity" : "Infinity" }

    let sign = value < 0 ? "-" : ""
    let parts = String(abs(value)).split(separator: "e")
    let raw = parts[0]
    let coefficient = raw.hasSuffix(".0") ? String(raw.dropLast(2)) : String(raw)
    guard parts.count == 2, let exponent = Int(parts[1]) else { return sign + coefficient }
    guard (-6..<21).contains(exponent) else {
        return "\(sign)\(coefficient)e\(exponent >= 0 ? "+" : "")\(exponent)"
    }

    let digits = coefficient.filter { $0 != "." }
    let point = 1 + exponent
    if point <= 0 {
        return sign + "0." + String(repeating: "0", count: -point) + digits
    }
    if point >= digits.count {
        return sign + digits + String(repeating: "0", count: point - digits.count)
    }
    return sign + String(digits.prefix(point)) + "." + String(digits.dropFirst(point))
}
