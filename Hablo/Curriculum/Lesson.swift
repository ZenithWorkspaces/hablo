import Foundation

struct SpeechBit: Codable, Equatable {
    var text: String
    var language: String

    enum CodingKeys: String, CodingKey { case text, language }

    init(text: String, language: String) {
        self.text = text
        self.language = language == "es" ? "es" : "en"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        let language = try container.decodeIfPresent(String.self, forKey: .language) ?? "en"
        self.language = language == "es" ? "es" : "en"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .text)
        try container.encode(language, forKey: .language)
    }
}

struct LessonStep: Codable, Equatable, Identifiable {
    var id: String
    var kind: String
    var say: String
    var expect: String
    var patternID: String
    var meaning: String
    var speech: [SpeechBit]

    enum CodingKeys: String, CodingKey {
        case id, kind, say, expect, patternID, meaning, speech
    }

    var listens: Bool { !expect.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    init(
        id: String,
        kind: String,
        say: String,
        expect: String,
        patternID: String,
        meaning: String = "",
        speech: [SpeechBit] = []
    ) {
        self.id = id
        self.kind = kind
        self.say = say
        self.expect = expect
        self.patternID = patternID
        self.meaning = meaning
        self.speech = speech
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        kind = try container.decodeIfPresent(String.self, forKey: .kind) ?? "say"
        say = try container.decodeIfPresent(String.self, forKey: .say) ?? ""
        expect = try container.decodeIfPresent(String.self, forKey: .expect) ?? ""
        patternID = try container.decodeIfPresent(String.self, forKey: .patternID) ?? ""
        meaning = try container.decodeIfPresent(String.self, forKey: .meaning) ?? ""
        speech = try container.decodeIfPresent([SpeechBit].self, forKey: .speech) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(kind, forKey: .kind)
        try container.encode(say, forKey: .say)
        try container.encode(expect, forKey: .expect)
        try container.encode(patternID, forKey: .patternID)
        try container.encode(meaning, forKey: .meaning)
        try container.encode(speech, forKey: .speech)
    }
}

struct LessonPlan: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var patternID: String
    var focusTopic: String
    var steps: [LessonStep]
}

struct LessonTurn: Codable, Equatable {
    var say: String
    var advance: Bool
    var quality: Int
    var note: String?
    var meaning: String
    var speech: [SpeechBit]

    enum CodingKeys: String, CodingKey {
        case say, advance, quality, note, meaning, speech
    }

    init(
        say: String,
        advance: Bool,
        quality: Int,
        note: String?,
        meaning: String = "",
        speech: [SpeechBit] = []
    ) {
        self.say = say
        self.advance = advance
        self.quality = quality
        self.note = note
        self.meaning = meaning
        self.speech = speech
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        say = try container.decodeIfPresent(String.self, forKey: .say) ?? ""
        advance = try container.decodeIfPresent(Bool.self, forKey: .advance) ?? false
        quality = try container.decodeIfPresent(Int.self, forKey: .quality) ?? 0
        note = try container.decodeIfPresent(String.self, forKey: .note)
        meaning = try container.decodeIfPresent(String.self, forKey: .meaning) ?? ""
        speech = try container.decodeIfPresent([SpeechBit].self, forKey: .speech) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(say, forKey: .say)
        try container.encode(advance, forKey: .advance)
        try container.encode(quality, forKey: .quality)
        try container.encodeIfPresent(note, forKey: .note)
        try container.encode(meaning, forKey: .meaning)
        try container.encode(speech, forKey: .speech)
    }
}

enum LessonAside: String, Equatable {
    case meaning
    case repeatLast
    case slower
    case howToSay
    case free

