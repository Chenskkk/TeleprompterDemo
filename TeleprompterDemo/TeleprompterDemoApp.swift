import SwiftUI

@main
struct TeleprompterDemoApp: App {
    @StateObject private var store = ScriptStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}
