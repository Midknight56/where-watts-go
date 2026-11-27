import Foundation

public struct HoursItem: Codable, Equatable, Sendable {
    public let thingName: String
    public let hoursPerDay: Double

    public init(thingName: String, hoursPerDay: Double) {
        self.thingName = thingName
        self.hoursPerDay = hoursPerDay
    }

    enum CodingKeys: String, CodingKey {
        case thingName = "thing_name"
        case hoursPerDay = "hours_per_day"
    }
}

public struct HoursMatch: Decodable, Equatable, Sendable {
    public let matched: [HoursItem]
    public let pick: [HoursItem]
    public let refused: [HoursItem]

    public init(matched: [HoursItem], pick: [HoursItem], refused: [HoursItem]) {
        self.matched = matched
        self.pick = pick
        self.refused = refused
    }
}

public func uniqueHours(_ items: [HoursItem], names: [String])
    -> (items: [HoursItem], conflicts: Set<String>, refused: [HoursItem]) {
    let groups = Dictionary(grouping: items) { $0.thingName.lowercased() }
    let known = Set(names.map { Array($0.utf8) })
    var seen = Set<String>()
    var unique: [HoursItem] = []
    var conflicts = Set<String>()
    var refused: [HoursItem] = []
    for item in items {
        let key = item.thingName.lowercased()
        guard seen.insert(key).inserted, let group = groups[key] else { continue }
        if group.contains(where: { $0.hoursPerDay != item.hoursPerDay }) {
            conflicts.insert(key)
            refused.append(contentsOf: group)
        } else {
            unique.append(group.first { known.contains(Array($0.thingName.utf8)) } ?? item)
        }
    }
    return (unique, conflicts, refused)
}

public func matchHours(_ items: [HoursItem], names: [String]) -> HoursMatch {
    let known = Dictionary(names.map { (Array($0.utf8), $0) }, uniquingKeysWith: { first, _ in first })
    let folded = Dictionary(grouping: known.values) {
        Array($0.lowercased().utf8)
    }
    var matched: [HoursItem] = []
    var pick: [HoursItem] = []
    var refused: [HoursItem] = []
    for item in items {
        let matches = folded[Array(item.thingName.lowercased().utf8)]
        if !item.hoursPerDay.isFinite || !(0...24).contains(item.hoursPerDay) {
            refused.append(item)
        } else if known[Array(item.thingName.utf8)] != nil {
            matched.append(item)
        } else if let matches, matches.count == 1 {
            matched.append(HoursItem(thingName: matches[0], hoursPerDay: item.hoursPerDay))
        } else {
            pick.append(item)
        }
    }
    return HoursMatch(matched: matched, pick: pick, refused: refused)
}

public struct CloudHoursBody: Encodable, Sendable {
    public let line: String
    public let thingNames: [String]

    enum CodingKeys: String, CodingKey {
        case line
        case thingNames = "thing_names"
    }
}

public func cloudHoursBody(line: String, thingNames: [String]) -> CloudHoursBody {
    CloudHoursBody(line: line, thingNames: thingNames)
}

