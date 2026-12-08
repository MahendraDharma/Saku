import SwiftUI
import SwiftData

@main
struct SakuApp: App {
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            HomeView()
                .preferredColorScheme(.dark)
                .task {
                    #if DEBUG
                    DemoData.seedIfRequested(AppModel.container.mainContext)
                    #endif
                    await PatternSync.sync()
                    await BillReminders.requestAuthorization()
                }
                .onChange(of: scenePhase) {
                    if scenePhase == .active { Task { await PatternSync.sync() } }
                }
        }
        .modelContainer(AppModel.container)
    }
}
