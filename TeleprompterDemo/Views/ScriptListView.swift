import SwiftUI

struct ScriptListView: View {
    @EnvironmentObject private var store: ScriptStore
    @State private var editingItem: ScriptItem?

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.09, green: 0.11, blue: 0.16), Color(red: 0.05, green: 0.06, blue: 0.08)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                if store.scripts.isEmpty {
                    Text("还没有稿件，点击右上角 + 新建")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white.opacity(0.78))
                        .padding()
                } else {
                    List(selection: $store.selectedScriptID) {
                        ForEach(store.scripts) { item in
                            scriptCard(item: item)
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                                .onTapGesture {
                                    store.selectedScriptID = item.id
                                }
                                .onLongPressGesture {
                                    editingItem = item
                                }
                        }
                        .onDelete { indexSet in
                            let ids = Set(indexSet.map { store.scripts[$0].id })
                            store.delete(ids: ids)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("我的稿件")
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        editingItem = store.addScript()
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.bold)
                    }
                }
            }
            .sheet(item: $editingItem) { item in
                ScriptEditorView(item: item) { updated in
                    store.update(updated)
                    editingItem = nil
                }
            }
        }
    }

    private func scriptCard(item: ScriptItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(item.title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Spacer()

                if store.selectedScriptID == item.id {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.cyan)
                }
            }

            Text(item.content)
                .lineLimit(2)
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.75))
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
        )
    }
}
