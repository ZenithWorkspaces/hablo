import Foundation
import SwiftData

enum LearnerLevel: String, CaseIterable, Identifiable, Codable {
    case returning
    case comfortable
    case stretching

    var id: String { rawValue }

    var title: String {
        switch self {
        case .returning: return "Returning"
        case .comfortable: return "Comfortable"
        case .stretching: return "Stretching"
        }
    }

    var detail: String {
        switch self {
        case .returning: return "You used to speak. The app starts by putting the systems back in reach."
        case .comfortable: return "Everyday talk is mostly there. Stories and conversation can run a little longer."
        case .stretching: return "You want fewer hints and more of the language at once."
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

    static let preview = LearnerContext(
        name: "Alex",
        focusTopic: "Everyday life",
        level: LearnerLevel.returning.rawValue,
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
}

@Model
class LearnerProfile {
    var name: String
    var focusTopic: String
    var levelRaw: String
    var enabledPacksRaw: String
    var createdAt: Date

    init(name: String = "Alex", focusTopic: String = "Everyday life", levelRaw: String = LearnerLevel.returning.rawValue) {
        self.name = name
        self.focusTopic = focusTopic
        self.levelRaw = levelRaw
        self.enabledPacksRaw = ""
        self.createdAt = Date()
    }

    var level: LearnerLevel {
        get { LearnerLevel(rawValue: levelRaw) ?? .returning }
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
