import SwiftData
import SwiftUI

struct CardsHomeView: View {
    @Environment(\.hablo) private var palette
    @Environment(\.modelContext) private var context
    @Query private var profiles: [LearnerProfile]

    private var enabled: Set<String> { profiles.first?.enabledPackIDs ?? [] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("About 5–10 minutes. Leave whenever you want. Nothing is counted as a streak.")
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)

                NavigationLink {
                    CardsSessionView(pack: nil)
                } label: {
                    HabloCard {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Patterns and tricks")
                                .font(.title2)
                                .foregroundStyle(palette.ink)
                            Text("Cognate rules, endings, and the verb families. This is the main path.")
                                .font(.subheadline)
                                .foregroundStyle(palette.muted)
                        }
                    }
                }
                .buttonStyle(.plain)

                Text("Vocab lists")
                    .font(.headline)
                    .padding(.top, 8)
                Text("Animals, food, the house, repairs. Off unless you want the list.")
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)

                ForEach(VocabCatalog.packs) { pack in
                    HabloCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Toggle(isOn: binding(for: pack.id)) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pack.title)
                                        .foregroundStyle(palette.ink)
                                    Text(pack.blurb)
                                        .font(.caption)
                                        .foregroundStyle(palette.muted)
                                }
                            }
                            if enabled.contains(pack.id) {
                                NavigationLink("Practice \(pack.title)") {
                                    CardsSessionView(pack: pack)
                                }
                                .font(.body.weight(.medium))
                            }
                        }
                    }
                }
            }
            .padding(24)
        }
        .background(palette.paper.ignoresSafeArea())
        .navigationTitle("Cards")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func binding(for packID: String) -> Binding<Bool> {
        Binding(
            get: { enabled.contains(packID) },
            set: { isOn in
                ProgressStore(context: context).updateProfile { profile in
                    var ids = profile.enabledPackIDs
                    if isOn { ids.insert(packID) } else { ids.remove(packID) }
                    profile.enabledPackIDs = ids
                }
            }
        )
    }
}

struct CardsSessionView: View {
    @Environment(\.hablo) private var palette
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = CardsSessionModel()
    var pack: VocabPack?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if model.finished {
                    summary
                } else if let exercise = model.current {
                    card(exercise)
                } else {
                    Text("Nothing is queued.")
                        .foregroundStyle(palette.muted)
                }
            }
            .padding(24)
        }
        .background(palette.paper.ignoresSafeArea())
        .navigationTitle(pack?.title ?? "Patterns")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            model.load(store: ProgressStore(context: context), pack: pack)
        }
        .onDisappear {
            model.commit(store: ProgressStore(context: context), pack: pack)
        }
    }

    private func card(_ exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Card \(model.index + 1) of \(model.exercises.count)")
                .font(.subheadline)
                .foregroundStyle(palette.muted)
            Text(exercise.prompt)
                .font(HabloFont.spanish(.title2))
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(exercise.hint)
                .font(.subheadline)
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)

            if model.feedback == nil {
                if exercise.prefersTyping && !model.showChoices {
                    TextField("Your answer", text: $model.draft)
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    AccentKeys { model.draft.append($0) }
                    Button("Check") { model.submit(store: ProgressStore(context: context)) }
                        .buttonStyle(.borderedProminent)
                    Button("Show choices") { model.showChoices = true }
                        .foregroundStyle(palette.muted)
                } else {
                    ForEach(exercise.choices, id: \.self) { choice in
                        Button(choice) {
                            model.choose(choice, store: ProgressStore(context: context))
                        }
                        .font(HabloFont.spanish(.title3))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.line))
                    }
                }
            } else {
                feedback(exercise)
            }
        }
    }

    private func feedback(_ exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            switch model.feedback {
            case .right:
                Text("That's it.")
                    .font(.title3)
                    .foregroundStyle(palette.solid)
            case .wrong(let answer):
                Text(answer)
                    .font(HabloFont.spanish(.title2))
                    .foregroundStyle(palette.ink)
            case nil:
                EmptyView()
            }
            Text(exercise.explanation)
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button(model.index + 1 >= model.exercises.count ? "Finish" : "Continue") {
                model.advance(store: ProgressStore(context: context), pack: pack)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(model.correct) of \(model.exercises.count) came back easily.")
                .font(.title2)
                .foregroundStyle(palette.ink)
            Text("The shaky ones stay on the list. Come back whenever.")
                .foregroundStyle(palette.muted)
            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
        }
    }
}

