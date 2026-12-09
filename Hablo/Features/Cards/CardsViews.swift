import Combine
import SwiftData
import SwiftUI

struct CardsHomeView: View {
    @Environment(\.hablo) private var palette
    @Environment(\.modelContext) private var context
    @Query private var profiles: [LearnerProfile]
    @State private var topic = ""

    private var enabled: Set<String> { profiles.first?.enabledPackIDs ?? [] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                NavigationLink {
                    CardsSessionView(pack: nil)
                } label: {
                    HabloCard {
                        HStack(spacing: 12) {
                            Image(systemName: "rectangle.on.rectangle.angled")
                                .font(.title2)
                                .foregroundStyle(palette.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Patterns")
                                    .font(.title2)
                                    .foregroundStyle(palette.ink)
                                if !topic.isEmpty {
                                    Text(topic)
                                        .font(.subheadline)
                                        .foregroundStyle(palette.muted)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundStyle(palette.muted)
                        }
                    }
                }
                .buttonStyle(HabloTapStyle())
                .accessibilityIdentifier("cards.patterns")

                Text("Vocab")
                    .font(.headline)
                    .padding(.top, 8)

                ForEach(VocabCatalog.packs) { pack in
                    HabloCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Toggle(isOn: binding(for: pack.id)) {
                                Text(pack.title)
                                    .foregroundStyle(palette.ink)
                            }
                            if enabled.contains(pack.id) {
                                NavigationLink {
                                    CardsSessionView(pack: pack)
                                } label: {
                                    Text("Practice")
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(palette.accent)
                                        .padding(.vertical, 8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(HabloTapStyle())
                                .accessibilityIdentifier("cards.practice.\(pack.id)")
                            }
                        }
                    }
                }
            }
            .padding(24)
        }
        .habloPaper()
        .navigationTitle("Cards")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let store = ProgressStore(context: context)
            topic = SessionOpener.cards(
                states: store.patternStates(),
                context: store.learnerContext(),
                pack: nil
            ).topic
        }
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
                } else if !model.began {
                    Text(model.topic)
                        .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                        .foregroundStyle(palette.ink)
                    Button {
                        model.begin()
                    } label: {
                        Text("Start")
                            .font(.system(.title3, design: .rounded).weight(.medium))
                            .foregroundStyle(palette.accentInk)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(palette.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(HabloTapStyle())
                    .accessibilityIdentifier("cards.start")
                } else if let exercise = model.current {
                    if !model.topic.isEmpty {
                        Text(model.topic)
                            .font(.subheadline)
                            .foregroundStyle(palette.muted)
                    }
                    card(exercise)
                } else {
                    Text("None yet")
                        .foregroundStyle(palette.muted)
                }
            }
            .padding(24)
        }
        .habloPaper()
        .navigationTitle(pack?.title ?? "Patterns")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            model.load(store: ProgressStore(context: context), pack: pack)
        }
        .onDisappear {
            model.shutdown()
            model.commit(store: ProgressStore(context: context), pack: pack)
        }
    }

    private func card(_ exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            if let pattern = model.introPattern {
                Text(pattern.title)
                    .font(.system(.title, design: .rounded).weight(.semibold))
                    .foregroundStyle(palette.ink)
                Text(pattern.summary)
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    model.dismissIntro()
                } label: {
                    Text("Go")
                        .font(.system(.title3, design: .rounded).weight(.medium))
                        .foregroundStyle(palette.accentInk)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(palette.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(HabloTapStyle())
                .accessibilityIdentifier("cards.go")
            } else {
                Text(cue(exercise))
                    .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(question(for: exercise))
                    .font(.system(.title3, design: .rounded))
                    .foregroundStyle(palette.muted)

                if exercise.prefersTyping && !model.showChoices && model.feedback == nil {
                    TextField("Your answer", text: $model.draft)
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    AccentKeys { model.draft.append($0) }
                    if !model.hearingNote.isEmpty {
                        Text(model.hearingNote)
                            .font(.subheadline)
                            .foregroundStyle(palette.muted)
                    }
                    HStack {
                        Button {
                            model.submit(store: ProgressStore(context: context))
                        } label: {
                            Text("Check")
                                .font(.system(.body, design: .rounded).weight(.medium))
                                .foregroundStyle(palette.accentInk)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(palette.accent, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(HabloTapStyle())
                        .accessibilityIdentifier("cards.check")
                        Button {
                            model.listen(store: ProgressStore(context: context))
                        } label: {
                            Text(model.sayTitle)
                                .font(.system(.body, design: .rounded))
                                .foregroundStyle(palette.ink)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(HabloTapStyle())
                        .disabled(model.hearing)
                        .accessibilityIdentifier("cards.say")
                        Button {
                            model.showChoices = true
                        } label: {
                            Text("Choices")
                                .font(.system(.body, design: .rounded))
                                .foregroundStyle(palette.muted)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(HabloTapStyle())
                        .accessibilityIdentifier("cards.choices")
                    }
                } else {
                    ForEach(exercise.choices, id: \.self) { choice in
                        Button {
                            if model.feedback == nil {
                                model.choose(choice, store: ProgressStore(context: context))
                            }
                        } label: {
                            Text(choice)
                                .font(HabloFont.spanish(.title3))
                                .foregroundStyle(choiceInk(choice, exercise: exercise))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                                .background(choiceFill(choice, exercise: exercise), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.line))
                                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(HabloTapStyle())
                        .disabled(model.feedback != nil)
                    }
                    if model.feedback == nil {
                        if !model.hearingNote.isEmpty {
                            Text(model.hearingNote)
                                .font(.subheadline)
                                .foregroundStyle(palette.muted)
                        }
                        Button {
                            model.listen(store: ProgressStore(context: context))
                        } label: {
                            Text(model.sayTitle)
                                .font(.system(.body, design: .rounded))
                                .foregroundStyle(palette.ink)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(HabloTapStyle())
                        .disabled(model.hearing)
                    }
                }

                if model.feedback != nil {
                    Text(exercise.explanation)
                        .font(.system(.body, design: .rounded))
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        model.advance(store: ProgressStore(context: context), pack: pack)
                    } label: {
                        Text(model.index + 1 >= model.exercises.count ? "Finish" : "Continue")
                            .font(.system(.title3, design: .rounded).weight(.medium))
                            .foregroundStyle(palette.accentInk)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(palette.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(HabloTapStyle())
                    .accessibilityIdentifier("cards.continue")
                }
            }
        }
    }

    private func cue(_ exercise: Exercise) -> String {
        let lines = exercise.prompt
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard let last = lines.last else { return exercise.prompt }
        return String(last)
    }

    private func question(for exercise: Exercise) -> String {
        let line = cue(exercise)
        if line.contains("___") || line.contains("¿") { return "¿En español?" }
        if exercise.patternID != nil || exercise.prefersTyping { return "How do you say this in Spanish?" }
        return "What does this mean?"
    }

    private func choiceFill(_ choice: String, exercise: Exercise) -> Color {
        guard model.feedback != nil else { return palette.card }
        if AnswerCheck.accepts(choice, answers: exercise.answers) {
            return Color(red: 0.22, green: 0.48, blue: 0.32)
        }
        if choice == model.picked {
            return palette.bright
        }
        return palette.card
    }

    private func choiceInk(_ choice: String, exercise: Exercise) -> Color {
        guard model.feedback != nil else { return palette.ink }
        if AnswerCheck.accepts(choice, answers: exercise.answers) || choice == model.picked {
            return palette.accentInk
        }
        return palette.ink
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(model.correct) of \(model.exercises.count)")
                .font(.title2)
                .foregroundStyle(palette.ink)
            Button {
                dismiss()
            } label: {
                Text("Done")
                    .font(.system(.title3, design: .rounded).weight(.medium))
                    .foregroundStyle(palette.accentInk)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(palette.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(HabloTapStyle())
            .accessibilityIdentifier("cards.done")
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
    @Published var picked: String?
    @Published var hearing = false
    @Published var hearingNote = ""
    @Published var micLive = false
    @Published var inputLevel: Float = 0
    @Published var began = false
    @Published var topic = ""
    @Published var correct = 0
    @Published var finished = false
    @Published private var introduced: Set<String> = []

    private let started = Date()
    private let capture = SpeechCapture()
    private var micBag = Set<AnyCancellable>()

    init() {
        capture.$isLive.sink { [weak self] live in
            self?.micLive = live
        }.store(in: &micBag)
        capture.$inputLevel.sink { [weak self] level in
            self?.inputLevel = level
        }.store(in: &micBag)
    }

    var sayTitle: String {
        guard hearing else { return "Say it" }
        return micLive ? "Listening" : "…"
    }
    private let speech = SpeechPlayback()
    private var opening: SessionBrief?
    private var loaded = false
    private var saved = false
    private var listenTask: Task<Void, Never>?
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

    var introPattern: LearningPattern? {
        guard let id = current?.patternID, !introduced.contains(id) else { return nil }
        return Curriculum.pattern(id: id)
    }

    func dismissIntro() {
        if let id = current?.patternID {
            introduced.insert(id)
        }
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
        let context = store.learnerContext()
        let brief = SessionOpener.cards(states: store.patternStates(), context: context, pack: pack)
        opening = brief
        topic = brief.topic
        speech.pace = AppSettings.playbackSpeed(for: LearnerLevel.resolve(context.level)).multiplier
    }

    func begin() {
        guard !began, !finished else { return }
        began = true
        let summary = introPattern?.summary
        Task {
            HabloAudioSession.playback()
            var pieces = opening?.speech ?? []
            if let summary, !summary.isEmpty {
                pieces.append(SpeechBit(text: summary, language: "en"))
            }
            if !pieces.isEmpty {
                await speech.speak(pieces: pieces)
            }
            dismissIntro()
            await speakPrompt()
        }
    }

    func speakPrompt() async {
        guard let exercise = current else { return }
        let lines = exercise.prompt
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let cue = lines.last.map { String($0) } ?? exercise.prompt
        let spanishCue = cue.range(of: "[áéíóúñ¿¡]", options: .regularExpression) != nil || cue.contains("___")
        let ask = spanishCue ? "¿En español?" : (exercise.patternID != nil || exercise.prefersTyping ? "How do you say this in Spanish?" : "What does this mean?")
        await speech.speak(pieces: [
            SpeechBit(text: ask, language: "en"),
            SpeechBit(text: cue, language: spanishCue ? "es" : "en")
        ])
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
        picked = choice
        draft = choice
        showChoices = true
        submit(store: store)
    }

    func listen(store: ProgressStore) {
        guard feedback == nil, !hearing else { return }
        hearing = true
        hearingNote = ""
        listenTask?.cancel()
        listenTask = Task {
            speech.stop()
            let ready = await capture.prepare()
            guard ready, !Task.isCancelled else {
                hearing = false
                if !Task.isCancelled { hearingNote = "Microphone is off." }
                return
            }
            if !capture.isLive {
                do { try capture.openSession() } catch {
                    hearing = false
                    hearingNote = "Microphone is off."
                    return
                }
            }
            let live = await capture.waitUntilLive()
            guard live, !Task.isCancelled else {
                hearing = false
                if !Task.isCancelled { hearingNote = "Microphone is off." }
                return
            }
            micLive = true
            MicCue.ready()
            let hints = (current?.answers ?? []) + (current?.choices ?? [])
            let utterance = await capture.takeTurn(hints: hints, emptyAfter: 6)
            hearing = false
            guard !Task.isCancelled, feedback == nil, let exercise = current else { return }
            var lines = utterance.apple.lines
            if utterance.hadSpeech, !utterance.wav.isEmpty,
               let server = await TutorRouter.transcribe(wav: utterance.wav, prompt: hints.joined(separator: ", ")) {
                lines.insert(server, at: 0)
            }
            if lines.isEmpty { lines = [utterance.apple.best] }
            if let match = exercise.choices.first(where: { choice in
                AnswerCheck.hears(lines, answer: choice) || lines.contains { AnswerCheck.accepts($0, answers: [choice]) }
            }) {
                choose(match, store: store)
            } else if let best = lines.first, !best.isEmpty {
                draft = best
                submit(store: store)
            }
        }
    }

    func stopListening() {
        listenTask?.cancel()
        capture.cancelTurn()
        speech.stop()
        hearing = false
    }

    func shutdown() {
        stopListening()
        capture.closeSession()
    }

    func advance(store: ProgressStore, pack: VocabPack?) {
        feedback = nil
        picked = nil
        draft = ""
        showChoices = false
        hearingNote = ""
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
