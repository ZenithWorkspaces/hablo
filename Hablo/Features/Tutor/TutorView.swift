import Combine
import SwiftData
import SwiftUI

struct TutorView: View {
    @Environment(\.hablo) private var palette
    @Environment(\.modelContext) private var context
    @StateObject private var model: LessonSession
    @State private var gate: Gate = .pending
    var handsFree: Bool

    private enum Gate { case pending, placement, lesson }

    init(handsFree: Bool = false) {
        self.handsFree = handsFree
        _model = StateObject(wrappedValue: LessonSession(handsFree: handsFree))
    }

    var body: some View {
        Group {
            switch gate {
            case .pending:
                palette.paper
            case .placement:
                PlacementView(handsFree: handsFree) {
                    openLesson()
                }
            case .lesson:
                lessonBody
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .habloPaper()
        .navigationTitle(gate == .placement ? "Placement" : "Tutor")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard gate == .pending else { return }
            let store = ProgressStore(context: context)
            if store.profile().placementDone {
                gate = .lesson
                model.prepare(store: store)
                if handsFree { model.startIfNeeded(store: store) }
            } else {
                gate = .placement
            }
        }
        .onDisappear { model.end(store: ProgressStore(context: context)) }
    }

    private var lessonBody: some View {
        VStack(spacing: 24) {
            HStack(spacing: 12) {
                Text(model.status)
                    .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                    .foregroundStyle(palette.ink)
                if model.phase == .listening {
                    MicMeter(level: model.inputLevel, live: model.micLive)
                }
            }
            .frame(maxWidth: .infinity)
            if !model.topic.isEmpty {
                Text(model.topic)
                    .font(.system(.title3, design: .rounded))
                    .foregroundStyle(palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button {
                model.primaryTap(store: ProgressStore(context: context))
            } label: {
                Text(model.buttonTitle)
                    .font(.system(.largeTitle, design: .rounded).weight(.medium))
                    .foregroundStyle(palette.accentInk)
                    .frame(maxWidth: .infinity, minHeight: handsFree ? 220 : 140)
                    .background(palette.accent, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
            }
            .buttonStyle(HabloTapStyle())
            .accessibilityIdentifier("tutor.start")

            TutorCaption(bits: model.captionBits, index: model.captionIndex, live: model.captionLive)

            if !model.heardLine.isEmpty {
                HStack(spacing: 12) {
                    Text(model.heardLine)
                        .font(.system(.body, design: .rounded))
                        .foregroundStyle(palette.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("tutor.heard")
                    if model.canReplayHeard {
                        Button {
                            model.replayHeard()
                        } label: {
                            Image(systemName: "play.fill")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(palette.accentInk)
                                .frame(width: 44, height: 44)
                                .background(palette.accent, in: Circle())
                                .contentShape(Circle())
                        }
                        .buttonStyle(HabloTapStyle())
                        .accessibilityLabel("Play what I heard")
                    }
                }
            }

            if model.showWords {
                if !model.promptSpanish.isEmpty {
                    Text(model.promptSpanish)
                        .font(HabloFont.spanish(.title))
                        .foregroundStyle(palette.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if !model.meaning.isEmpty {
                    Text(model.meaning)
                        .font(.system(.title3, design: .rounded))
                        .foregroundStyle(palette.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if model.phase == .needsTyping {
                TextField("Say it here", text: $model.draft)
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
                .accessibilityIdentifier("tutor.send")
            }
            if model.offlineNote {
                Text("Offline")
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(palette.muted)
            }
            PaceControl(pace: paceBinding) { model.replaySlow() }
            HStack(spacing: 16) {
                Button {
                    model.repeatLine()
                } label: {
                    Text("Repeat")
                        .font(.system(.body, design: .rounded))
                        .foregroundStyle(palette.ink)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(HabloTapStyle())
                .accessibilityIdentifier("tutor.repeat")
                Spacer()
                Button {
                    model.showWords.toggle()
                } label: {
                    Text(model.showWords ? "Hide words" : "Show words")
                        .font(.system(.body, design: .rounded))
                        .foregroundStyle(palette.muted)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(HabloTapStyle())
                .accessibilityIdentifier("tutor.words")
                Button {
                    model.end(store: ProgressStore(context: context))
                } label: {
                    Text("End")
                        .font(.system(.title3, design: .rounded))
                        .foregroundStyle(palette.accent)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(HabloTapStyle())
                .accessibilityIdentifier("tutor.end")
            }
            if model.finished {
                Text(model.closing)
                    .font(.system(.title3, design: .rounded))
                    .foregroundStyle(palette.ink)
            }
        }
        .padding(24)
    }

    private func openLesson() {
        let store = ProgressStore(context: context)
        gate = .lesson
        model.prepare(store: store)
        if handsFree { model.startIfNeeded(store: store) }
    }

    private var paceBinding: Binding<PlaybackSpeed> {
        Binding(
            get: { model.pace },
            set: { model.setPace($0) }
        )
    }
}

@MainActor
final class LessonSession: ObservableObject {
    enum Phase: Equatable { case ready, speaking, listening, thinking, needsTyping, done }

    @Published var phase: Phase = .ready
    @Published var status = "Ready"
    @Published var topic = ""
    @Published var promptSpanish = ""
    @Published var meaning = ""
    @Published var showWords = false
    @Published var draft = ""
    @Published var offlineNote = false
    @Published var finished = false
    @Published var closing = ""
    @Published var pace: PlaybackSpeed = .slow
    @Published var captionBits: [SpeechBit] = []
    @Published var captionIndex = 0
    @Published var captionLive = false
    @Published var heardLine = ""
    @Published var micLive = false
    @Published var inputLevel: Float = 0

    let handsFree: Bool
    private let speech = SpeechPlayback()
    private let capture = SpeechCapture(localeIdentifier: "es-MX")
    private var micBag = Set<AnyCancellable>()
    private var loop: Task<Void, Never>?
    private var lastHeard = HeardSpeech.empty
    private var heardAudio: Data?
    private var listenWait: CheckedContinuation<String, Never>?
    private var typeWait: CheckedContinuation<String, Never>?
    private var started = Date()
    private var ended = false
    private var didRun = false
    private var replay = false
    private var oncePace: Float?
    private var paceTouched = false
    private var opening: SessionBrief?
    private var prepared: (plan: LessonPlan, usedOffline: Bool)?
    private var prepareTask: Task<Void, Never>?

    init(handsFree: Bool) {
        self.handsFree = handsFree
        showWords = !handsFree
        capture.$isLive.sink { [weak self] live in
            guard let self else { return }
            self.micLive = live
            if self.phase == .listening {
                self.status = live ? "Your turn" : "…"
            }
        }.store(in: &micBag)
        capture.$inputLevel.sink { [weak self] level in
            self?.inputLevel = level
        }.store(in: &micBag)
        capture.$transcript.sink { [weak self] text in
            guard let self, self.phase == .listening else { return }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { self.heardLine = trimmed }
        }.store(in: &micBag)
    }

    var canReplayHeard: Bool { heardAudio?.isEmpty == false }

    var buttonTitle: String {
        switch phase {
        case .ready: return "Start"
        case .listening: return micLive ? "Your turn" : "…"
        case .speaking: return "Speaking"
        case .thinking: return "…"
        case .needsTyping: return "Type"
        case .done: return "Done"
        }
    }

    func replayHeard() {
        guard let heardAudio, !heardAudio.isEmpty else { return }
        Task {
            capture.tutorSpeaking(true)
            await speech.speak("", audio: heardAudio)
            capture.tutorSpeaking(false)
        }
    }

    func primaryTap(store: ProgressStore) {
        switch phase {
        case .ready:
            startIfNeeded(store: store)
        case .listening:
            capture.releaseTurn()
        case .speaking:
            speech.stop()
        case .thinking, .needsTyping, .done:
            break
        }
    }

    func setPace(_ pace: PlaybackSpeed) {
        paceTouched = true
        self.pace = pace
        speech.pace = pace.multiplier
        AppSettings.setPlaybackSpeed(pace)
    }

    func prepare(store: ProgressStore) {
        let context = store.learnerContext()
        if !paceTouched {
            pace = AppSettings.playbackSpeed(for: LearnerLevel.resolve(context.level))
            speech.pace = pace.multiplier
        }
        let brief = SessionOpener.tutor(states: store.patternStates(), context: context)
        let openingTitle = OfflineLesson.lessonPatterns(
            states: store.patternStates(),
            level: LearnerLevel.resolve(context.level)
        ).first?.title ?? brief.topic
        if topic.isEmpty { topic = openingTitle }
        if opening == nil { opening = brief }
        guard prepareTask == nil else { return }
        prepareTask = Task {
            let planned = await TutorRouter.lessonPlan(states: store.patternStates(), context: context)
            guard !didRun else { return }
            prepared = planned
            topic = planned.plan.title
            let say = "Today we're learning \(context.focusTopic), using \(planned.plan.title)."
            opening = SessionBrief(topic: planned.plan.title, say: say, speech: [SpeechBit(text: say, language: "en")])
            offlineNote = planned.usedOffline
        }
    }

    func startIfNeeded(store: ProgressStore) {
        guard phase == .ready, !didRun else { return }
        didRun = true
        begin { await self.run(store: store) }
    }

    func sendTyped() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""
        resume(text: text)
    }

    func repeatLine() {
        replay = true
        interruptWait()
    }

    func replaySlow() {
        oncePace = 0.6
        replay = true
        interruptWait()
    }

    func end(store: ProgressStore) {
        guard !ended else { return }
        ended = true
        loop?.cancel()
        speech.stop()
        capture.stop()
        releaseWaits()
        HabloAudioSession.end()
        phase = .done
        status = "Done"
        captionLive = false
        captionBits = []
        heardLine = ""
    }

    private func begin(_ work: @escaping () async -> Void) {
        loop?.cancel()
        ended = false
        started = Date()
        speech.pace = pace.multiplier
        loop = Task { await work() }
    }

    private func run(store: ProgressStore) async {
        HabloAudioSession.conversation()
        replay = false
        oncePace = nil
        async let micReady = capture.prepare()
        let context = store.learnerContext()
        let planned = prepared ?? (OfflineLesson.plan(states: store.patternStates(), context: context), false)
        offlineNote = planned.usedOffline || offlineNote
        topic = planned.plan.title
        let intro = opening ?? SessionOpener.tutor(states: store.patternStates(), context: context)
        await speak(say: intro.say, speech: intro.speech)
        let allowed = await micReady
        if allowed {
            try? capture.openSession()
        } else {
            capture.markUnavailable()
        }
        if Task.isCancelled || ended { return }
        var scores: [Int] = []
        var checkCorrect = 0
        var checkTotal = 0
        let steps = LessonDedup.apply(planned.plan).steps
        for step in steps {
            if Task.isCancelled || ended { return }
            var attempt = 0
            heardLine = ""
            while !Task.isCancelled && !ended {
                show(step)
                await speak(say: step.say, speech: step.speech)
                if Task.isCancelled || ended { return }
                if consumeControl() { continue }
                let heard = await nextUtterance(emptyAfter: step.listens ? nil : 2.8, hints: hints(for: step))
                if Task.isCancelled || ended { return }
                if consumeControl() { continue }
                let trimmed = heard.trimmingCharacters(in: .whitespacesAndNewlines)
                let lines = lastHeard.lines.isEmpty ? [trimmed] : lastHeard.lines
                if trimmed.isEmpty {
                    heardLine = step.listens ? "I didn't catch that." : ""
                } else {
                    heardLine = "I heard: \(trimmed)"
                }
                if let aside = LessonAside.detect(trimmed, expect: step.expect) {
                    if aside == .slower {
                        setPace(pace.slower)
                        replay = true
                    }
                    if aside == .repeatLast || aside == .slower { continue }
                    phase = .thinking
                    status = "One moment"
                    let result = await TutorRouter.lessonAside(
                        step: step,
                        transcript: trimmed,
                        kind: aside,
                        context: store.learnerContext()
                    )
                    if result.usedOffline { offlineNote = true }
                    show(result.turn, fallback: step)
                    await speak(say: result.turn.say, speech: result.turn.speech)
                    continue
                }
                if trimmed.isEmpty {
                    if step.listens { continue }
                    break
                }
                if !step.listens { break }
                if let match = lines.first(where: { AnswerCheck.hears([$0], answer: step.expect) }) {
                    heardLine = "I heard: \(match)"
                    let turn = OfflineLesson.feedback(step: step, transcript: match, attempt: 0)
                    show(turn, fallback: step)
                    await speak(say: turn.say, speech: turn.speech)
                    if turn.quality > 0 { scores.append(turn.quality) }
                    if step.isCheck {
                        checkTotal += 1
                        if turn.quality >= 4 { checkCorrect += 1 }
                    }
                    break
                }
                if attempt == 0 {
                    let turn = OfflineLesson.retry(step: step, heard: trimmed)
                    show(turn, fallback: step)
                    await speak(say: turn.say, speech: turn.speech)
                    attempt += 1
                    continue
                }
                phase = .thinking
                status = "One moment"
                let result = await TutorRouter.lessonFeedback(
                    step: step,
                    transcript: trimmed,
                    alternatives: lines,
                    attempt: attempt,
                    context: store.learnerContext()
                )
                if result.usedOffline { offlineNote = true }
                show(result.turn, fallback: step)
                await speak(say: result.turn.say, speech: result.turn.speech)
                if result.turn.advance {
                    if result.turn.quality > 0 { scores.append(result.turn.quality) }
                    if step.isCheck {
                        checkTotal += 1
                        if result.turn.quality >= 4 { checkCorrect += 1 }
                    }
                    break
                }
                attempt += 1
            }
        }
        if ended || Task.isCancelled { return }
        let quality = OfflineLesson.sessionQuality(scores)
        let patternIDs = Array(Set(steps.map(\.patternID).filter { !$0.isEmpty }))
        let reviewed = patternIDs.isEmpty ? [planned.plan.patternID] : patternIDs
        for id in reviewed {
            store.reviewPattern(id: id, quality: quality)
        }
        store.bumpCycle(patternIDs: reviewed)
        store.noteComprehension(correct: checkCorrect, total: checkTotal)
        store.recordSession(
            mode: "tutor",
            startedAt: started,
            summary: "\(planned.plan.title). \(context.focusTopic)."
        )
        closing = planned.plan.title
        finished = true
        phase = .done
        status = "Done"
        HabloAudioSession.end()
    }

    private func show(_ step: LessonStep) {
        promptSpanish = step.expect
        meaning = step.meaning
    }

    private func show(_ turn: LessonTurn, fallback: LessonStep) {
        if !turn.meaning.isEmpty { meaning = turn.meaning }
        else if meaning.isEmpty { meaning = fallback.meaning }
        if !fallback.expect.isEmpty { promptSpanish = fallback.expect }
    }

    private func speak(say: String, speech bits: [SpeechBit]) async {
        capture.tutorSpeaking(true)
        defer { capture.tutorSpeaking(false) }
        let pieces = bits.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let shown = pieces.isEmpty ? [SpeechBit(text: say, language: Self.voiceLanguage(say))] : pieces
        captionBits = shown.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        captionIndex = 0
        captionLive = !captionBits.isEmpty
        defer { captionLive = false }
        let desired = oncePace ?? pace.multiplier
        oncePace = nil
        let rendered = SpeechPace.elevenSpeed(desired)
        let saved = speech.pace
        speech.pace = desired
        speech.renderedPace = rendered
        phase = .speaking
        status = "Speaking"
        let audio = await TutorRouter.audio(for: say, speed: desired)
        if Task.isCancelled || ended {
            speech.pace = saved
            return
        }
        await speech.speak(say, audio: audio, renderedPace: rendered, pieces: captionBits) { index in
            self.captionIndex = index
        }
        speech.pace = saved
    }

    private static func voiceLanguage(_ text: String) -> String {
        if text.range(of: "[áéíóúñ¿¡]", options: .regularExpression) != nil { return "es" }
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_MX"))
        let spanish = ["hoy ", "repite", "estas ", "otra vez", "bien.", "casi.", "se dice"]
        return spanish.contains { folded.hasPrefix($0) } ? "es" : "en"
    }

    private func consumeControl() -> Bool {
        let again = replay
        replay = false
        return again
    }

    private func hints(for step: LessonStep) -> [String] {
        [step.expect, step.phrase, "qué significa", "más despacio", "otra vez", "cómo se dice"]
    }

    private func nextUtterance(emptyAfter: TimeInterval?, hints: [String]) async -> String {
        if !capture.isAvailable {
            guard emptyAfter == nil else { return "" }
            phase = .needsTyping
            status = "Type it"
            return await withCheckedContinuation { (wait: CheckedContinuation<String, Never>) in
                typeWait = wait
            }
        }
        speech.stop()
        if capture.isLive == false {
            try? capture.openSession()
        }
        let live = await capture.waitUntilLive()
        if Task.isCancelled || ended || !live {
            guard !Task.isCancelled, !ended, emptyAfter == nil else { return "" }
            phase = .needsTyping
            status = "Type it"
            return await withCheckedContinuation { (wait: CheckedContinuation<String, Never>) in
                typeWait = wait
            }
        }
        micLive = true
        phase = .listening
        status = "Your turn"
        MicCue.ready()
        let utterance = await capture.takeTurn(hints: hints, emptyAfter: emptyAfter)
        if phase == .listening {
            phase = .thinking
            status = "One moment"
        }
        var lines = utterance.apple.lines
        if utterance.hadSpeech, !utterance.wav.isEmpty,
           let server = await TutorRouter.transcribe(wav: utterance.wav, prompt: hints.joined(separator: ", ")) {
            lines.insert(server, at: 0)
        }
        let best = lines.first ?? utterance.apple.best
        lastHeard = HeardSpeech(best: best, alternatives: Array(lines.dropFirst()) + utterance.apple.alternatives)
        heardAudio = utterance.hadSpeech ? utterance.wav : nil
        return best
    }

    private func interruptWait() {
        speech.stop()
        capture.cancelTurn()
        if listenWait != nil || typeWait != nil {
            resume(text: "")
        }
    }

    private func resume(text: String) {
        if let wait = typeWait {
            typeWait = nil
            wait.resume(returning: text)
        }
        if let wait = listenWait {
            listenWait = nil
            wait.resume(returning: text)
        }
    }

    private func releaseWaits() {
        resume(text: "")
    }
}
