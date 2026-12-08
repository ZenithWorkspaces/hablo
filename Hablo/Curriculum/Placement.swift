import Foundation

enum KnownPhrases {
    static let limit = 40

    static func unique(_ phrases: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for phrase in phrases {
            let trimmed = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = AnswerCheck.normalize(trimmed)
            guard !key.isEmpty, !seen.contains(key) else { continue }
            seen.insert(key)
            result.append(trimmed)
            if result.count == limit { break }
        }
        return result
    }

    static func decode(_ raw: String?) -> [String] {
        guard let raw, let data = raw.data(using: .utf8),
              let list = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return list
    }

    static func encode(_ phrases: [String]) -> String? {
        let cleaned = unique(phrases)
        guard !cleaned.isEmpty, let data = try? JSONEncoder().encode(cleaned) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

struct PlacementItem: Decodable, Equatable, Identifiable {
    var id: String
    var level: String
    var kind: String
    var prompt: String
    var stimulus: String
    var choices: [String]
    var answerIndex: Int
    var known: [String]

    var stimulusIsSpanish: Bool { kind != "translate" }
    var choicesAreSpanish: Bool { kind == "translate" || kind == "fill" }
    var hidesStimulus: Bool { kind == "listen" }

    enum CodingKeys: String, CodingKey {
        case id, level, kind, prompt, stimulus, choices, answerIndex, known
    }

    init(
        id: String,
        level: String,
        kind: String,
        prompt: String,
        stimulus: String,
        choices: [String],
        answerIndex: Int,
        known: [String]
    ) {
        self.id = id
        self.level = level
        self.kind = kind
        self.prompt = prompt
        self.stimulus = stimulus
        self.choices = choices
        self.answerIndex = answerIndex
        self.known = known
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        level = try container.decodeIfPresent(String.self, forKey: .level) ?? ""
        kind = try container.decodeIfPresent(String.self, forKey: .kind) ?? ""
        prompt = try container.decodeIfPresent(String.self, forKey: .prompt) ?? ""
        stimulus = try container.decodeIfPresent(String.self, forKey: .stimulus) ?? ""
        choices = try container.decodeIfPresent([String].self, forKey: .choices) ?? []
        answerIndex = try container.decodeIfPresent(Int.self, forKey: .answerIndex) ?? -1
        known = try container.decodeIfPresent([String].self, forKey: .known) ?? []
    }
}

enum PlacementGrade {
    struct Mark: Equatable {
        var level: LearnerLevel
        var correct: Bool
        var known: [String]
    }

    /// Stop offering items after this many misses in a row.
    static let missStreak = 3

    /// Highest level where at least half the answered items were right.
    /// A level that misses that bar ends the climb, so a later lucky item cannot skip him upward.
    /// Marks after the miss streak are ignored.
    static func outcome(marks: [Mark]) -> (level: LearnerLevel, known: [String]) {
        var used: [Mark] = []
        var streak = 0
        for mark in marks {
            used.append(mark)
            if mark.correct {
                streak = 0
            } else {
                streak += 1
                if streak >= missStreak { break }
            }
        }
        var placed = LearnerLevel.absoluteBeginner
        for level in LearnerLevel.allCases {
            let rows = used.filter { $0.level == level }
            if rows.isEmpty { continue }
            let correct = rows.filter(\.correct).count
            if correct > 0, correct * 2 >= rows.count {
                placed = level
            } else {
                break
            }
        }
        let known = KnownPhrases.unique(used.filter(\.correct).flatMap(\.known))
        return (placed, known)
    }
}

enum PlacementValidator {
    static let kinds: Set<String> = ["comprehension", "translate", "fill", "listen"]

    static func isValid(_ items: [PlacementItem]) -> Bool {
        guard (10...15).contains(items.count) else { return false }
        guard let first = items.first, LearnerLevel(rawValue: first.level) == .absoluteBeginner else { return false }
        var lastRank = -1
        var ranks = Set<Int>()
        for item in items {
            guard let level = LearnerLevel(rawValue: item.level) else { return false }
            guard level.rank >= lastRank else { return false }
            lastRank = level.rank
            ranks.insert(level.rank)
            guard kinds.contains(item.kind) else { return false }
            guard !item.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            guard !item.stimulus.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            guard item.choices.count == 3, item.choices.indices.contains(item.answerIndex) else { return false }
            guard item.choices.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { return false }
            let keys = Set(item.choices.map { AnswerCheck.normalize($0) })
            guard keys.count == 3 else { return false }
            let lines = [item.prompt, item.stimulus] + item.choices + item.known
            guard LanguageRules.violations(in: lines).isEmpty else { return false }
        }
        return ranks.count >= 4
    }
}

enum PlacementQueue {
    /// The on-device set is ready immediately. A worker set can replace it only before the check has started.
    static func nextItems(current: [PlacementItem], fetched: [PlacementItem], started: Bool) -> [PlacementItem] {
        let showing = current.isEmpty ? PlacementBank.items : current
        guard !started, !fetched.isEmpty else { return showing }
        return fetched
    }
}

enum PlacementBank {
    static let items: [PlacementItem] = [
        item(
            id: "abs-read",
            level: .absoluteBeginner,
            kind: "comprehension",
            prompt: "What does this mean?",
            stimulus: "Hablo español.",
            choices: ["I speak Spanish.", "I eat breakfast.", "I live here."],
            answerIndex: 0,
            known: ["hablo"]
        ),
        item(
            id: "abs-listen",
            level: .absoluteBeginner,
            kind: "listen",
            prompt: "Listen.",
            stimulus: "Estoy en casa.",
            choices: ["I am at home.", "I am the house.", "I go home."],
            answerIndex: 0,
            known: ["estoy"]
        ),
        item(
            id: "beg-say",
            level: .beginner,
            kind: "translate",
            prompt: "How do you say this?",
            stimulus: "I am going to eat.",
            choices: ["Voy a comer.", "Voy comer.", "Como ayer."],
            answerIndex: 0,
            known: ["voy a comer"]
        ),
        item(
            id: "beg-fill",
            level: .beginner,
            kind: "fill",
            prompt: "Pick the word.",
            stimulus: "¿____ puede terminar?",
            choices: ["Cuándo", "Quién", "Dónde"],
            answerIndex: 0,
            known: ["cuándo"]
        ),
        item(
            id: "upper-read",
            level: .upperBeginner,
            kind: "comprehension",
            prompt: "What does this mean?",
            stimulus: "Ayer hablé con el contratista.",
            choices: [
                "Yesterday I spoke with the contractor.",
                "Tomorrow I speak with the contractor.",
                "I used to speak with the contractor."
            ],
            answerIndex: 0,
            known: ["hablé"]
        ),
        item(
            id: "upper-say",
            level: .upperBeginner,
            kind: "translate",
            prompt: "How do you say this?",
            stimulus: "Yesterday you all ate.",
            choices: ["Ayer comieron.", "Ayer comían.", "Ayer comen."],
            answerIndex: 0,
            known: ["comieron"]
        ),
        item(
            id: "mid-listen",
            level: .intermediate,
            kind: "listen",
            prompt: "Listen.",
            stimulus: "Ayer hizo frío.",
            choices: ["Yesterday it was cold.", "It is cold today.", "It used to be cold."],
            answerIndex: 0,
            known: ["hizo"]
        ),
        item(
            id: "mid-fill",
            level: .intermediate,
            kind: "fill",
            prompt: "Pick the word.",
            stimulus: "Antes, la pared ____ mojada.",
            choices: ["estaba", "estuvo", "está"],
            answerIndex: 0,
            known: ["estaba"]
        ),
        item(
            id: "upper-mid-read",
            level: .upperIntermediate,
            kind: "comprehension",
            prompt: "What does this mean?",
            stimulus: "Este regalo es para Ana.",
            choices: ["This gift is for Ana.", "This gift is because of Ana.", "This gift is from Ana."],
            answerIndex: 0,
            known: ["para"]
        ),
        item(
            id: "upper-mid-say",
            level: .upperIntermediate,
            kind: "translate",
            prompt: "How do you say this?",
            stimulus: "I have already eaten.",
            choices: ["Ya he comido.", "Ya soy comido.", "Ya comí mañana."],
            answerIndex: 0,
            known: ["he comido"]
        ),
        item(
            id: "adv-fill",
            level: .advanced,
            kind: "fill",
            prompt: "Pick the word.",
            stimulus: "Quiero que usted ____ hoy.",
            choices: ["termine", "termina", "terminó"],
            answerIndex: 0,
            known: ["termine"]
        ),
        item(
            id: "adv-read",
            level: .advanced,
            kind: "comprehension",
            prompt: "What does this mean?",
            stimulus: "Si tuviera tiempo, lo haría.",
            choices: ["If I had time, I would do it.", "If I have time, I do it.", "I had time and I did it."],
            answerIndex: 0,
            known: ["tuviera"]
        )
    ]

    private static func item(
        id: String,
        level: LearnerLevel,
        kind: String,
        prompt: String,
        stimulus: String,
        choices: [String],
        answerIndex: Int,
        known: [String]
    ) -> PlacementItem {
        PlacementItem(
            id: id,
            level: level.rawValue,
            kind: kind,
            prompt: prompt,
            stimulus: stimulus,
            choices: choices,
            answerIndex: answerIndex,
            known: known
        )
    }
}
