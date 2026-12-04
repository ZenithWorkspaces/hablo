import Foundation

enum CognateCurriculum {
    static func patterns() -> [LearningPattern] {
        [
            rule(
                id: "cognate-tion",
                title: "-tion → -ción",
                order: 10,
                summary: "English -tion usually becomes -ción. The stress falls on that new ending: nación, conversación.",
                regular: [
                    ("nation", "nación", "nation → nación"),
                    ("information", "información", "information → información"),
                    ("education", "educación", "education → educación"),
                    ("situation", "situación", "situation → situación"),
                    ("attention", "atención", "attention → atención"),
                    ("conversation", "conversación", "conversation → conversación"),
                    ("construction", "construcción", "construction → construcción")
                ],
                exceptions: [
                    ("question (something you ask)", "pregunta", "cuestión is a real word, but it means an issue or matter. A question you ask is pregunta."),
                    ("station", "estación", "station is estación. The ending is there, with an e in front. It is not stación.")
                ],
                focus: [
                    FocusCard(
                        keywords: ["construct", "repair", "build", "maintenance"],
                        exercise: focusExercise(
                            id: "cognate-tion-construction",
                            patternID: "cognate-tion",
                            prompt: "On a job site, the -tion rule still holds.\n\nconstruction",
                            hint: "English -tion usually becomes -ción.",
                            answers: ["construcción"],
                            distractors: ["construción", "constructa", "construcción"],
                            explanation: "construction → construcción. Same trick as nation → nación."
                        )
                    )
                ]
            ),
            rule(
                id: "cognate-ty",
                title: "-ty → -dad",
                order: 20,
                summary: "English -ty often becomes -dad. Say the Spanish word with the stress on -dad: ciudad, libertad.",
                regular: [
                    ("university", "universidad", "university → universidad"),
                    ("liberty", "libertad", "liberty → libertad"),
                    ("identity", "identidad", "identity → identidad"),
                    ("activity", "actividad", "activity → actividad"),
                    ("community", "comunidad", "community → comunidad. One m, not two."),
                    ("difficulty", "dificultad", "difficulty → dificultad"),
                    ("city", "ciudad", "city → ciudad")
                ],
                exceptions: [
                    ("party", "fiesta", "A party you attend is fiesta, not partidad."),
                    ("beauty", "belleza", "beauty is belleza. The -ty rule does not make belledad.")
                ],
                focus: [
                    FocusCard(
                        keywords: ["everyday", "daily"],
                        exercise: focusExercise(
                            id: "cognate-ty-city",
                            patternID: "cognate-ty",
                            prompt: "Everyday word. The -ty rule.\n\ncity",
                            hint: "English -ty often becomes -dad.",
                            answers: ["ciudad"],
                            distractors: ["cita", "ciudadad", "pueblo"],
                            explanation: "city → ciudad. Very common, and the ending is the rule."
                        )
                    )
                ]
            ),
            rule(
                id: "cognate-ous",
                title: "-ous → -oso",
                order: 30,
                summary: "English -ous often becomes -oso. famoso, curioso, nervioso. The ending has to agree later (famosa), but the stem trick comes first.",
                regular: [
                    ("famous", "famoso", "famous → famoso"),
                    ("curious", "curioso", "curious → curioso"),
                    ("delicious", "delicioso", "delicious → delicioso"),
                    ("nervous", "nervioso", "nervous → nervioso"),
                    ("generous", "generoso", "generous → generoso"),
                    ("religious", "religioso", "religious → religioso")
                ],
                exceptions: [
                    ("dangerous", "peligroso", "dangerous is peligroso, from peligro. It is not dangerouso.")
                ],
                focus: []
            ),
            rule(
                id: "cognate-ly",
                title: "-ly → -mente",
                order: 40,
                summary: "English -ly often becomes -mente, added to the feminine form of the adjective: normal → normalmente, final → finalmente.",
                regular: [
                    ("normally", "normalmente", "normally → normalmente"),
                    ("finally", "finalmente", "finally → finalmente"),
                    ("really", "realmente", "really → realmente"),
                    ("totally", "totalmente", "totally → totalmente"),
                    ("exactly", "exactamente", "exactly → exactamente"),
                    ("recently", "recientemente", "recently → recientemente")
                ],
                exceptions: [
                    ("early", "temprano", "early is temprano, not earlimente."),
                    ("hardly", "apenas", "hardly is not duramente. apenas means hardly or barely.")
                ],
                focus: [
                    FocusCard(
                        keywords: ["construct", "repair", "build", "maintenance"],
                        exercise: focusExercise(
                            id: "cognate-ly-finally",
                            patternID: "cognate-ly",
                            prompt: "The contractor is done.\n\nfinally",
                            hint: "English -ly often becomes -mente.",
                            answers: ["finalmente"],
                            distractors: ["finmente", "al final", "finaloso"],
                            explanation: "finally → finalmente. You can also say al final, but the pattern word is finalmente."
                        )
                    )
                ]
            ),
            rule(
                id: "cognate-ist",
                title: "-ist → -ista",
                order: 50,
                summary: "English -ist becomes -ista for a lot of jobs and roles: artist → artista, tourist → turista. Some English -or jobs do this too.",
                regular: [
                    ("artist", "artista", "artist → artista"),
                    ("dentist", "dentista", "dentist → dentista"),
                    ("tourist", "turista", "tourist → turista"),
                    ("pianist", "pianista", "pianist → pianista"),
                    ("specialist", "especialista", "specialist → especialista")
                ],
                exceptions: [
                    ("scientist", "científico", "scientist is científico, not scientista."),
                    ("journalist", "periodista", "journalist is periodista. The ending is -ista, the stem is not journal.")
                ],
                focus: [
                    FocusCard(
                        keywords: ["construct", "repair", "build", "maintenance"],
                        exercise: focusExercise(
                            id: "cognate-ist-contractor",
                            patternID: "cognate-ist",
                            prompt: "The person you hire for the work.\n\ncontractor",
                            hint: "Many job names land on -ista, even when English ends in -or.",
                            answers: ["contratista", "el contratista"],
                            distractors: ["contractorista", "constructor", "contrato"],
                            explanation: "contractor → el contratista. constructor is also a real word, for a builder. The person you call for the repair is el contratista."
                        )
                    )
                ]
            ),
            rule(
                id: "cognate-ble",
                title: "-ble stays -ble",
                order: 60,
                summary: "-ble stays -ble. A double consonant in English often becomes single: possible → posible, responsible → responsable.",
                regular: [
                    ("possible", "posible", "possible → posible. One s."),
                    ("impossible", "imposible", "impossible → imposible"),
                    ("visible", "visible", "visible stays visible"),
                    ("terrible", "terrible", "terrible stays terrible"),
                    ("flexible", "flexible", "flexible stays flexible"),
                    ("probable", "probable", "probable stays probable"),
                    ("responsible", "responsable", "responsible → responsable")
                ],
                exceptions: [
                    ("comfortable", "cómodo", "comfortable is cómodo, not confortable in everyday speech. confortable exists, but people say cómodo.")
                ],
                focus: [
                    FocusCard(
                        keywords: ["construct", "repair", "build", "maintenance"],
                        exercise: focusExercise(
                            id: "cognate-ble-possible",
                            patternID: "cognate-ble",
                            prompt: "Can the repair happen this week?\n\npossible",
                            hint: "-ble stays -ble. Double consonants often become single.",
                            answers: ["posible"],
                            distractors: ["possible", "posibilidad", "poderoso"],
                            explanation: "possible → posible. The sentence sounds like: ¿Es posible esta semana?"
                        )
                    )
                ]
            ),
            falseFriends()
        ]
    }

