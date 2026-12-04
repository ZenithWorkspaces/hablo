import Foundation

struct LessonStep: Codable, Equatable, Identifiable {
    var id: String
    var kind: String
    var say: String
    var expect: String
    var patternID: String

    var listens: Bool { !expect.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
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
}

enum LessonValidator {
    static func isValid(_ plan: LessonPlan) -> Bool {
        guard plan.steps.count >= 3 else { return false }
        guard plan.steps.contains(where: { $0.kind == "roleplay" && $0.listens }) else { return false }
        guard plan.steps.contains(where: { $0.kind == "teach" }) else { return false }
        guard plan.steps.allSatisfy({ !$0.say.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { return false }
        let lines = plan.steps.flatMap { [$0.say, $0.expect] } + [plan.title]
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
                    say: "Hoy practicamos \(pattern.title). Escucha: \(first).",
                    expect: "",
                    patternID: pattern.id
                ),
                LessonStep(
                    id: "\(pattern.id)-say",
                    kind: "say",
                    say: "Repite: \(first).",
                    expect: first,
                    patternID: pattern.id
                ),
                LessonStep(
                    id: "\(pattern.id)-say-2",
                    kind: "say",
                    say: "Otra vez, con otra frase. Repite: \(second).",
                    expect: second,
                    patternID: pattern.id
                ),
                LessonStep(
                    id: "\(pattern.id)-role",
                    kind: "roleplay",
                    say: scene.say,
                    expect: scene.expect,
                    patternID: pattern.id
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
        if matched {
            return LessonTurn(say: "Bien. \(step.expect).", advance: true, quality: 5, note: nil)
        }
        if attempt >= 1 {
            return LessonTurn(
                say: "Casi. Se dice: \(step.expect).",
                advance: true,
                quality: 2,
                note: "Se dice \(step.expect)."
            )
        }
        return LessonTurn(
            say: "Otra vez, despacio. \(step.expect).",
            advance: false,
            quality: 0,
            note: nil
        )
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

    private static func scene(for focus: String, phrase: String) -> (say: String, expect: String) {
        let folded = AnswerCheck.normalize(focus)
        if folded.contains("construct") || folded.contains("repair") || folded.contains("build") || folded.contains("maintenance") {
            return ("Estás con el contratista. Hay una gotera en el techo. Di: \(phrase).", phrase)
        }
        if folded.contains("weather") || folded.contains("clima") {
            return ("Miras por la ventana. Di cómo está el día, con esta frase: \(phrase).", phrase)
        }
        if folded.contains("restaurant") || folded.contains("comida") || folded.contains("cena") {
            return ("Estás en la mesa. El mesero espera. Di: \(phrase).", phrase)
        }
        return ("Una escena de todos los días. Di: \(phrase).", phrase)
    }
}
