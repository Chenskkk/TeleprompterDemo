import Foundation
import Combine
final class ScriptStore: ObservableObject {
    @Published private(set) var scripts: [ScriptItem] = []
    @Published var selectedScriptID: UUID?

    private let storageKey = "teleprompter.scripts"

    init() {
        load()
        if scripts.isEmpty {
            scripts = [
                ScriptItem(
                    title: "示例稿件",
                    content: "大家好，欢迎来到今天的视频。这里是提词器示例文本，你可以在稿件里自由编辑。",
                    updatedAt: Date()
                )
            ]
            selectedScriptID = scripts.first?.id
            persist()
        } else {
            selectedScriptID = scripts.first?.id
        }
    }

    var selectedScript: ScriptItem? {
        guard let selectedScriptID else { return scripts.first }
        return scripts.first(where: { $0.id == selectedScriptID })
    }

    func addScript() -> ScriptItem {
        let item = ScriptItem(title: "新稿件", content: "在这里输入你的台词")
        scripts.insert(item, at: 0)
        selectedScriptID = item.id
        persist()
        return item
    }

    func update(_ item: ScriptItem) {
        guard let index = scripts.firstIndex(where: { $0.id == item.id }) else { return }
        var updated = item
        updated.updatedAt = Date()
        scripts[index] = updated
        persist()
    }

    func delete(ids: Set<UUID>) {
        scripts.removeAll { ids.contains($0.id) }
        if let selectedScriptID, ids.contains(selectedScriptID) {
            self.selectedScriptID = scripts.first?.id
        }
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(scripts) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    private func load() {
        guard
            let data = UserDefaults.standard.data(forKey: storageKey),
            let decoded = try? JSONDecoder().decode([ScriptItem].self, from: data)
        else { return }
        scripts = decoded.sorted(by: { $0.updatedAt > $1.updatedAt })
    }
}