    private static func rule(
        id: String,
        title: String,
        order: Int,
        summary: String,
        regular: [(String, String, String)],
        exceptions: [(String, String, String)],
        focus: [FocusCard]
    ) -> LearningPattern {
        var exercises: [Exercise] = []
        for (index, item) in regular.enumerated() {
            let distractors = regular.map { $0.1 }.filter { AnswerCheck.normalize($0) != AnswerCheck.normalize(item.1) }
            exercises.append(
                Exercise(
                    id: "\(id)-r-\(index)",
                    kind: .pattern(id),
                    prompt: "Apply the pattern.\n\n\(item.0)",
                    hint: summary,
                    answers: [item.1],
                    choices: ChoiceBuilder.make(answer: item.1, distractors: distractors, seed: "\(id)-r-\(index)"),
                    explanation: item.2,
                    prefersTyping: index % 2 == 1
                )
            )
        }
        for (index, item) in exceptions.enumerated() {
            let distractors = regular.prefix(3).map { $0.1 }
            exercises.append(
                Exercise(
                    id: "\(id)-x-\(index)",
                    kind: .pattern(id),
                    prompt: "This one breaks the pattern.\n\n\(item.0)",
                    hint: "Exceptions are part of the pattern. Learn the handful, then trust the rule.",
                    answers: [item.1],
                    choices: ChoiceBuilder.make(answer: item.1, distractors: distractors + ["cuestión", "partidad"], seed: "\(id)-x-\(index)"),
                    explanation: item.2,
                    prefersTyping: true
                )
            )
        }
        return LearningPattern(
            id: id,
            title: title,
            family: id == "false-friends" ? "False friends" : "Cognate rules",
            summary: summary,
            order: order,
            exercises: exercises,
            focusCards: focus
        )
    }

