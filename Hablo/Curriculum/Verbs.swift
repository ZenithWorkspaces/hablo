import Foundation

enum VerbCurriculum {
    struct Row {
        let infinitive: String
        let gloss: String
        let person: String
        let tense: String
        let answer: String
        let note: String
    }

    static func patterns() -> [LearningPattern] {
        [
            present(),
            nearFuture(),
            imperfect(),
            preterite(),
            irregularPreterite(),
            gGroup(),
            stemChanges(),
            serEstar(),
            gustar()
        ]
    }

    private static func present() -> LearningPattern {
        let hint = "Present endings. -ar: o, as, a, amos, an. -er: o, es, e, emos, en. -ir: o, es, e, imos, en. Ustedes uses the last one."
        let rows = interleave([
            forms("hablar", "to speak", "presente", ["hablo", "hablas", "habla", "hablamos", "hablan"], "Regular -ar."),
            forms("comer", "to eat", "presente", ["como", "comes", "come", "comemos", "comen"], "Regular -er."),
            forms("vivir", "to live", "presente", ["vivo", "vives", "vive", "vivimos", "viven"], "Regular -ir. Ustedes viven, with -en, like -er.")
        ])
        return pattern(
            id: "present",
            title: "Present tense",
            family: "Present tense",
            summary: "Three regular endings cover most present-tense verbs. Learn the columns, not each verb alone. Ustedes shares the él/ella ending's family: hablan, comen, viven.",
            order: 100,
            hint: hint,
            rows: rows,
            focus: [
                focus(
                    id: "present-terminar",
                    patternID: "present",
                    keywords: ["construct", "repair", "build", "maintenance"],
                    prompt: "usted · presente · terminar\nThe contractor finishes on Friday.",
                    hint: hint,
                    answers: ["termina"],
                    distractors: ["termino", "terminan", "terminas"],
                    explanation: "Usted uses the same present ending as él and ella. terminar → termina. For a polite question about timing, people often say ¿Cuándo puede terminar?"
                ),
                focus(
                    id: "present-everyday",
                    patternID: "present",
                    keywords: ["everyday", "daily"],
                    prompt: "tú · presente · hablar\nYou speak with a friend.",
                    hint: hint,
                    answers: ["hablas"],
                    distractors: ["hablo", "habla", "hablan"],
                    explanation: "tú + -ar → -as. hablas."
                )
            ]
        )
    }

    private static func nearFuture() -> LearningPattern {
        let hint = "ir a + infinitive. Only ir changes. The main verb stays whole: voy a comer, van a terminar."
        let rows: [Row] = [
            Row(infinitive: "comer", gloss: "I am going to eat", person: "yo", tense: "futuro cercano", answer: "voy a comer", note: "voy a + infinitive. The a is required."),
            Row(infinitive: "terminar", gloss: "you (tú) are going to finish", person: "tú", tense: "futuro cercano", answer: "vas a terminar", note: "vas a terminar."),
            Row(infinitive: "salir", gloss: "you (usted) are going to leave", person: "usted", tense: "futuro cercano", answer: "va a salir", note: "usted uses va, the same form as él and ella."),
            Row(infinitive: "hablar", gloss: "we are going to speak", person: "nosotros", tense: "futuro cercano", answer: "vamos a hablar", note: "vamos a hablar."),
            Row(infinitive: "llegar", gloss: "you all are going to arrive", person: "ustedes", tense: "futuro cercano", answer: "van a llegar", note: "ustedes → van a + infinitive."),
            Row(infinitive: "pedir la cuenta", gloss: "I am going to ask for the check", person: "yo", tense: "futuro cercano", answer: "voy a pedir la cuenta", note: "The second verb stays in the infinitive: pedir."),
            Row(infinitive: "llamar", gloss: "she is going to call", person: "ella", tense: "futuro cercano", answer: "va a llamar", note: "va a llamar.")
        ]
        return pattern(
            id: "near-future",
            title: "ir a + infinitive",
            family: "Past and future",
            summary: "The near future is ir in the present plus a, plus the infinitive. You do not conjugate the second verb. voy a terminar, not voy terminar and not voy a termino.",
            order: 110,
            hint: hint,
            rows: rows,
            focus: [
                focus(
                    id: "near-future-finish",
                    patternID: "near-future",
                    keywords: ["construct", "repair", "build", "maintenance"],
                    prompt: "The contractor, speaking for himself.\n\nyo · futuro cercano · terminar el viernes",
                    hint: hint,
                    answers: ["voy a terminar el viernes", "voy a terminar"],
                    distractors: ["voy terminar el viernes", "voy a termino", "terminé el viernes"],
                    explanation: "Voy a terminar el viernes. ir a + infinitive. The a stays."
                ),
                focus(
                    id: "near-future-restaurant",
                    patternID: "near-future",
                    keywords: ["restaurant", "comida", "cena"],
                    prompt: "At the table.\n\nyo · futuro cercano · pedir la cuenta",
                    hint: hint,
                    answers: ["voy a pedir la cuenta"],
                    distractors: ["voy pedir la cuenta", "pido la cuenta mañana", "voy a pido la cuenta"],
                    explanation: "Voy a pedir la cuenta. pedir stays in the infinitive."
                )
            ]
        )
    }

