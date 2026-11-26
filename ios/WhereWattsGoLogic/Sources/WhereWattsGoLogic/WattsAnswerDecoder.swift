import Foundation

public enum WattsAnswerDecoder {
    public static func decode<Value: Decodable>(
        _ type: Value.Type, text: String, validate: (Data) -> Bool
    ) -> Value? {
        guard let data = answerData(text), validate(data) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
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
