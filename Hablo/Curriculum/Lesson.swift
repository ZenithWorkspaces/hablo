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
    /// Spanish target of this step. Empty when the step only explains.
    var phrase: String
    var patternID: String
    var meaning: String
    var speech: [SpeechBit]

    enum CodingKeys: String, CodingKey {
        case id, kind, say, expect, phrase, patternID, meaning, speech
    }

    var listens: Bool { !expect.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var isCheck: Bool { kind == "check" || kind == "question" }

    /// A step that asks him to produce a phrase. Teach and example introduce it first.
    var isDrill: Bool {
        ["repeat", "drill", "translate", "check", "question"].contains(kind)
    }

    init(
        id: String,
        kind: String,
        say: String,
        expect: String,
        patternID: String,
        meaning: String = "",
        speech: [SpeechBit] = [],
        phrase: String = ""
    ) {
        self.id = id
        self.kind = kind
        self.say = say
        self.expect = expect
        self.phrase = phrase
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
        phrase = try container.decodeIfPresent(String.self, forKey: .phrase) ?? ""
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
        try container.encode(phrase, forKey: .phrase)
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
        let steps = plan.steps
        guard steps.count >= 8 else { return false }
        guard steps.first?.kind == "teach" else { return false }
        guard steps.contains(where: { $0.kind == "roleplay" && $0.listens }) else { return false }
        guard steps.contains(where: \.isCheck) else { return false }
        guard steps.contains(where: { $0.kind == "repeat" || $0.kind == "drill" }) else { return false }
        guard steps.allSatisfy({ !$0.say.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { return false }
        let drilled = steps.filter(\.isDrill)
        let keys = Set(drilled.map { LessonDedup.drillKey($0) }.filter { !$0.isEmpty })
        guard keys.count >= 4 else { return false }
        var seen = Set<String>()
        for step in drilled {
            let key = LessonDedup.drillKey(step)
            if key.isEmpty { continue }
            if seen.contains(key) { return false }
            seen.insert(key)
        }
        let lines = steps.flatMap { [$0.say, $0.expect, $0.meaning, $0.phrase] + $0.speech.map(\.text) } + [plan.title]
        return LanguageRules.violations(in: lines).isEmpty
    }
}

enum LessonDedup {
    /// Small words and grammar glue. A content word like a drilled adverb is not in here.
    static let functionWords: Set<String> = [
        "el", "la", "los", "las", "un", "una", "unos", "unas", "de", "del", "al", "y", "o", "u", "que",
        "en", "con", "por", "para", "es", "son", "esta", "estan", "estoy", "estas", "estamos",
        "yo", "tu", "ella", "usted", "nosotros", "nosotras", "ustedes", "me", "te", "se", "lo", "le",
        "les", "nos", "mi", "mis", "su", "sus", "no", "si", "muy", "mas", "pero", "como", "cuando",
        "donde", "hay", "hoy", "bien", "aqui", "tambien", "porque", "este", "eso", "esa", "ese"
    ]

    static func apply(_ plan: LessonPlan) -> LessonPlan {
        var seen = Set<String>()
        var reviewed = Set<String>()
        var wordCounts: [String: Int] = [:]
        var steps: [LessonStep] = []
        for step in plan.steps {
            let key = drillKey(step)
            if step.kind == "review" {
                if !key.isEmpty {
                    if reviewed.contains(key) { continue }
                    reviewed.insert(key)
                }
                steps.append(step)
                continue
            }
            if step.kind == "roleplay" || !step.isDrill {
                steps.append(step)
                continue
            }
            if !key.isEmpty && seen.contains(key) { continue }
            let words = contentWords(in: key)
            if words.contains(where: { (wordCounts[$0] ?? 0) >= 1 }) { continue }
            if !key.isEmpty { seen.insert(key) }
            for word in words {
                wordCounts[word, default: 0] += 1
            }
            steps.append(step)
        }
        var cleaned = plan
        cleaned.steps = steps
        return cleaned
    }

    static func drillKey(_ step: LessonStep) -> String {
        let explicit = step.phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        if !explicit.isEmpty { return AnswerCheck.normalize(explicit) }
        return AnswerCheck.normalize(step.expect)
    }

    private static func contentWords(in key: String) -> [String] {
        key.split(separator: " ").map(String.init).filter { word in
            word.count >= 6 && !functionWords.contains(word)
        }
    }
}

enum OfflineLesson {
    static func plan(states: [ReviewState], context: LearnerContext, now: Date = Date()) -> LessonPlan {
        let level = LearnerLevel.resolve(context.level)
        let patterns = lessonPatterns(states: states, level: level, now: now)
        let primary = patterns[0]
        let secondary = patterns.count > 1 ? patterns[1] : patterns[0]
        let phrases = collect(from: patterns, limit: 4, level: level, known: context.knownPhrases)
        let a = phrases[0]
        let b = phrases.count > 1 ? phrases[1] : a
        let c = phrases.count > 2 ? phrases[2] : b
        let d = phrases.count > 3 ? phrases[3] : c
        let hint = primary.exercises.first?.hint ?? primary.summary
        let scene = scene(for: context.focusTopic, phrase: b.spanish)
        let steps = [
            made(
                id: "\(primary.id)-teach",
                kind: "teach",
                say: "Here's the pattern. \(primary.title). \(hint) \(a.english) is \(a.spanish). Now you say it.",
                expect: "",
                phrase: "",
                pattern: primary,
                meaning: "\(a.english) — \(a.spanish)",
                speech: [
                    SpeechBit(text: "Here's the pattern. \(primary.title). \(hint) \(a.english) is", language: "en"),
                    SpeechBit(text: a.spanish, language: "es"),
                    SpeechBit(text: "Now you say it.", language: "en")
                ]
            ),
            made(
                id: "repeat-\(a.pattern.id)-1",
                kind: "repeat",
                say: "Say it with me. \(a.spanish).",
                expect: a.spanish,
                phrase: a.spanish,
                pattern: a.pattern,
                meaning: a.english,
                speech: [
                    SpeechBit(text: "Say it with me.", language: "en"),
                    SpeechBit(text: a.spanish, language: "es")
                ]
            ),
            made(
                id: "example-\(b.pattern.id)",
                kind: "example",
                say: "Here's another one. \(b.english) is \(b.spanish).",
                expect: "",
                phrase: "",
                pattern: b.pattern,
                meaning: b.english,
                speech: [
                    SpeechBit(text: "Here's another one. \(b.english) is", language: "en"),
                    SpeechBit(text: b.spanish, language: "es")
                ]
            ),
            made(
                id: "drill-\(b.pattern.id)",
                kind: "drill",
                say: "Your turn. How do you say \(b.english)?",
                expect: b.spanish,
                phrase: b.spanish,
                pattern: b.pattern,
                meaning: b.english,
                speech: [SpeechBit(text: "Your turn. How do you say \(b.english)?", language: "en")]
            ),
            made(
                id: "translate-\(c.pattern.id)",
                kind: "translate",
                say: "In Spanish: \(c.english).",
                expect: c.spanish,
                phrase: c.spanish,
                pattern: c.pattern,
                meaning: c.english,
                speech: [SpeechBit(text: "In Spanish: \(c.english).", language: "en")]
            ),
            made(
                id: "check-\(a.pattern.id)-1",
                kind: "check",
                say: "Quick check. What does \(a.spanish) mean?",
                expect: a.english,
                phrase: a.english,
                pattern: a.pattern,
                meaning: a.english,
                speech: [
                    SpeechBit(text: "Quick check. What does", language: "en"),
                    SpeechBit(text: a.spanish, language: "es"),
                    SpeechBit(text: "mean?", language: "en")
                ]
            ),
            made(
                id: "\(secondary.id)-teach",
                kind: "teach",
                say: "Next pattern. \(secondary.title). \(d.english) is \(d.spanish).",
                expect: "",
                phrase: "",
                pattern: secondary,
                meaning: "\(d.english) — \(d.spanish)",
                speech: [
                    SpeechBit(text: "Next pattern. \(secondary.title). \(d.english) is", language: "en"),
                    SpeechBit(text: d.spanish, language: "es")
                ]
            ),
            made(
                id: "repeat-\(d.pattern.id)-2",
                kind: "repeat",
                say: "Say it with me. \(d.spanish).",
                expect: d.spanish,
                phrase: d.spanish,
                pattern: d.pattern,
                meaning: d.english,
                speech: [
                    SpeechBit(text: "Say it with me.", language: "en"),
                    SpeechBit(text: d.spanish, language: "es")
                ]
            ),
            made(
                id: "check-\(c.pattern.id)-2",
                kind: "check",
                say: "What does \(c.spanish) mean?",
                expect: c.english,
                phrase: c.english,
                pattern: c.pattern,
                meaning: c.english,
                speech: [
                    SpeechBit(text: "What does", language: "en"),
                    SpeechBit(text: c.spanish, language: "es"),
                    SpeechBit(text: "mean?", language: "en")
                ]
            ),
            made(
                id: "review-\(a.pattern.id)",
                kind: "review",
                say: "Once more, from earlier. \(a.english).",
                expect: a.spanish,
                phrase: a.spanish,
                pattern: a.pattern,
                meaning: a.english,
                speech: [
                    SpeechBit(text: "Once more, from earlier. \(a.english).", language: "en")
                ]
            ),
            made(
                id: "\(primary.id)-role",
                kind: "roleplay",
                say: scene.say,
                expect: scene.expect,
                phrase: scene.expect,
                pattern: primary,
                meaning: scene.meaning,
                speech: scene.speech
            )
        ]
        return LessonPlan(
            id: "offline-\(primary.id)",
            title: primary.title,
            patternID: primary.id,
            focusTopic: context.focusTopic,
            steps: steps
        )
    }

    static func lessonPatterns(states: [ReviewState], level: LearnerLevel, now: Date = Date()) -> [LearningPattern] {
        let allowed = level.teachingPatternIDs.filter { level.allows(patternID: $0) }
        let shaky = states
            .filter { state in
                allowed.contains(state.patternID)
                    && ProgressEngine.band(for: state) == .shaky
                    && state.isDue(now)
            }
            .sorted { lhs, rhs in
                if lhs.strength != rhs.strength { return lhs.strength < rhs.strength }
                return lhs.nextReview < rhs.nextReview
            }
            .map(\.patternID)
        var ids: [String] = []
        for id in shaky + allowed where !ids.contains(id) {
            ids.append(id)
        }
        var result = ids.compactMap { Curriculum.pattern(id: $0) }
        if result.isEmpty {
            result = Curriculum.patterns.filter { level.allows(patternID: $0.id) }
        }
        if result.isEmpty, let first = Curriculum.patterns.first {
            result = [first]
        }
        return Array(result.prefix(2))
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
        return retry(step: step, heard: heard)
    }

    static func retry(step: LessonStep, heard: String) -> LessonTurn {
        let gloss = step.meaning.isEmpty ? step.expect : step.meaning
        let trimmed = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        let notice = trimmed.isEmpty ? "I didn't catch that." : "I heard \(trimmed)."
        return LessonTurn(
            say: "\(notice) Once more.",
            advance: false,
            quality: 0,
            note: gloss,
            meaning: gloss,
            speech: [
                SpeechBit(text: "\(notice) Once more.", language: "en")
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

    private struct Phrase {
        var spanish: String
        var english: String
        var pattern: LearningPattern
    }

    /// Words a returning learner already has. Lessons above absolute beginner leave these out.
    static let starterWords: Set<String> = ["hablo", "soy", "estoy", "hola"]
    static let elementaryWords: Set<String> = [
        "hablo", "hablas", "habla", "hablamos", "hablan",
        "soy", "eres", "es", "somos", "son",
        "estoy", "estas", "esta", "estamos", "estan",
        "como", "comes", "come", "hola"
    ]

    static func skipsPhrase(
        _ spanish: String,
        level: LearnerLevel,
        known: [String],
        honorKnown: Bool = true,
        honorElementary: Bool = true
    ) -> Bool {
        let key = AnswerCheck.normalize(spanish)
        guard !key.isEmpty else { return true }
        if honorKnown {
            let knownKeys = Set(known.map { AnswerCheck.normalize($0) }.filter { !$0.isEmpty })
            if knownKeys.contains(key) { return true }
            let tokens = key.split(separator: " ").map(String.init)
            if (1...4).contains(tokens.count), tokens.allSatisfy({ knownKeys.contains($0) }) { return true }
        }
        if honorElementary {
            if level.rank >= LearnerLevel.beginner.rank && starterWords.contains(key) { return true }
            if level.rank >= LearnerLevel.upperBeginner.rank && elementaryWords.contains(key) { return true }
        }
        return false
    }

    private static func collect(from patterns: [LearningPattern], limit: Int, level: LearnerLevel, known: [String]) -> [Phrase] {
        var result = gather(from: patterns, limit: limit, level: level, known: known, honorKnown: true, honorElementary: true)
        if result.count < limit {
            let more = gather(from: patterns, limit: limit, level: level, known: known, honorKnown: false, honorElementary: true)
            result = merge(result, more, limit: limit)
        }
        if result.isEmpty {
            result = gather(from: patterns, limit: limit, level: level, known: [], honorKnown: false, honorElementary: false)
        }
        if result.isEmpty, let pattern = patterns.first {
            result.append(Phrase(spanish: pattern.title, english: pattern.title, pattern: pattern))
        }
        return result
    }

    private static func merge(_ current: [Phrase], _ more: [Phrase], limit: Int) -> [Phrase] {
        var result = current
        var used = Set(current.map { AnswerCheck.normalize($0.spanish) })
        for phrase in more where result.count < limit {
            let key = AnswerCheck.normalize(phrase.spanish)
            if key.isEmpty || used.contains(key) { continue }
            used.insert(key)
            result.append(phrase)
        }
        return result
    }

    private static func gather(
        from patterns: [LearningPattern],
        limit: Int,
        level: LearnerLevel,
        known: [String],
        honorKnown: Bool,
        honorElementary: Bool
    ) -> [Phrase] {
        var used = Set<String>()
        var result: [Phrase] = []
        var index = 0
        let longest = patterns.map(\.exercises.count).max() ?? 0
        while result.count < limit && index <= longest {
            var added = false
            for pattern in patterns where pattern.exercises.indices.contains(index) {
                let exercise = pattern.exercises[index]
                guard let spanish = exercise.answers.first else { continue }
                if skipsPhrase(spanish, level: level, known: known, honorKnown: honorKnown, honorElementary: honorElementary) {
                    continue
                }
                let key = AnswerCheck.normalize(spanish)
                if used.contains(key) { continue }
                used.insert(key)
                result.append(Phrase(spanish: spanish, english: cue(from: exercise), pattern: pattern))
                added = true
                if result.count == limit { break }
            }
            if !added && index >= longest { break }
            index += 1
        }
        return result
    }

    private static func cue(from exercise: Exercise) -> String {
        let lines = exercise.prompt
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard let last = lines.last else { return exercise.prompt }
        return String(last)
    }

    private static func made(
        id: String,
        kind: String,
        say: String,
        expect: String,
        phrase: String,
        pattern: LearningPattern,
        meaning: String,
        speech: [SpeechBit]
    ) -> LessonStep {
        LessonStep(
            id: id,
            kind: kind,
            say: say,
            expect: expect,
            patternID: pattern.id,
            meaning: meaning,
            speech: speech,
            phrase: phrase
        )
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