    private static func imperfect() -> LearningPattern {
        let hint = "Imperfect is the ongoing or background past. -ar uses -aba. -er and -ir use -ía. Ustedes: hablaban, comían, vivían."
        let rows = interleave([
            forms("hablar", "to speak, background past", "imperfecto", ["hablaba", "hablabas", "hablaba", "hablábamos", "hablaban"], "Regular imperfect -ar: -aba, -abas, -aba, -ábamos, -aban."),
            forms("comer", "to eat, background past", "imperfecto", ["comía", "comías", "comía", "comíamos", "comían"], "Regular imperfect -er/-ir: -ía, -ías, -ía, -íamos, -ían.")
        ])
        return pattern(
            id: "imperfect",
            title: "Imperfect",
            family: "Past and future",
            summary: "The imperfect is for what used to happen, or what was going on. Two endings do the work: -aba for -ar, -ía for -er and -ir. hablaba, comía, vivía.",
            order: 120,
            hint: hint,
            rows: rows,
            focus: [
                focus(
                    id: "imperfect-wall",
                    patternID: "imperfect",
                    keywords: ["construct", "repair", "build", "maintenance"],
                    prompt: "Background, before the repair.\n\nLa pared ___ mojada. (estar, imperfecto)",
                    hint: hint,
                    answers: ["estaba"],
                    distractors: ["estuvo", "está", "era"],
                    explanation: "La pared estaba mojada. A state in the background uses the imperfect: estaba."
                ),
                focus(
                    id: "imperfect-weather",
                    patternID: "imperfect",
                    keywords: ["weather", "clima"],
                    prompt: "What the day was like.\n\n___ nublado. (estar, imperfecto)",
                    hint: hint,
                    answers: ["estaba"],
                    distractors: ["estuvo", "era", "hacía nublado"],
                    explanation: "Estaba nublado. Weather as a background scene often uses estaba."
                )
            ]
        )
    }

    private static func preterite() -> LearningPattern {
        let hint = "Preterite is a completed past. -ar: é, aste, ó, amos, aron. -er/-ir: í, iste, ió, imos, ieron. Ustedes: hablaron, comieron, vivieron."
        let rows = interleave([
            forms("hablar", "spoke, completed", "pretérito", ["hablé", "hablaste", "habló", "hablamos", "hablaron"], "Preterite -ar. Nosotros hablamos looks like the present. The moment in the sentence tells them apart."),
            forms("comer", "ate, completed", "pretérito", ["comí", "comiste", "comió", "comimos", "comieron"], "Preterite -er."),
            forms("vivir", "lived, completed", "pretérito", ["viví", "viviste", "vivió", "vivimos", "vivieron"], "Preterite -ir uses the same endings as -er.")
        ])
        return pattern(
            id: "preterite",
            title: "Preterite",
            family: "Past and future",
            summary: "The preterite is a finished event. Regular -ar endings are é, aste, ó, amos, aron. Regular -er and -ir share í, iste, ió, imos, ieron.",
            order: 130,
            hint: hint,
            rows: rows,
            focus: [
                focus(
                    id: "preterite-finish",
                    patternID: "preterite",
                    keywords: ["construct", "repair", "build", "maintenance"],
                    prompt: "él · pretérito · terminar\nThe contractor finished.",
                    hint: hint,
                    answers: ["terminó"],
                    distractors: ["terminaba", "termina", "terminaron"],
                    explanation: "terminó. Completed, one person. Ustedes would be terminaron."
                ),
                focus(
                    id: "preterite-restaurant",
                    patternID: "preterite",
                    keywords: ["restaurant", "comida", "cena"],
                    prompt: "nosotros · pretérito · pedir\nWe ordered. pedir → pedimos in the preterite for nosotros.",
                    hint: hint,
                    answers: ["pedimos"],
                    distractors: ["pedí", "pidieron", "pedíamos"],
                    explanation: "pedimos. For nosotros, pedir keeps ped- in this form."
                )
            ]
        )
    }

