import SwiftData
import SwiftUI

struct TutorView: View {
    @Environment(\.hablo) private var palette
    @Environment(\.modelContext) private var context
    @StateObject private var model: LessonSession
    var handsFree: Bool

    init(handsFree: Bool = false) {
        self.handsFree = handsFree
        _model = StateObject(wrappedValue: LessonSession(handsFree: handsFree))
    }

    var body: some View {
        VStack(spacing: 24) {
            Text(model.status)
                .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                .foregroundStyle(palette.ink)
                .frame(maxWidth: .infinity)

            Button {
                model.primaryTap(store: ProgressStore(context: context))
            } label: {
                Text(model.buttonTitle)
                    .font(.system(.largeTitle, design: .rounded).weight(.medium))
                    .foregroundStyle(palette.accentInk)
                    .frame(maxWidth: .infinity, minHeight: handsFree ? 220 : 140)
                    .background(palette.accent, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
            }
            .buttonStyle(.plain)

            if (model.showWords || !handsFree) && !model.caption.isEmpty {
                Text(model.caption)
                    .font(HabloFont.spanish(.title3))
                    .foregroundStyle(palette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let note = model.note, model.showWords || !handsFree {
                Text(note)
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(palette.bright)
            }
            if model.phase == .needsTyping {
                TextField("Say it here", text: $model.draft)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Send") { model.sendTyped() }
                    .buttonStyle(.borderedProminent)
            }
            if model.offlineNote {
                Text("Offline lesson.")
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(palette.muted)
            }
            HStack {
                Button(model.showWords ? "Hide words" : "Show words") { model.showWords.toggle() }
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(palette.muted)
                Spacer()
                Button("End") { model.end(store: ProgressStore(context: context)) }
                    .font(.system(.title3, design: .rounded))
                    .foregroundStyle(palette.accent)
            }
            if model.finished {
                Text(model.closing)
                    .font(.system(.title3, design: .rounded))
                    .foregroundStyle(palette.ink)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(palette.paper.ignoresSafeArea())
        .navigationTitle("Tutor")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if handsFree { model.startIfNeeded(store: ProgressStore(context: context)) }
        }
        .onDisappear { model.end(store: ProgressStore(context: context)) }
    }
}

@MainActor
final class LessonSession: ObservableObject {
    enum Phase: Equatable { case ready, speaking, listening, thinking, needsTyping, done }

    @Published var phase: Phase = .ready
    @Published var status = "Ready"
    @Published var caption = ""
    @Published var note: String?
    @Published var showWords = false
    @Published var draft = ""
    @Published var offlineNote = false
    @Published var finished = false
    @Published var closing = "Whenever you want another."

    let handsFree: Bool
    private let speech = SpeechPlayback()
    private let capture = SpeechCapture()
    private var loop: Task<Void, Never>?
    private var listenWait: CheckedContinuation<String, Never>?
    private var typeWait: CheckedContinuation<String, Never>?
    private var silence: Task<Void, Never>?
    private var started = Date()
    private var ended = false
    private var didRun = false

    init(handsFree: Bool) {
        self.handsFree = handsFree
        showWords = !handsFree
    }

    var buttonTitle: String {
        switch phase {
        case .ready: return "Start"
        case .listening: return "Listening"
        case .speaking: return "Speaking"
        case .thinking: return "…"
        case .needsTyping: return "Type"
        case .done: return "Done"
        }
    }

    func primaryTap(store: ProgressStore) {
        switch phase {
        case .ready:
            startIfNeeded(store: store)
        case .listening:
            finishListening()
        case .speaking:
            speech.stop()
        case .thinking, .needsTyping, .done:
            break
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
        resume(text: text, typed: true)
    }

    func end(store: ProgressStore) {
        guard !ended else { return }
        ended = true
        loop?.cancel()
        speech.stop()
        capture.stop()
        silence?.cancel()
        releaseWaits()
        HabloAudioSession.end()
        phase = .done
        status = "Done"
    }

    private func begin(_ work: @escaping () async -> Void) {
        loop?.cancel()
        ended = false
        started = Date()
        speech.rate = AppSettings.speechRate
        loop = Task { await work() }
    }

    private func run(store: ProgressStore) async {
        HabloAudioSession.conversation()
        let allowed = await capture.prepare()
        if !allowed { capture.markUnavailable() }
        if Task.isCancelled || ended { return }
        let context = store.learnerContext()
        let planned = await TutorRouter.lessonPlan(states: store.patternStates(), context: context)
        offlineNote = planned.usedOffline
        var scores: [Int] = []
        for step in planned.plan.steps {
            if Task.isCancelled || ended { return }
            await speak(step.say)
            guard step.listens else { continue }
            var attempt = 0
            while !Task.isCancelled && !ended {
                let heard = await nextUtterance()
                if Task.isCancelled || ended { return }
                phase = .thinking
                status = "One moment"
                let result = await TutorRouter.lessonFeedback(
                    step: step,
                    transcript: heard,
                    attempt: attempt,
                    context: store.learnerContext()
                )
                if result.usedOffline { offlineNote = true }
                note = result.turn.note
                await speak(result.turn.say)
                if result.turn.advance {
                    if result.turn.quality > 0 { scores.append(result.turn.quality) }
                    break
                }
                attempt += 1
            }
        }
        if ended || Task.isCancelled { return }
        let quality = OfflineLesson.sessionQuality(scores)
        store.reviewPattern(id: planned.plan.patternID, quality: quality)
        store.bumpCycle(patternIDs: [planned.plan.patternID])
        store.recordSession(
            mode: "tutor",
            startedAt: started,
            summary: "\(planned.plan.title). \(context.focusTopic)."
        )
        closing = "\(planned.plan.title) is on the list."
        finished = true
        phase = .done
        status = "Done"
        HabloAudioSession.end()
    }

    private func speak(_ text: String) async {
        phase = .speaking
        status = "Speaking"
        caption = text
        let audio = await TutorRouter.audio(for: text)
        await speech.speak(text, audio: audio)
    }

    private func nextUtterance() async -> String {
        if !capture.isAvailable {
            phase = .needsTyping
            status = "Type it"
            return await withCheckedContinuation { (wait: CheckedContinuation<String, Never>) in
                typeWait = wait
            }
        }
        phase = .listening
        status = "Your turn"
        return await withCheckedContinuation { (wait: CheckedContinuation<String, Never>) in
            listenWait = wait
            do {
                try capture.start()
                armSilence()
            } catch {
                capture.markUnavailable()
                resume(text: "", typed: false)
            }
        }
    }

    private func armSilence() {
        silence?.cancel()
        silence = Task {
            var last = ""
            var stable = 0
            while !Task.isCancelled && phase == .listening {
                try? await Task.sleep(nanoseconds: 400_000_000)
                let current = capture.transcript
                if current == last { stable += 1 } else { last = current; stable = 0 }
                if stable >= 3, !last.isEmpty {
                    finishListening()
                    return
                }
            }
        }
    }

    private func finishListening() {
        silence?.cancel()
        let text = capture.transcript
        capture.stop()
        resume(text: text, typed: false)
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

    private func releaseWaits() {
        resume(text: "", typed: true)
    }
}
