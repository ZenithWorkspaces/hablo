import Foundation
import SwiftData

@MainActor
struct ProgressStore {
    let context: ModelContext

    func prepare() {
        if fetch(LearnerProfile.self).isEmpty {
            context.insert(LearnerProfile())
        }
        let existing = Set(fetch(PatternProgress.self).map(\.patternID))
        for pattern in Curriculum.patterns where !existing.contains(pattern.id) {
            context.insert(PatternProgress(patternID: pattern.id))
        }
        let person = profile()
        let resolved = person.level
        if person.levelRaw != resolved.rawValue {
            person.level = resolved
        }
        save()
    }

    func profile() -> LearnerProfile {
        if let profile = fetch(LearnerProfile.self).first {
            return profile
        }
        let created = LearnerProfile()
        context.insert(created)
        save()
        return created
    }

    func updateProfile(_ body: (LearnerProfile) -> Void) {
        body(profile())
        save()
    }

    func patternRows() -> [PatternProgress] {
        fetch(PatternProgress.self)
    }

    func patternStates(now: Date = Date()) -> [ReviewState] {
        patternRows().map { row in
            row.state(order: Curriculum.pattern(id: row.patternID)?.order ?? 0)
        }
    }

    func reviewPattern(id: String, quality: Int, now: Date = Date()) {
        guard let row = patternRows().first(where: { $0.patternID == id }) else { return }
        let order = Curriculum.pattern(id: id)?.order ?? 0
        row.apply(ProgressEngine.apply(quality: quality, to: row.state(order: order), now: now))
        save()
    }

    func bumpCycle(patternIDs: [String]) {
        let ids = Set(patternIDs)
        for row in patternRows() where ids.contains(row.patternID) {
            row.cycle += 1
        }
        save()
    }

    func ensureVocab(pack: VocabPack) {
        let existing = Set(fetch(VocabProgress.self).map(\.itemID))
        for item in pack.items where !existing.contains(item.id) {
            context.insert(VocabProgress(itemID: item.id, packID: pack.id))
        }
        save()
    }

    func vocabStates(packID: String, now: Date = Date()) -> [ReviewState] {
        fetch(VocabProgress.self).filter { $0.packID == packID }.map { $0.state() }
    }

    func reviewVocab(itemID: String, quality: Int, now: Date = Date()) {
        guard let row = fetch(VocabProgress.self).first(where: { $0.itemID == itemID }) else { return }
        row.apply(ProgressEngine.apply(quality: quality, to: row.state(), now: now))
        save()
    }

    func recordStory(_ story: Story, mode: String, correct: Int, total: Int) {
        let repeatPlay = heardRecently(story.id)
        context.insert(StoryRecord(
            storyID: story.id,
            title: story.title,
            topic: story.topic,
            mode: mode,
            correct: correct,
            total: total
        ))
        if !repeatPlay {
            applyComprehension(correct: correct, total: total)
        }
        save()
    }

    /// Moves the shared level one step after a comprehension score. Stories and tutor checks both call this.
    func noteComprehension(correct: Int, total: Int) {
        applyComprehension(correct: correct, total: total)
        save()
    }

    func recordSession(mode: String, startedAt: Date, summary: String) {
        context.insert(StudySession(mode: mode, startedAt: startedAt, summary: summary))
        save()
    }

    func insight() -> String {
        ProgressEngine.insight(headlineRows())
    }

    func recommendation() -> String {
        let next = SessionPlanner.nextStates(patternStates(), now: Date(), limit: 1).first
        let name = next.flatMap { Curriculum.pattern(id: $0.patternID)?.title }
        return ProgressEngine.recommendation(nextPatternName: name)
    }

    func learnerContext() -> LearnerContext {
        let person = profile()
        let rows = headlineRows()
        return LearnerContext(
            name: person.name,
            focusTopic: person.focusTopic,
            level: person.level.rawValue,
            shakyPatterns: rows.filter { $0.band == .shaky }.map(\.name),
            solidPatterns: rows.filter { $0.band == .solid }.map(\.name),
            shakyPatternIDs: patternStates().filter { ProgressEngine.band(for: $0) == .shaky }.map(\.patternID),
            knownPhrases: person.knownPhrases
        )
    }

    func vocabSolidCount() -> Int {
        fetch(VocabProgress.self).filter {
            ProgressEngine.band(strength: $0.strength, reviewCount: $0.reviewCount, successfulRecalls: $0.successfulRecalls) == .solid
        }.count
    }

    func recentStories() -> [StoryRecord] {
        fetch(StoryRecord.self).sorted { $0.heardAt > $1.heardAt }
    }

    private func applyComprehension(correct: Int, total: Int) {
        let current = profile().level
        let next = LearnerLevel.adjusted(current, correct: correct, total: total)
        guard next != current else { return }
        profile().level = next
    }

    private func heardRecently(_ storyID: String, within seconds: TimeInterval = 3600) -> Bool {
        let cutoff = Date().addingTimeInterval(-seconds)
        return recentStories().contains { $0.storyID == storyID && $0.heardAt >= cutoff }
    }

    private func headlineRows() -> [(name: String, band: MasteryBand)] {
        patternStates().compactMap { state in
            guard let title = Curriculum.pattern(id: state.patternID)?.title else { return nil }
            return (title, ProgressEngine.band(for: state))
        }
    }

    private func fetch<T: PersistentModel>(_ type: T.Type) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }

    private func save() {
        try? context.save()
    }
}