    private static func irregularPreterite() -> LearningPattern {
        let hint = "A closed set, not a rule you can stretch. Group them: tuve/estuve, fui, hice/dijo."
        let rows: [Row] = [
            Row(infinitive: "tener", gloss: "I had", person: "yo", tense: "pretérito", answer: "tuve", note: "tener → tuve. The whole stem changes."),
            Row(infinitive: "tener", gloss: "you (tú) had", person: "tú", tense: "pretérito", answer: "tuviste", note: "tuviste."),
            Row(infinitive: "tener", gloss: "you all had", person: "ustedes", tense: "pretérito", answer: "tuvieron", note: "ustedes tuvieron."),
            Row(infinitive: "estar", gloss: "I was (located or in a state, completed)", person: "yo", tense: "pretérito", answer: "estuve", note: "estar lines up with tener: estuve, like tuve."),
            Row(infinitive: "estar", gloss: "you all were", person: "ustedes", tense: "pretérito", answer: "estuvieron", note: "estuvieron."),
            Row(infinitive: "ir", gloss: "I went", person: "yo", tense: "pretérito", answer: "fui", note: "ir and ser share this preterite: fui, fuiste, fue, fuimos, fueron."),
            Row(infinitive: "ir", gloss: "you all went", person: "ustedes", tense: "pretérito", answer: "fueron", note: "ustedes fueron."),
            Row(infinitive: "hacer", gloss: "I did or made", person: "yo", tense: "pretérito", answer: "hice", note: "hacer → hice. The c is only in yo."),
            Row(infinitive: "hacer", gloss: "he did or made", person: "él", tense: "pretérito", answer: "hizo", note: "hizo, with a z. Not hació."),
            Row(infinitive: "hacer", gloss: "you all did", person: "ustedes", tense: "pretérito", answer: "hicieron", note: "hicieron."),
            Row(infinitive: "decir", gloss: "I said", person: "yo", tense: "pretérito", answer: "dije", note: "decir joins hacer's family in spirit: dije, dijiste, dijo, dijimos, dijeron."),
            Row(infinitive: "decir", gloss: "you all said", person: "ustedes", tense: "pretérito", answer: "dijeron", note: "dijeron. No i before the ending.")
        ]
        return pattern(
            id: "irregular-preterite",
            title: "Irregular preterite",
            family: "Irregular families",
            summary: "Some of the most common past forms do not use the regular endings. They travel in families: tuve and estuve, fui and fue, hice and hizo, dije and dijo. Memorize the family, not fifty separate verbs.",
            order: 140,
            hint: hint,
            rows: rows,
            focus: [
                focus(
                    id: "irregular-weather",
                    patternID: "irregular-preterite",
                    keywords: ["weather", "clima"],
                    prompt: "Ayer ___ frío. (hacer, pretérito, él)",
                    hint: hint,
                    answers: ["hizo"],
                    distractors: ["hacía", "hice", "hació"],
                    explanation: "Ayer hizo frío. Weather in the completed past uses hizo frío or hizo calor."
                )
            ]
        )
    }

