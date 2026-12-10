import Combine
import SwiftData
import SwiftUI

struct DriveView: View {
    @Environment(\.hablo) private var palette
    @Environment(\.modelContext) private var context
    @StateObject private var model = DriveSessionModel()

    var body: some View {
        VStack(spacing: 28) {
            HStack(spacing: 12) {
                Text(model.status)
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(palette.ink)
                if model.phase == .listening {
                    MicMeter(level: model.inputLevel, live: model.micLive)
                }
            }
            .frame(maxWidth: .infinity)
            if !model.topic.isEmpty {
                Text(model.topic)
                    .font(.title3)
                    .foregroundStyle(palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button {
                model.primaryTap(store: ProgressStore(context: context))
            } label: {
                Text(model.buttonTitle)
                    .font(.largeTitle.weight(.medium))
                    .foregroundStyle(palette.accentInk)
                    .frame(maxWidth: .infinity, minHeight: 220)
                    .background(palette.accent, in: RoundedRectangle(cornerRadius: 36, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
            }
            .buttonStyle(HabloTapStyle())
            .accessibilityLabel(model.buttonTitle)
            .accessibilityIdentifier("drive.start")

            if model.showWords, !model.caption.isEmpty {
                Text(model.caption)
                    .font(HabloFont.spanish(.body))
                    .foregroundStyle(palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !model.choices.isEmpty {
                ForEach(model.choices, id: \.self) { choice in
                    Button {
                        model.choose(choice)
                    } label: {
                        Text(choice)
                            .font(.title3)
                            .foregroundStyle(palette.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .background(palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(HabloTapStyle())
                }
            }

            if model.phase == .needsTyping {
                TextField("Reply", text: $model.draft)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    model.sendTyped()
                } label: {
                    Text("Send")
                        .font(.system(.body, design: .rounded).weight(.medium))
                        .foregroundStyle(palette.accentInk)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(palette.accent, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(HabloTapStyle())
                .accessibilityIdentifier("drive.send")
            }

            if model.offlineNote {
                Text("Offline")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
            }

            PaceControl(pace: paceBinding) { model.replaySlow() }

            HStack(spacing: 16) {
                NavigationLink {
                    TutorView(handsFree: true)
                } label: {
                    Text("Lesson")
                        .font(.system(.title3, design: .rounded))
                        .foregroundStyle(palette.ink)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(HabloTapStyle())
                .accessibilityIdentifier("drive.lesson")
                Button {
                    model.storyTapped(store: ProgressStore(context: context))
                } label: {
                    Text("Story")
                        .font(.system(.title3, design: .rounded))
                        .foregroundStyle(palette.ink)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(HabloTapStyle())
                .accessibilityIdentifier("drive.story")
                Spacer()
                Button {
                    model.showWords.toggle()
                } label: {
                    Text(model.showWords ? "Hide words" : "Show words")
                        .font(.body)
                        .foregroundStyle(palette.muted)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(HabloTapStyle())
                Spacer()
                Button {
                    model.end(store: ProgressStore(context: context))
                } label: {
                    Text("End")
                        .font(.title3)
                        .foregroundStyle(palette.accent)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(HabloTapStyle())
                .accessibilityIdentifier("drive.end")
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .habloPaper()
        .navigationTitle("Drive")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.prepare(store: ProgressStore(context: context)) }
        .onDisappear { model.end(store: ProgressStore(context: context)) }
    }

    private var paceBinding: Binding<PlaybackSpeed> {
        Binding(
            get: { model.pace },
            set: { model.setPace($0) }
        )
    }
}

@MainActor
final class DriveSessionModel: ObservableObject {
    enum Phase: Equatable { case ready, speaking, listening, thinking, needsTyping }

    @Published var phase: Phase = .ready
    @Published var status = "Ready"
    @Published var topic = ""
    @Published var caption = ""
    @Published var showWords = false
    @Published var draft = ""
    @Published var choices: [String] = []
    @Published var offlineNote = false
    @Published var pace: PlaybackSpeed = .slow
    @Published var micLive = false
    @Published var inputLevel: Float = 0

    private let speech = SpeechPlayback()
    private let capture = SpeechCapture()
    private var micBag = Set<AnyCancellable>()
    private var loop: Task<Void, Never>?
    private var listenWait: CheckedContinuation<String, Never>?
    private var typeWait: CheckedContinuation<String, Never>?
    private var history: [ChatLine] = []
    private var started = Date()
    private var ended = false
    private var didSpeak = false
    private var preparedStory: (story: Story, usedOffline: Bool)?
    private var opening: SessionBrief?
    private var warmUp: Task<Void, Never>?
    private var activeStory: Story?
    private var storyCorrect = 0
    private var storyAsked = 0
    private var paceTouched = false
    private var replay = false
    private var oncePace: Float?
    private var helpStep = 0
    private var chunkIndex = 0
    private var lastTutorSay = ""

    init() {
        capture.$isLive.sink { [weak self] live in
            guard let self else { return }
            self.micLive = live
            if self.phase == .listening {
                self.status = live ? "Listening" : "…"
            }
        }.store(in: &micBag)
        capture.$inputLevel.sink { [weak self] level in
            self?.inputLevel = level
        }.store(in: &micBag)
    }

    var buttonTitle: String {
        switch phase {
        case .ready: return "Start"
        case .listening: return micLive ? "Listening" : "…"
        case .speaking: return "Speaking"
        case .thinking: return "…"
        case .needsTyping: return "Type"
        }
    }

    func setPace(_ pace: PlaybackSpeed) {
        paceTouched = true
        self.pace = pace
        speech.pace = pace.multiplier
        AppSettings.setPlaybackSpeed(pace)
    }

    func replaySlow() {
        oncePace = 0.6
        if speech.isBusy {
            replay = true
            speech.stop()
        } else if !caption.isEmpty {
            Task { await self.speak(self.caption) }
        }
    }

    func prepare(store: ProgressStore) {
        let context = store.learnerContext()
        if !paceTouched {
            pace = AppSettings.playbackSpeed(for: LearnerLevel.resolve(context.level))
            speech.pace = pace.multiplier
        }
        let brief = SessionOpener.talk(context)
        if topic.isEmpty { topic = brief.topic }
        opening = brief
        guard warmUp == nil else { return }
        let rendered = SpeechPace.elevenSpeed(pace.multiplier)
        warmUp = Task {
            async let mic = capture.prepare()
            if let audio = await TutorRouter.audio(for: brief.say, speed: pace.multiplier) {
                PreparedSpeech.store(text: brief.say, speed: rendered, data: audio)
            }
            let story = await TutorRouter.story(context: store.learnerContext())
            if preparedStory == nil { preparedStory = story }
            _ = await mic
        }
    }

    func primaryTap(store: ProgressStore) {
        switch phase {
        case .ready:
            begin { await self.runConversation(store: store, followUp: nil) }
        case .listening:
            capture.releaseTurn()
        case .speaking:
            speech.stop()
        case .thinking, .needsTyping:
            break
        }
    }

    func storyTapped(store: ProgressStore) {
        loop?.cancel()
        speech.stop()
        releaseWaits(with: "")
        phase = .thinking
        status = "One moment"
        begin { await self.runStory(store: store) }
    }

    func sendTyped() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""
        resume(text: text, typed: true)
    }

    func choose(_ choice: String) {
        choices = []
        resume(text: choice, typed: true)
        capture.cancelTurn()
    }

    func end(store: ProgressStore) {
        guard !ended else { return }
        ended = true
        loop?.cancel()
        speech.stop()
        capture.stop()
        releaseWaits(with: "")
        if let story = activeStory, storyAsked > 0 {
            store.recordStory(story, mode: "drive", correct: storyCorrect, total: storyAsked)
            activeStory = nil
        }
        if didSpeak || storyAsked > 0 {
            store.recordSession(mode: "drive", startedAt: started, summary: caption.isEmpty ? "Drive session" : String(caption.prefix(140)))
        }
        HabloAudioSession.end()
        phase = .ready
        status = "Ready"
    }

    private func begin(_ work: @escaping () async -> Void) {
        loop?.cancel()
        ended = false
        started = Date()
        didSpeak = false
        speech.pace = pace.multiplier
        loop = Task { await work() }
    }

    private func runConversation(store: ProgressStore, followUp: String?) async {
        HabloAudioSession.conversation()
        async let micReady = capture.prepare()
        if let followUp {
            lastTutorSay = followUp
            await speak(followUp)
        } else {
            let brief = opening ?? SessionOpener.talk(store.learnerContext())
            topic = brief.topic
            phase = .speaking
            status = "Speaking"
            caption = brief.say
            lastTutorSay = brief.say
            didSpeak = true
            let rendered = SpeechPace.elevenSpeed(pace.multiplier)
            speech.renderedPace = rendered
            if let audio = PreparedSpeech.clip(for: brief.say, speed: rendered) {
                await speech.speak(brief.say, audio: audio, renderedPace: rendered)
            } else {
                await speech.speak(pieces: brief.speech)
            }
            if replay && !ended && !Task.isCancelled {
                replay = false
                await speak(brief.say)
            }
        }
        let allowed = await micReady
        if allowed {
            try? capture.openSession()
        } else {
            capture.markUnavailable()
        }
        if Task.isCancelled { return }
        while !Task.isCancelled && !ended {
            let heard = await nextUtterance(emptyAfter: 7)
            if Task.isCancelled || ended { return }
            let trimmed = heard.trimmingCharacters(in: .whitespacesAndNewlines)
            let command = HelpCommandDetector.detect(trimmed)
            if trimmed.isEmpty || command != nil {
                advanceHelp(command)
                if command == .slower || command == .again || helpStep == 1 {
                    oncePace = 0.6
                }
                if helpStep == 1 {
                    let turn = HelpLadder.reply(step: 1, lastSay: lastTutorSay)
                    await speak(turn.say)
                    continue
                }
                let help = TutorHelp(kind: command?.rawValue ?? "silence", step: helpStep, lastSay: lastTutorSay, chunk: chunkIndex)
                let outcome = await TutorRouter.reply(
                    history: history,
                    userText: trimmed.isEmpty ? "…" : trimmed,
                    context: store.learnerContext(),
                    help: help
                )
                offlineNote = outcome.usedOffline || offlineNote
                if outcome.turn.pace == "slow" { oncePace = 0.6 }
                history.append(ChatLine(role: "user", text: trimmed.isEmpty ? "…" : trimmed))
                history.append(ChatLine(role: "tutor", text: outcome.turn.say, correction: outcome.turn.correction))
                await speak(outcome.turn.say)
                continue
            }
            helpStep = 0
            chunkIndex = 0
            history.append(ChatLine(role: "user", text: trimmed))
            phase = .thinking
            status = "One moment"
            let prior = Array(history.dropLast())
            let outcome = await TutorRouter.reply(history: prior, userText: trimmed, context: store.learnerContext())
            offlineNote = outcome.usedOffline || offlineNote
            history.append(ChatLine(role: "tutor", text: outcome.turn.say, correction: outcome.turn.correction))
            lastTutorSay = outcome.turn.say
            if outcome.turn.pace == "slow" { oncePace = 0.6 }
            await speak(outcome.turn.say)
        }
    }

    private func runStory(store: ProgressStore) async {
        HabloAudioSession.conversation()
        async let micReady = capture.prepare()
        let result: (story: Story, usedOffline: Bool)
        if let preparedStory {
            result = preparedStory
        } else {
            result = await TutorRouter.story(context: store.learnerContext())
        }
        preparedStory = nil
        if Task.isCancelled || ended { return }
        let brief = SessionOpener.listen(result.story)
        topic = brief.topic
        phase = .speaking
        status = "Speaking"
        caption = brief.say
        didSpeak = true
        await speech.speak(pieces: brief.speech)
        let allowed = await micReady
        if allowed {
            try? capture.openSession()
        } else {
            capture.markUnavailable()
        }
        if Task.isCancelled || ended { return }
        activeStory = result.story
        offlineNote = result.usedOffline
        storyCorrect = 0
        storyAsked = 0
        for segment in result.story.segments {
            if Task.isCancelled { return }
            let audio = await TutorRouter.audio(for: segment.text, speed: pace.multiplier)
            await speak(segment.text, audio: audio)
            if Task.isCancelled { return }
            if let question = segment.question {
                storyAsked += 1
                if !capture.isAvailable {
                    choices = question.choices
                }
                await speak(question.prompt)
                let heard = await nextUtterance(hint: question.answer, emptyAfter: 7)
                if Task.isCancelled || ended { return }
                choices = []
                let stuck = heard.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || HelpCommandDetector.detect(heard) != nil
                if stuck {
                    oncePace = 0.6
                    await speak("Di: \(question.answer).")
                } else if AnswerCheck.hears([heard], answer: question.answer) {
                    storyCorrect += 1
                    await speak("Sí.")
                } else if !heard.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    await speak("Casi. \(question.answer).")
                }
            }
        }
        if let story = activeStory {
            store.recordStory(story, mode: "drive", correct: storyCorrect, total: storyAsked)
            activeStory = nil
        }
        let easy = LearnerLevel.resolve(store.learnerContext().level).rank <= 1
        await runConversation(store: store, followUp: easy ? "¿Te gusta la historia?" : "¿Qué te pareció la historia?")
    }

    private func speak(_ text: String, audio: Data? = nil) async {
        capture.tutorSpeaking(true)
        defer { capture.tutorSpeaking(false) }
        var clip = audio
        repeat {
            let desired = oncePace ?? pace.multiplier
            oncePace = nil
            let rendered = SpeechPace.elevenSpeed(desired)
            if clip == nil || abs(rendered - speech.renderedPace) > 0.01 {
                clip = await TutorRouter.audio(for: text, speed: desired)
            }
            let saved = speech.pace
            speech.pace = desired
            speech.renderedPace = rendered
            phase = .speaking
            status = "Speaking"
            caption = text
            didSpeak = true
            await speech.speak(text, audio: clip, renderedPace: rendered)
            speech.pace = saved
            let again = replay
            replay = false
            if !again || ended || Task.isCancelled { break }
            clip = nil
        } while !ended && !Task.isCancelled
    }

    private func advanceHelp(_ command: HelpCommand?) {
        switch command {
        case .slower, .again:
            if helpStep == 0 { helpStep = 1 }
        case .english:
            if helpStep < 3 {
                helpStep = 3
            } else if helpStep < 4 {
                helpStep = 4
            } else {
                chunkIndex += 1
            }
        case .meaning, nil:
            if helpStep < 4 {
                helpStep += 1
            } else {
                chunkIndex += 1
            }
        }
    }

    private func nextUtterance(hint: String = "", emptyAfter: TimeInterval? = 7) async -> String {
        if !capture.isAvailable {
            phase = .needsTyping
            status = "Type a reply"
            return await withCheckedContinuation { (wait: CheckedContinuation<String, Never>) in
                typeWait = wait
            }
        }
        speech.stop()
        let live = await capture.waitUntilLive()
        if Task.isCancelled || ended || !live {
            guard !Task.isCancelled, !ended else { return "" }
            phase = .needsTyping
            status = "Type a reply"
            return await withCheckedContinuation { (wait: CheckedContinuation<String, Never>) in
                typeWait = wait
            }
        }
        micLive = true
        phase = .listening
        status = "Listening"
        MicCue.ready()
        let hints = hint.isEmpty ? ["español"] : [hint]
        let utterance = await capture.takeTurn(hints: hints, emptyAfter: emptyAfter)
        if phase == .listening {
            phase = .thinking
            status = "One moment"
        }
        if !utterance.hadSpeech { return "" }
        if let server = await TutorRouter.transcribe(wav: utterance.wav, prompt: hints.joined(separator: ", ")) {
            return server
        }
        return utterance.apple.best
    }

    private func resume(text: String, typed: Bool) {
        if typed, let wait = typeWait {
            typeWait = nil
            wait.resume(returning: text)
        }
        if let wait = listenWait {
            listenWait = nil
            wait.resume(returning: text)
        }
    }

    private func releaseWaits(with text: String) {
        resume(text: text, typed: true)
    }
}