    static func detect(_ transcript: String, expect: String) -> LessonAside? {
        let heard = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !heard.isEmpty else { return nil }
        if !expect.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           AnswerCheck.accepts(heard, answers: [expect]) || AnswerCheck.spokenMatch(transcript: heard, choice: expect) {
            return nil
        }
        let text = AnswerCheck.normalize(heard)
        if text.contains("what does") && text.contains("mean") { return .meaning }
        if text.contains("que significa") || text.contains("qué significa") { return .meaning }
        if text.contains("what did you say") || text.contains("say that again") || text.contains("come again") || text.contains("repeat that") || text == "repeat" || text.hasPrefix("repeat ") {
            return .repeatLast
        }
        if text.contains("otra vez") && text.contains("dijiste") { return .repeatLast }
        if text.contains("slower") || text.contains("slow down") || text.contains("more slowly") || text.contains("mas despacio") || text.contains("más despacio") {
            return .slower
        }
        if text.contains("how do you say") || text.contains("how do i say") || text.contains("como se dice") || text.contains("cómo se dice") {
            return .howToSay
        }
        let asks = text.hasPrefix("what") || text.contains(" what ")
            || text.hasPrefix("why") || text.contains(" why ")
            || text.hasPrefix("how") || text.contains(" how ")
            || text.contains("can you") || text.contains("could you")
            || heard.hasSuffix("?")
        return asks ? .free : nil
    }
}

