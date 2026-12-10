import Foundation

enum OfflineTutor {
    static func reply(history: [ChatLine], userText: String, context: LearnerContext, help: TutorHelp? = nil) -> TutorTurn {
        if let help {
            return HelpLadder.reply(step: help.step, lastSay: help.lastSay, chunk: help.chunk)
        }
        let trimmed = userText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let command = HelpCommandDetector.detect(trimmed) {
            let last = history.last(where: { $0.role == "tutor" })?.text ?? ""
            let step = command == .slower || command == .again ? 1 : 2
            return HelpLadder.reply(step: step, lastSay: last)
        }
        if trimmed.isEmpty {
            return TutorTurn(say: greeting(context), correction: nil, practicedPatternIDs: [])
        }
        if wantsStory(trimmed) {
            return storyTurn(context)
        }
        if let recast = missingIrA(in: trimmed) {
            return TutorTurn(
                say: "\(sentence(recast)). \(followUp(context))",
                correction: "Casi: se dice «\(recast)». El futuro cercano es ir a + infinitivo.",
                practicedPatternIDs: ["near-future"]
            )
        }
        if let swap = serEstarSwap(in: trimmed) {
            return TutorTurn(
                say: "\(sentence(swap.say)). \(followUp(context))",
                correction: swap.correction,
                practicedPatternIDs: ["ser-estar"]
            )
        }
        if looksEnglish(trimmed) {
            return TutorTurn(
                say: englishBridge(trimmed, context: context),
                correction: nil,
                practicedPatternIDs: []
            )
        }
        let nudgeID = context.shakyPatternIDs.first
        var say = "Sí. \(echo(trimmed)) \(followUp(context))"
        if let nudgeID, let nudge = nudge(for: nudgeID) {
            say += " " + nudge
        }
        return TutorTurn(
            say: say.replacingOccurrences(of: "  ", with: " "),
            correction: nil,
            practicedPatternIDs: nudgeID.map { [$0] } ?? []
        )
    }

    static func greeting(_ context: LearnerContext) -> String {
        "Hola, \(context.name). \(followUp(context))"
    }

    static func followUp(_ context: LearnerContext) -> String {
        let simple = LearnerLevel.resolve(context.level).rank <= 1
        let folded = AnswerCheck.normalize(context.focusTopic)
        if folded.contains("construct") || folded.contains("repair") || folded.contains("build") || folded.contains("maintenance") {
            return simple ? "¿Hay una gotera?" : "¿Hay algo en la casa que arreglar, como una gotera, una pared o el piso?"
        }
        if folded.contains("weather") || folded.contains("clima") {
            return simple ? "¿Hace sol hoy?" : "¿Qué tiempo hace hoy donde estás?"
        }
        if folded.contains("restaurant") || folded.contains("comida") || folded.contains("cena") {
            return simple ? "¿Quieres café?" : "Si estás en un restaurante, ¿qué pides de tomar?"
        }
        if folded.contains("everyday") || folded.contains("daily") || folded.isEmpty {
            return simple ? "¿Qué haces hoy?" : "¿Qué haces hoy, en una frase?"
        }
        return simple ? "Hablamos de \(context.focusTopic)." : "Podemos hablar de \(context.focusTopic). ¿Qué quieres decir sobre eso?"
    }

    private static func wantsStory(_ text: String) -> Bool {
        let folded = AnswerCheck.normalize(text)
        return folded.contains("historia") || folded.contains("cuentame") || folded.contains("story")
    }

    private static func storyTurn(_ context: LearnerContext) -> TutorTurn {
        let level = LearnerLevel.resolve(context.level)
        let story = SampleStories.matching(focus: context.focusTopic, level: level).first ?? SampleStories.casa
        let snippet = story.segments.prefix(2).map(\.text).joined(separator: " ")
        let question = story.segments.compactMap(\.question).first?.prompt ?? "¿Qué pasó?"
        return TutorTurn(
            say: "\(snippet) \(question)",
            correction: nil,
            practicedPatternIDs: story.patternIDs
        )
    }

