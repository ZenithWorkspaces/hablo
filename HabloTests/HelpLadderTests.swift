import XCTest
@testable import Hablo

final class HelpLadderTests: XCTestCase {
    func testHelpPhrases() {
        XCTAssertEqual(HelpCommandDetector.detect("no entiendo"), .meaning)
        XCTAssertEqual(HelpCommandDetector.detect("No comprendo eso"), .meaning)
        XCTAssertEqual(HelpCommandDetector.detect("no entendo"), .meaning)
        XCTAssertEqual(HelpCommandDetector.detect("repite"), .again)
        XCTAssertEqual(HelpCommandDetector.detect("repítelo"), .again)
        XCTAssertEqual(HelpCommandDetector.detect("otra vez"), .again)
        XCTAssertEqual(HelpCommandDetector.detect("más despacio"), .slower)
        XCTAssertEqual(HelpCommandDetector.detect("slower"), .slower)
        XCTAssertEqual(HelpCommandDetector.detect("qué significa casa"), .meaning)
        XCTAssertEqual(HelpCommandDetector.detect("what does that mean"), .meaning)
        XCTAssertEqual(HelpCommandDetector.detect("English"), .english)
        XCTAssertEqual(HelpCommandDetector.detect("en inglés"), .english)
        XCTAssertEqual(HelpCommandDetector.detect("help"), .meaning)
        XCTAssertEqual(HelpCommandDetector.detect("what?"), .meaning)
        XCTAssertEqual(HelpCommandDetector.detect("huh"), .meaning)
        XCTAssertNil(HelpCommandDetector.detect("Voy a comer"))
    }

    func testSlowerTurnNamesTheLine() {
        let turn = HelpLadder.reply(step: 1, lastSay: "¿Qué hiciste ayer en el trabajo?")
        XCTAssertTrue(turn.say.contains("Di:"))
        XCTAssertFalse(turn.say.trimmingCharacters(in: .whitespacesAndNewlines) == "Repite")
        XCTAssertEqual(turn.pace, "slow")
        let chunks = HelpLadder.reply(step: 4, lastSay: "Ayer fui al trabajo con Ana")
        XCTAssertTrue(chunks.say.contains("Di:"))
        XCTAssertFalse(chunks.say.contains("Ayer fui al trabajo con Ana"))
    }

    func testTalkMentionsHelp() {
        let brief = SessionOpener.talk(LearnerContext(
            name: "Alex",
            focusTopic: "Everyday life",
            level: "beginner",
            shakyPatterns: [],
            solidPatterns: [],
            shakyPatternIDs: []
        ))
        XCTAssertTrue(brief.say.contains("no entiendo"))
        XCTAssertTrue(brief.speech.contains { $0.language == "en" && $0.text.contains("no entiendo") })
    }
}
