import SwiftData
import SwiftUI

struct PlacementView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hablo) private var palette
    @Environment(\.modelContext) private var context
    var handsFree: Bool = false
    var onComplete: (() -> Void)?

    @State private var speech = SpeechPlayback()
    @State private var items: [PlacementItem] = PlacementBank.items
    @State private var offline = false
    @State private var phase: Phase = .intro
    @State private var cursor = 0
    @State private var marks: [PlacementGrade.Mark] = []
    @State private var result: LearnerLevel?
    @State private var advancing = false

    private enum Phase { case intro, asking, result }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            switch phase {
            case .intro:
                intro
            case .asking:
                if items.indices.contains(cursor) {
                    question(items[cursor])
                }
            case .result:
                resultView
            }
            if offline {
                Text("Offline")
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(palette.muted)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .habloPaper()
        .task { await load() }
        .onDisappear { speech.stop() }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Placement")
                .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                .foregroundStyle(palette.ink)
            Text("Easy to hard.")
                .font(.system(.title3, design: .rounded))
                .foregroundStyle(palette.muted)
            Button(action: start) {
                Text("Start")
                    .font(.system(.largeTitle, design: .rounded).weight(.medium))
                    .foregroundStyle(palette.accentInk)
                    .frame(maxWidth: .infinity, minHeight: handsFree ? 160 : 96)
                    .background(palette.accent, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
            }
            .buttonStyle(HabloTapStyle())
            .accessibilityIdentifier("placement.start")
            Button(action: skip) {
                Text("Skip")
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(palette.muted)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(HabloTapStyle())
            .accessibilityIdentifier("placement.skip")
        }
    }

    private func question(_ item: PlacementItem) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            progress
            Text(item.prompt)
                .font(.system(.title3, design: .rounded))
                .foregroundStyle(palette.muted)
            if item.hidesStimulus {
                Button {
                    Task { await play(item) }
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(palette.accentInk)
                        .frame(width: handsFree ? 112 : 88, height: handsFree ? 112 : 88)
                        .background(palette.accent, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(HabloTapStyle())
                .accessibilityLabel("Play")
                .accessibilityIdentifier("placement.play")
            } else {
                Text(item.stimulus)
                    .font(.system(.title, design: .rounded).weight(item.stimulusIsSpanish ? .semibold : .regular))
                    .foregroundStyle(item.stimulusIsSpanish ? palette.accent : palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(item.choices.enumerated()), id: \.offset) { index, choice in
                Button {
                    choose(index)
                } label: {
                    Text(choice)
                        .font(.system(handsFree ? .title2 : .title3, design: .rounded))
                        .foregroundStyle(item.choicesAreSpanish ? palette.accent : palette.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18)
                        .padding(.vertical, handsFree ? 22 : 16)
                        .background(palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(palette.line, lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(HabloTapStyle())
                .accessibilityIdentifier("placement.choice.\(index)")
            }
        }
    }

    private var progress: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.line)
                Capsule()
                    .fill(palette.accent)
                    .frame(width: geo.size.width * CGFloat(cursor + 1) / CGFloat(max(items.count, 1)))
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var resultView: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(result?.title ?? "")
                .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                .foregroundStyle(palette.ink)
            Button(action: close) {
                Text("Continue")
                    .font(.system(.largeTitle, design: .rounded).weight(.medium))
                    .foregroundStyle(palette.accentInk)
                    .frame(maxWidth: .infinity, minHeight: handsFree ? 160 : 96)
                    .background(palette.accent, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
            }
            .buttonStyle(HabloTapStyle())
            .accessibilityIdentifier("placement.continue")
        }
    }

    private func load() async {
        let loaded = await TutorRouter.placement(context: ProgressStore(context: context).learnerContext())
        items = PlacementQueue.nextItems(current: items, fetched: loaded.items, started: phase != .intro)
        if phase == .intro {
            offline = loaded.usedOffline
        }
    }

    private func start() {
        guard phase == .intro, !items.isEmpty else { return }
        phase = .asking
        cursor = 0
        if items[0].kind == "listen" {
            Task { await play(items[0]) }
        }
    }

    private func play(_ item: PlacementItem) async {
        let level = LearnerLevel(rawValue: item.level) ?? .absoluteBeginner
        let desired = AppSettings.playbackSpeed(for: level).multiplier
        speech.pace = desired
        HabloAudioSession.playback()
        let rendered = SpeechPace.elevenSpeed(desired)
        let audio = await TutorRouter.audio(for: item.stimulus, speed: desired)
        guard phase == .asking, items.indices.contains(cursor), items[cursor].id == item.id else { return }
        await speech.speak(item.stimulus, audio: audio, language: "es", renderedPace: rendered)
    }

    private func choose(_ index: Int) {
        guard phase == .asking, !advancing, items.indices.contains(cursor) else { return }
        advancing = true
        speech.stop()
        let item = items[cursor]
        let correct = index == item.answerIndex
        let level = LearnerLevel(rawValue: item.level) ?? .absoluteBeginner
        marks.append(PlacementGrade.Mark(level: level, correct: correct, known: correct ? item.known : []))
        let streak = marks.reversed().prefix(while: { !$0.correct }).count
        if streak >= PlacementGrade.missStreak || cursor + 1 >= items.count {
            let outcome = PlacementGrade.outcome(marks: marks)
            result = outcome.level
            ProgressStore(context: context).updateProfile { profile in
                profile.level = outcome.level
                profile.placementDone = true
                profile.knownPhrases = outcome.known
            }
            phase = .result
        } else {
            cursor += 1
            let next = items[cursor]
            if next.kind == "listen" {
                Task { await play(next) }
            }
        }
        advancing = false
    }

    private func skip() {
        speech.stop()
        ProgressStore(context: context).updateProfile { $0.placementDone = true }
        close()
    }

    private func close() {
        speech.stop()
        if let onComplete {
            onComplete()
        } else {
            dismiss()
        }
    }
}
