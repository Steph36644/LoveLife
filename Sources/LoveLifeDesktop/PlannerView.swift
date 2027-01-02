import LoveLifeCore
import SwiftUI

struct PlannerView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationSplitView {
            SidebarView()
        } detail: {
            VStack(spacing: 0) {
                if store.isShowingStaleData {
                    HStack {
                        Label(store.errorMessage ?? "刷新失败，当前显示上次读取结果", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Spacer()
                        Button("重新读取") { Task { await store.refresh() } }
                            .disabled(store.isBusy)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(.orange.opacity(0.1))
                } else if let error = store.errorMessage, store.hasVisibleCache {
                    HStack(alignment: .top) {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                        Spacer()
                        Button("重新读取") { Task { await store.refresh() } }
                            .disabled(store.isBusy)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(.red.opacity(0.08))
                }
                content
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toolbar {
                ToolbarItemGroup {
                    Button("刷新", systemImage: "arrow.clockwise") { Task { await store.refresh() } }
                        .help("重新读取本机任务 (⌘R)")
                        .accessibilityLabel("刷新")
                        .disabled(store.isBusy)
                    Button(store.isInspectorPresented ? "隐藏详情" : "显示详情", systemImage: "sidebar.trailing") {
                        if store.isInspectorPresented {
                            store.setInspectorPresented(false)
                        } else if store.taskSelection.selectedIDs.count > 1 {
                            store.setInspectorPresented(true)
                        } else if store.selectedTaskID != nil {
                            store.setInspectorPresented(true)
                        } else if let id = store.taskSelection.selectedIDs.first ?? firstVisibleTaskID {
                            Task { await store.selectTask(id) }
                        }
                    }
                    .help("显示或隐藏任务详情")
                    .accessibilityLabel("显示或隐藏任务详情")
                    .disabled(!store.isInspectorPresented && store.selectedTaskID == nil && store.taskSelection.selectedIDs.isEmpty && firstVisibleTaskID == nil)
                }
            }
            .inspector(isPresented: Binding(
                get: { store.isInspectorPresented },
                set: { store.setInspectorPresented($0) }
            )) {
                inspectorContent
                    .frame(minWidth: 320, alignment: .topLeading)
                    .inspectorColumnWidth(min: 320, ideal: 360, max: 460)
            }
        }
        .tint(.teal)
        .confirmationDialog(
            deleteConfirmationTitle,
            isPresented: Binding(
                get: { store.isDeleteConfirmationPresented },
                set: { newValue in if !newValue { store.cancelPendingDelete() } }
            ),
            titleVisibility: .visible
        ) {
            Button("永久删除", role: .destructive) {
                let snapshot = store.pendingDeleteItems
                Task { await store.confirmPendingDelete(items: snapshot) }
            }
            .disabled(store.isBusy)
            Button("取消", role: .cancel) {
                store.cancelPendingDelete()
            }
        } message: {
            Text(deleteConfirmationMessage)
        }
        .task { await store.refresh() }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active { Task { await store.refresh() } }
        }
    }

    @ViewBuilder private var content: some View {
        if store.errorMessage != nil && !store.hasVisibleCache {
            ContentUnavailableView {
                Label("读取本机计划失败", systemImage: "exclamationmark.triangle")
            } description: {
                Text(store.errorMessage ?? "请重试")
            } actions: {
                Button("重新读取") { Task { await store.refresh() } }
                    .disabled(store.isBusy)
            }
        } else if !store.hasVisibleCache {
            ProgressView("正在读取本机计划…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            switch store.selection {
            case .inbox:
                InboxView()
            case .day(let date):
                DayPlanView(date: date)
            case .week(let key):
                PeriodPlanView(type: .week, key: key)
            case .month(let key):
                PeriodPlanView(type: .month, key: key)
            case .list(let id):
                ListTasksView(listID: id)
            }
        }
    }

    @ViewBuilder private var inspectorContent: some View {
        if store.taskSelection.selectedIDs.count > 1 {
            TaskSelectionSummaryView()
        } else if store.isLoadingDetail {
            ProgressView("正在读取任务详情…")
        } else if let detail = store.selectedTaskDetail, detail.task.id == store.selectedTaskID {
            TaskDetailView(detail: detail)
        } else if let failedID = store.selectedTaskID {
            VStack(spacing: 12) {
                ContentUnavailableView(
                    "任务详情未加载",
                    systemImage: "exclamationmark.triangle",
                    description: Text("任务 #\(failedID) 详情尚未就绪或读取失败，请点击重试。")
                )
                Button("重新读取详情") { Task { await store.selectTask(failedID) } }
                    .disabled(store.isBusy)
            }
        } else {
            ContentUnavailableView(
                "未选择任务",
                systemImage: "checklist",
                description: Text("在左侧列表中点击任务查看详情，或用 Shift/⌘ 点击进行多选。")
            )
        }
    }

    private var deleteConfirmationTitle: String {
        let items = store.displayDeleteItems
        return items.count == 1
            ? "永久删除这个任务？"
            : "永久删除这 \(items.count) 个任务？"
    }

    private var deleteConfirmationMessage: String {
        let items = store.displayDeleteItems
        let idPreview = items.prefix(5).map { String($0.id) }.joined(separator: ", ")
            + (items.count > 5 ? ", …" : "")
        let firstParagraph: String
        if items.count == 1, let item = items.first {
            firstParagraph = "将永久删除任务 #\(item.id)「\(item.title)」。永久删除后不可恢复（取消任务仍会保留记录）。关联的日行动与子任务不会被删除，只会解除归属。"
        } else {
            firstParagraph = "将永久删除这 \(items.count) 个任务（ID：\(idPreview)）。永久删除后不可恢复（取消任务仍会保留记录）。关联的日行动与子任务不会被删除，只会解除归属。"
        }
        return firstParagraph + "\n\n确认后先在本机 Backups/AutoDelete 目录生成整库备份，备份失败则不删除。「本机保护 → 从备份恢复…」会把整个数据库回滚到备份时点，不是只找回被删任务；备份之后的其他新增和修改也会一并回退，恢复前会再次确认。"
    }

    private var firstVisibleTaskID: Int64? {
        switch store.selection {
        case .inbox: store.inbox.first?.id
        case .day: store.dayPlan?.items.first?.id
        case .week, .month: store.periodPlan?.items.first?.id
        case .list: store.listItems.first?.id
        }
    }
}
