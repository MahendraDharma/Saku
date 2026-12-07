import SwiftUI
import SwiftData

@main
struct SakuApp: App {
    var body: some Scene {
        WindowGroup {
            HomeView()
                .preferredColorScheme(.dark)
                .task {
                    #if DEBUG
                    DemoData.seedIfRequested(AppModel.container.mainContext)
                    #endif
                    await BillReminders.requestAuthorization()
                }
        }
        .modelContainer(AppModel.container)
    }
}
