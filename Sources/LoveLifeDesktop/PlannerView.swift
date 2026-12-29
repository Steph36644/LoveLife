import LoveLifeCore
import SwiftUI

struct PlannerView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var store = store
        NavigationSplitView {
            SidebarView()
        } detail: {
            VStack(spacing: 0) {
                if store.isShowingStaleData {
                    HStack {
                        Label("刷新失败，当前显示上次读取结果", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Spacer()
                        Button("重试") { Task { await store.refresh() } }
                            .disabled(store.isBusy)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(.orange.opacity(0.1))
                } else if let error = store.errorMessage {
                    HStack(alignment: .top) {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                        Spacer()
                        Button("重试") { Task { await store.refresh() } }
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
                        .keyboardShortcut("r")
                        .help("重新读取本机任务 (⌘R)")
                        .accessibilityLabel("刷新")
                        .disabled(store.isBusy)
                    Button(store.selectedTaskID == nil ? "显示详情" : "隐藏详情", systemImage: "sidebar.trailing") {
                        if store.selectedTaskID == nil {
                            if let id = firstVisibleTaskID { Task { await store.selectTask(id) } }
                        } else {
                            Task { await store.selectTask(nil) }
                        }
                    }
                    .help("显示或隐藏任务详情")
                    .accessibilityLabel("显示或隐藏任务详情")
                    .disabled(store.selectedTaskID == nil && firstVisibleTaskID == nil)
                    Button("保存当前内容", systemImage: "square.and.arrow.down") {
                        if store.selectedTaskDetail != nil {
                            NotificationCenter.default.post(name: .loveLifeSaveActiveEditors, object: nil)
                        } else {
                            Task { await store.saveReview() }
                        }
                    }
                    .keyboardShortcut("s")
                    .hidden()
                    .disabled(store.isBusy)
                }
            }
            .inspector(isPresented: Binding(
                get: { store.selectedTaskID != nil && store.selectedTaskDetail != nil },
                set: { shown in if !shown { Task { await store.selectTask(nil) } } }
            )) {
                if let detail = store.selectedTaskDetail {
                    TaskDetailView(detail: detail)
                        .inspectorColumnWidth(min: 320, ideal: 360, max: 460)
                }
            }
        }
        .tint(.teal)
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
                Button("重试") { Task { await store.refresh() } }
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

    private var firstVisibleTaskID: Int64? {
        switch store.selection {
        case .inbox: store.inbox.first?.id
        case .day: store.dayPlan?.items.first?.id
        case .week, .month: store.periodPlan?.items.first?.id
        case .list: store.listItems.first?.id
        }
    }
}
