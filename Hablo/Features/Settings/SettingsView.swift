import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.hablo) private var palette
    @Environment(\.modelContext) private var context
    @Query private var profiles: [LearnerProfile]
    @State private var workerURL = AppSettings.workerURL
    @State private var token = ""
    @State private var hasToken = !AppSettings.accessToken.isEmpty
    @State private var pace = PlaybackSpeed.normal
    @State private var status = ""
    @State private var checking = false

    var body: some View {
        Form {
            Section("Level") {
                Picker("Level", selection: levelBinding) {
                    ForEach(LearnerLevel.allCases) { level in
                        Text(level.title).tag(level)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                NavigationLink("Placement") { PlacementView() }
                    .accessibilityIdentifier("settings.placement")
            }

            Section("Speed") {
                PaceControl(pace: paceBinding, replaySlow: nil)
            }

            Section("Connection") {
                TextField("Worker URL", text: $workerURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                SecureField(hasToken ? "New token" : "Access token", text: $token)
                Button(checking ? "Checking…" : "Save and check") {
                    Task { await saveAndCheck() }
                }
                .disabled(checking)
                .accessibilityIdentifier("settings.save")
                if !status.isEmpty {
                    Text(status)
                        .font(.footnote)
                        .foregroundStyle(palette.muted)
                }
            }

        }
        .scrollContentBackground(.hidden)
        .habloPaper()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            pace = AppSettings.playbackSpeed(for: profiles.first?.level ?? .absoluteBeginner)
        }
        .onChange(of: profiles.first?.levelRaw) { _, _ in
            guard !AppSettings.hasPlaybackChoice else { return }
            pace = AppSettings.playbackSpeed(for: profiles.first?.level ?? .absoluteBeginner)
        }
    }

    private var paceBinding: Binding<PlaybackSpeed> {
        Binding(
            get: { pace },
            set: { newValue in
                pace = newValue
                AppSettings.setPlaybackSpeed(newValue)
            }
        )
    }

    private var levelBinding: Binding<LearnerLevel> {
        Binding(
            get: { profiles.first?.level ?? .absoluteBeginner },
            set: { level in
                ProgressStore(context: context).updateProfile { profile in
                    let changed = profile.level != level
                    profile.level = level
                    if changed {
                        profile.placementDone = true
                        profile.knownPhrases = []
                    }
                }
            }
        )
    }

    private func saveAndCheck() async {
        checking = true
        defer { checking = false }
        AppSettings.workerURL = workerURL
        workerURL = AppSettings.workerURL
        if !token.isEmpty {
            KeychainToken.save(token)
            token = ""
        }
        hasToken = !AppSettings.accessToken.isEmpty
        guard AppSettings.hasWorker else {
            status = "Offline"
            return
        }
        do {
            let ok = try await ProxyTutor.health()
            status = ok ? "Connected" : "Not ready"
        } catch {
            status = "Couldn't reach it"
        }
    }
}
