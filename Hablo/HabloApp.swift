import SwiftData
import SwiftUI

@main
struct HabloApp: App {
    private let container: ModelContainer

    init() {
        let schema = Schema([
            LearnerProfile.self,
            PatternProgress.self,
            VocabProgress.self,
            StoryRecord.self,
            StudySession.self
        ])
        let uiTest = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        do {
            container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(isStoredInMemoryOnly: uiTest)]
            )
        } catch {
            fatalError("Hablo could not open its local store. \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}

struct RootView: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HomeView()
            .environment(\.hablo, HabloPalette.resolve(scheme))
            .tint(HabloPalette.resolve(scheme).accent)
    }
}