    private static func gGroup() -> LearningPattern {
        let hint = "In the present, yo adds a g. The other persons do not use that g. tengo / tienes, salgo / sales, hago / haces."
        let rows: [Row] = [
            Row(infinitive: "tener", gloss: "I have", person: "yo", tense: "presente", answer: "tengo", note: "tener → tengo. The g is the family marker."),
            Row(infinitive: "tener", gloss: "you (tú) have", person: "tú", tense: "presente", answer: "tienes", note: "tú does not take the g. tienes. It is also a stem change."),
            Row(infinitive: "venir", gloss: "I come", person: "yo", tense: "presente", answer: "vengo", note: "venir → vengo."),
            Row(infinitive: "venir", gloss: "you (tú) come", person: "tú", tense: "presente", answer: "vienes", note: "vienes, no g."),
            Row(infinitive: "poner", gloss: "I put", person: "yo", tense: "presente", answer: "pongo", note: "poner → pongo."),
            Row(infinitive: "poner", gloss: "you (ustedes) put", person: "ustedes", tense: "presente", answer: "ponen", note: "ponen. The g is only in yo."),
            Row(infinitive: "salir", gloss: "I leave", person: "yo", tense: "presente", answer: "salgo", note: "salir → salgo."),
            Row(infinitive: "salir", gloss: "you (tú) leave", person: "tú", tense: "presente", answer: "sales", note: "sales."),
            Row(infinitive: "hacer", gloss: "I do or make", person: "yo", tense: "presente", answer: "hago", note: "hacer → hago."),
            Row(infinitive: "hacer", gloss: "you (tú) do", person: "tú", tense: "presente", answer: "haces", note: "haces."),
            Row(infinitive: "decir", gloss: "I say", person: "yo", tense: "presente", answer: "digo", note: "decir → digo."),
            Row(infinitive: "traer", gloss: "I bring", person: "yo", tense: "presente", answer: "traigo", note: "traer → traigo. An i plus the g.")
        ]
        return pattern(
            id: "g-group",
            title: "The -g- group",
            family: "Irregular families",
            summary: "tener, venir, poner, salir, hacer, decir, and traer add a g in the yo present: tengo, vengo, pongo, salgo, hago, digo, traigo. Everyone else follows the normal present, sometimes with a stem change.",
            order: 150,
            hint: hint,
            rows: rows,
            focus: [
                focus(
                    id: "g-group-everyday",
                    patternID: "g-group",
                    keywords: ["everyday", "daily"],
                    prompt: "yo · presente · tener\nI have time this morning.",
                    hint: hint,
                    answers: ["tengo"],
                    distractors: ["teno", "tiene", "tienes"],
                    explanation: "tengo. Yo tengo tiempo."
                )
            ]
        )
    }

    private static func stemChanges() -> LearningPattern {
        let hint = "The vowel changes in the boot: yo, tú, él/usted, ustedes. Nosotros and the infinitive stem stay. e→ie, o→ue, or e→i."
        let rows: [Row] = [
            Row(infinitive: "querer", gloss: "I want. e → ie", person: "yo", tense: "presente", answer: "quiero", note: "querer → quiero."),
            Row(infinitive: "querer", gloss: "you (tú) want", person: "tú", tense: "presente", answer: "quieres", note: "quieres."),
            Row(infinitive: "querer", gloss: "we want. No stem change.", person: "nosotros", tense: "presente", answer: "queremos", note: "nosotros keeps the e: queremos."),
            Row(infinitive: "querer", gloss: "you all want", person: "ustedes", tense: "presente", answer: "quieren", note: "quieren. Ustedes is inside the boot."),
            Row(infinitive: "pensar", gloss: "I think. e → ie", person: "yo", tense: "presente", answer: "pienso", note: "pensar → pienso."),
            Row(infinitive: "poder", gloss: "I can. o → ue", person: "yo", tense: "presente", answer: "puedo", note: "poder → puedo."),
            Row(infinitive: "poder", gloss: "you (usted) can", person: "usted", tense: "presente", answer: "puede", note: "puede. This is the polite singular."),
            Row(infinitive: "poder", gloss: "we can. No stem change.", person: "nosotros", tense: "presente", answer: "podemos", note: "podemos. The o stays."),
            Row(infinitive: "poder", gloss: "you all can", person: "ustedes", tense: "presente", answer: "pueden", note: "pueden."),
            Row(infinitive: "dormir", gloss: "I sleep. o → ue", person: "yo", tense: "presente", answer: "duermo", note: "dormir → duermo."),
            Row(infinitive: "volver", gloss: "you (tú) return. o → ue", person: "tú", tense: "presente", answer: "vuelves", note: "volver → vuelves."),
            Row(infinitive: "pedir", gloss: "I ask for. e → i", person: "yo", tense: "presente", answer: "pido", note: "pedir → pido. The e becomes i, not ie."),
            Row(infinitive: "pedir", gloss: "you (tú) ask for", person: "tú", tense: "presente", answer: "pides", note: "pides."),
            Row(infinitive: "pedir", gloss: "we ask for. No stem change.", person: "nosotros", tense: "presente", answer: "pedimos", note: "pedimos. Nosotros does not change."),
            Row(infinitive: "servir", gloss: "you all serve. e → i", person: "ustedes", tense: "presente", answer: "sirven", note: "servir → sirven.")
        ]
        return pattern(
            id: "stem-changes",
            title: "Stem changes",
            family: "Irregular families",
            summary: "Three boots: e→ie (querer, pensar), o→ue (poder, dormir, volver), e→i (pedir, servir). The change hits yo, tú, él, ella, usted, and ustedes. Nosotros keeps the original vowel.",
            order: 160,
            hint: hint,
            rows: rows,
            focus: [
                focus(
                    id: "stem-puede",
                    patternID: "stem-changes",
                    keywords: ["construct", "repair", "build", "maintenance"],
                    prompt: "A polite question for the contractor.\n\n¿Cuándo ___ terminar? (poder, usted)",
                    hint: hint,
                    answers: ["puede"],
                    distractors: ["puedo", "podemos", "podrá"],
                    explanation: "¿Cuándo puede terminar? poder → puede for usted. terminar stays in the infinitive after puede."
                ),
                focus(
                    id: "stem-restaurant",
                    patternID: "stem-changes",
                    keywords: ["restaurant", "comida", "cena"],
                    prompt: "yo · presente · querer\nI want the soup.",
                    hint: hint,
                    answers: ["quiero"],
                    distractors: ["quero", "quiere", "queremos"],
                    explanation: "quiero. Quiero la sopa."
                ),
                focus(
                    id: "stem-weather",
                    patternID: "stem-changes",
                    keywords: ["weather", "clima"],
                    prompt: "tú · presente · poder\nCan you go out in this rain?",
                    hint: hint,
                    answers: ["puedes"],
                    distractors: ["puedo", "puede", "poder"],
                    explanation: "puedes. ¿Puedes salir con esta lluvia?"
                )
            ]
        )
    }

