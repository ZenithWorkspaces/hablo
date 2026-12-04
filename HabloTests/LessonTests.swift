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
        XCTAssertEqual(plan.steps.first?.kind, "teach")
        XCTAssertEqual(plan.steps.last?.kind, "roleplay")
        XCTAssertTrue(plan.steps.last?.say.contains("contratista") == true || plan.steps.last?.say.contains("gotera") == true)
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

    func testSessionQuality() {
        XCTAssertEqual(OfflineLesson.sessionQuality([5, 5, 5]), 5)
        XCTAssertEqual(OfflineLesson.sessionQuality([2, 2]), 2)
    }
}
