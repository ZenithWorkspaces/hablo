import Foundation
import SwiftData

enum LearnerLevel: String, CaseIterable, Identifiable, Codable {
    case absoluteBeginner = "absolute-beginner"
    case beginner
    case upperBeginner = "upper-beginner"
    case intermediate
    case upperIntermediate = "upper-intermediate"
    case advanced

    var id: String { rawValue }

    var title: String {
        switch self {
        case .absoluteBeginner: return "Absolute beginner"
        case .beginner: return "Beginner"
        case .upperBeginner: return "Upper beginner"
        case .intermediate: return "Intermediate"
        case .upperIntermediate: return "Upper intermediate"
        case .advanced: return "Advanced"
        }
    }

    var rank: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }

    var harder: LearnerLevel {
        let cases = Self.allCases
        guard let index = cases.firstIndex(of: self), index + 1 < cases.count else { return self }
        return cases[index + 1]
    }

    var easier: LearnerLevel {
        let cases = Self.allCases
        guard let index = cases.firstIndex(of: self), index > 0 else { return self }
        return cases[index - 1]
    }

    /// Stored values from the earlier comfort picker still resolve.
    static func resolve(_ raw: String) -> LearnerLevel {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "absolute-beginner", "absolutebeginner":
            return .absoluteBeginner
        case "beginner":
            return .beginner
        case "upper-beginner", "upperbeginner", "comfortable":
            return .upperBeginner
        case "intermediate", "stretching":
            return .intermediate
        case "upper-intermediate", "upperintermediate", "upper intermediate":
            return .upperIntermediate
        case "advanced":
            return .advanced
        case "returning", "":
            return .absoluteBeginner
        default:
            return .absoluteBeginner
        }
    }

    /// One step at a time. A high comprehension score moves up; a low one moves down.
    static func adjusted(_ level: LearnerLevel, correct: Int, total: Int) -> LearnerLevel {
        guard total >= 2 else { return level }
        let ratio = Double(correct) / Double(total)
        if ratio >= 0.8 { return level.harder }
        if ratio <= 0.5 { return level.easier }
        return level
    }

    func allows(patternID: String) -> Bool {
        switch self {
        case .absoluteBeginner:
            return ["present", "ser-estar", "gustar"].contains(patternID)
        case .beginner:
            return ["present", "ser-estar", "gustar", "near-future", "cognate-tion", "cognate-ty", "stem-changes", "g-group"].contains(patternID)
        case .upperBeginner:
            return patternID != "imperfect" && patternID != "irregular-preterite"
        case .intermediate, .upperIntermediate, .advanced:
            return true
        }
    }

    /// Patterns a lesson should open on. Basics stay below this list once the level is past them.
    var teachingPatternIDs: [String] {
        switch self {
        case .absoluteBeginner:
            return ["present", "ser-estar"]
        case .beginner:
            return ["near-future", "ser-estar", "gustar", "present"]
        case .upperBeginner:
            return ["preterite", "near-future", "g-group", "stem-changes"]
        case .intermediate:
            return ["imperfect", "preterite", "irregular-preterite", "gustar"]
        case .upperIntermediate:
            return ["imperfect", "irregular-preterite", "preterite"]
        case .advanced:
            return ["irregular-preterite", "imperfect", "preterite"]
        }
    }
}

struct LearnerContext: Codable, Equatable {
    var name: String
    var focusTopic: String
    var level: String
    var shakyPatterns: [String]
    var solidPatterns: [String]
    var shakyPatternIDs: [String]
    /// Spanish he already showed he knows. Lessons should not open on these.
    var knownPhrases: [String] = []

    static let preview = LearnerContext(
        name: "Alex",
        focusTopic: "Everyday life",
        level: LearnerLevel.absoluteBeginner.rawValue,
        shakyPatterns: [],
        solidPatterns: [],
        shakyPatternIDs: []
    )
}

struct ChatLine: Codable, Equatable, Identifiable {
    var id: UUID
    var role: String
    var text: String
    var correction: String?

    init(id: UUID = UUID(), role: String, text: String, correction: String? = nil) {
        self.id = id
        self.role = role
        self.text = text
        self.correction = correction
    }
}

struct TutorTurn: Codable, Equatable {
    var say: String
    var correction: String?
    var practicedPatternIDs: [String]
    /// "slow" asks the phone to speak this turn more slowly.
    var pace: String?

    init(say: String, correction: String?, practicedPatternIDs: [String], pace: String? = nil) {
        self.say = say
        self.correction = correction
        self.practicedPatternIDs = practicedPatternIDs
        self.pace = pace
    }

    private enum CodingKeys: String, CodingKey {
        case say, correction, practicedPatternIDs, pace
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        say = try container.decode(String.self, forKey: .say)
        correction = try container.decodeIfPresent(String.self, forKey: .correction)
        practicedPatternIDs = try container.decodeIfPresent([String].self, forKey: .practicedPatternIDs) ?? []
        pace = try container.decodeIfPresent(String.self, forKey: .pace)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(say, forKey: .say)
        try container.encodeIfPresent(correction, forKey: .correction)
        try container.encode(practicedPatternIDs, forKey: .practicedPatternIDs)
        try container.encodeIfPresent(pace, forKey: .pace)
    }
}

