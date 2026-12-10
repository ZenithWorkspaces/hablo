import Foundation

struct TutorOutcome {
    var turn: TutorTurn
    var usedOffline: Bool
}

enum TutorRouter {
    static func reply(history: [ChatLine], userText: String, context: LearnerContext, help: TutorHelp? = nil) async -> TutorOutcome {
        if AppSettings.hasWorker {
            do {
                let turn = try await ProxyTutor.reply(history: history, userText: userText, context: context, help: help)
                if LanguageRules.violations(in: turn.say).isEmpty {
                    return TutorOutcome(turn: turn, usedOffline: false)
                }
            } catch {
                // Fall through to the on-device tutor.
            }
        }
        return TutorOutcome(
            turn: OfflineTutor.reply(history: history, userText: userText, context: context, help: help),
            usedOffline: AppSettings.hasWorker
        )
    }

    static func story(context: LearnerContext) async -> (story: Story, usedOffline: Bool) {
        let level = LearnerLevel.resolve(context.level)
        let fallback = SampleStories.matching(focus: context.focusTopic, level: level).first ?? SampleStories.casa
        guard AppSettings.hasWorker else { return (fallback, false) }
        do {
            let story = try await ProxyTutor.story(context: context)
            if StoryValidator.isValid(story) {
                return (story, false)
            }
        } catch {
            // Bundled story below.
        }
        return (fallback, true)
    }

    static func transcribe(wav: Data, prompt: String) async -> String? {
        guard AppSettings.hasWorker, wav.count > 44 else { return nil }
        return try? await ProxyTutor.transcribe(wav: wav, prompt: prompt)
    }

    static func audio(for text: String, speed: Float = 1) async -> Data? {
        guard AppSettings.hasWorker else { return nil }
        return try? await ProxyTutor.speech(text: text, speed: SpeechPace.elevenSpeed(speed))
    }

    static func placement(context: LearnerContext) async -> (items: [PlacementItem], usedOffline: Bool) {
        let fallback = PlacementBank.items
        guard AppSettings.hasWorker else { return (fallback, false) }
        do {
            let items = try await ProxyTutor.placement(context: context)
            if PlacementValidator.isValid(items) {
                return (items, false)
            }
        } catch {
            // On-device bank below.
        }
        return (fallback, true)
    }

    static func lessonPlan(states: [ReviewState], context: LearnerContext) async -> (plan: LessonPlan, usedOffline: Bool) {
        let fallback = OfflineLesson.plan(states: states, context: context)
        guard AppSettings.hasWorker else { return (fallback, false) }
        do {
            let plan = LessonDedup.apply(try await ProxyTutor.lessonPlan(context: context))
            if LessonValidator.isValid(plan) {
                return (plan, false)
            }
        } catch {
            // Scripted lesson below.
        }
        return (fallback, true)
    }

    static func lessonFeedback(step: LessonStep, transcript: String, alternatives: [String] = [], attempt: Int, context: LearnerContext) async -> (turn: LessonTurn, usedOffline: Bool) {
        let fallback = OfflineLesson.feedback(step: step, transcript: transcript, attempt: attempt)
        guard AppSettings.hasWorker else { return (fallback, false) }
        do {
            let turn = try await ProxyTutor.lessonFeedback(
                step: step,
                transcript: transcript,
                alternatives: alternatives,
                attempt: attempt,
                context: context
            )
            if LanguageRules.violations(in: turn.say).isEmpty, !turn.say.isEmpty {
                return (turn, false)
            }
        } catch {
            // Scripted feedback below.
        }
        return (fallback, true)
    }

    static func lessonAside(step: LessonStep, transcript: String, kind: LessonAside, context: LearnerContext) async -> (turn: LessonTurn, usedOffline: Bool) {
        let fallback = OfflineLesson.aside(kind: kind, step: step, transcript: transcript)
        guard AppSettings.hasWorker else { return (fallback, false) }
        do {
            let turn = try await ProxyTutor.lessonAside(step: step, transcript: transcript, kind: kind.rawValue, context: context)
            if LanguageRules.violations(in: turn.say).isEmpty, !turn.say.isEmpty {
                return (turn, false)
            }
        } catch {
            // On-device answer below.
        }
        return (fallback, true)
    }
}

