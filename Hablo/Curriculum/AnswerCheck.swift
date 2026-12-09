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

    /// Leading articles and hesitation sounds. Kept when they are the whole answer.
    static let fillers: Set<String> = [
        "el", "la", "los", "las", "un", "una", "unos", "unas",
        "um", "uh", "eh", "ehm", "pues"
    ]

    /// Loose match for a spoken answer, where the transcript is longer than the choice.
    static func spokenMatch(transcript: String, choice: String) -> Bool {
        hears([transcript], answer: choice)
    }

    /// True when any transcript (best or an alternative) is the answer, ignoring case, accents, and small slips.
    static func hears(_ transcripts: [String], answer: String) -> Bool {
        let expected = contentTokens(answer)
        guard !expected.isEmpty else { return false }
        let target = expected.joined(separator: " ")
        for raw in transcripts {
            let heardTokens = contentTokens(raw)
            guard !heardTokens.isEmpty else { continue }
            let heard = heardTokens.joined(separator: " ")
            if heard == target { return true }
            if containsPhrase(heardTokens, expected) { return true }
            if fuzzy(heard, target) { return true }
            if expected.count == 1 {
                for token in heardTokens where fuzzy(token, expected[0]) {
                    return true
                }
            }
        }
        return false
    }

    static func contentTokens(_ text: String) -> [String] {
        var parts = normalize(text).split(separator: " ").map(String.init)
        while parts.count > 1, let first = parts.first, fillers.contains(first) {
            parts.removeFirst()
        }
        return parts
    }

    static func editDistance(_ left: String, _ right: String) -> Int {
        let a = Array(left)
        let b = Array(right)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var current = [i]
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                let insert = current[j - 1] + 1
                let delete = previous[j] + 1
                let replace = previous[j - 1] + cost
                current.append(min(insert, delete, replace))
            }
            previous = current
        }
        return previous[b.count]
    }

    private static func containsPhrase(_ heard: [String], _ expected: [String]) -> Bool {
        guard !expected.isEmpty, heard.count >= expected.count else { return false }
        let width = expected.count
        for start in 0...(heard.count - width) {
            if Array(heard[start..<(start + width)]) == expected { return true }
        }
        return false
    }

    private static func fuzzy(_ heard: String, _ expected: String) -> Bool {
        if heard == expected { return true }
        let distance = editDistance(heard, expected)
        let cap = max(heard.count, expected.count)
        guard cap > 0 else { return false }
        if cap <= 6 && distance <= 1 { return true }
        return Double(cap - distance) / Double(cap) >= 0.8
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
