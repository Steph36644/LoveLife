import LoveLifeCore
import SwiftUI

struct PeriodPlanView: View {
    @Environment(PlannerStore.self) private var store
    let type: PeriodType
    let key: String

    @State private var draft = ""
    @FocusState private var titleFocused: Bool

    private var plan: PeriodPlan? {
        store.periodPlan?.periodType == type && store.periodPlan?.periodKey == key ? store.periodPlan : nil
    }
    private var items: [PlannedTask] { plan?.items ?? [] }
    private var scope: TaskScope { type == .week ? .week(key) : .month(key) }
    private var trimmedDraft: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                HStack(spacing: 10) {
                    Image(systemName: "plus.circle.fill").foregroundStyle(.teal)
                    TextField(type == .week ? "添加本周目标，回车保存" : "添加本月任务，回车保存", text: $draft)
                        .textFieldStyle(.plain)
                        .focused($titleFocused)
                        .onSubmit(add)
                    Button("添加", action: add)
                        .buttonStyle(.borderedProminent)
                        .disabled(store.isBusy || trimmedDraft.isEmpty)
                }
                .padding(12)
                .background(.background, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(titleFocused ? Color.teal : Color.secondary.opacity(0.25)))
                Divider()
                HStack {
                    Text(type == .week ? "周目标与任务" : "月任务").font(.headline)
                    Spacer()
                    Text("\(items.count) 项").foregroundStyle(.secondary)
                }
                if items.isEmpty {
                    ContentUnavailableView(
                        type == .week ? "本周清单还是空的" : "本月清单还是空的",
                        systemImage: type == .week ? "target" : "calendar",
                        description: Text("可直接写目标，不必先拆到某一天。")
                    )
                    .frame(minHeight: 160)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { task in
                            PeriodTaskRow(task: task, scope: scope, orderedIDs: items.map(\.id))
                            Divider()
                        }
                    }
                }
                ReviewEditorView()
                NumbersEditorView(type: type, key: key)
            }
            .padding(24)
        }
    }

    private var header: some View {
        HStack {
            Button(type == .week ? "上一周" : "上一月", systemImage: "chevron.left") { move(-1) }
                .labelStyle(.iconOnly).help(type == .week ? "上一周" : "上一月")
            Button(type == .week ? "下一周" : "下一月", systemImage: "chevron.right") { move(1) }
                .labelStyle(.iconOnly).help(type == .week ? "下一周" : "下一月")
            VStack(alignment: .leading) {
                Text(type == .week ? "周计划" : "月计划").font(.headline).foregroundStyle(.secondary)
                Text(type == .week ? DesktopDate.weekRange(key) : DesktopDate.monthTitle(key))
                    .font(.largeTitle.bold())
            }
            Spacer()
            Button(type == .week ? "回到本周" : "回到本月") {
                if type == .week {
                    Task { await store.select(.week(DesktopDate.monday(containing: store.todayKey))) }
                } else {
                    Task { await store.select(.month(String(store.todayKey.prefix(7)))) }
                }
            }
        }
    }

    private func move(_ amount: Int) {
        if type == .week {
            Task { await store.moveWeek(by: amount) }
        } else {
            Task { await store.moveMonth(by: amount) }
        }
    }

    private func add() {
        guard !store.isBusy else { return }
        let title = draft
        Task {
            let succeeded = await store.runMutation { service in
                if type == .week {
                    _ = try await service.add(title: title, weekKey: key)
                } else {
                    _ = try await service.add(title: title, monthKey: key)
                }
            }
            if succeeded { draft = "" }
            titleFocused = true
        }
    }
}

private struct PeriodTaskRow: View {
    @Environment(PlannerStore.self) private var store
    let task: PlannedTask
    let scope: TaskScope
    let orderedIDs: [Int64]

    @State private var expanded = false
    @State private var actions: [TaskRecord] = []
    @State private var errorMessage: String?

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 6) {
                Text("关联日行动").font(.caption.bold()).foregroundStyle(.secondary)
                if let errorMessage {
                    Text(errorMessage).font(.caption).foregroundStyle(.red)
                } else if actions.isEmpty {
                    Text("暂无关联日行动").font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(actions) { action in
                        Button {
                            Task { await store.openRelatedTaskDetail(id: action.id) }
                        } label: {
                            HStack {
                                Image(systemName: action.status == .completed ? "checkmark.circle.fill" : "circle")
                                Text(action.title)
                                Text(DesktopDate.schedule(start: action.scheduledStart, end: action.scheduledEnd))
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                            .font(.callout)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("查看详情") { Task { await store.openRelatedTaskDetail(id: action.id) } }
                            Divider()
                            Button("删除任务…", role: .destructive) {
                                store.requestDeleteConfirmation(ids: [action.id])
                            }
                            .disabled(store.isBusy)
                        }
                    }
                }
            }
            .padding(.leading, 36).padding(.bottom, 8)
        } label: {
            TaskRowView(task: TaskRowModel(task), scope: scope, orderedIDs: orderedIDs)
        }
        .onChange(of: expanded) { _, isExpanded in
            if isExpanded { Task { await loadActions() } }
        }
        .onChange(of: store.periodPlan) { _, _ in
            if expanded { Task { await loadActions() } }
        }
    }

    private func loadActions() async {
        do {
            actions = try await store.linkedActions(goalID: task.id)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
