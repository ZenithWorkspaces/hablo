import SwiftData
import SwiftUI

struct HomeView: View {
    @Environment(\.hablo) private var palette
    @Environment(\.modelContext) private var context
    @Query private var profiles: [LearnerProfile]
    @Query private var patterns: [PatternProgress]
    @Query private var stories: [StoryRecord]
    @State private var showFocus = false

    private var profile: LearnerProfile? { profiles.first }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Hola, \(profile?.name ?? "Alex").")
                            .font(HabloFont.title())
                            .foregroundStyle(palette.ink)
                    }

                    Button {
                        showFocus = true
                    } label: {
                        HabloCard {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Focus")
                                        .font(.subheadline)
                                        .foregroundStyle(palette.muted)
                                    Text(profile?.focusTopic ?? "Everyday life")
                                        .font(.title3)
                                        .foregroundStyle(palette.ink)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(palette.muted)
                            }
                        }
                    }
                    .buttonStyle(HabloTapStyle())
                    .accessibilityIdentifier("home.focus")

                    NavigationLink {
                        ProgressScreen()
                    } label: {
                        HabloCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(insightText)
                                    .font(.body)
                                    .foregroundStyle(palette.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(recommendationText)
                                    .font(.subheadline)
                                    .foregroundStyle(palette.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                                if !recentTitle.isEmpty {
                                    Text(recentTitle)
                                        .font(.subheadline)
                                        .foregroundStyle(palette.muted)
                                }
                            }
                        }
                    }
                    .buttonStyle(HabloTapStyle())
                    .accessibilityIdentifier("home.progress")

                    VStack(spacing: 12) {
                        modeLink(
                            title: "Tutor",
                            systemImage: "person.wave.2.fill",
                            detail: "Out loud",
                            fill: palette.accent,
                            titleInk: palette.accentInk,
                            destination: TutorView()
                        )
                        modeLink(
                            title: "Listen",
                            systemImage: "headphones",
                            detail: "Stories",
                            fill: palette.bright,
                            titleInk: palette.accentInk,
                            destination: ListenLibraryView()
                        )
                        modeLink(
                            title: "Drive",
                            systemImage: "car.fill",
                            detail: "Hands-free",
                            fill: palette.yellow,
                            titleInk: palette.accent,
                            destination: DriveView()
                        )
                        modeLink(
                            title: "Cards",
                            systemImage: "rectangle.on.rectangle.angled",
                            detail: "Patterns",
                            fill: palette.card,
                            titleInk: palette.ink,
                            destination: CardsHomeView()
                        )
                        modeLink(
                            title: "Chat",
                            systemImage: "text.bubble.fill",
                            detail: "Write",
                            fill: palette.card,
                            titleInk: palette.ink,
                            destination: ChatView()
                        )
                    }
                }
                .padding(24)
            }
            .habloPaper()
            .navigationTitle("Hablo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink("Settings") { SettingsView() }
                        .foregroundStyle(palette.muted)
                        .accessibilityIdentifier("home.settings")
                }
            }
        }
        .task {
            ProgressStore(context: context).prepare()
        }
        .sheet(isPresented: $showFocus) {
            FocusSheet(current: profile?.focusTopic ?? "Everyday life")
        }
    }

    private var insightText: String {
        let rows: [(name: String, band: MasteryBand)] = patterns.compactMap { row in
            guard let title = Curriculum.pattern(id: row.patternID)?.title else { return nil }
            let band = ProgressEngine.band(
                strength: row.strength,
                reviewCount: row.reviewCount,
                successfulRecalls: row.successfulRecalls
            )
            return (title, band)
        }
        return ProgressEngine.insight(rows)
    }

    private var recommendationText: String {
        let states = patterns.map { row in
            row.state(order: Curriculum.pattern(id: row.patternID)?.order ?? 0)
        }
        let next = SessionPlanner.nextStates(states, now: Date(), limit: 1).first
        let name = next.flatMap { Curriculum.pattern(id: $0.patternID)?.title }
        return ProgressEngine.recommendation(nextPatternName: name)
    }

    private var recentTitle: String {
        guard let story = stories.sorted(by: { $0.heardAt > $1.heardAt }).first else { return "" }
        return "Recent story: \(story.title)"
    }

    private func modeLink<Destination: View>(
        title: String,
        systemImage: String,
        detail: String,
        fill: Color,
        titleInk: Color,
        destination: Destination
    ) -> some View {
        NavigationLink {
            destination
        } label: {
            HStack(alignment: .center, spacing: 16) {
                Image(systemName: systemImage)
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(titleInk)
                    .frame(width: 52, height: 52)
                    .background(titleInk.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(.title2, design: .rounded).weight(.semibold))
                        .foregroundStyle(titleInk)
                    Text(detail)
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundStyle(titleInk.opacity(0.82))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(palette.line))
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(HabloTapStyle())
        .accessibilityIdentifier("home.\(title.lowercased())")
    }
}

struct FocusSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hablo) private var palette
    @Environment(\.modelContext) private var context
    @State private var custom: String

    init(current: String) {
        let presets = FocusSheet.presets
        _custom = State(initialValue: presets.contains(current) ? "" : current)
    }

    static let presets = [
        "Everyday life",
        "Construction and repairs",
        "Weather",
        "Restaurants"
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(Self.presets, id: \.self) { preset in
                        Button {
                            save(preset)
                        } label: {
                            Text(preset)
                                .font(.title3)
                                .foregroundStyle(palette.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                                .background(palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(HabloTapStyle())
                        .accessibilityIdentifier("focus.\(preset)")
                    }
                    TextField("Or write your own", text: $custom)
                        .textFieldStyle(.roundedBorder)
                    Button("Use this") { save(custom) }
                        .buttonStyle(.borderedProminent)
                }
                .padding(24)
            }
            .habloPaper()
            .navigationTitle("Focus")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    private func save(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        ProgressStore(context: context).updateProfile { $0.focusTopic = trimmed }
        dismiss()
    }
}
