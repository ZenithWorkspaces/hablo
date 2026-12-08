import SwiftData
import XCTest
@testable import Hablo

final class PlacementTests: XCTestCase {
    func testBankIsAShortOrderedCheck() {
        XCTAssertTrue(PlacementValidator.isValid(PlacementBank.items))
        XCTAssertEqual(PlacementBank.items.count, 12)
        let kinds = Set(PlacementBank.items.map(\.kind))
        XCTAssertEqual(kinds, ["comprehension", "translate", "fill", "listen"])
        XCTAssertEqual(Set(PlacementBank.items.map(\.level)).count, LearnerLevel.allCases.count)
        let lines = PlacementBank.items.flatMap { [$0.prompt, $0.stimulus] + $0.choices + $0.known }
        XCTAssertTrue(LanguageRules.violations(in: lines).isEmpty)
    }

    func testAllCorrectPlacesAtAdvanced() {
        let marks = PlacementBank.items.map { item in
            PlacementGrade.Mark(level: LearnerLevel.resolve(item.level), correct: true, known: item.known)
        }
        let outcome = PlacementGrade.outcome(marks: marks)
        XCTAssertEqual(outcome.level, .advanced)
        XCTAssertTrue(outcome.known.contains("hablo"))
        XCTAssertTrue(outcome.known.contains("tuviera"))
    }

    func testThreeMissesStopAtTheFloor() {
        var marks = PlacementBank.items.prefix(3).map { item in
            PlacementGrade.Mark(level: LearnerLevel.resolve(item.level), correct: false, known: item.known)
        }
        marks.append(PlacementGrade.Mark(level: .advanced, correct: true, known: ["tuviera"]))
        let outcome = PlacementGrade.outcome(marks: marks)
        XCTAssertEqual(outcome.level, .absoluteBeginner)
        XCTAssertTrue(outcome.known.isEmpty)
    }

    func testAFailedLevelStopsTheClimb() {
        let marks = PlacementBank.items.map { item in
            let level = LearnerLevel.resolve(item.level)
            let correct = level.rank <= LearnerLevel.intermediate.rank
            return PlacementGrade.Mark(level: level, correct: correct, known: correct ? item.known : [])
        }
        let outcome = PlacementGrade.outcome(marks: marks)
        XCTAssertEqual(outcome.level, .intermediate)
        XCTAssertFalse(outcome.known.contains("tuviera"))
        XCTAssertTrue(outcome.known.contains("hablé"))
    }

    func testHalfRightStillClearsALevel() {
        let marks = PlacementBank.items.enumerated().map { index, item in
            PlacementGrade.Mark(level: LearnerLevel.resolve(item.level), correct: index % 2 == 0, known: [])
        }
        XCTAssertEqual(PlacementGrade.outcome(marks: marks).level, .advanced)
    }

    func testValidatorRejectsAShortOrUnorderedSet() {
        XCTAssertFalse(PlacementValidator.isValid(Array(PlacementBank.items.prefix(4))))
        var reversed = PlacementBank.items
        reversed.reverse()
        XCTAssertFalse(PlacementValidator.isValid(reversed))
    }

    func testPlacementCanStartBeforeAWorkerReply() {
        let bank = PlacementBank.items
        let swapped = Array(bank.reversed())
        XCTAssertEqual(
            PlacementQueue.nextItems(current: [], fetched: [], started: false).map(\.id),
            bank.map(\.id)
        )
        XCTAssertEqual(
            PlacementQueue.nextItems(current: bank, fetched: swapped, started: false).map(\.id),
            swapped.map(\.id)
        )
        XCTAssertEqual(
            PlacementQueue.nextItems(current: bank, fetched: swapped, started: true).map(\.id),
            bank.map(\.id)
        )
    }

    func testKnownPhrasesDropDuplicates() {
        XCTAssertEqual(KnownPhrases.unique(["hablo", "Hablo", "Voy a comer"]), ["hablo", "Voy a comer"])
        XCTAssertNil(KnownPhrases.encode([]))
    }
}

@MainActor
final class PlacementStoreTests: XCTestCase {
    func testPlacementIsStoredOnTheProfile() throws {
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
        XCTAssertFalse(store.profile().placementDone)
        XCTAssertTrue(store.learnerContext().knownPhrases.isEmpty)

        store.updateProfile { profile in
            profile.level = .upperIntermediate
            profile.placementDone = true
            profile.knownPhrases = ["hablo", "hablo", "Voy a comer"]
        }
        XCTAssertEqual(store.profile().level, .upperIntermediate)
        XCTAssertTrue(store.profile().placementDone)
        XCTAssertEqual(store.learnerContext().knownPhrases, ["hablo", "Voy a comer"])
        XCTAssertEqual(store.learnerContext().level, LearnerLevel.upperIntermediate.rawValue)
    }
}
