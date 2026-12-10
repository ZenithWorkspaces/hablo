import SwiftData
import SwiftUI

struct ChatView: View {
    @Environment(\.hablo) private var palette
    @Environment(\.modelContext) private var context
    @StateObject private var model = ChatSessionModel()

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if !model.topic.isEmpty {
                            Text(model.topic)
                                .font(.system(.title3, design: .rounded))
                                .foregroundStyle(palette.ink)
                        }
                        if model.offlineNote {
                            Text("Offline")
                                .font(.footnote)
                                .foregroundStyle(palette.muted)
                        }
                        ForEach(model.messages) { line in
                            bubble(line)
                                .id(line.id)
                        }
                    }
                    .padding(20)
                }
                .onChange(of: model.messages.count) { _, _ in
                    if let last = model.messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
            VStack(spacing: 8) {
                AccentKeys { model.draft.append($0) }
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("Escribe en español", text: $model.draft, axis: .vertical)
                        .accessibilityIdentifier("chat.draft")
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.sentences)
                        .lineLimit(1...4)
                    Button {
                        Task { await model.send(store: ProgressStore(context: context)) }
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
                    .disabled(model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.sending)
                    .accessibilityIdentifier("chat.send")
                }
            }
            .padding(16)
            .background(palette.paper)
        }
        .habloPaper()
        .navigationTitle("Chat")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.prepare(store: ProgressStore(context: context)) }
        .onDisappear { model.finish(store: ProgressStore(context: context)) }
    }

    private func bubble(_ line: ChatLine) -> some View {
        VStack(alignment: line.role == "user" ? .trailing : .leading, spacing: 4) {
            Text(line.text)
                .font(HabloFont.spanish(.body))
                .foregroundStyle(line.role == "user" ? palette.accentInk : palette.ink)
                .padding(14)
                .background(
                    line.role == "user" ? palette.accent : palette.card,
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
                .frame(maxWidth: .infinity, alignment: line.role == "user" ? .trailing : .leading)
            if let correction = line.correction, line.role == "user" {
                Text(correction)
                    .font(.footnote)
                    .foregroundStyle(palette.shaky)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}

@MainActor
final class ChatSessionModel: ObservableObject {
    @Published var messages: [ChatLine] = []
    @Published var draft = ""
    @Published var sending = false
    @Published var offlineNote = false
    @Published var topic = ""

    private let started = Date()
    private let speech = SpeechPlayback()
    private var prepared = false
    private var finished = false
    private var helpStep = 0
    private var chunkIndex = 0

    func prepare(store: ProgressStore) {
        guard !prepared else { return }
        prepared = true
        let context = store.learnerContext()
        let brief = SessionOpener.talk(context)
        topic = brief.topic
        messages = [ChatLine(role: "tutor", text: brief.say)]
        let desired = AppSettings.playbackSpeed(for: LearnerLevel.resolve(context.level)).multiplier
        let rendered = SpeechPace.elevenSpeed(desired)
        speech.pace = desired
        speech.renderedPace = rendered
        Task {
            HabloAudioSession.playback()
            if let audio = await TutorRouter.audio(for: brief.say, speed: desired) {
                await speech.speak(brief.say, audio: audio, renderedPace: rendered)
            } else {
                await speech.speak(pieces: brief.speech)
            }
        }
    }

    func send(store: ProgressStore) async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        draft = ""
        sending = true
        defer { sending = false }
        messages.append(ChatLine(role: "user", text: text))
        let prior = Array(messages.dropLast())
        let command = HelpCommandDetector.detect(text)
        if command == .slower || command == .again {
            if helpStep == 0 { helpStep = 1 }
        } else if command == .english {
            if helpStep < 3 {
                helpStep = 3
            } else if helpStep < 4 {
                helpStep = 4
            } else {
                chunkIndex += 1
            }
        } else if command == .meaning {
            if helpStep < 4 {
                helpStep += 1
            } else {
                chunkIndex += 1
            }
        } else {
            helpStep = 0
            chunkIndex = 0
        }
        let last = prior.last(where: { $0.role == "tutor" })?.text ?? ""
        let help = command.map { TutorHelp(kind: $0.rawValue, step: helpStep, lastSay: last, chunk: chunkIndex) }
        let outcome = await TutorRouter.reply(history: prior, userText: text, context: store.learnerContext(), help: help)
        if var last = messages.last, last.role == "user" {
            last.correction = outcome.turn.correction
            messages[messages.count - 1] = last
        }
        messages.append(ChatLine(role: "tutor", text: outcome.turn.say))
        if outcome.usedOffline { offlineNote = true }
        if command != nil {
            let desired = AppSettings.playbackSpeed(for: LearnerLevel.resolve(store.learnerContext().level)).multiplier
            speech.pace = outcome.turn.pace == "slow" || command == .slower || command == .again ? 0.6 : desired
            await speech.speak(outcome.turn.say)
            speech.pace = desired
        }
    }

    func finish(store: ProgressStore) {
        speech.stop()
        guard prepared, !finished else { return }
        let userLines = messages.filter { $0.role == "user" }
        guard !userLines.isEmpty else { return }
        finished = true
        store.recordSession(mode: "chat", startedAt: started, summary: "\(userLines.count) messages.")
    }
}
