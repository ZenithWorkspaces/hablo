import SwiftData
import XCTest
@testable import Hablo

final class OfflineTutorTests: XCTestCase {
    func testRecastsAMissingA() {
        let turn = OfflineTutor.reply(
            history: [],
            userText: "Voy hablar con el contratista",
            context: context(focus: "Everyday life", shaky: [])
        )
        XCTAssertEqual(turn.correction?.contains("voy a hablar"), true)
        XCTAssertTrue(turn.say.lowercased().contains("voy a hablar"))
        XCTAssertTrue(LanguageRules.violations(in: turn.say).isEmpty)
        XCTAssertEqual(turn.practicedPatternIDs, ["near-future"])
    }

    func testConstructionFocusIsWovenIn() {
        let turn = OfflineTutor.reply(
            history: [],
            userText: "Hola",
            context: context(focus: "Construction and repairs", shaky: ["preterite"])
        )
        let blob = (turn.say + " " + (turn.correction ?? "")).lowercased()
        XCTAssertTrue(blob.contains("gotera") || blob.contains("pared") || blob.contains("piso"))
        XCTAssertTrue(turn.say.contains("¿Qué hiciste ayer?"))
        XCTAssertTrue(LanguageRules.violations(in: [turn.say, turn.correction ?? ""]).isEmpty)
    }

    func testEnglishLeakGetsANeutralWord() {
        let turn = OfflineTutor.reply(
            history: [],
            userText: "how do you say leak",
            context: context(focus: "building maintenance", shaky: [])
        )
        XCTAssertTrue(turn.say.contains("gotera"))
        XCTAssertTrue(turn.say.contains("fuga"))
    }

    func testFreeTextFocusIsMentioned() {
        let turn = OfflineTutor.reply(
            history: [],
            userText: "Hola",
            context: context(focus: "train stations", shaky: [])
        )
        XCTAssertTrue(turn.say.contains("train stations"))
    }

    private func context(focus: String, shaky: [String]) -> LearnerContext {
        LearnerContext(
            name: "Alex",
            focusTopic: focus,
            level: "returning",
            shakyPatterns: shaky,
            solidPatterns: [],
            shakyPatternIDs: shaky
        )
    }
}

@MainActor
final class ProgressStoreTests: XCTestCase {
    func testSeedIsIdempotentAndShared() throws {
        let schema = Schema([
            LearnerProfile.self,
            PatternProgress.self,
            VocabProgress.self,
            StoryRecord.self,
            StudySession.self
        ])
        let container = try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
        let store = ProgressStore(context: container.mainContext)
        store.prepare()
        store.prepare()
        let profiles = try container.mainContext.fetch(FetchDescriptor<LearnerProfile>())
        XCTAssertEqual(profiles.count, 1)
        XCTAssertEqual(profiles[0].name, "Alex")
        XCTAssertEqual(profiles[0].focusTopic, "Everyday life")
        XCTAssertEqual(profiles[0].enabledPackIDs, [])
        let patterns = try container.mainContext.fetch(FetchDescriptor<PatternProgress>())
        XCTAssertEqual(patterns.count, Curriculum.patterns.count)

        store.reviewPattern(id: "present", quality: 5)
        store.reviewPattern(id: "preterite", quality: 2)
        let insight = store.insight()
        XCTAssertTrue(insight.contains("shaky") || insight.contains("Getting") || insight.contains("motion") || insight.contains("Present"))
        XCTAssertEqual(store.learnerContext().shakyPatternIDs.contains("preterite"), true)

        let story = SampleStories.leak
        store.recordStory(story, mode: "listen", correct: 2, total: 3)
        XCTAssertEqual(store.recentStories().first?.title, story.title)
        XCTAssertEqual(store.profile().level, .absoluteBeginner)

        store.updateProfile { $0.levelRaw = "returning" }
        store.prepare()
        XCTAssertEqual(store.profile().levelRaw, LearnerLevel.absoluteBeginner.rawValue)

        store.recordStory(SampleStories.casa, mode: "listen", correct: 3, total: 3)
        XCTAssertEqual(store.profile().level, .beginner)
        store.recordStory(SampleStories.casa, mode: "listen", correct: 0, total: 3)
        XCTAssertEqual(store.profile().level, .beginner)
        store.recordStory(SampleStories.cafe, mode: "listen", correct: 0, total: 3)
        XCTAssertEqual(store.profile().level, .absoluteBeginner)
    }
}
