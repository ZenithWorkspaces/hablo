import Foundation

enum FocusMatch {
    static func matches(focus: String, keywords: [String]) -> Bool {
        let folded = AnswerCheck.normalize(focus)
        guard !folded.isEmpty else { return false }
        return keywords.contains { folded.contains(AnswerCheck.normalize($0)) }
    }
}

enum Curriculum {
    static let patterns: [LearningPattern] = CognateCurriculum.patterns() + VerbCurriculum.patterns()

    static func pattern(id: String) -> LearningPattern? {
        patterns.first { $0.id == id }
    }

    static func auditedCorpus() -> [String] {
        var lines: [String] = []
        for pattern in patterns {
            lines.append(pattern.title)
            lines.append(pattern.summary)
            for exercise in pattern.exercises {
                lines.append(exercise.prompt)
                lines.append(exercise.hint)
                lines.append(exercise.explanation)
                lines.append(contentsOf: exercise.answers)
                lines.append(contentsOf: exercise.choices)
            }
            for card in pattern.focusCards {
                lines.append(card.exercise.prompt)
                lines.append(card.exercise.explanation)
                lines.append(contentsOf: card.exercise.answers)
                lines.append(contentsOf: card.exercise.choices)
            }
        }
        for pack in VocabCatalog.packs {
            for item in pack.items {
                lines.append(item.spanish)
                lines.append(item.english)
            }
        }
        for story in SampleStories.all {
            lines.append(contentsOf: StoryValidator.corpus(of: story))
        }
        lines.append(contentsOf: WordBank.entries.keys)
        lines.append(contentsOf: WordBank.entries.values)
        return lines
    }
}

enum SessionPlanner {
    static func nextStates(_ states: [ReviewState], now: Date, limit: Int) -> [ReviewState] {
        let due = states.filter { $0.isDue(now) }
        let reviewed = due.filter { $0.reviewCount > 0 }.sorted { lhs, rhs in
            if lhs.strength != rhs.strength { return lhs.strength < rhs.strength }
            return lhs.order < rhs.order
        }
        let fresh = due.filter { $0.reviewCount == 0 }.sorted { $0.order < $1.order }
        return Array((reviewed + fresh).prefix(max(0, limit)))
    }

    static func cardSession(
        states: [ReviewState],
        focus: String,
        now: Date,
        count: Int = 8
    ) -> [Exercise] {
        let patterns = Curriculum.patterns
        let next = nextStates(states, now: now, limit: 2)
        guard let primaryState = next.first, let primary = patterns.first(where: { $0.id == primaryState.patternID }) else {
            return []
        }
        var chosen: [Exercise]
        if primaryState.reviewCount == 0 || next.count == 1 {
            chosen = take(primary, cycle: primaryState.cycle, count: count)
        } else if let secondState = next.dropFirst().first,
                  let second = patterns.first(where: { $0.id == secondState.patternID }) {
            let firstCount = max(1, count / 2)
            chosen = take(primary, cycle: primaryState.cycle, count: firstCount)
            chosen += take(second, cycle: secondState.cycle, count: count - chosen.count)
        } else {
            chosen = take(primary, cycle: primaryState.cycle, count: count)
        }
        if let overlay = focusExercise(focus: focus, preferred: [primary] + patterns) {
            if chosen.isEmpty {
                chosen = [overlay]
            } else if chosen.contains(where: { $0.id == overlay.id }) {
                // already in the slice
            } else {
                chosen[chosen.count - 1] = overlay
            }
        }
        return Array(chosen.prefix(count))
    }

    static func vocabSession(pack: VocabPack, states: [ReviewState], now: Date, count: Int = 8) -> [Exercise] {
        let byID = Dictionary(states.map { ($0.patternID, $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = pack.items.sorted { lhs, rhs in
            let left = byID[lhs.id] ?? ReviewState.fresh(patternID: lhs.id, order: 0, now: now)
            let right = byID[rhs.id] ?? ReviewState.fresh(patternID: rhs.id, order: 0, now: now)
            let leftDue = left.isDue(now)
            let rightDue = right.isDue(now)
            if leftDue != rightDue { return leftDue && !rightDue }
            if left.strength != right.strength { return left.strength < right.strength }
            return lhs.spanish < rhs.spanish
        }
        return ordered.prefix(count).enumerated().map { index, item in
            let produceSpanish = index % 2 == 0
            let prompt = produceSpanish ? item.english : item.spanish
            let answer = produceSpanish ? item.spanish : item.english
            let distractors = pack.items.filter { $0.id != item.id }.map { produceSpanish ? $0.spanish : $0.english }
            return Exercise(
                id: "vocab-\(item.id)-\(produceSpanish ? "es" : "en")",
                kind: .vocab(packID: pack.id, itemID: item.id),
                prompt: prompt,
                hint: "A list word. The patterns are still the main path.",
                answers: answerVariants(answer),
                choices: ChoiceBuilder.make(answer: answer, distractors: distractors, seed: item.id + (produceSpanish ? "es" : "en")),
                explanation: item.detail,
                prefersTyping: produceSpanish
            )
        }
    }

    static func focusExercise(focus: String, preferred: [LearningPattern]) -> Exercise? {
        for pattern in preferred {
            if let card = pattern.focusCards.first(where: { FocusMatch.matches(focus: focus, keywords: $0.keywords) }) {
                return card.exercise
            }
        }
        return nil
    }

    private static func take(_ pattern: LearningPattern, cycle: Int, count: Int) -> [Exercise] {
        let pool = pattern.exercises
        guard !pool.isEmpty, count > 0 else { return [] }
        let start = (cycle * max(1, count / 2)) % pool.count
        var result: [Exercise] = []
        var seen = Set<String>()
        var offset = 0
        while result.count < count && offset < pool.count {
            let exercise = pool[(start + offset) % pool.count]
            if seen.insert(exercise.id).inserted {
                result.append(exercise)
            }
            offset += 1
        }
        return result
    }

    private static func answerVariants(_ answer: String) -> [String] {
        var variants = [answer]
        let lowered = answer.lowercased()
        for article in ["el ", "la ", "los ", "las "] where lowered.hasPrefix(article) {
            variants.append(String(answer.dropFirst(article.count)))
        }
        return variants
    }
}
