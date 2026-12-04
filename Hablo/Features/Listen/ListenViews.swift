import SwiftData
import SwiftUI

struct ListenLibraryView: View {
    @Environment(\.hablo) private var palette
    @Environment(\.modelContext) private var context
    @Query private var profiles: [LearnerProfile]
    @State private var making = false
    @State private var offlineNote = false
    @State private var fresh: Story?
    @State private var featured: Story?

    private var focus: String { profiles.first?.focusTopic ?? "Everyday life" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let featured {
                    Text(featured.title)
                        .font(HabloFont.spanish(.title2))
                        .foregroundStyle(palette.ink)
                    Text(featured.summary)
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                    NavigationLink("Start") {
                        ListenPlayerView(story: featured)
                    }
                    .buttonStyle(.borderedProminent)
                }
                if offlineNote {
                    Text("On this phone")
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                }
                if AppSettings.hasWorker {
                    Button(making ? "Making a story…" : "New story") {
                        Task { await makeStory() }
                    }
                    .buttonStyle(.bordered)
                    .disabled(making)
                }
                if let fresh {
                    storyLink(fresh, fits: true)
                }
                ForEach(SampleStories.all) { story in
                    storyLink(story, fits: fits(story))
                }
            }
            .padding(24)
        }
        .background(palette.paper.ignoresSafeArea())
        .navigationTitle("Listen")
        .navigationBarTitleDisplayMode(.inline)
        .task { await prepareFeatured() }
    }

    private func prepareFeatured() async {
        let story = SampleStories.matching(focus: focus).first ?? SampleStories.cafe
        featured = story
        guard let line = story.segments.first?.text else { return }
        if let audio = await TutorRouter.audio(for: line) {
            PreparedSpeech.store(text: line, data: audio)
        }
    }

    private func storyLink(_ story: Story, fits: Bool) -> some View {
        NavigationLink {
            ListenPlayerView(story: story)
        } label: {
            HabloCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text(story.title)
                        .font(HabloFont.spanish(.title3))
                        .foregroundStyle(palette.ink)
                    Text(story.summary)
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if fits {
                        Text("Fits your focus")
                            .font(.caption)
                            .foregroundStyle(palette.accent)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func fits(_ story: Story) -> Bool {
        story.topicKeywords.contains { AnswerCheck.normalize(focus).contains(AnswerCheck.normalize($0)) }
    }

    private func makeStory() async {
        making = true
        defer { making = false }
        let result = await TutorRouter.story(context: ProgressStore(context: context).learnerContext())
        fresh = result.story
        offlineNote = result.usedOffline
    }
}

struct ListenPlayerView: View {
    @Environment(\.hablo) private var palette
    @Environment(\.modelContext) private var context
    @StateObject private var model: ListenPlayerModel
    @State private var selectedWord: WordLookup?

    init(story: Story) {
        _model = StateObject(wrappedValue: ListenPlayerModel(story: story))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(model.story.title)
                    .font(HabloFont.spanish(.title2))
                    .foregroundStyle(palette.ink)
                Text("Part \(model.segmentIndex + 1) of \(model.story.segments.count)")
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)

                if model.phase == .question, let question = model.question {
                    Text(question.prompt)
                        .font(HabloFont.spanish(.title3))
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(question.choices.enumerated()), id: \.offset) { index, choice in
                        Button(choice) { model.answer(index, store: ProgressStore(context: context)) }
                            .font(HabloFont.spanish(.body))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .background(background(for: index), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .foregroundStyle(palette.ink)
                    }
                    if let note = model.questionNote {
                        Text(note)
                            .foregroundStyle(palette.muted)
                    }
                } else if model.phase == .done {
                    Text(model.closing)
                        .font(.title3)
                        .foregroundStyle(palette.ink)
                    Text("\(model.correct) of \(model.asked).")
                        .foregroundStyle(palette.muted)
                } else {
                    Text(model.phase == .paused ? "Paused" : "Playing")
                        .foregroundStyle(palette.muted)
                    Button(model.phase == .paused ? "Resume" : "Pause") {
                        model.togglePause()
                    }
                    .buttonStyle(.bordered)
                }

                Toggle("Transcript", isOn: $model.showTranscript)
                    .foregroundStyle(palette.ink)
                if model.showTranscript {
                    WordTokens(text: model.visibleText) { word in
                        selectedWord = WordLookup(word: word)
                    }
                }
            }
            .padding(24)
        }
        .background(palette.paper.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.play(store: ProgressStore(context: context)) }
        .onDisappear { model.stop() }
        .sheet(item: $selectedWord) { lookup in
            MeaningSheet(word: lookup.word, glossary: model.story.glossary)
        }
    }

    private func background(for index: Int) -> Color {
        guard let picked = model.pickedIndex else { return palette.card }
        if index == model.question?.answerIndex { return palette.solid.opacity(0.25) }
        if index == picked { return palette.shaky.opacity(0.2) }
        return palette.card
    }
}

