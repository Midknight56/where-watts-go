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
    let known = Set(names.map { Array($0.utf8) })
    var matched: [HoursItem] = []
    var pick: [HoursItem] = []
    var refused: [HoursItem] = []
    for item in items {
        if !item.hoursPerDay.isFinite || !(0...24).contains(item.hoursPerDay) {
            refused.append(item)
        } else if known.contains(Array(item.thingName.utf8)) {
            matched.append(item)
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
        aDigit.found(in: candidates.reduce(allDayWords.blanked(part)) { rest, name in called(name).blanked(rest) })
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

private func hoursName(_ name: String) -> String {
    name.lowercased().replacingOccurrences(of: #"\ba/c\b"#, with: "ac", options: .regularExpression)
}

/// Separate each thing's words so one appliance cannot supply evidence for another.
private func hoursPhrases(_ line: String, names: [String]) -> [String: [String]] {
    let candidates = longestFirst(names.map(hoursName))
    guard !candidates.isEmpty else { return [:] }
    let keys = Set(candidates)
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
            let name = text.substring(with: mention.range)
            group.append(keys.contains(name) ? name : String(name.dropLast()))
        }
        add(text.length)
    }
    return phrases
}

/// Refuse unsupported zeroes and readings that took a count of uses for a duration.
public func deviceHoursGuesses(line: String, names: [String], items: [HoursItem], rules: DeviceReadRules) -> [HoursItem] {
    let phrases = hoursPhrases(line, names: names + items.map(\.thingName))
    let frequency = hoursRegex(rules.frequency)
    let duration = hoursRegex(rules.duration)
    let unused = hoursRegex(rules.unused)
    let notUnused = hoursRegex(rules.notUnused)
    return items.filter { item in
        let parts = phrases[hoursName(item.thingName)] ?? []
        if item.hoursPerDay == 0 {
            return !parts.contains { unused.found(in: $0) && !notUnused.found(in: $0) }
        }
        if parts.isEmpty { return frequency.found(in: line) }
        guard parts.contains(where: { frequency.found(in: $0) }) else { return false }
        return !parts.contains { part in
            let words = part as NSString
            return duration.matches(in: part, range: NSRange(location: 0, length: words.length)).contains { match in
                let daily = match.range(at: 3).location != NSNotFound
                guard daily || !frequency.found(in: part),
                      let amount = Double(words.substring(with: match.range(at: 1)).replacingOccurrences(of: ",", with: ".")) else { return false }
                let unit = words.substring(with: match.range(at: 2))
                return amount / (unit.hasPrefix("m") ? 60 : 1) == item.hoursPerDay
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