enum ProxyTutor {
    struct ProxyError: Error {}

    static func reply(history: [ChatLine], userText: String, context: LearnerContext, help: TutorHelp? = nil) async throws -> TutorTurn {
        struct Body: Encodable {
            var context: LearnerContext
            var messages: [ChatLine]
            var userText: String
            var help: TutorHelp?
        }
        let turn: TutorTurn = try await post(
            path: "v1/chat",
            body: Body(context: context, messages: history, userText: userText, help: help)
        )
        return turn
    }

    static func story(context: LearnerContext) async throws -> Story {
        struct Body: Encodable { var context: LearnerContext }
        return try await post(path: "v1/story", body: Body(context: context))
    }

    static func transcribe(wav: Data, prompt: String) async throws -> String {
        struct Body: Encodable {
            var audio: String
            var mime: String
            var prompt: String
            var language: String
        }
        struct Reply: Decodable { var text: String }
        let reply: Reply = try await post(
            path: "v1/transcribe",
            body: Body(audio: wav.base64EncodedString(), mime: "audio/wav", prompt: prompt, language: "es")
        )
        let text = reply.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ProxyError() }
        return text
    }

    static func speech(text: String, speed: Float) async throws -> Data {
        struct Body: Encodable {
            var text: String
            var speed: Double
        }
        return try await postData(path: "v1/tts", body: Body(text: text, speed: Double(speed)))
    }

    static func placement(context: LearnerContext) async throws -> [PlacementItem] {
        struct Body: Encodable { var context: LearnerContext }
        struct Response: Decodable { var items: [PlacementItem] }
        let response: Response = try await post(path: "v1/placement", body: Body(context: context))
        return response.items
    }

    static func lessonPlan(context: LearnerContext) async throws -> LessonPlan {
        struct Body: Encodable { var context: LearnerContext }
        return try await post(path: "v1/lesson/plan", body: Body(context: context))
    }

    static func lessonAside(step: LessonStep, transcript: String, kind: String, context: LearnerContext) async throws -> LessonTurn {
        struct Body: Encodable {
            var step: LessonStep
            var transcript: String
            var kind: String
            var context: LearnerContext
        }
        return try await post(
            path: "v1/lesson/aside",
            body: Body(step: step, transcript: transcript, kind: kind, context: context)
        )
    }

    static func lessonFeedback(step: LessonStep, transcript: String, alternatives: [String] = [], attempt: Int, context: LearnerContext) async throws -> LessonTurn {
        struct Body: Encodable {
            var step: LessonStep
            var transcript: String
            var alternatives: [String]
            var attempt: Int
            var context: LearnerContext
        }
        return try await post(
            path: "v1/lesson/feedback",
            body: Body(step: step, transcript: transcript, alternatives: alternatives, attempt: attempt, context: context)
        )
    }

    static func health() async throws -> Bool {
        struct Health: Decodable { var ok: Bool }
        let health: Health = try await get(path: "health")
        return health.ok
    }

    private static func post<Body: Encodable, Response: Decodable>(path: String, body: Body) async throws -> Response {
        let data = try await postData(path: path, body: body)
        return try JSONDecoder().decode(Response.self, from: data)
    }

    private static func postData<Body: Encodable>(path: String, body: Body) async throws -> Data {
        let request = try makeRequest(path: path, method: "POST")
        var mutable = request
        mutable.httpBody = try JSONEncoder().encode(body)
        mutable.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return try await send(mutable)
    }

    private static func get<Response: Decodable>(path: String) async throws -> Response {
        let data = try await send(makeRequest(path: path, method: "GET"))
        return try JSONDecoder().decode(Response.self, from: data)
    }

    private static func makeRequest(path: String, method: String) throws -> URLRequest {
        var root = AppSettings.workerURL
        if !root.hasSuffix("/") { root += "/" }
        guard let url = URL(string: root + path) else { throw ProxyError() }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        let token = AppSettings.accessToken
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private static func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw ProxyError()
        }
        return data
    }
}
