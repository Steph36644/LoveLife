import LoveLifeCore
import SwiftUI

struct GoalPickerView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let actionID: Int64
    let initialDay: String?
    let onSelect: (Int64?) async -> Bool

    @State private var weekKey = ""
    @State private var plan: PeriodPlan?
    @State private var search = ""
    @State private var errorMessage: String?
    @State private var loading = false

    private var items: [PlannedTask] {
        (plan?.items ?? []).filter {
            $0.id != actionID && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("选择周目标").font(.title2.bold())
                Spacer()
                Button("关闭", systemImage: "xmark") { dismiss() }
                    .labelStyle(.iconOnly)
                    .help("关闭目标选择")
                    .accessibilityLabel("关闭目标选择")
            }
            HStack {
                Button("上一周", systemImage: "chevron.left") { moveWeek(-7) }
                    .labelStyle(.iconOnly)
                    .help("上一周")
                Button("下一周", systemImage: "chevron.right") { moveWeek(7) }
                    .labelStyle(.iconOnly)
                    .help("下一周")
                Text(DesktopDate.weekRange(weekKey))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                Button("本周") {
                    weekKey = DesktopDate.monday(containing: store.todayKey)
                    Task { await load() }
                }
            }
            TextField("搜索本周目标", text: $search)
                .textFieldStyle(.roundedBorder)
            Group {
                if loading {
                    ProgressView("正在读取周目标…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage {
                    ContentUnavailableView {
                        Label("周目标读取失败", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("重试") { Task { await load() } }
                    }
                } else if items.isEmpty {
                    ContentUnavailableView("本周没有可选目标", systemImage: "target", description: Text("可切换周，或先在周计划中添加目标。"))
                } else {
                    List(items) { item in
                        Button {
                            Task {
                                if await onSelect(item.id) { dismiss() }
                            }
                        } label: {
                            HStack {
                                Image(systemName: "target").foregroundStyle(.teal)
                                VStack(alignment: .leading) {
                                    Text(item.title)
                                    Text(DesktopDate.schedule(start: item.scheduledStart, end: item.scheduledEnd))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("#\(item.id)").foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(store.isBusy)
                    }
                    .listStyle(.plain)
                }
            }
            .frame(minHeight: 260)
            Divider()
            HStack {
                Button("不关联周目标") {
                    Task {
                        if await onSelect(nil) { dismiss() }
                    }
                }
                .disabled(store.isBusy)
                Spacer()
                Text("只改变目标关联，不改变计划日与周清单")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(width: 520, height: 520)
        .onExitCommand { dismiss() }
        .task {
            if weekKey.isEmpty {
                let day = initialDay ?? defaultDay
                weekKey = DesktopDate.monday(containing: day)
            }
            await load()
        }
    }

    private var defaultDay: String {
        switch store.selection {
        case .day(let day): day
        case .week(let week): week
        case .month(let month): month + "-01"
        case .inbox, .list: store.todayKey
        }
    }

    private func moveWeek(_ days: Int) {
        weekKey = DesktopDate.addingDays(weekKey, days)
        Task { await load() }
    }

    private func load() async {
        guard !weekKey.isEmpty else { return }
        loading = true
        defer { loading = false }
        do {
            plan = try await store.service.weekPlan(containing: weekKey)
            errorMessage = nil
        } catch {
            plan = nil
            errorMessage = error.localizedDescription
        }
    }
}