@Model
class LearnerProfile {
    var name: String
    var focusTopic: String
    var levelRaw: String
    var enabledPacksRaw: String
    var createdAt: Date
    /// Nil until a placement check finishes or he picks a level himself.
    /// Older profiles keep nil, so the tutor still offers the check.
    var didPlace: Bool? = nil
    var knownPhrasesRaw: String? = nil

    init(name: String = "Alex", focusTopic: String = "Everyday life", levelRaw: String = LearnerLevel.absoluteBeginner.rawValue) {
        self.name = name
        self.focusTopic = focusTopic
        self.levelRaw = levelRaw
        self.enabledPacksRaw = ""
        self.createdAt = Date()
        self.didPlace = false
        self.knownPhrasesRaw = nil
    }

    var placementDone: Bool {
        get { didPlace ?? false }
        set { didPlace = newValue }
    }

    var knownPhrases: [String] {
        get { KnownPhrases.decode(knownPhrasesRaw) }
        set { knownPhrasesRaw = KnownPhrases.encode(newValue) }
    }

    var level: LearnerLevel {
        get { LearnerLevel.resolve(levelRaw) }
        set { levelRaw = newValue.rawValue }
    }

    var enabledPackIDs: Set<String> {
        get { Set(enabledPacksRaw.split(separator: ",").map(String.init).filter { !$0.isEmpty }) }
        set { enabledPacksRaw = newValue.sorted().joined(separator: ",") }
    }
}

@Model
class PatternProgress {
    var patternID: String
    var ease: Double
    var intervalDays: Double
    var nextReview: Date
    var strength: Double
    var reviewCount: Int
    var successfulRecalls: Int
    var lapseCount: Int
    var cycle: Int

    init(patternID: String, now: Date = Date()) {
        self.patternID = patternID
        self.ease = 2.5
        self.intervalDays = 0
        self.nextReview = now
        self.strength = 0
        self.reviewCount = 0
        self.successfulRecalls = 0
        self.lapseCount = 0
        self.cycle = 0
    }

    func state(order: Int) -> ReviewState {
        ReviewState(
            patternID: patternID,
            order: order,
            ease: ease,
            intervalDays: intervalDays,
            nextReview: nextReview,
            strength: strength,
            reviewCount: reviewCount,
            successfulRecalls: successfulRecalls,
            lapseCount: lapseCount,
            cycle: cycle
        )
    }

    func apply(_ state: ReviewState) {
        ease = state.ease
        intervalDays = state.intervalDays
        nextReview = state.nextReview
        strength = state.strength
        reviewCount = state.reviewCount
        successfulRecalls = state.successfulRecalls
        lapseCount = state.lapseCount
        cycle = state.cycle
    }
}

@Model
class VocabProgress {
    var itemID: String
    var packID: String
    var ease: Double
    var intervalDays: Double
    var nextReview: Date
    var strength: Double
    var reviewCount: Int
    var successfulRecalls: Int
    var lapseCount: Int

    init(itemID: String, packID: String, now: Date = Date()) {
        self.itemID = itemID
        self.packID = packID
        self.ease = 2.5
        self.intervalDays = 0
        self.nextReview = now
        self.strength = 0
        self.reviewCount = 0
        self.successfulRecalls = 0
        self.lapseCount = 0
    }

    func state() -> ReviewState {
        ReviewState(
            patternID: itemID,
            order: 0,
            ease: ease,
            intervalDays: intervalDays,
            nextReview: nextReview,
            strength: strength,
            reviewCount: reviewCount,
            successfulRecalls: successfulRecalls,
            lapseCount: lapseCount,
            cycle: 0
        )
    }

    func apply(_ state: ReviewState) {
        ease = state.ease
        intervalDays = state.intervalDays
        nextReview = state.nextReview
        strength = state.strength
        reviewCount = state.reviewCount
        successfulRecalls = state.successfulRecalls
        lapseCount = state.lapseCount
    }
}

@Model
class StoryRecord {
    var storyID: String
    var title: String
    var topic: String
    var mode: String
    var heardAt: Date
    var correct: Int
    var total: Int

    init(storyID: String, title: String, topic: String, mode: String, heardAt: Date = Date(), correct: Int, total: Int) {
        self.storyID = storyID
        self.title = title
        self.topic = topic
        self.mode = mode
        self.heardAt = heardAt
        self.correct = correct
        self.total = total
    }
}

@Model
class StudySession {
    var mode: String
    var startedAt: Date
    var endedAt: Date
    var summary: String

    init(mode: String, startedAt: Date, endedAt: Date = Date(), summary: String) {
        self.mode = mode
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.summary = summary
    }
}
