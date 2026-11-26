import Foundation

public enum WattsAnswerDecoder {
    private static let factNumbers: [String: Set<String>] = [
        "f2_label": ["watts", "volts", "amps", "kwh_per_year"],
        "f4_bill": ["kwh_billed", "total_amount", "fixed_charges", "prev_reading", "curr_reading"],
    ]

    private static let numberInWords = try! NSRegularExpression(
        pattern: #"\A[\x09-\x0D ]*[$€£]?[\x09-\x0D ]*(-?(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.[0-9]+)?)[\x09-\x0D ]*\z"#
    )

    public static func decode<Value: Decodable>(
        _ type: Value.Type, text: String, feature: String, onDevice: Bool, validate: (Data) -> Bool
    ) -> Value? {
        guard let data = answerData(text) else { return nil }
        let answer = onDevice ? numbersFromWords(data, feature: feature) : data
        guard validate(answer) else { return nil }
        return try? JSONDecoder().decode(type, from: answer)
    }

    /// The device sometimes quotes a number. Only the numeric fields are read this way, before the schema check.
    private static func numbersFromWords(_ answer: Data, feature: String) -> Data {
        let numbers = factNumbers[feature]
        guard numbers != nil || feature == "f3_hours",
              var fields = (try? JSONSerialization.jsonObject(with: answer)) as? [String: Any] else { return answer }
        if let numbers {
            for field in numbers {
                if let fact = fields[field] { fields[field] = readNumber(fact, key: "value") }
            }
        } else if let items = fields["items"] as? [Any] {
            fields["items"] = items.map { readNumber($0, key: "hours_per_day") }
        }
        return (try? JSONSerialization.data(withJSONObject: fields)) ?? answer
    }

    private static func readNumber(_ value: Any, key: String) -> Any {
        guard var fields = value as? [String: Any], let words = fields[key] as? String,
              let match = numberInWords.firstMatch(in: words, range: NSRange(words.startIndex..., in: words)),
              let range = Range(match.range(at: 1), in: words),
              let number = Double(words[range].replacingOccurrences(of: ",", with: "")), number.isFinite else {
            return value
        }
        fields[key] = number
        return fields
    }

    private static func answerData(_ value: String) -> Data? {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("{"), text.hasSuffix("}") { return Data(text.utf8) }
        if text.hasPrefix("```"), text.hasSuffix("```"), let first = text.firstIndex(of: "\n") {
            return Data(text[text.index(after: first)..<text.index(text.endIndex, offsetBy: -3)].utf8)
        }
        return nil
    }
}