@MainActor
final class CardsSessionModel: ObservableObject {
    @Published var exercises: [Exercise] = []
    @Published var index = 0
    @Published var draft = ""
    @Published var showChoices = false
    @Published var feedback: Feedback?
    @Published var correct = 0
    @Published var finished = false

    private let started = Date()
    private var loaded = false
    private var saved = false
    private var tallies: [String: Tally] = [:]

    private struct Tally {
        var correct = 0
        var total = 0
        var vocab = false
    }

    enum Feedback: Equatable {
        case right
        case wrong(answer: String)
    }

    var current: Exercise? {
        exercises.indices.contains(index) ? exercises[index] : nil
    }

    func load(store: ProgressStore, pack: VocabPack?) {
        guard !loaded else { return }
        loaded = true
        if let pack {
            store.ensureVocab(pack: pack)
            exercises = SessionPlanner.vocabSession(pack: pack, states: store.vocabStates(packID: pack.id), now: Date())
        } else {
            exercises = SessionPlanner.cardSession(
                states: store.patternStates(),
                focus: store.profile().focusTopic,
                now: Date()
            )
            store.bumpCycle(patternIDs: exercises.compactMap(\.patternID))
        }
        if exercises.isEmpty { finished = true }
    }

    func submit(store: ProgressStore) {
        guard feedback == nil, let exercise = current else { return }
        let ok = AnswerCheck.accepts(draft, answers: exercise.answers)
        let helped = exercise.prefersTyping && showChoices
        if ok {
            if !helped { correct += 1 }
            feedback = .right
            tally(exercise, correct: !helped)
        } else {
            feedback = .wrong(answer: exercise.answers[0])
            tally(exercise, correct: false)
        }
    }

    func choose(_ choice: String, store: ProgressStore) {
        draft = choice
        showChoices = true
        submit(store: store)
    }

    func advance(store: ProgressStore, pack: VocabPack?) {
        feedback = nil
        draft = ""
        showChoices = false
        if index + 1 >= exercises.count {
            finished = true
            commit(store: store, pack: pack)
        } else {
            index += 1
        }
    }

    func commit(store: ProgressStore, pack: VocabPack?) {
        guard !saved, !tallies.isEmpty else { return }
        saved = true
        for (key, tally) in tallies {
            let quality = Self.quality(correct: tally.correct, total: tally.total)
            if tally.vocab {
                store.reviewVocab(itemID: key, quality: quality)
            } else {
                store.reviewPattern(id: key, quality: quality)
            }
        }
        saveSession(store: store, pack: pack)
    }

    private static func quality(correct: Int, total: Int) -> Int {
        guard total > 0 else { return 2 }
        let ratio = Double(correct) / Double(total)
        if ratio >= 0.85 { return 5 }
        if ratio >= 0.65 { return 4 }
        if ratio >= 0.4 { return 3 }
        return 2
    }

    private func tally(_ exercise: Exercise, correct: Bool) {
        let key: String
        let vocab: Bool
        switch exercise.kind {
        case .pattern(let id):
            key = id
            vocab = false
        case .vocab(_, let itemID):
            key = itemID
            vocab = true
        }
        var tally = tallies[key] ?? Tally(vocab: vocab)
        tally.total += 1
        if correct { tally.correct += 1 }
        tallies[key] = tally
    }

    private func saveSession(store: ProgressStore, pack: VocabPack?) {
        let summary: String
        if let pack {
            summary = "\(correct) of \(exercises.count) came back easily. \(pack.title)"
        } else {
            let titles = Set(exercises.compactMap { exercise -> String? in
                guard let id = exercise.patternID else { return nil }
                return Curriculum.pattern(id: id)?.title
            })
            summary = "\(correct) of \(exercises.count) came back easily. \(titles.sorted().joined(separator: ", "))"
        }
        store.recordSession(mode: "cards", startedAt: started, summary: summary)
    }
}
