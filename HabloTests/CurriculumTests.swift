import XCTest
@testable import Hablo

final class CurriculumTests: XCTestCase {
    func testCorpusUsesNeutralSpanish() {
        let hits = LanguageRules.violations(in: Curriculum.auditedCorpus())
        XCTAssertEqual(hits, [], hits.joined(separator: "\n"))
    }

    func testPatternIDsAndOrderAreUnique() {
        let ids = Curriculum.patterns.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        let orders = Curriculum.patterns.map(\.order)
        XCTAssertEqual(Set(orders).count, orders.count)
    }

    func testPresentTenseTeachesUstedes() {
        let answers = Curriculum.pattern(id: "present")?.exercises.flatMap(\.answers) ?? []
        XCTAssertTrue(answers.contains("hablan"))
        XCTAssertTrue(answers.contains("comen"))
        XCTAssertTrue(answers.contains("viven"))
        XCTAssertFalse(answers.contains("habláis"))
    }

    func testVerbFamiliesAreSeeded() {
        let ids = Set(Curriculum.patterns.map(\.id))
        for required in ["near-future", "imperfect", "preterite", "g-group", "stem-changes", "ser-estar"] {
            XCTAssertTrue(ids.contains(required), required)
        }
        let gAnswers = Curriculum.pattern(id: "g-group")?.exercises.flatMap(\.answers) ?? []
        XCTAssertTrue(gAnswers.contains("tengo"))
        XCTAssertTrue(gAnswers.contains("vengo"))
        XCTAssertTrue(gAnswers.contains("pongo"))
        XCTAssertTrue(gAnswers.contains("salgo"))
        XCTAssertTrue(gAnswers.contains("hago"))
    }

    func testCognateRuleAndException() {
        let tion = Curriculum.pattern(id: "cognate-tion")
        let answers = tion?.exercises.flatMap(\.answers) ?? []
        XCTAssertTrue(answers.contains("nación"))
        XCTAssertTrue(answers.contains("pregunta"))
        XCTAssertTrue(AnswerCheck.accepts("nacion", answers: ["nación"]))
        XCTAssertFalse(AnswerCheck.accepts("habla", answers: ["hablan"]))
    }

    func testEveryExerciseOffersItsAnswer() {
        for pattern in Curriculum.patterns {
            for exercise in pattern.exercises + pattern.focusCards.map(\.exercise) {
                XCTAssertFalse(exercise.answers.isEmpty, exercise.id)
                let foldedChoices = exercise.choices.map(AnswerCheck.normalize)
                XCTAssertTrue(
                    foldedChoices.contains(AnswerCheck.normalize(exercise.answers[0])),
                    exercise.id
                )
            }
        }
    }

    func testStoriesPauseMidwayAndAtTheEnd() {
        XCTAssertEqual(SampleStories.all.count, 5)
        for story in SampleStories.all {
            XCTAssertTrue(StoryValidator.isValid(story), story.id)
        }
    }

    func testVocabPacksAreNotTheDefaultPath() {
        XCTAssertEqual(VocabCatalog.packs.count, 4)
        let construction = VocabCatalog.pack(id: "construction")
        XCTAssertTrue(construction?.items.contains { $0.spanish == "techo" && $0.english == "ceiling" } == true)
        XCTAssertTrue(construction?.items.contains { $0.english == "when can you finish" } == true)
    }

    func testFocusWeavesConstructionWithoutReplacingTheSession() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let states = Curriculum.patterns.map {
            ReviewState.fresh(patternID: $0.id, order: $0.order, now: now)
        }
        let session = SessionPlanner.cardSession(states: states, focus: "building maintenance", now: now)
        XCTAssertEqual(session.count, 8)
        XCTAssertTrue(session.contains { $0.patternID == "cognate-tion" })
        XCTAssertTrue(session.contains { $0.id == "cognate-tion-construction" })
    }

    func testStoryLevelFiltersOutHarderStories() {
        XCTAssertEqual(SampleStories.fitting(.absoluteBeginner).map(\.id), ["casa-simple"])
        XCTAssertFalse(SampleStories.fitting(.beginner).contains { $0.id == "clima-domingo" })
        XCTAssertTrue(SampleStories.fitting(.intermediate).contains { $0.id == "clima-domingo" })
        let easy = SampleStories.matching(focus: "Construction and repairs", level: .absoluteBeginner)
        XCTAssertEqual(easy.map(\.id), ["casa-simple"])
    }

    func testSpokenAnswerMatch() {
        XCTAssertTrue(AnswerCheck.spokenMatch(transcript: "el viernes creo", choice: "El viernes"))
        XCTAssertFalse(AnswerCheck.spokenMatch(transcript: "un café", choice: "El viernes"))
        XCTAssertTrue(AnswerCheck.hears(["tuve"], answer: "tuve"))
        XCTAssertTrue(AnswerCheck.hears(["Tuve"], answer: "tuve"))
        XCTAssertTrue(AnswerCheck.hears(["túve"], answer: "tuve"))
        XCTAssertTrue(AnswerCheck.hears(["tube"], answer: "tuve"))
        XCTAssertTrue(AnswerCheck.hears(["tengo"], answer: "tengo"))
        XCTAssertTrue(AnswerCheck.hears(["esta"], answer: "está"))
        XCTAssertTrue(AnswerCheck.hears(["donde"], answer: "¿Dónde?"))
        XCTAssertTrue(AnswerCheck.hears(["uh tuve"], answer: "tuve"))
        XCTAssertTrue(AnswerCheck.hears(["too bay", "tuve"], answer: "tuve"))
        XCTAssertFalse(AnswerCheck.hears(["estuve"], answer: "tuve"))
        XCTAssertFalse(AnswerCheck.hears([""], answer: "tuve"))
        XCTAssertFalse(AnswerCheck.hears(["hola"], answer: "tuve"))
        XCTAssertEqual(AnswerCheck.editDistance("tuve", "tube"), 1)
        XCTAssertEqual(AnswerCheck.normalize("está"), "esta")
        XCTAssertEqual(AnswerCheck.normalize("¿Dónde?"), "donde")
    }
}
