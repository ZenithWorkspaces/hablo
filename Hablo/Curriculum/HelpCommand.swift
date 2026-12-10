import Foundation

/// A request to slow down, repeat, or explain. Matched on the transcript before the model sees it.
enum HelpCommand: String, Equatable {
    case meaning
    case slower
    case again
    case english
}

enum HelpCommandDetector {
    static func detect(_ transcript: String) -> HelpCommand? {
        let text = AnswerCheck.normalize(transcript)
        guard !text.isEmpty else { return nil }
        let tokens = text.split(separator: " ").map(String.init)
        if matches(text, tokens, phrases: ["english", "en ingles", "in english"]) { return .english }
        if matches(text, tokens, phrases: ["mas despacio", "slower", "slow down", "more slowly"]) { return .slower }
        if matches(text, tokens, phrases: ["repite", "repitelo", "otra vez", "say again", "repeat that", "repeat"]) { return .again }
        if matches(text, tokens, phrases: ["no entiendo", "no comprendo", "que significa", "what does", "what do you mean", "help", "what", "huh"]) {
            return .meaning
        }
        return nil
    }

    private static func matches(_ text: String, _ tokens: [String], phrases: [String]) -> Bool {
        for phrase in phrases {
            let target = AnswerCheck.normalize(phrase)
            if text == target || text.contains(" \(target) ") || text.hasPrefix(target + " ") || text.hasSuffix(" " + target) || text.contains(target) && target.contains(" ") {
                return true
            }
            if text == target || text.contains(target) { return true }
            let targetTokens = target.split(separator: " ").map(String.init)
            if targetTokens.count == 1, let word = targetTokens.first {
                if word.count <= 4 {
                    if tokens.contains(word) { return true }
                } else if tokens.contains(where: { AnswerCheck.editDistance($0, word) <= 1 }) {
                    return true
                }
            } else if fuzzyPhrase(tokens, targetTokens) {
                return true
            }
        }
        return false
    }

    private static func fuzzyPhrase(_ heard: [String], _ target: [String]) -> Bool {
        guard !target.isEmpty else { return false }
        var start = 0
        for word in target {
            let limit = word.count >= 6 ? 1 : 0
            guard let index = heard[start...].firstIndex(where: { AnswerCheck.editDistance($0, word) <= limit || $0 == word }) else {
                return false
            }
            start = index + 1
        }
        return true
    }
}

struct TutorHelp: Codable, Equatable {
    var kind: String
    var step: Int
    var lastSay: String
    /// Which 2–4 word piece to ask for once step is 4.
    var chunk: Int = 0
}

enum HelpLadder {
    /// The last sentence, capped so a help turn is not a paragraph.
    static func shortLine(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let sentences = trimmed.split(whereSeparator: { ".!?".contains($0) }).map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
        let last = sentences.last ?? trimmed
        let words = last.split(separator: " ").map(String.init)
        if words.count <= 8 { return words.joined(separator: " ") }
        return words.prefix(6).joined(separator: " ")
    }

    static func chunks(of text: String) -> [String] {
        let words = shortLine(text).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        var result: [String] = []
        var index = 0
        while index < words.count {
            let end = min(index + 3, words.count)
            let slice = words[index..<end]
            if slice.count == 1, let only = slice.first, index > 0, var previous = result.popLast() {
                previous += " " + only
                result.append(previous)
            } else {
                result.append(slice.joined(separator: " "))
            }
            index = end
        }
        return result
    }

    static func reply(step: Int, lastSay: String, chunk: Int = 0) -> TutorTurn {
        let line = shortLine(lastSay)
        let rung = min(4, max(1, step))
        switch rung {
        case 1:
            let phrase = line.isEmpty ? "Estoy bien" : line
            return turn("Slower. \(phrase). Di: \(phrase).", pace: "slow")
        case 2:
            let phrase = simpler(line)
            return turn("Más corto. \(phrase). Di: \(phrase).")
        case 3:
            let phrase = simpler(line)
            return turn("In English: say this short phrase back. Di: \(phrase).")
        default:
            let parts = chunks(of: line.isEmpty ? "Estoy bien" : line)
            if parts.isEmpty { return turn("Di: Estoy bien.") }
            if chunk >= parts.count {
                let whole = parts.joined(separator: " ")
                return turn("Todo junto. Di: \(whole).")
            }
            return turn("One piece. Di: \(parts[chunk]).")
        }
    }

    private static func simpler(_ line: String) -> String {
        let words = line.split(separator: " ").map(String.init)
        if words.count >= 2 && words.count <= 4 { return words.joined(separator: " ") }
        if words.count > 4 { return words.prefix(4).joined(separator: " ") }
        return "Estoy bien"
    }

    private static func turn(_ say: String, pace: String? = nil) -> TutorTurn {
        TutorTurn(say: say, correction: nil, practicedPatternIDs: [], pace: pace)
    }
}
