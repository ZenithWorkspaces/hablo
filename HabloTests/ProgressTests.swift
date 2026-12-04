import XCTest
@testable import Hablo

final class ProgressEngineTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    func testMissResetsTheInterval() {
        var state = ReviewState.fresh(patternID: "preterite", order: 1, now: now)
        state = ProgressEngine.apply(quality: 5, to: state, now: now)
        state = ProgressEngine.apply(quality: 2, to: state, now: now.addingTimeInterval(86_400))
        XCTAssertEqual(state.intervalDays, 1, accuracy: 0.001)
        XCTAssertEqual(state.lapseCount, 1)
        XCTAssertEqual(ProgressEngine.band(for: state), .shaky)
    }

    func testCleanSessionsMoveTowardSolid() {
        var state = ReviewState.fresh(patternID: "present", order: 1, now: now)
        var cursor = now
        state = ProgressEngine.apply(quality: 5, to: state, now: cursor)
        XCTAssertEqual(ProgressEngine.band(for: state), .gettingThere)
        cursor = state.nextReview
        state = ProgressEngine.apply(quality: 5, to: state, now: cursor)
        XCTAssertEqual(ProgressEngine.band(for: state), .gettingThere)
        for _ in 0..<2 {
            cursor = state.nextReview
            state = ProgressEngine.apply(quality: 5, to: state, now: cursor)
        }
        XCTAssertEqual(ProgressEngine.band(for: state), .solid)
        XCTAssertGreaterThan(state.intervalDays, 3)
    }

    func testInsightUsesPlainLanguage() {
        let text = ProgressEngine.insight([
            ("Present tense", .solid),
            ("Preterite", .shaky),
            ("Imperfect", .notYet)
        ])
        XCTAssertEqual(text, "Present tense solid; preterite shaky.")
    }

    func testNothingScoredYet() {
        let text = ProgressEngine.insight([
            ("Present tense", .notYet),
            ("Preterite", .notYet)
        ])
        XCTAssertTrue(text.contains("Nothing is marked yet"))
    }

    func testShakyDuePatternComesBeforeFreshOnes() {
        let present = ReviewState(
            patternID: "present",
            order: 100,
            ease: 2.5,
            intervalDays: 10,
            nextReview: now.addingTimeInterval(10 * 86_400),
            strength: 0.9,
            reviewCount: 5,
            successfulRecalls: 4,
            lapseCount: 0,
            cycle: 0
        )
        let preterite = ReviewState(
            patternID: "preterite",
            order: 130,
            ease: 2.2,
            intervalDays: 1,
            nextReview: now.addingTimeInterval(-86_400),
            strength: 0.2,
            reviewCount: 2,
            successfulRecalls: 0,
            lapseCount: 1,
            cycle: 1
        )
        let fresh = ReviewState.fresh(patternID: "g-group", order: 150, now: now)
        let next = SessionPlanner.nextStates([present, preterite, fresh], now: now, limit: 2)
        XCTAssertEqual(next.map(\.patternID), ["preterite", "g-group"])
        XCTAssertEqual(
            ProgressEngine.recommendation(nextPatternName: "Preterite"),
            "Next: Preterite. Cards start there, and the other modes follow."
        )
    }

    func testFirstSessionStartsAtTheFirstPattern() {
        let states = Curriculum.patterns.map {
            ReviewState.fresh(patternID: $0.id, order: $0.order, now: now)
        }
        let next = SessionPlanner.nextStates(states, now: now, limit: 1)
        XCTAssertEqual(next.first?.patternID, Curriculum.patterns.first?.id)
        let cards = SessionPlanner.cardSession(states: states, focus: "Everyday life", now: now)
        let lead = cards.filter { $0.patternID == "cognate-tion" }
        XCTAssertEqual(lead.count, 7)
        XCTAssertEqual(cards.last?.id, "cognate-ty-city")
    }
}
