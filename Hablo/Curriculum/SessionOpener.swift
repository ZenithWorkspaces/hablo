import Foundation

struct SessionBrief: Equatable {
    var topic: String
    var say: String
    var speech: [SpeechBit]
}

enum SessionOpener {
    static func tutor(states: [ReviewState], context: LearnerContext, now: Date = Date()) -> SessionBrief {
        let pattern = nextPattern(states: states, now: now)
        let say = "Today we're learning \(context.focusTopic), using \(pattern.title)."
        return SessionBrief(
            topic: pattern.title,
            say: say,
            speech: [SpeechBit(text: say, language: "en")]
        )
    }

    static func cards(states: [ReviewState], context: LearnerContext, pack: VocabPack?, now: Date = Date()) -> SessionBrief {
        if let pack {
            let say = "Today we're learning \(pack.title)."
            return SessionBrief(topic: pack.title, say: say, speech: [SpeechBit(text: say, language: "en")])
        }
        return tutor(states: states, context: context, now: now)
    }

    static func listen(_ story: Story) -> SessionBrief {
        let help = "Say no entiendo or English any time and I'll help."
        return SessionBrief(
            topic: story.title,
            say: "\(story.title). \(story.summary) \(help)",
            speech: [
                SpeechBit(text: story.title + ".", language: "es"),
                SpeechBit(text: story.summary + " " + help, language: "en")
            ]
        )
    }

    static func talk(_ context: LearnerContext) -> SessionBrief {
        let prompt = OfflineTutor.followUp(context)
        let help = "Say no entiendo or English any time and I'll help."
        return SessionBrief(
            topic: context.focusTopic,
            say: "Today we'll talk about \(context.focusTopic). \(help) \(prompt)",
            speech: [
                SpeechBit(text: "Today we'll talk about \(context.focusTopic). \(help)", language: "en"),
                SpeechBit(text: prompt, language: "es")
            ]
        )
    }

    static func nextPattern(states: [ReviewState], now: Date = Date()) -> LearningPattern {
        SessionPlanner.nextStates(states, now: now, limit: 1).first
            .flatMap { Curriculum.pattern(id: $0.patternID) }
            ?? Curriculum.patterns[0]
    }
}

enum PreparedSpeech {
    private static var clips: [String: Data] = [:]

    static func store(text: String, speed: Float, data: Data) {
        guard !data.isEmpty else { return }
        clips[key(text, speed: speed)] = data
    }

    static func clip(for text: String, speed: Float) -> Data? {
        clips[key(text, speed: speed)]
    }

    private static func key(_ text: String, speed: Float) -> String {
        let scaled = Int((speed * 100).rounded())
        return "\(text)\n@\(scaled)"
    }
}
