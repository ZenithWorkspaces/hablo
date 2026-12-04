import Foundation

enum AnswerCheck {
    static func normalize(_ text: String) -> String {
        let folded = text.folding(
            options: [.diacriticInsensitive, .caseInsensitive],
            locale: Locale(identifier: "es_MX")
        )
        let replaced = String(folded.unicodeScalars.map { scalar in
            if CharacterSet.alphanumerics.contains(scalar) || scalar == " " {
                return Character(scalar)
            }
            return " "
        })
        return replaced
            .split(whereSeparator: { $0 == " " })
            .map(String.init)
            .joined(separator: " ")
    }

    static func accepts(_ input: String, answers: [String]) -> Bool {
        let normalized = normalize(input)
        guard !normalized.isEmpty else { return false }
        return answers.contains { normalize($0) == normalized }
    }

    /// Loose match for a spoken answer, where the transcript is longer than the choice.
    static func spokenMatch(transcript: String, choice: String) -> Bool {
        let heard = normalize(transcript)
        let expected = normalize(choice)
        guard !heard.isEmpty, !expected.isEmpty else { return false }
        if heard.contains(expected) || expected.contains(heard) && heard.split(separator: " ").count >= 2 {
            return true
        }
        let words = expected.split(separator: " ").map(String.init).filter { $0.count > 3 }
        guard !words.isEmpty else { return heard == expected }
        let hits = words.filter { heard.contains($0) }.count
        return hits * 2 >= words.count
    }
}

enum LanguageRules {
    /// Whole words that do not belong in this course.
    static let bannedWords: Set<String> = [
        "vosotros", "vosotras", "vale", "guay", "tio", "ordenador", "coger", "vos"
    ]

    /// Substrings that are Spain-only verb endings. Checked on the folded text.
    static let bannedFragments = [
        "hablais", "comeis", "vivis", "teneis", "podeis", "estais", "quereis", "sabeis"
    ]

    static func violations(in text: String) -> [String] {
        let folded = AnswerCheck.normalize(text)
        var found: [String] = []
        let tokens = Set(folded.split(separator: " ").map(String.init))
        for word in bannedWords where tokens.contains(word) {
            found.append(word)
        }
        // Whole forms only. "viviste" is a Latin American preterite and must not match "vivís".
        for fragment in bannedFragments where tokens.contains(fragment) {
            found.append(fragment)
        }
        return found
    }

    static func violations(in lines: [String]) -> [String] {
        var found: [String] = []
        for line in lines {
            for hit in violations(in: line) where !found.contains(hit) {
                found.append("\(hit) in: \(line)")
            }
        }
        return found
    }
}
