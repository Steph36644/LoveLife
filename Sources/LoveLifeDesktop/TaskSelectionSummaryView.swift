import SwiftUI

struct TaskSelectionSummaryView: View {
    @Environment(PlannerStore.self) private var store

    private var targetIDs: [Int64] { store.batchDeleteTargetIDs }
    private var count: Int { targetIDs.count }
    private var isReadOnly: Bool { store.isCurrentSelectionReadOnly }

    var body: some View {
        List {
            Group {
                card("选中摘要") {
                    Text("已选中 \(count) 项任务").font(.title3.bold())
                    ForEach(Array(targetIDs.prefix(10)), id: \.self) { id in
                        Text("\(store.displayTitle(for: id))  #\(id)")
                            .font(.callout)
                            .lineLimit(1)
                    }
                    if count > 10 {
                        Text("… 以及另外 \(count - 10) 项")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                card("批量操作") {
                    Button("删除 \(count) 个任务…", role: .destructive) {
                        store.requestDeleteConfirmation(ids: targetIDs)
                    }
                    .disabled(store.isBusy || isReadOnly || targetIDs.isEmpty)
                    .accessibilityLabel("删除 \(count) 个任务…")
                    Text(deleteReasonText).font(.caption).foregroundStyle(.secondary)
                    Button("取消多选") { Task { await store.clearTaskSelection() } }
                        .disabled(store.isBusy)
                    if let error = store.errorMessage {
                        Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)
                    }
                }
            }
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .frame(minWidth: 320)
        .navigationTitle("多选任务")
    }

    private var deleteReasonText: String {
        if isReadOnly {
            return "当前为已归档清单只读视图，不能永久删除；请先在上方取消归档。"
        }
        if store.isBusy || store.isLoadingDetail {
            return "正在处理其他操作或读取任务详情，请稍候再试。"
        }
        return "永久删除不可恢复（取消任务仍会保留记录）；只想停止做这件事请用上方「取消任务」。删除前会自动生成整库备份（恢复为整库回滚）。"
    }

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.22), in: RoundedRectangle(cornerRadius: 10))
    }
}