    private static func missingIrA(in text: String) -> String? {
        let pattern = #"\b(voy|vas|va|vamos|van)\s+(?!a\b)([A-Za-zÁÉÍÓÚÜÑáéíóúüñ]+)\b"#
        guard let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = expression.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges >= 3,
              let helperRange = Range(match.range(at: 1), in: text),
              let verbRange = Range(match.range(at: 2), in: text) else { return nil }
        let verb = text[verbRange].lowercased()
        guard verb.hasSuffix("ar") || verb.hasSuffix("er") || verb.hasSuffix("ir") else { return nil }
        let helper = text[helperRange].lowercased()
        return "\(helper) a \(verb)"
    }

    private static func serEstarSwap(in text: String) -> (say: String, correction: String)? {
        let folded = AnswerCheck.normalize(text)
        let states = ["cansado", "cansada", "mojado", "mojada", "ocupado", "lista", "listo"]
        if folded.contains("soy") {
            for state in states where folded.contains(state) {
                let say = text.replacingOccurrences(of: "soy", with: "estoy", options: .caseInsensitive)
                return (say, "Casi: para un estado de ahora se usa estar. «Estoy \(state)», no soy.")
            }
        }
        if folded.hasPrefix("estoy de ") || folded.contains(" estoy de ") {
            let say = text.replacingOccurrences(of: "estoy", with: "soy", options: .caseInsensitive)
            return (say, "Casi: el origen usa ser. «Soy de…», no estoy de…")
        }
        return nil
    }

    private static func looksEnglish(_ text: String) -> Bool {
        let tokens = AnswerCheck.normalize(text).split(separator: " ").map(String.init)
        guard !tokens.isEmpty else { return false }
        let english: Set<String> = ["the", "what", "how", "does", "this", "want", "please", "hello", "can", "you", "say", "my", "is", "are", "where", "when", "finish", "leak", "wall", "floor"]
        let hits = tokens.filter { english.contains($0) }.count
        let spanishMarkers = tokens.filter { ["el", "la", "que", "hola", "hoy", "estoy", "soy", "voy"].contains($0) }.count
        if spanishMarkers > hits { return false }
        return hits >= 2 || (hits >= 1 && tokens.count <= 5 && spanishMarkers == 0)
    }

    private static func englishBridge(_ text: String, context: LearnerContext) -> String {
        let folded = AnswerCheck.normalize(text)
        if folded.contains("leak") {
            return "Se dice «la gotera» si viene del techo, y «la fuga» si es una tubería. ¿Puedes usarla en una frase?"
        }
        if folded.contains("finish") || folded.contains("contractor") {
            return "Puedes preguntar: «¿Cuándo puede terminar?». ¿Lo intentas?"
        }
        if folded.contains("hello") {
            return "Hola. Se dice «hola». \(followUp(context))"
        }
        return "Podemos decirlo en español. Una frase corta está bien. \(followUp(context))"
    }

    private static func nudge(for patternID: String) -> String? {
        switch patternID {
        case "present": return "Si puedes, responde en presente."
        case "near-future": return "¿Qué vas a hacer después?"
        case "imperfect": return "¿Cómo era ese lugar antes?"
        case "preterite": return "¿Qué hiciste ayer?"
        case "irregular-preterite": return "Prueba con fui, tuve o hice."
        case "g-group": return "Puedes usar tengo, salgo o hago."
        case "stem-changes": return "¿Puedes o quieres hacer algo hoy?"
        case "ser-estar": return "¿Cómo estás, y dónde estás?"
        case "gustar": return "¿Qué te gusta comer?"
        case "cognate-tion": return "Di una palabra en inglés con -tion y pásala al español."
        default: return nil
        }
    }

    private static func echo(_ text: String) -> String {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.count > 180 { return "Te sigo." }
        return "«\(cleaned)»"
    }

    private static func sentence(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }
}
