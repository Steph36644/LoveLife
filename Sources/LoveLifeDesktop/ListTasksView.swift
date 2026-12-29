import LoveLifeCore
import SwiftUI

struct ListTasksView: View {
    @Environment(PlannerStore.self) private var store
    let listID: Int64

    @State private var draft = ""
    @FocusState private var titleFocused: Bool

    private var collection: CollectionRecord? { store.collection(id: listID) }
    private var isArchived: Bool { collection?.archived ?? true }
    private var breadcrumb: String {
        var names: [String] = []
        var visited: Set<Int64> = []
        var current = collection
        while let item = current, visited.insert(item.id).inserted, names.count < 32 {
            names.append(item.name)
            current = item.parentID.flatMap { store.collection(id: $0) }
        }
        return names.reversed().joined(separator: " / ")
    }
    private var trimmedDraft: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !breadcrumb.isEmpty {
                Text(breadcrumb).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
            HStack {
                Label(collection?.name ?? "清单 #\(listID)", systemImage: "list.bullet")
                    .font(.largeTitle.bold())
                Spacer()
                Text("\(store.listItems.count) 项").foregroundStyle(.secondary)
            }
            if isArchived {
                HStack {
                    Label("已归档（只读查看），任务、排期与历史仍然保留", systemImage: "archivebox")
                    Spacer()
                    Button("取消归档") {
                        Task {
                            await store.runMutation { _ = try await $0.setCollectionArchived(id: listID, archived: false) }
                        }
                    }
                    .disabled(store.isBusy)
                }
                .padding(10)
                .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            }
            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill").foregroundStyle(.teal)
                TextField("添加到本清单，回车保存", text: $draft)
                    .textFieldStyle(.plain)
                    .focused($titleFocused)
                    .onSubmit(add)
                    .disabled(isArchived)
                Button("添加", action: add)
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isBusy || isArchived || trimmedDraft.isEmpty)
            }
            .padding(12)
            .background(.background, in: RoundedRectangle(cornerRadius: 10))
            Divider()
            if store.listItems.isEmpty {
                ContentUnavailableView("清单还是空的", systemImage: "list.bullet", description: Text("在上方添加，或从其他任务右键移动到本清单。"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(store.listItems) { task in
                            TaskRowView(
                                task: TaskRowModel(task, today: store.todayKey),
                                scope: .list(listID),
                                orderedIDs: store.listItems.map(\.id),
                                allowsEditing: !isArchived
                            )
                            Divider()
                        }
                    }
                }
            }
        }
        .padding(24)
    }

    private func add() {
        guard !store.isBusy, !isArchived else { return }
        let title = draft
        Task {
            let succeeded = await store.runMutation { _ = try await $0.add(title: title, listID: listID) }
            if succeeded { draft = "" }
            titleFocused = true
        }
    }
}
