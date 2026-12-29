import LoveLifeCore
import SwiftUI

struct InboxView: View {
    @Environment(PlannerStore.self) private var store
    @State private var draft = ""
    @FocusState private var titleFocused: Bool

    private var trimmedDraft: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Label("收集箱", systemImage: "tray.full").font(.largeTitle.bold())
                Spacer()
                Text("\(store.inbox.count) 项未分类任务").foregroundStyle(.secondary)
            }
            Text("先记下来，再安排日期或清单。已排日但未分类的任务也会留在这里。")
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill").foregroundStyle(.teal)
                TextField("快速添加任务标题，回车保存", text: $draft)
                    .textFieldStyle(.plain)
                    .focused($titleFocused)
                    .onSubmit(add)
                    .accessibilityLabel("收集箱快速添加标题")
                Button("添加", action: add)
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isBusy || trimmedDraft.isEmpty)
            }
            .padding(12)
            .background(.background, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(titleFocused ? Color.teal : Color.secondary.opacity(0.25)))
            Divider()
            if store.inbox.isEmpty {
                ContentUnavailableView {
                    Label("收集箱还是空的", systemImage: "tray")
                } description: {
                    Text("在上方输入第一条任务，按回车保存到本机。无需选择日期或目录。")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(store.inbox) { task in
                            TaskRowView(
                                task: TaskRowModel(task, today: store.todayKey),
                                scope: .inbox,
                                orderedIDs: store.inbox.map(\.id)
                            )
                            Divider()
                        }
                    }
                }
            }
        }
        .padding(24)
        .onAppear { titleFocused = true }
    }

    private func add() {
        guard !store.isBusy else { return }
        let title = draft
        Task {
            await store.runMutation { _ = try await $0.add(title: title) }
            if store.errorMessage == nil { draft = "" }
            titleFocused = true
        }
    }
}
