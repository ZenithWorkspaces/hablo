import Foundation

struct Gloss: Codable, Equatable, Identifiable {
    var id: String { word }
    let word: String
    let meaning: String
}

struct ComprehensionQuestion: Codable, Equatable, Identifiable {
    var id: String { prompt }
    let prompt: String
    let choices: [String]
    let answerIndex: Int

    var answer: String {
        choices.indices.contains(answerIndex) ? choices[answerIndex] : ""
    }
}

struct StorySegment: Codable, Equatable, Identifiable {
    let id: String
    let text: String
    let question: ComprehensionQuestion?
}

struct Story: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let topic: String
    let topicKeywords: [String]
    let summary: String
    let patternIDs: [String]
    let segments: [StorySegment]
    let glossary: [Gloss]
}

enum StoryValidator {
    static func isValid(_ story: Story) -> Bool {
        guard story.segments.count >= 3 else { return false }
        guard story.segments.allSatisfy({ !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { return false }
        guard story.segments.last?.question != nil else { return false }
        let earlier = story.segments.dropLast()
        guard earlier.contains(where: { $0.question != nil }) else { return false }
        let questions = story.segments.compactMap(\.question)
        guard (2...4).contains(questions.count) else { return false }
        let midCount = earlier.compactMap(\.question).count
        guard (1...3).contains(midCount) else { return false }
        for question in questions {
            guard question.choices.count == 3 else { return false }
            guard question.choices.indices.contains(question.answerIndex) else { return false }
            guard !question.prompt.isEmpty else { return false }
        }
        return LanguageRules.violations(in: corpus(of: story)).isEmpty
    }

    static func corpus(of story: Story) -> [String] {
        var lines = [story.title, story.summary]
        for segment in story.segments {
            lines.append(segment.text)
            if let question = segment.question {
                lines.append(question.prompt)
                lines.append(contentsOf: question.choices)
            }
        }
        lines.append(contentsOf: story.glossary.map { "\($0.word) \($0.meaning)" })
        return lines
    }
}

enum SampleStories {
    static let all: [Story] = [casa, cafe, leak, dinner, weather]

    static func fitting(_ level: LearnerLevel) -> [Story] {
        switch level {
        case .absoluteBeginner:
            return [casa]
        case .beginner:
            return [casa, cafe]
        case .upperBeginner:
            return [casa, cafe, dinner, leak]
        case .intermediate, .upperIntermediate, .advanced:
            return all
        }
    }

    static func matching(focus: String, level: LearnerLevel = .absoluteBeginner) -> [Story] {
        let pool = fitting(level)
        let hits = pool.filter { story in
            story.topicKeywords.contains { keyword in
                AnswerCheck.normalize(focus).contains(AnswerCheck.normalize(keyword))
            }
        }
        return hits.isEmpty ? pool : hits
    }

    static let casa = Story(
        id: "casa-simple",
        title: "En casa",
        topic: "Everyday life",
        topicKeywords: ["everyday", "daily", "casa", "home"],
        summary: "Ana is at home. Present tense, a few common words.",
        patternIDs: ["present", "ser-estar"],
        segments: [
            StorySegment(
                id: "casa-1",
                text: "Ana está en casa. Son las ocho.",
                question: nil
            ),
            StorySegment(
                id: "casa-2",
                text: "Ana tiene café. El café está caliente.",
                question: ComprehensionQuestion(
                    prompt: "¿Qué tiene Ana?",
                    choices: ["Café", "Agua", "Pan"],
                    answerIndex: 0
                )
            ),
            StorySegment(
                id: "casa-3",
                text: "Ana habla con Luis. Luis está bien.",
                question: ComprehensionQuestion(
                    prompt: "¿Con quién habla Ana?",
                    choices: ["Con Luis", "Con el mesero", "Con nadie"],
                    answerIndex: 0
                )
            ),
            StorySegment(
                id: "casa-4",
                text: "Ana quiere agua. Ana está en la mesa.",
                question: ComprehensionQuestion(
                    prompt: "¿Dónde está Ana?",
                    choices: ["En la mesa", "En el parque", "En el trabajo"],
                    answerIndex: 0
                )
            )
        ],
        glossary: [
            Gloss(word: "casa", meaning: "house, home"),
            Gloss(word: "café", meaning: "coffee"),
            Gloss(word: "caliente", meaning: "hot"),
            Gloss(word: "mesa", meaning: "table"),
            Gloss(word: "agua", meaning: "water"),
            Gloss(word: "habla", meaning: "speaks")
        ]
    )

    static let cafe = Story(
        id: "cafe-manana",
        title: "El café de la mañana",
        topic: "Everyday life",
        topicKeywords: ["everyday", "daily", "cafe", "café"],
        summary: "Ana gets coffee before work. Present tense, a short order, a wet street.",
        patternIDs: ["present", "gustar", "near-future"],
        segments: [
            StorySegment(
                id: "cafe-1",
                text: "Ana entra a un café cerca de su casa. Son las ocho de la mañana y hace un poco de frío. El lugar está tranquilo. Un mesero la saluda con una sonrisa.",
                question: nil
            ),
            StorySegment(
                id: "cafe-2",
                text: "Ana pide un café con leche y un pan. El mesero pregunta: «¿Lo quiere caliente?». Ana dice que sí. También pide un vaso de agua.",
                question: ComprehensionQuestion(
                    prompt: "¿Qué pide Ana además del agua?",
                    choices: ["Un café con leche y un pan", "Un té frío", "Un jugo de naranja"],
                    answerIndex: 0
                )
            ),
            StorySegment(
                id: "cafe-3",
                text: "Mientras espera, Ana mira por la ventana. La calle está mojada porque llovió en la noche. Hoy va a trabajar cerca, así que no tiene prisa.",
                question: ComprehensionQuestion(
                    prompt: "¿Por qué está mojada la calle?",
                    choices: ["Porque llovió en la noche", "Porque el mesero la limpió", "Porque hay un río cerca"],
                    answerIndex: 0
                )
            ),
            StorySegment(
                id: "cafe-4",
                text: "El mesero trae el café. Ana lo prueba y sonríe. Está caliente y rico. Después pide la cuenta, deja una propina y sale al día frío.",
                question: ComprehensionQuestion(
                    prompt: "¿Qué hace Ana al final?",
                    choices: ["Pide la cuenta y sale", "Se queda a almorzar", "Llama a un contratista"],
                    answerIndex: 0
                )
            )
        ],
        glossary: [
            Gloss(word: "mesero", meaning: "waiter"),
            Gloss(word: "caliente", meaning: "hot"),
            Gloss(word: "mojada", meaning: "wet"),
            Gloss(word: "prisa", meaning: "a hurry"),
            Gloss(word: "propina", meaning: "tip"),
            Gloss(word: "cuenta", meaning: "the check, the bill"),
            Gloss(word: "rico", meaning: "tasty"),
            Gloss(word: "vaso", meaning: "glass")
        ]
    )

    static let leak = Story(
        id: "gotera-techo",
        title: "La gotera del techo",
        topic: "Construction and repairs",
        topicKeywords: ["construct", "repair", "build", "maintenance", "gotera"],
        summary: "A leak in the ceiling, a contractor, and the question: when can you finish?",
        patternIDs: ["near-future", "stem-changes", "ser-estar", "preterite"],
        segments: [
            StorySegment(
                id: "leak-1",
                text: "Marcos llega a su apartamento y ve una mancha en el techo. El piso de la sala está mojado. Hay una gotera. Marcos llama a un contratista.",
                question: nil
            ),
            StorySegment(
                id: "leak-2",
                text: "El contratista llega por la tarde. Mira la pared y el techo. Dice que la humedad viene de una tubería. Marcos pregunta: «¿Cuándo puede terminar?».",
                question: ComprehensionQuestion(
                    prompt: "¿Qué problema hay en el apartamento?",
                    choices: ["Una gotera en el techo", "Una ventana nueva", "No hay luz en la cocina"],
                    answerIndex: 0
                )
            ),
            StorySegment(
                id: "leak-3",
                text: "El contratista responde: «Puedo terminar el viernes, si el material llega mañana». También da un presupuesto. No es barato, pero la gotera puede dañar el piso.",
                question: ComprehensionQuestion(
                    prompt: "¿Cuándo puede terminar el contratista?",
                    choices: ["El viernes", "Esta noche", "El mes que viene"],
                    answerIndex: 0
                )
            ),
            StorySegment(
                id: "leak-4",
                text: "Marcos acepta. El contratista va a cambiar la tubería y va a pintar el techo. Marcos abre la ventana para secar la humedad. El piso sigue mojado, pero ya hay un plan.",
                question: ComprehensionQuestion(
                    prompt: "¿Qué va a hacer el contratista?",
                    choices: ["Cambiar la tubería y pintar el techo", "Vender el apartamento", "Traer un café"],
                    answerIndex: 0
                )
            )
        ],
        glossary: [
            Gloss(word: "techo", meaning: "ceiling"),
            Gloss(word: "pared", meaning: "wall"),
            Gloss(word: "piso", meaning: "floor"),
            Gloss(word: "gotera", meaning: "a leak, usually from the ceiling"),
            Gloss(word: "contratista", meaning: "contractor"),
            Gloss(word: "humedad", meaning: "dampness"),
            Gloss(word: "tubería", meaning: "pipe"),
            Gloss(word: "presupuesto", meaning: "estimate, quote"),
            Gloss(word: "dañar", meaning: "to damage"),
            Gloss(word: "secar", meaning: "to dry"),
            Gloss(word: "mancha", meaning: "stain, spot"),
            Gloss(word: "material", meaning: "materials")
        ]
    )

    static let dinner = Story(
        id: "cena-viernes",
        title: "La cena del viernes",
        topic: "Restaurants",
        topicKeywords: ["restaurant", "comida", "cena"],
        summary: "Two friends get a table, order, and ask for the check.",
        patternIDs: ["gustar", "stem-changes", "present", "near-future"],
        segments: [
            StorySegment(
                id: "dinner-1",
                text: "Luis y Marta llegan a un restaurante pequeño. El mesero los lleva a una mesa junto a la ventana. Afuera hace buen tiempo.",
                question: nil
            ),
            StorySegment(
                id: "dinner-2",
                text: "Marta mira el menú. «Quiero la sopa y un vaso de agua», dice. Luis pide pescado y arroz. Al mesero le pregunta: «¿Qué recomienda de tomar?».",
                question: ComprehensionQuestion(
                    prompt: "¿Qué pide Marta?",
                    choices: ["La sopa y un vaso de agua", "Pescado y arroz", "Solo un café"],
                    answerIndex: 0
                )
            ),
            StorySegment(
                id: "dinner-3",
                text: "La comida llega pronto. A Marta le gusta la sopa. Luis dice que el pescado está rico, aunque un poco salado. Hablan del trabajo y de un viaje que van a hacer en mayo.",
                question: ComprehensionQuestion(
                    prompt: "¿Qué le parece el pescado a Luis?",
                    choices: ["Está rico, un poco salado", "Está frío y no le gusta", "Todavía no llega"],
                    answerIndex: 0
                )
            ),
            StorySegment(
                id: "dinner-4",
                text: "Después piden la cuenta. Dejan una propina y salen a caminar. Marta dice: «Me gusta este lugar. Podemos volver el otro viernes».",
                question: ComprehensionQuestion(
                    prompt: "¿Qué hacen al final?",
                    choices: ["Piden la cuenta y salen", "Piden otro plato", "Llaman al plomero"],
                    answerIndex: 0
                )
            )
        ],
        glossary: [
            Gloss(word: "menú", meaning: "menu"),
            Gloss(word: "sopa", meaning: "soup"),
            Gloss(word: "pescado", meaning: "fish"),
            Gloss(word: "recomienda", meaning: "recommends"),
            Gloss(word: "salado", meaning: "salty"),
            Gloss(word: "cuenta", meaning: "the check"),
            Gloss(word: "propina", meaning: "tip"),
            Gloss(word: "volver", meaning: "to come back")
        ]
    )

    static let weather = Story(
        id: "clima-domingo",
        title: "El clima del domingo",
        topic: "Weather",
        topicKeywords: ["weather", "clima"],
        summary: "A cloudy morning, a change in the afternoon, and a plan that moves indoors.",
        patternIDs: ["imperfect", "irregular-preterite", "near-future", "ser-estar"],
        segments: [
            StorySegment(
                id: "weather-1",
                text: "El domingo empieza gris. Está nublado y hace frío. Elena mira por la ventana con una taza de café.",
                question: nil
            ),
            StorySegment(
                id: "weather-2",
                text: "Por la mañana el cielo sigue cerrado. Elena iba a caminar en el parque, pero lleva un paraguas por si acaso. Ayer hizo sol. Hoy no.",
                question: ComprehensionQuestion(
                    prompt: "¿Cómo está el cielo por la mañana?",
                    choices: ["Nublado y con frío", "Con mucho sol", "Neva en la calle"],
                    answerIndex: 0
                )
            ),
            StorySegment(
                id: "weather-3",
                text: "A las tres empieza a llover. No es una tormenta, solo una lluvia fina. Elena cambia el plan: va a leer en casa y va a llamar a su hermano.",
                question: ComprehensionQuestion(
                    prompt: "¿Qué va a hacer Elena cuando llueve?",
                    choices: ["Leer en casa y llamar a su hermano", "Correr en el parque", "Pintar el techo"],
                    answerIndex: 0
                )
            ),
            StorySegment(
                id: "weather-4",
                text: "Por la noche la lluvia para. El piso de la terraza está mojado, pero el aire está limpio. Elena dice: «Mañana puede hacer sol otra vez».",
                question: ComprehensionQuestion(
                    prompt: "¿Qué pasa con la lluvia al final?",
                    choices: ["Para por la noche", "Sigue toda la semana", "Se convierte en nieve"],
                    answerIndex: 0
                )
            )
        ],
        glossary: [
            Gloss(word: "nublado", meaning: "cloudy"),
            Gloss(word: "frío", meaning: "cold"),
            Gloss(word: "paraguas", meaning: "umbrella"),
            Gloss(word: "llover", meaning: "to rain"),
            Gloss(word: "lluvia", meaning: "rain"),
            Gloss(word: "tormenta", meaning: "storm"),
            Gloss(word: "terraza", meaning: "terrace, balcony"),
            Gloss(word: "sol", meaning: "sun")
        ]
    )
}
