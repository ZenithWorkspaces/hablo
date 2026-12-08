import SwiftData
import SwiftUI

struct ProgressScreen: View {
    @Environment(\.hablo) private var palette
    @Query private var profiles: [LearnerProfile]
    @Query private var patterns: [PatternProgress]
    @Query private var vocab: [VocabProgress]
    @Query private var stories: [StoryRecord]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(profiles.first?.level.title ?? LearnerLevel.absoluteBeginner.title)
                        .font(.title2)
                        .foregroundStyle(palette.ink)
                    NavigationLink {
                        PlacementView()
                    } label: {
                        Text("Placement")
                            .foregroundStyle(palette.accent)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(HabloTapStyle())
                    .accessibilityIdentifier("progress.placement")
                }

                ForEach(families, id: \.self) { family in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(family)
                            .font(.headline)
                            .foregroundStyle(palette.ink)
                        ForEach(rows(in: family)) { row in
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.title)
                                        .foregroundStyle(palette.ink)
                                }
                                Spacer(minLength: 12)
                                Text(row.band.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(color(for: row.band))
                            }
                            .padding(.vertical, 6)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Vocab")
                        .font(.headline)
                    Text(vocabLine)
                        .foregroundStyle(palette.muted)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Recent stories")
                        .font(.headline)
                    if stories.isEmpty {
                        Text("None yet.")
                            .foregroundStyle(palette.muted)
                    } else {
                        ForEach(stories.sorted { $0.heardAt > $1.heardAt }.prefix(6)) { story in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(story.title)
                                    .foregroundStyle(palette.ink)
                                Text("\(story.topic) · \(story.correct) of \(story.total) · \(story.mode)")
                                    .font(.caption)
                                    .foregroundStyle(palette.muted)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .padding(24)
        }
        .habloPaper()
        .navigationTitle("Progress")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var families: [String] {
        var seen: [String] = []
        for pattern in Curriculum.patterns where !seen.contains(pattern.family) {
            seen.append(pattern.family)
        }
        return seen
    }

    private func rows(in family: String) -> [ProgressRow] {
        Curriculum.patterns.filter { $0.family == family }.map { pattern in
            let stored = patterns.first { $0.patternID == pattern.id }
            let band = ProgressEngine.band(
                strength: stored?.strength ?? 0,
                reviewCount: stored?.reviewCount ?? 0,
                successfulRecalls: stored?.successfulRecalls ?? 0
            )
            return ProgressRow(id: pattern.id, title: pattern.title, summary: pattern.summary, band: band)
        }
    }

    private var vocabLine: String {
        let solid = vocab.filter {
            ProgressEngine.band(strength: $0.strength, reviewCount: $0.reviewCount, successfulRecalls: $0.successfulRecalls) == .solid
        }.count
        let touched = vocab.filter { $0.reviewCount > 0 }.count
        if touched == 0 {
            return "No list words yet."
        }
        return "\(solid) solid, \(touched) practiced."
    }

    private func color(for band: MasteryBand) -> Color {
        switch band {
        case .solid: return palette.solid
        case .shaky: return palette.shaky
        case .gettingThere: return palette.getting
        case .notYet: return palette.muted
        }
    }
}

private struct ProgressRow: Identifiable {
    let id: String
    let title: String
    let summary: String
    let band: MasteryBand
}
