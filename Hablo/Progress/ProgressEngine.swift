import Foundation

enum MasteryBand: String, Equatable {
    case notYet
    case shaky
    case gettingThere
    case solid

    var title: String {
        switch self {
        case .notYet: return "Not yet"
        case .shaky: return "Shaky"
        case .gettingThere: return "Getting there"
        case .solid: return "Solid"
        }
    }
}

struct ReviewState: Equatable {
    var patternID: String
    var order: Int
    var ease: Double
    var intervalDays: Double
    var nextReview: Date
    var strength: Double
    var reviewCount: Int
    var successfulRecalls: Int
    var lapseCount: Int
    var cycle: Int

    static func fresh(patternID: String, order: Int, now: Date) -> ReviewState {
        ReviewState(
            patternID: patternID,
            order: order,
            ease: 2.5,
            intervalDays: 0,
            nextReview: now,
            strength: 0,
            reviewCount: 0,
            successfulRecalls: 0,
            lapseCount: 0,
            cycle: 0
        )
    }

    var isDue: (Date) -> Bool {
        { now in reviewCount == 0 || nextReview <= now }
    }
}

enum ProgressEngine {
    static func band(strength: Double, reviewCount: Int, successfulRecalls: Int) -> MasteryBand {
        if reviewCount == 0 { return .notYet }
        if strength >= 0.75 && successfulRecalls >= 3 { return .solid }
        // One clean session should read as in progress, not as a failure and not as finished.
        if successfulRecalls == 0 || strength < 0.25 { return .shaky }
        return .gettingThere
    }

    static func band(for state: ReviewState) -> MasteryBand {
        band(strength: state.strength, reviewCount: state.reviewCount, successfulRecalls: state.successfulRecalls)
    }

    /// Quality is 0...5. A card session sends one score per pattern: 5 when almost every answer was unaided, down to 2 for a miss.
    static func apply(quality: Int, to state: ReviewState, now: Date) -> ReviewState {
        var next = state
        let clamped = min(5, max(0, quality))
        next.reviewCount += 1
        if clamped < 3 {
            next.lapseCount += 1
            next.intervalDays = 1
            next.ease = max(1.3, next.ease - 0.2)
            next.strength = max(0.05, next.strength * 0.6)
        } else {
            if clamped >= 4 {
                next.successfulRecalls += 1
            }
            if next.reviewCount == 1 {
                next.intervalDays = 1
            } else if next.reviewCount == 2 {
                next.intervalDays = 3
            } else {
                next.intervalDays = max(1, next.intervalDays * next.ease)
            }
            let easeDelta = 0.1 - Double(5 - clamped) * 0.08
            next.ease = max(1.3, next.ease + easeDelta)
            let gain = 0.18 + 0.08 * Double(clamped - 3)
            next.strength = min(1, next.strength + gain * (1 - next.strength))
        }
        next.nextReview = now.addingTimeInterval(next.intervalDays * 86_400)
        return next
    }

    static func insight(_ rows: [(name: String, band: MasteryBand)]) -> String {
        let solid = rows.filter { $0.band == .solid }.map(\.name)
        let shaky = rows.filter { $0.band == .shaky }.map(\.name)
        let started = rows.contains { $0.band != .notYet }
        if !started {
            return "Nothing is marked yet. A short card session draws the picture."
        }
        if solid.count == 1, shaky.count == 1 {
            return "\(solid[0]) solid; \(shaky[0].lowercased()) shaky."
        }
        var parts: [String] = []
        if !solid.isEmpty {
            parts.append("\(join(solid)) solid")
        }
        if !shaky.isEmpty {
            parts.append("\(join(shaky)) shaky")
        }
        if parts.isEmpty {
            return "Things are in motion. Nothing is solid yet, and nothing is shaky enough to single out."
        }
        if parts.count == 2 {
            return "\(capitalize(parts[0])); \(parts[1])."
        }
        return capitalize(parts[0]) + "."
    }

    static func recommendation(nextPatternName: String?) -> String {
        guard let nextPatternName else {
            return "The core patterns are in good shape. A story or a drive conversation will keep them in use."
        }
        return "Next: \(nextPatternName). Cards start there, and the other modes follow."
    }

    private static func join(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return "\(names[0]) and \(names[1])"
        default:
            let head = names.dropLast().joined(separator: ", ")
            return "\(head), and \(names[names.count - 1])"
        }
    }

    private static func capitalize(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }
}