    private static func serEstar() -> LearningPattern {
        let hint = "ser is what something is. estar is how or where it is right now. Soy de aquí. Estoy en casa. Está mojado."
        let rows: [Row] = [
            Row(infinitive: "ser", gloss: "I am (identity)", person: "yo", tense: "presente", answer: "soy", note: "soy, eres, es, somos, son."),
            Row(infinitive: "ser", gloss: "you (tú) are (identity)", person: "tú", tense: "presente", answer: "eres", note: "eres."),
            Row(infinitive: "ser", gloss: "you all are (identity)", person: "ustedes", tense: "presente", answer: "son", note: "ustedes son."),
            Row(infinitive: "estar", gloss: "I am (state or place)", person: "yo", tense: "presente", answer: "estoy", note: "estoy, estás, está, estamos, están."),
            Row(infinitive: "estar", gloss: "you (tú) are (state)", person: "tú", tense: "presente", answer: "estás", note: "estás. How are you: ¿Cómo estás?"),
            Row(infinitive: "estar", gloss: "you all are (place or state)", person: "ustedes", tense: "presente", answer: "están", note: "están."),
            Row(infinitive: "ser", gloss: "origin: I am from Mexico", person: "yo", tense: "origen", answer: "soy", note: "Origin uses ser. Soy de México."),
            Row(infinitive: "estar", gloss: "location: I am at home", person: "yo", tense: "lugar", answer: "estoy", note: "Location uses estar. Estoy en casa."),
            Row(infinitive: "estar", gloss: "the wall is wet", person: "la pared", tense: "estado", answer: "está", note: "A condition uses estar. La pared está mojada."),
            Row(infinitive: "ser", gloss: "the contractor is punctual, as a trait", person: "el contratista", tense: "rasgo", answer: "es", note: "A lasting trait uses ser. El contratista es puntual.")
        ]
        return pattern(
            id: "ser-estar",
            title: "Ser and estar",
            family: "How sentences work",
            summary: "ser is identity, origin, and lasting traits. estar is location, mood, and conditions. Soy Alex. Estoy cansado. La pared está mojada. El café es bueno.",
            order: 170,
            hint: hint,
            rows: rows,
            focus: [
                focus(
                    id: "ser-estar-wall",
                    patternID: "ser-estar",
                    keywords: ["construct", "repair", "build", "maintenance"],
                    prompt: "The floor is wet right now.\n\nEl piso ___ mojado.",
                    hint: hint,
                    answers: ["está"],
                    distractors: ["es", "están", "soy"],
                    explanation: "El piso está mojado. Wet right now is a condition, so estar."
                ),
                focus(
                    id: "ser-estar-weather",
                    patternID: "ser-estar",
                    keywords: ["weather", "clima"],
                    prompt: "It is cloudy right now.\n\n___ nublado.",
                    hint: hint,
                    answers: ["está"],
                    distractors: ["es", "soy", "son"],
                    explanation: "Está nublado. The sky's current condition uses estar."
                )
            ]
        )
    }