struct WordLookup: Identifiable {
    let word: String
    var id: String { word }
}

struct MeaningSheet: View {
    @Environment(\.hablo) private var palette
    @Environment(\.dismiss) private var dismiss
    let word: String
    let glossary: [Gloss]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(word)
                .font(HabloFont.spanish(.largeTitle))
                .foregroundStyle(palette.ink)
            if let meaning = WordBank.meaning(of: word, glossary: glossary) {
                Text(meaning)
                    .font(.title3)
                    .foregroundStyle(palette.muted)
            }
            Button("Close") { dismiss() }
                .buttonStyle(.bordered)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.paper.ignoresSafeArea())
    }
}

@MainActor
final class ListenPlayerModel: ObservableObject {
    enum Phase { case playing, paused, question, done }

    let story: Story
    @Published var segmentIndex = 0
    @Published var phase: Phase = .playing
    @Published var showTranscript = false
    @Published var questionNote: String?
    @Published var pickedIndex: Int?
    @Published var correct = 0
    @Published var asked = 0

    private let speech = SpeechPlayback()
    private var startedPlay = false
    private var saved = false
    private var advanceWait: CheckedContinuation<Void, Never>?

    init(story: Story) {
        self.story = story
        speech.rate = AppSettings.speechRate
    }

    var question: ComprehensionQuestion? {
        guard story.segments.indices.contains(segmentIndex) else { return nil }
        return story.segments[segmentIndex].question
    }

    var visibleText: String {
        guard story.segments.indices.contains(segmentIndex) else { return "" }
        return story.segments[segmentIndex].text
    }

    var closing: String {
        correct == asked ? "You followed it." : "You have the shape of it."
    }

    func play(store: ProgressStore) async {
        guard !startedPlay else { return }
        startedPlay = true
        HabloAudioSession.playback()
        let brief = SessionOpener.listen(story)
        await speech.speak(pieces: brief.speech)
        while segmentIndex < story.segments.count {
            if Task.isCancelled { return }
            let segment = story.segments[segmentIndex]
            phase = .playing
            let audio: Data?
            if let cached = PreparedSpeech.clip(for: segment.text) {
                audio = cached
            } else {
                audio = await TutorRouter.audio(for: segment.text)
            }
            if Task.isCancelled { return }
            await speech.speak(segment.text, audio: audio)
            if phase == .paused {
                await waitForAdvance()
            }
            if Task.isCancelled { return }
            if let question = segment.question {
                phase = .question
                asked += 1
                await speech.speak(question.prompt)
                if Task.isCancelled { return }
                await waitForAdvance()
            }
            if segmentIndex + 1 < story.segments.count {
                segmentIndex += 1
            } else {
                break
            }
        }
        phase = .done
        save(store: store)
        HabloAudioSession.end()
    }

    func togglePause() {
        if phase == .playing {
            phase = .paused
            speech.stop()
        } else if phase == .paused {
            phase = .playing
            resumeAdvance()
        }
    }

    private func waitForAdvance() async {
        await withCheckedContinuation { (wait: CheckedContinuation<Void, Never>) in
            advanceWait = wait
        }
    }

    private func resumeAdvance() {
        advanceWait?.resume()
        advanceWait = nil
    }

    func answer(_ index: Int, store: ProgressStore) {
        guard phase == .question, pickedIndex == nil, let question else { return }
        pickedIndex = index
        if index == question.answerIndex {
            correct += 1
            questionNote = "Yes."
        } else {
            questionNote = question.answer
        }
        Task {
            try? await Task.sleep(nanoseconds: 700_000_000)
            pickedIndex = nil
            questionNote = nil
            resumeAdvance()
        }
    }

    func stop() {
        speech.stop()
        resumeAdvance()
        HabloAudioSession.end()
    }

    private func save(store: ProgressStore) {
        guard !saved else { return }
        saved = true
        store.recordStory(story, mode: "listen", correct: correct, total: asked)
        store.recordSession(mode: "listen", startedAt: Date(), summary: "\(story.title). \(correct) of \(asked).")
    }
}
