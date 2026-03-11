import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: ScriptStore

    var body: some View {
        TabView {
            ScriptListView()
                .tabItem {
                    Label("稿件", systemImage: "doc.text")
                }

            PrompterView()
                .tabItem {
                    Label("提词", systemImage: "text.viewfinder")
                }
        }
        .toolbarColorScheme(.dark, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .toolbarBackground(Color.black.opacity(0.82), for: .tabBar)
        .onAppear {
            if store.selectedScriptID == nil {
                store.selectedScriptID = store.scripts.first?.id
            }
        }
    }
}
