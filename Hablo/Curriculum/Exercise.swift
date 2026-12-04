import Foundation

struct Exercise: Identifiable, Equatable {
    enum Kind: Equatable {
        case pattern(String)
        case vocab(packID: String, itemID: String)
    }

    let id: String
    let kind: Kind
    let prompt: String
    let hint: String
    let answers: [String]
    let choices: [String]
    let explanation: String
    let prefersTyping: Bool

    var patternID: String? {
        if case .pattern(let id) = kind { return id }
        return nil
    }
}

struct FocusCard: Equatable {
    let keywords: [String]
    let exercise: Exercise
}

struct LearningPattern: Identifiable, Equatable {
    let id: String
    let title: String
    let family: String
    let summary: String
    let order: Int
    let exercises: [Exercise]
    let focusCards: [FocusCard]

    static func == (lhs: LearningPattern, rhs: LearningPattern) -> Bool {
        lhs.id == rhs.id
    }
}

struct VocabItem: Identifiable, Equatable {
    let id: String
    let packID: String
    let spanish: String
    let english: String
    let detail: String
}

struct VocabPack: Identifiable, Equatable {
    let id: String
    let title: String
    let blurb: String
    let items: [VocabItem]
}

enum ChoiceBuilder {
    static func make(answer: String, distractors: [String], seed: String) -> [String] {
        var seen = Set<String>()
        let answerKey = AnswerCheck.normalize(answer)
        var pool: [String] = []
        for item in distractors {
            let key = AnswerCheck.normalize(item)
            if key.isEmpty || key == answerKey || seen.contains(key) { continue }
            seen.insert(key)
            pool.append(item)
        }
        let picked = Array(stableShuffle(pool, seed: seed).prefix(2))
        return stableShuffle([answer] + picked, seed: seed + "-order")
    }

    static func stableShuffle<T>(_ items: [T], seed: String) -> [T] {
        var copy = items
        var rng = SeededRNG(seed: seed)
        guard copy.count > 1 else { return copy }
        for index in stride(from: copy.count - 1, through: 1, by: -1) {
            let swap = rng.nextInt(upper: index + 1)
            copy.swapAt(index, swap)
        }
        return copy
    }
}

struct SeededRNG {
    private var state: UInt64

    init(seed: String) {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in seed.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        state = hash == 0 ? 1 : hash
    }

    mutating func nextInt(upper: Int) -> Int {
        precondition(upper > 0)
        state = state &* 6_364_136_223_846_793_005 &+ 1
        return Int(state % UInt64(upper))
    }
}
