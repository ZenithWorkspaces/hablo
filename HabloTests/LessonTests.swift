import XCTest
@testable import Hablo

final class LessonTests: XCTestCase {
    func testOfflineLessonTeachesThenRolePlays() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let states = Curriculum.patterns.map {
            ReviewState.fresh(patternID: $0.id, order: $0.order, now: now)
        }
        let context = LearnerContext(
            name: "Alex",
            focusTopic: "Construction and repairs",
            level: "returning",
            shakyPatterns: [],
            solidPatterns: [],
            shakyPatternIDs: []
        )
        let plan = OfflineLesson.plan(states: states, context: context, now: now)
        XCTAssertTrue(LessonValidator.isValid(plan))
        XCTAssertGreaterThanOrEqual(plan.steps.count, 8)
        let drills = plan.steps.filter(\.isDrill)
        let keys = Set(drills.map { LessonDedup.drillKey($0) }.filter { !$0.isEmpty })
        XCTAssertGreaterThanOrEqual(keys.count, 4)
        XCTAssertEqual(plan.steps.first?.kind, "teach")
        XCTAssertEqual(plan.steps.last?.kind, "roleplay")
        XCTAssertTrue(plan.steps.contains { AnswerCheck.normalize($0.expect) == "hablo" || $0.say.localizedCaseInsensitiveContains("hablo") })
        XCTAssertTrue(plan.steps.first?.say.contains("Now you say") == true)
        XCTAssertTrue(plan.steps.last?.say.contains("contratista") == true || plan.steps.last?.say.contains("gotera") == true)
        XCTAssertFalse(plan.steps.contains { $0.say.contains("Repite:") })
        XCTAssertTrue(LanguageRules.violations(in: plan.steps.flatMap { [$0.say, $0.expect] }).isEmpty)
    }

    func testFeedbackRepeatsOnceThenAdvances() {
        let step = LessonStep(id: "1", kind: "say", say: "Repite: nación.", expect: "nación", patternID: "cognate-tion")
        let miss = OfflineLesson.feedback(step: step, transcript: "hola", attempt: 0)
        XCTAssertFalse(miss.advance)
        let handed = OfflineLesson.feedback(step: step, transcript: "hola", attempt: 1)
        XCTAssertTrue(handed.advance)
        XCTAssertEqual(handed.quality, 2)
        let hit = OfflineLesson.feedback(step: step, transcript: "nacion", attempt: 0)
        XCTAssertTrue(hit.advance)
        XCTAssertEqual(hit.quality, 5)
    }

    func testBakedWorkerValuesIgnoreUnsetBuildSettings() {
        XCTAssertEqual(BuildDefaults.usable(nil), "")
        XCTAssertEqual(BuildDefaults.usable("  "), "")
        XCTAssertEqual(BuildDefaults.usable("$(HABLO_WORKER_URL)"), "")
        XCTAssertEqual(BuildDefaults.usable(" https://hablo-proxy.zenithworkspaces.workers.dev "), "https://hablo-proxy.zenithworkspaces.workers.dev")
    }

    func testInterruptionsDoNotCountAsAnswers() {
        XCTAssertEqual(LessonAside.detect("what does that mean", expect: "nación"), .meaning)
        XCTAssertEqual(LessonAside.detect("repeat that", expect: "nación"), .repeatLast)
        XCTAssertEqual(LessonAside.detect("slower please", expect: "nación"), .slower)
        XCTAssertEqual(LessonAside.detect("how do you say letters", expect: "cartas"), .howToSay)
        XCTAssertEqual(LessonAside.detect("why is the ending o?", expect: "escribo"), .free)
        XCTAssertNil(LessonAside.detect("nacion", expect: "nación"))
    }

    func testLegacyLessonTurnStillDecodes() throws {
        let json = #"{"say":"Bien.","advance":true,"quality":5,"note":null}"#
        let turn = try JSONDecoder().decode(LessonTurn.self, from: Data(json.utf8))
        XCTAssertEqual(turn.say, "Bien.")
        XCTAssertTrue(turn.advance)
        XCTAssertEqual(turn.meaning, "")
        XCTAssertTrue(turn.speech.isEmpty)
    }

    func testSessionOpenerNamesTheWork() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let states = Curriculum.patterns.map {
            ReviewState.fresh(patternID: $0.id, order: $0.order, now: now)
        }
        let context = LearnerContext(
            name: "Alex",
            focusTopic: "Everyday life",
            level: "returning",
            shakyPatterns: [],
            solidPatterns: [],
            shakyPatternIDs: []
        )
        let brief = SessionOpener.tutor(states: states, context: context, now: now)
        XCTAssertEqual(brief.topic, SessionOpener.nextPattern(states: states, now: now).title)
        XCTAssertTrue(brief.say.contains("Today we're learning"))
        XCTAssertTrue(brief.say.contains(brief.topic))
        XCTAssertTrue(brief.say.contains("Everyday life"))
        let talk = SessionOpener.talk(context)
        XCTAssertEqual(talk.topic, "Everyday life")
        XCTAssertFalse(talk.speech.isEmpty)
    }

    func testDedupDropsRepeatedDrillsAndKeepsOneReview() {
        let plan = LessonPlan(
            id: "t",
            title: "Present",
            patternID: "present",
            focusTopic: "Everyday life",
            steps: [
                LessonStep(id: "1", kind: "repeat", say: "Say hablo.", expect: "hablo", patternID: "present", phrase: "hablo"),
                LessonStep(id: "2", kind: "drill", say: "Say hablo again.", expect: "hablo", patternID: "present", phrase: "hablo"),
                LessonStep(id: "3", kind: "drill", say: "Say como.", expect: "como", patternID: "present", phrase: "como"),
                LessonStep(id: "4", kind: "drill", say: "Say finalmente hoy.", expect: "finalmente hoy", patternID: "present", phrase: "finalmente hoy"),
                LessonStep(id: "5", kind: "drill", say: "Say finalmente mañana.", expect: "finalmente mañana", patternID: "present", phrase: "finalmente mañana"),
                LessonStep(id: "6", kind: "review", say: "Once more. hablo.", expect: "hablo", patternID: "present", phrase: "hablo")
            ]
        )
        let cleaned = LessonDedup.apply(plan)
        XCTAssertEqual(cleaned.steps.map(\.id), ["1", "3", "4", "6"])
    }

    func testLevelStepsOneNotchOnComprehension() {
        XCTAssertEqual(LearnerLevel.resolve("returning"), .absoluteBeginner)
        XCTAssertEqual(LearnerLevel.resolve("comfortable"), .upperBeginner)
        XCTAssertEqual(LearnerLevel.resolve("stretching"), .intermediate)
        XCTAssertEqual(LearnerLevel.adjusted(.absoluteBeginner, correct: 3, total: 3), .beginner)
        XCTAssertEqual(LearnerLevel.adjusted(.beginner, correct: 2, total: 3), .beginner)
        XCTAssertEqual(LearnerLevel.adjusted(.beginner, correct: 1, total: 3), .absoluteBeginner)
        XCTAssertEqual(LearnerLevel.adjusted(.intermediate, correct: 3, total: 3), .upperIntermediate)
        XCTAssertEqual(LearnerLevel.adjusted(.upperIntermediate, correct: 1, total: 3), .intermediate)
        XCTAssertEqual(LearnerLevel.adjusted(.advanced, correct: 3, total: 3), .advanced)
        XCTAssertEqual(LearnerLevel.resolve("upper-intermediate"), .upperIntermediate)
        XCTAssertEqual(LearnerLevel.resolve("advanced"), .advanced)
        XCTAssertEqual(AppSettings.defaultPace(for: .absoluteBeginner), .slow)
        XCTAssertEqual(AppSettings.defaultPace(for: .beginner), .reduced)
        XCTAssertEqual(AppSettings.defaultPace(for: .intermediate), .normal)
        XCTAssertEqual(AppSettings.defaultPace(for: .advanced), .normal)
        XCTAssertEqual(SpeechPace.elevenSpeed(0.6), 0.7, accuracy: 0.001)
        XCTAssertEqual(SpeechPace.playerRate(desired: 0.6, rendered: 0.7), 0.6 / 0.7, accuracy: 0.001)
    }

    func testHigherLevelLessonsSkipStarterWords() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let states = Curriculum.patterns.map {
            ReviewState.fresh(patternID: $0.id, order: $0.order, now: now)
        }
        let context = LearnerContext(
            name: "Alex",
            focusTopic: "Everyday life",
            level: LearnerLevel.intermediate.rawValue,
            shakyPatterns: [],
            solidPatterns: [],
            shakyPatternIDs: [],
            knownPhrases: ["hablo", "soy"]
        )
        let plan = OfflineLesson.plan(states: states, context: context, now: now)
        XCTAssertTrue(LessonValidator.isValid(plan))
        let produced = plan.steps.flatMap { [$0.expect, $0.phrase] }.map { AnswerCheck.normalize($0) }
        XCTAssertFalse(produced.contains("hablo"))
        XCTAssertFalse(produced.contains("soy"))
        XCTAssertFalse(produced.contains("estoy"))
        XCTAssertFalse(plan.steps.contains { $0.patternID == "present" })
        XCTAssertTrue(OfflineLesson.skipsPhrase("hablo", level: .beginner, known: []))
        XCTAssertFalse(OfflineLesson.skipsPhrase("hablo", level: .absoluteBeginner, known: []))
        XCTAssertTrue(OfflineLesson.skipsPhrase("voy a comer", level: .absoluteBeginner, known: ["voy a comer"]))

        let beginner = LearnerContext(
            name: "Alex",
            focusTopic: "Everyday life",
            level: LearnerLevel.beginner.rawValue,
            shakyPatterns: [],
            solidPatterns: [],
            shakyPatternIDs: [],
            knownPhrases: ["voy a comer"]
        )
        let easier = OfflineLesson.plan(states: states, context: beginner, now: now)
        XCTAssertTrue(LessonValidator.isValid(easier))
        let easierLines = easier.steps.flatMap { [$0.expect, $0.phrase] }.map { AnswerCheck.normalize($0) }
        XCTAssertFalse(easierLines.contains("hablo"))
        XCTAssertFalse(easierLines.contains("soy"))
        XCTAssertFalse(easierLines.contains("voy a comer"))
    }

    func testCaptionsFollowSpeechSegments() {
        let pieces = [
            SpeechBit(text: "Say it with me.", language: "en"),
            SpeechBit(text: "Ayer hablé.", language: "es")
        ]
        let weights = CaptionSync.weights(for: pieces)
        XCTAssertEqual(CaptionSync.index(fraction: 0, weights: weights), 0)
        XCTAssertEqual(CaptionSync.index(fraction: 0.2, weights: weights), 0)
        XCTAssertEqual(CaptionSync.index(fraction: 0.95, weights: weights), 1)
        XCTAssertEqual(CaptionSync.index(fraction: 1, weights: weights), 1)
        XCTAssertEqual(CaptionSync.index(fraction: 0, weights: []), 0)
    }

    func testSessionQuality() {
        XCTAssertEqual(OfflineLesson.sessionQuality([5, 5, 5]), 5)
        XCTAssertEqual(OfflineLesson.sessionQuality([2, 2]), 2)
    }
}