enum LessonValidator {
    static func isValid(_ plan: LessonPlan) -> Bool {
        guard plan.steps.count >= 3 else { return false }
        guard plan.steps.contains(where: { $0.kind == "roleplay" && $0.listens }) else { return false }
        guard plan.steps.contains(where: { $0.kind == "teach" }) else { return false }
        guard plan.steps.allSatisfy({ !$0.say.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { return false }
        let lines = plan.steps.flatMap { [$0.say, $0.expect, $0.meaning] + $0.speech.map(\.text) } + [plan.title]
        return LanguageRules.violations(in: lines).isEmpty
    }
}

enum OfflineLesson {
    static func plan(states: [ReviewState], context: LearnerContext, now: Date = Date()) -> LessonPlan {
        let pattern = SessionPlanner.nextStates(states, now: now, limit: 1).first
            .flatMap { Curriculum.pattern(id: $0.patternID) }
            ?? Curriculum.patterns[0]
        let answers = pattern.exercises.flatMap(\.answers).filter { !$0.isEmpty }
        let first = answers.first ?? "nación"
        let second = answers.dropFirst().first ?? first
        let firstCue = spokenCue(from: pattern, index: 0)
        let nextCue = spokenCue(from: pattern, index: 1)
        let scene = scene(for: context.focusTopic, phrase: second)
        return LessonPlan(
            id: "offline-\(pattern.id)",
            title: pattern.title,
            patternID: pattern.id,
            focusTopic: context.focusTopic,
            steps: [
                LessonStep(
                    id: "\(pattern.id)-teach",
                    kind: "teach",
                    say: "Here's the pattern. \(pattern.title). \(firstCue) is \(first). Now you say it.",
                    expect: "",
                    patternID: pattern.id,
                    meaning: "\(firstCue) — \(first)",
                    speech: [
                        SpeechBit(text: "Here's the pattern. \(pattern.title). \(firstCue) is", language: "en"),
                        SpeechBit(text: first, language: "es"),
                        SpeechBit(text: "Now you say it.", language: "en")
                    ]
                ),
                LessonStep(
                    id: "\(pattern.id)-say",
                    kind: "drill",
                    say: "Your turn. How do you say \(firstCue)?",
                    expect: first,
                    patternID: pattern.id,
                    meaning: firstCue,
                    speech: [SpeechBit(text: "Your turn. How do you say \(firstCue)?", language: "en")]
                ),
                LessonStep(
                    id: "\(pattern.id)-say-2",
                    kind: "drill",
                    say: "Now say: \(nextCue).",
                    expect: second,
                    patternID: pattern.id,
                    meaning: nextCue,
                    speech: [SpeechBit(text: "Now say: \(nextCue).", language: "en")]
                ),
                LessonStep(
                    id: "\(pattern.id)-role",
                    kind: "roleplay",
                    say: scene.say,
                    expect: scene.expect,
                    patternID: pattern.id,
                    meaning: scene.meaning,
                    speech: scene.speech
                )
            ]
        )
    }

    static func feedback(step: LessonStep, transcript: String, attempt: Int) -> LessonTurn {
        let heard = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = !heard.isEmpty && (
            AnswerCheck.accepts(heard, answers: [step.expect])
                || AnswerCheck.spokenMatch(transcript: heard, choice: step.expect)
        )
        let gloss = step.meaning.isEmpty ? step.expect : step.meaning
        if matched {
            return LessonTurn(
                say: "That's it. \(step.expect).",
                advance: true,
                quality: 5,
                note: gloss,
                meaning: gloss,
                speech: [
                    SpeechBit(text: "That's it.", language: "en"),
                    SpeechBit(text: step.expect, language: "es")
                ]
            )
        }
        if attempt >= 1 {
            return LessonTurn(
                say: "Almost. It's \(step.expect). That means \(gloss).",
                advance: true,
                quality: 2,
                note: gloss,
                meaning: gloss,
                speech: [
                    SpeechBit(text: "Almost. It's", language: "en"),
                    SpeechBit(text: step.expect, language: "es"),
                    SpeechBit(text: "That means \(gloss).", language: "en")
                ]
            )
        }
        return LessonTurn(
            say: "Once more, slowly. \(step.expect).",
            advance: false,
            quality: 0,
            note: gloss,
            meaning: gloss,
            speech: [
                SpeechBit(text: "Once more, slowly.", language: "en"),
                SpeechBit(text: step.expect, language: "es")
            ]
        )
    }

    static func aside(kind: LessonAside, step: LessonStep, transcript: String) -> LessonTurn {
        let gloss = step.meaning.isEmpty ? "the phrase on the screen" : step.meaning
        let phrase = step.expect.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .meaning:
            return LessonTurn(
                say: "It means \(gloss).",
                advance: false,
                quality: 0,
                note: gloss,
                meaning: gloss,
                speech: [SpeechBit(text: "It means \(gloss).", language: "en")]
            )
        case .repeatLast, .slower:
            return LessonTurn(say: step.say, advance: false, quality: 0, note: gloss, meaning: gloss, speech: step.speech)
        case .howToSay:
            let spoken = phrase.isEmpty ? "that phrase" : phrase
            return LessonTurn(
                say: "You can say \(spoken). It means \(gloss).",
                advance: false,
                quality: 0,
                note: gloss,
                meaning: gloss,
                speech: [
                    SpeechBit(text: "You can say", language: "en"),
                    SpeechBit(text: spoken, language: phrase.isEmpty ? "en" : "es"),
                    SpeechBit(text: "It means \(gloss).", language: "en")
                ]
            )
        case .free:
            return LessonTurn(
                say: "Good question. \(gloss). We'll pick the lesson back up.",
                advance: false,
                quality: 0,
                note: gloss,
                meaning: gloss,
                speech: [SpeechBit(text: "Good question. \(gloss). We'll pick the lesson back up.", language: "en")]
            )
        }
    }

    static func sessionQuality(_ scores: [Int]) -> Int {
        let counted = scores.filter { $0 > 0 }
        guard !counted.isEmpty else { return 2 }
        let average = Double(counted.reduce(0, +)) / Double(counted.count)
        if average >= 4.5 { return 5 }
        if average >= 3.5 { return 4 }
        if average >= 2.5 { return 3 }
        return 2
    }

    private static func spokenCue(from pattern: LearningPattern, index: Int) -> String {
        guard pattern.exercises.indices.contains(index) else { return pattern.title }
        let lines = pattern.exercises[index].prompt
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard let last = lines.last else { return pattern.title }
        return String(last)
    }

    private static func scene(for focus: String, phrase: String) -> (say: String, expect: String, meaning: String, speech: [SpeechBit]) {
        let folded = AnswerCheck.normalize(focus)
        let setup: String
        if folded.contains("construct") || folded.contains("repair") || folded.contains("build") || folded.contains("maintenance") {
            setup = "Last one. You're with the contratista about the leak. You say:"
        } else if folded.contains("weather") || folded.contains("clima") {
            setup = "Last one. You look out the window and say:"
        } else if folded.contains("restaurant") || folded.contains("comida") || folded.contains("cena") {
            setup = "Last one. You're at the table. You say:"
        } else {
            setup = "Last one, a short scene. You say:"
        }
        return (
            "\(setup) \(phrase).",
            phrase,
            phrase,
            [
                SpeechBit(text: setup, language: "en"),
                SpeechBit(text: phrase, language: "es")
            ]
        )
    }
}
