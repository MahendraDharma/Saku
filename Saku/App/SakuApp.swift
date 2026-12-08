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
                    await InstallExpiryReminders.refresh()
                }
                .onChange(of: scenePhase) {
                    if scenePhase == .active {
                        Task { await PatternSync.sync() }
                        Task { await InstallExpiryReminders.refresh() }
                    }
                }
        }
        .modelContainer(AppModel.container)
    }
}