// Port of shared/logic/hoursMatch.ts; shared/fixtures/logic/hours_all_day.json holds the cases.
// Words that say a thing never stops.
private let allDayWords = hoursRegex(#"\b(?:all day(?: long)?|all the time|always on|always plugged in|a?round the clock|day and night|non[- ]?stop)\b|\b24\s*/\s*7(?![\d/])"#)

public func isAllDayWords(_ text: String) -> Bool { allDayWords.found(in: text) }
// Words that say a thing runs through the night. They name no number of hours, so the person says.
private let allNightWords = hoursRegex(#"\b(?:all night(?: long)?|over ?night|through the night)\b"#)
// The all day words about some days or some times only, or turned round, say nothing about every day.
private let notDaily = hoursRegex(#"\b(?:not|never|no|sometimes|some days|when|while|weekends?|weekdays?|(?:mon|tues|wednes|thurs|fri|satur|sun)days?)\b|n['’]t\b"#)
private let aDigit = hoursRegex(#"\d"#)
private let clauseBreak = hoursRegex(#"[,;\n]|\.(?!\d)|\bbut\b"#)
private let andBreak = hoursRegex(#"\band\b(?!\s+night\b)"#)

private func hoursRegex(_ pattern: String) -> NSRegularExpression {
    // The patterns are fixed text, so they always compile.
    try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
}

private func called(_ name: String) -> NSRegularExpression {
    hoursRegex(#"(?<![\p{L}\p{N}])"# + NSRegularExpression.escapedPattern(for: name) + #"s?(?![\p{L}\p{N}])"#)
}

private extension NSRegularExpression {
    func found(in text: String) -> Bool {
        firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    func blanked(_ text: String) -> String {
        stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
    }

    func pieces(_ text: String) -> [String] {
        let whole = text as NSString
        var out: [String] = []
        var from = 0
        for match in matches(in: text, range: NSRange(location: 0, length: whole.length)) {
            out.append(whole.substring(with: NSRange(location: from, length: match.range.location - from)))
            from = match.range.location + match.range.length
        }
        out.append(whole.substring(from: from))
        return out
    }
}

/// Each name once, in first seen order, blanks left out, longest first (a stable sort, as in JavaScript), so
/// "Bedroom TV" is not also read as "TV".
private func longestFirst(_ names: [String]) -> [String] {
    var seen = Set<String>()
    let once = names.filter { seen.insert($0).inserted }
    return once.enumerated()
        .filter { !$0.element.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        .sorted { $0.element.utf16.count != $1.element.utf16.count ? $0.element.utf16.count > $1.element.utf16.count : $0.offset < $1.offset }
        .map(\.element)
}

/// The things (lower case) named in a part of the line that `wanted` takes. A part that states a number is not asked.
private func thingsSaid(_ line: String, names: [String], items: [HoursItem], wanted: (String) -> Bool) -> Set<String> {
    let candidates = longestFirst(names + items.map(\.thingName))
    func stated(_ part: String) -> Bool {
        let words = candidates.reduce(allDayWords.blanked(part)) { rest, name in called(name).blanked(rest) }
        return aDigit.found(in: words) || !wordDurations(words).isEmpty
    }
    var found = Set<String>()
    for clause in clauseBreak.pieces(line) {
        // A clause with a number, or with both day and night words, is read piece by piece.
        let mixed = stated(clause) || allDayWords.found(in: clause) && allNightWords.found(in: clause)
        for whole in mixed ? andBreak.pieces(clause) : [clause] {
            var part = whole
            if stated(part) || !wanted(part) { continue }
            for name in candidates where called(name).found(in: part) {
                found.insert(name.lowercased())
                part = called(name).blanked(part)
            }
        }
    }
    return found
}

private func saidAllDay(_ line: String, names: [String], items: [HoursItem]) -> Set<String> {
    thingsSaid(line, names: names, items: items) { allDayWords.found(in: $0) && !notDaily.found(in: $0) }
}

/// A thing the line says runs all day is 24 hours, whatever the model read for it. Only the part of the line that says
/// so counts, and a part that states a number keeps the model's reading.
public func allDayHours(line: String, names: [String], items: [HoursItem]) -> [HoursItem] {
    let allDay = saidAllDay(line, names: names, items: items)
    var out = items.map { allDay.contains($0.thingName.lowercased()) ? HoursItem(thingName: $0.thingName, hoursPerDay: 24) : $0 }
    let read = Set(out.map { $0.thingName.lowercased() })
    for name in names where allDay.contains(name.lowercased()) && !read.contains(name.lowercased()) {
        out.append(HoursItem(thingName: name, hoursPerDay: 24))
    }
    return out
}

/// The items whose hours the model can only have guessed: the line says the thing runs all night and gives no number.
/// A thing also said to run all day keeps its 24 hours.
public func nightGuesses(line: String, names: [String], items: [HoursItem]) -> [HoursItem] {
    let night = thingsSaid(line, names: names, items: items) { allNightWords.found(in: $0) && !allDayWords.found(in: $0) }
    let allDay = saidAllDay(line, names: names, items: items)
    return items.filter { night.contains($0.thingName.lowercased()) && !allDay.contains($0.thingName.lowercased()) }
}

private let hoursClause = hoursRegex(#"(?<!\d),|,(?!\d)|[;\n!?]|[.](?!\d)|\bbut\b"#)
private let joinedNames = hoursRegex(#"^\s*and\s+(?:(?:the|my|our)\s+)?$"#)
private let conjunction = hoursRegex(#"\band\b"#)
private let hoursSpace = hoursRegex(#"\s+"#)
private let nameWord = hoursRegex(#"[\p{L}\p{N}]+"#)
private let nameLetter = hoursRegex(#"\p{L}"#)
private let connectingWords: Set<String> = ["a", "an", "and", "of", "or", "the"]

private func hoursName(_ name: String) -> String {
    name.lowercased().replacingOccurrences(of: #"\ba/c\b"#, with: "ac", options: .regularExpression)
}

private func hoursForms(_ names: [String], aliases: [[String]]) -> [String: Set<String>] {
    let candidates = longestFirst(names.map(hoursName))
    var forms: [String: Set<String>] = [:]
    for name in candidates {
        let text = name as NSString
        let words = nameWord.matches(in: name, range: NSRange(location: 0, length: text.length))
            .map { text.substring(with: $0.range) }.filter { nameLetter.found(in: $0) }
        let related = aliases.filter { group in group.contains { $0 == name || words.contains($0) } }
            .flatMap { $0 }
        for form in words.filter({ !connectingWords.contains($0) }) + related {
            forms[form, default: []].insert(name)
        }
    }
    for name in candidates { forms[name] = [name] }
    return forms
}

/// Separate each thing's words so one appliance cannot supply evidence for another.
private func hoursPhrases(_ line: String, names: [String], aliases: [[String]]) -> [String: [String]] {
    let forms = hoursForms(names, aliases: aliases)
    let candidates = longestFirst(Array(forms.keys))
    guard !candidates.isEmpty else { return [:] }
    let mentions = hoursRegex(candidates.map { called($0).pattern }.joined(separator: "|"))
    var phrases: [String: [String]] = [:]
    for clause in hoursClause.pieces(hoursName(line)) {
        let text = clause as NSString
        let found = mentions.matches(in: clause, range: NSRange(location: 0, length: text.length))
        var start = 0
        var group: [String] = []
        func add(_ end: Int) {
            let withoutNames = mentions.blanked(text.substring(with: NSRange(location: start, length: end - start)))
            let words = hoursSpace.blanked(withoutNames).trimmingCharacters(in: .whitespacesAndNewlines)
            for name in group { phrases[name, default: []].append(words) }
            group.removeAll()
        }
        for (index, mention) in found.enumerated() {
            if index > 0 {
                let gapStart = NSMaxRange(found[index - 1].range)
                let gapRange = NSRange(location: gapStart, length: mention.range.location - gapStart)
                if !joinedNames.found(in: text.substring(with: gapRange)) {
                    let and = conjunction.matches(in: clause, range: gapRange).last?.range
                    add(and?.location ?? mention.range.location)
                    start = and.map(NSMaxRange) ?? mention.range.location
                }
            }
            let word = text.substring(with: mention.range)
            if let owners = forms[word] ?? forms[String(word.dropLast())], owners.count == 1, let name = owners.first {
                group.append(name)
            }
        }
        add(text.length)
    }
    return phrases
}

private let hourCounts = [
    "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
    "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty",
    "twenty one", "twenty two", "twenty three", "twenty four",
]
private let wordCounts = Dictionary(uniqueKeysWithValues: hourCounts.enumerated().map { ($0.element, Double($0.offset + 1)) })
// Match the whole number phrase so "five" cannot match the end of "twenty five".
private let numberToken = "(?:" + hourCounts.prefix(20).joined(separator: "|")
    + "|zero|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|million|billion|minus|negative)"
private let wordAmount = numberToken + #"(?:(?:[\s–—-]+|\s+(?:and|to|or)\s+)"# + numberToken + ")*"
private let wordWithUnit = "(" + wordAmount + #")\s+(hours?|hrs?|h|minutes?|mins?|m)"#
private let writtenWordDuration = hoursRegex("^" + wordWithUnit + "$")
private let sourceWordDuration = hoursRegex(
    #"(?<![\p{L}\p{N}_+–—-])"# + wordWithUnit + #"(?![\p{L}\p{N}_])(\s*(?:in total|total|a day|per day|daily)\b|\s*/\s*day\b)?"#
)
private let writtenMinutes = hoursRegex(#"^([0-9]+(?:[.,][0-9]+)?|[.,][0-9]+)\s*(?:minutes?|mins?)$"#)
private let countSpace = hoursRegex(#"[\s-]+"#)

private struct Duration {
    let amount: Double
    let unit: String
    let daily: Bool

    var hours: Double { amount / (unit.hasPrefix("m") ? 60 : 1) }
}

private func decimalAmount(_ digits: String) -> Double? {
    Double(digits.replacingOccurrences(of: ",", with: "."))
}

private func numberWordAmount(_ words: String) -> Double? {
    wordCounts[countSpace.blanked(words.lowercased())]
}

private func durations(
    _ part: String, pattern: NSRegularExpression, amount: (String) -> Double?
) -> [Duration] {
    let source = part as NSString
    return pattern.matches(in: part, range: NSRange(location: 0, length: source.length)).compactMap { match in
        guard let value = amount(source.substring(with: match.range(at: 1))), value.isFinite else { return nil }
        let unit = source.substring(with: match.range(at: 2)).lowercased()
        let daily = match.numberOfRanges > 3 && match.range(at: 3).location != NSNotFound
        return Duration(amount: value, unit: unit, daily: daily)
    }
}

private func wordDurations(_ part: String) -> [Duration] {
    durations(part, pattern: sourceWordDuration, amount: numberWordAmount)
}

/// Minutes and number words need the same duration for the same thing in the person's line.
public func readWrittenHours(_ words: String, line: String, name: String, names: [String], rules: DeviceReadRules) -> Double? {
    let written = trimmed(words)
    let source = written as NSString
    let minutes = writtenMinutes.firstMatch(in: written, range: NSRange(location: 0, length: source.length))
        .flatMap { decimalAmount(source.substring(with: $0.range(at: 1))) }
    let spelt = durations(written, pattern: writtenWordDuration, amount: numberWordAmount).first
    guard minutes != nil || spelt != nil else { return nil }

    let parts = hoursPhrases(line, names: names + [name], aliases: rules.hoursAliases)[hoursName(name)] ?? []
    let vaguePeriod = hoursRegex(rules.vaguePeriod)
    let frequency = hoursRegex(rules.frequency)
    let duration = hoursRegex(rules.duration)
    for part in parts where !vaguePeriod.found(in: part) {
        let hasFrequency = frequency.found(in: part)
        if let minutes,
           durations(part, pattern: duration, amount: decimalAmount).contains(where: {
               $0.unit.hasPrefix("m") && $0.amount == minutes && ($0.daily || !hasFrequency)
           }) {
            return minutes / 60
        }
        if let spelt, wordDurations(part).contains(where: {
            $0.amount == spelt.amount && $0.unit == spelt.unit && ($0.daily || !hasFrequency)
        }) {
            return spelt.hours
        }
    }
    return nil
}

/// Ask when the person's words do not support the device's reading.
public func deviceHoursGuesses(line: String, names: [String], items: [HoursItem], rules: DeviceReadRules) -> [HoursItem] {
    let phrases = hoursPhrases(line, names: names + items.map(\.thingName), aliases: rules.hoursAliases)
    let frequency = hoursRegex(rules.frequency)
    let duration = hoursRegex(rules.duration)
    let unused = hoursRegex(rules.unused)
    let notUnused = hoursRegex(rules.notUnused)
    let vaguePeriod = hoursRegex(rules.vaguePeriod)
    return items.filter { item in
        let parts = phrases[hoursName(item.thingName)] ?? []
        let precise = parts.filter { !vaguePeriod.found(in: $0) }
        if precise.isEmpty { return true }
        if item.hoursPerDay == 0 {
            return !precise.contains { unused.found(in: $0) && !notUnused.found(in: $0) }
        }
        if precise.count == parts.count && !precise.contains(where: { frequency.found(in: $0) }) { return false }
        return !precise.contains { part in
            let hasFrequency = frequency.found(in: part)
            return (durations(part, pattern: duration, amount: decimalAmount) + wordDurations(part)).contains {
                ($0.daily || !hasFrequency) && $0.hours == item.hoursPerDay
            }
        }
    }
}

/// The listed things the line names that got no hours, so the screen can ask for them.
public func unreadThings(line: String, names: [String], items: [HoursItem], conflicts: Set<String> = []) -> [String] {
    let listed = Set(names.map { $0.lowercased() })
    let read = items.map { $0.thingName.lowercased() }
    var unread = Set<String>()
    var rest = line
    for name in longestFirst(names) where called(name).found(in: rest) {
        rest = called(name).blanked(rest)
        // Read under its own name, or under a longer typed name that is none of the things ("ceiling fan").
        let wasRead = read.contains { typed in typed == name.lowercased() || !listed.contains(typed) && called(name).found(in: typed) }
        if conflicts.contains(name.lowercased()) || !wasRead { unread.insert(name) }
    }
    var seen = Set<String>()
    return names.filter { seen.insert($0).inserted && unread.contains($0) }
}