    private static func gustar() -> LearningPattern {
        let hint = "With gustar, the thing is the subject. Me gusta el café. Me gustan los tacos. Plural thing, plural verb."
        let rows: [Row] = [
            Row(infinitive: "gustar", gloss: "I like the coffee", person: "yo", tense: "presente", answer: "me gusta el café", note: "One thing: gusta. Me gusta el café."),
            Row(infinitive: "gustar", gloss: "I like the beans", person: "yo", tense: "presente", answer: "me gustan los frijoles", note: "Plural thing: gustan. Me gustan los frijoles."),
            Row(infinitive: "gustar", gloss: "you (tú) like the soup", person: "tú", tense: "presente", answer: "te gusta la sopa", note: "te gusta la sopa."),
            Row(infinitive: "gustar", gloss: "you all like the plan", person: "ustedes", tense: "presente", answer: "les gusta el plan", note: "ustedes → les. Les gusta el plan."),
            Row(infinitive: "gustar", gloss: "we like to talk", person: "nosotros", tense: "presente", answer: "nos gusta hablar", note: "An infinitive counts as singular. Nos gusta hablar.")
        ]
        return pattern(
            id: "gustar",
            title: "Gustar",
            family: "How sentences work",
            summary: "gustar means something is pleasing to someone. The food or activity is the subject. Me gusta el café. Me gustan los frijoles. A ustedes les gusta el lugar.",
            order: 180,
            hint: hint,
            rows: rows,
            focus: [
                focus(
                    id: "gustar-restaurant",
                    patternID: "gustar",
                    keywords: ["restaurant", "comida", "cena"],
                    prompt: "You like the soup.\n\n___ gusta la sopa. (tú)",
                    hint: hint,
                    answers: ["te"],
                    distractors: ["me", "les", "nos"],
                    explanation: "Te gusta la sopa. tú takes te."
                ),
                focus(
                    id: "gustar-everyday",
                    patternID: "gustar",
                    keywords: ["everyday", "daily"],
                    prompt: "I like coffee in the morning.\n\nMe ___ el café.",
                    hint: hint,
                    answers: ["gusta"],
                    distractors: ["gustan", "gusto", "gustas"],
                    explanation: "Me gusta el café. One thing, so gusta."
                )
            ]
        )
    }

    private static let persons = ["yo", "tú", "él/usted", "nosotros", "ustedes"]

    private static func forms(_ infinitive: String, _ gloss: String, _ tense: String, _ answers: [String], _ note: String) -> [Row] {
        zip(persons, answers).map { person, answer in
            Row(infinitive: infinitive, gloss: gloss, person: person, tense: tense, answer: answer, note: note)
        }
    }

    /// Round-robin so the first cards of a session show the system, not one verb ten times.
    private static func interleave(_ groups: [[Row]]) -> [Row] {
        let longest = groups.map(\.count).max() ?? 0
        var rows: [Row] = []
        for index in 0..<longest {
            for group in groups where index < group.count {
                rows.append(group[index])
            }
        }
        return rows
    }

    private static func pattern(
        id: String,
        title: String,
        family: String,
        summary: String,
        order: Int,
        hint: String,
        rows: [Row],
        focus: [FocusCard]
    ) -> LearningPattern {
        let answers = rows.map(\.answer)
        let exercises = rows.enumerated().map { index, row in
            Exercise(
                id: "\(id)-\(index)-\(AnswerCheck.normalize(row.answer))",
                kind: .pattern(id),
                prompt: "\(row.person) · \(row.tense) · \(row.infinitive)\n\(row.gloss)",
                hint: hint,
                answers: [row.answer],
                choices: ChoiceBuilder.make(answer: row.answer, distractors: answers, seed: "\(id)-\(index)"),
                explanation: row.note,
                prefersTyping: index % 2 == 1
            )
        }
        return LearningPattern(
            id: id,
            title: title,
            family: family,
            summary: summary,
            order: order,
            exercises: exercises,
            focusCards: focus
        )
    }

    private static func focus(
        id: String,
        patternID: String,
        keywords: [String],
        prompt: String,
        hint: String,
        answers: [String],
        distractors: [String],
        explanation: String
    ) -> FocusCard {
        FocusCard(
            keywords: keywords,
            exercise: Exercise(
                id: id,
                kind: .pattern(patternID),
                prompt: prompt,
                hint: hint,
                answers: answers,
                choices: ChoiceBuilder.make(answer: answers[0], distractors: distractors, seed: id),
                explanation: explanation,
                prefersTyping: true
            )
        )
    }
}