    private static func falseFriends() -> LearningPattern {
        let rows: [(String, String, String, String)] = [
            ("embarrassed", "avergonzado", "embarazada", "embarazada means pregnant. Embarrassed is avergonzado, or avergonzada."),
            ("exit, as in a way out", "salida", "éxito", "éxito means success. A way out is salida."),
            ("sensible, as in reasonable", "sensato", "sensible", "sensible means sensitive. Reasonable is sensato."),
            ("actual, as in real", "real", "actual", "actual means current, as in la semana actual. Real is real or verdadero."),
            ("library", "biblioteca", "librería", "librería is a bookstore. A library is biblioteca."),
            ("constipated", "estreñido", "constipado", "constipado means you have a cold. Constipated is estreñido."),
            ("to realize, as in notice", "darse cuenta", "realizar", "realizar means to carry out or fulfill. To notice is darse cuenta."),
            ("rope", "cuerda", "ropa", "ropa means clothes. A rope is cuerda."),
            ("large", "grande", "largo", "largo means long. Large is grande.")
        ]
        let exercises = rows.enumerated().map { index, row in
            Exercise(
                id: "false-friends-\(index)",
                kind: .pattern("false-friends"),
                prompt: "False friend.\n\nWhat is the ordinary word for: \(row.0)?",
                hint: "The lookalike is a trap. Pick the word people actually use.",
                answers: [row.1],
                choices: ChoiceBuilder.make(answer: row.1, distractors: rows.map { $0.1 } + [row.2], seed: "ff-\(index)"),
                explanation: row.3,
                prefersTyping: index % 2 == 1
            )
        }
        return LearningPattern(
            id: "false-friends",
            title: "False friends",
            family: "False friends",
            summary: "Some words look like English and mean something else. There is no suffix trick. There is a short list worth knowing cold.",
            order: 70,
            exercises: exercises,
            focusCards: []
        )
    }

    private static func focusExercise(
        id: String,
        patternID: String,
        prompt: String,
        hint: String,
        answers: [String],
        distractors: [String],
        explanation: String
    ) -> Exercise {
        Exercise(
            id: id,
            kind: .pattern(patternID),
            prompt: prompt,
            hint: hint,
            answers: answers,
            choices: ChoiceBuilder.make(answer: answers[0], distractors: distractors, seed: id),
            explanation: explanation,
            prefersTyping: true
        )
    }
}
