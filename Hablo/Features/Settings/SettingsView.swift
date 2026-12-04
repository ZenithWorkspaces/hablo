import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.hablo) private var palette
    @Environment(\.modelContext) private var context
    @Query private var profiles: [LearnerProfile]
    @State private var workerURL = AppSettings.workerURL
    @State private var token = ""
    @State private var hasToken = !AppSettings.accessToken.isEmpty
    @State private var rate = AppSettings.speechRate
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
                Text(profiles.first?.level.detail ?? LearnerLevel.returning.detail)
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
            }

            Section("Voice") {
                Slider(value: $rate, in: 0.35...0.58) {
                    Text("Speaking pace")
                }
                .onChange(of: rate) { _, newValue in
                    AppSettings.speechRate = newValue
                }
            }

            Section("Tutor connection") {
                Text("TestFlight already includes the tutor connection. Change these only if you want a different worker.")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
                TextField("https://hablo.example.workers.dev", text: $workerURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                SecureField(hasToken ? "Token saved. Enter a new one to replace it." : "Access token", text: $token)
                Button(checking ? "Checking…" : "Save and check") {
                    Task { await saveAndCheck() }
                }
                .disabled(checking)
                if !status.isEmpty {
                    Text(status)
                        .font(.footnote)
                        .foregroundStyle(palette.muted)
                }
            }

            Section("On this phone") {
                Text("Without a connection, Hablo still runs: card sessions, four bundled stories, the on-device Spanish voice, and a scripted tutor for chat and drive.")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.paper.ignoresSafeArea())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var levelBinding: Binding<LearnerLevel> {
        Binding(
            get: { profiles.first?.level ?? .returning },
            set: { level in
                ProgressStore(context: context).updateProfile { $0.level = level }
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
            status = "No https address yet. Offline mode stays on."
            return
        }
        do {
            let ok = try await ProxyTutor.health()
            status = ok ? "Connected." : "The worker answered, but it is not ready."
        } catch {
            status = "Could not reach that address, or the token was refused."
        }
    }
}
