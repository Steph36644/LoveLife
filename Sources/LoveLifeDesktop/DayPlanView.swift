import LoveLifeCore
import SwiftUI

struct DayPlanView: View {
    @Environment(PlannerStore.self) private var store
    let date: String

    @State private var draft = ""
    @State private var goalID: Int64?
    @State private var showingGoals = false
    @FocusState private var titleFocused: Bool

    private var plan: DayPlan? { store.dayPlan?.date == date ? store.dayPlan : nil }
    private var items: [PlannedTask] { plan?.items ?? [] }
    private var trimmedDraft: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var weekKey: String { DesktopDate.monday(containing: date) }
    private var openPastItems: [PlannedTask] {
        date < store.todayKey ? items.filter { $0.status == .open } : []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                composer
                if !openPastItems.isEmpty { pastBanner }
                Divider()
                HStack {
                    Text("计划任务").font(.headline)
                    Spacer()
                    Text("\(items.count) 项").foregroundStyle(.secondary)
                }
                if items.isEmpty {
                    ContentUnavailableView {
                        Label("这一天还没有计划任务", systemImage: "calendar")
                    } description: {
                        Text("在上方快速添加，或从周清单把已有目标安排到这一天。")
                    }
                    .frame(minHeight: 170)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { task in
                            TaskRowView(
                                task: TaskRowModel(task),
                                scope: .day(date),
                                orderedIDs: items.map(\.id),
                                originalWeekKey: weekKey
                            )
                            Divider()
                        }
                    }
                }
                if let traces = plan?.movedAway, !traces.isEmpty { movedAway(traces) }
                ReviewEditorView()
            }
            .padding(24)
        }
        .sheet(isPresented: $showingGoals) {
            GoalPickerView(actionID: 0, initialDay: date) { selectedID in
                goalID = selectedID
                return true
            }
        }
        .onChange(of: date) { _, _ in
            draft = ""
            goalID = nil
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button("前一天", systemImage: "chevron.left") { Task { await store.moveDay(by: -1) } }
                    .labelStyle(.iconOnly).help("前一天").accessibilityLabel("前一天")
                Button("后一天", systemImage: "chevron.right") { Task { await store.moveDay(by: 1) } }
                    .labelStyle(.iconOnly).help("后一天").accessibilityLabel("后一天")
                VStack(alignment: .leading) {
                    Text(DesktopDate.longDay(date)).font(.largeTitle.bold())
                    if date == store.todayKey { Text("今天").font(.callout).foregroundStyle(.teal) }
                }
                Spacer()
                Button("今天") { Task { await store.select(.day(store.todayKey)) } }
                Button("明天") { Task { await store.select(.day(DesktopDate.addingDays(store.todayKey, 1))) } }
            }
            DatePicker("计划日", selection: Binding(
                get: { DesktopDate.date(from: date) },
                set: { newDate in Task { await store.select(.day(DesktopDate.day(from: newDate))) } }
            ), displayedComponents: .date)
            .fixedSize()
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill").foregroundStyle(.teal)
                TextField("添加这一天的行动，回车保存", text: $draft)
                    .textFieldStyle(.plain)
                    .focused($titleFocused)
                    .onSubmit(add)
                    .accessibilityLabel("日计划快速添加标题")
                Button(goalID == nil ? "关联周目标…" : "目标：#\(goalID!)") {
                    showingGoals = true
                }
                .disabled(store.isBusy)
                if let goalID {
                    GoalTitleLabel(goalID: goalID)
                    Button("解除目标", systemImage: "xmark.circle.fill") { self.goalID = nil }
                        .labelStyle(.iconOnly).help("解除周目标").accessibilityLabel("解除周目标")
                }
                Button("添加", action: add)
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isBusy || trimmedDraft.isEmpty)
            }
            Text("添加到 \(DesktopDate.short(date))；周目标只建立关联，不会把行动复制进周目标清单。")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(titleFocused ? Color.teal : Color.secondary.opacity(0.25)))
    }

    private var pastBanner: some View {
        HStack {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
            Text("这一天有 \(openPastItems.count) 项未完成任务，可保留原样、勾选完成或改期到其他日期。")
                .font(.callout)
            Spacer()
            Button("打开今天") { Task { await store.select(.day(store.todayKey)) } }
        }
        .padding(10)
        .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }

    private func movedAway(_ traces: [MoveTrace]) -> some View {
        DisclosureGroup("改期移出记录（\(traces.count)，不计入任务数）") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(traces) { trace in
                    Text("\(trace.title) · 原排期 \(DesktopDate.schedule(start: trace.oldStart, end: trace.oldEnd)) → 现已改至 \(DesktopDate.schedule(start: trace.currentScheduledStart, end: trace.currentScheduledEnd))（状态：\(statusName(trace.currentStatus))）")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.top, 8)
        }
        .padding(12)
        .background(.quaternary.opacity(0.2), in: RoundedRectangle(cornerRadius: 8))
    }

    private func add() {
        guard !store.isBusy else { return }
        let title = draft
        let linkedGoal = goalID
        Task {
            let succeeded = await store.runMutation {
                _ = try await $0.add(title: title, start: date, end: date, weekGoalID: linkedGoal)
            }
            if succeeded {
                draft = ""
                goalID = nil
            }
            titleFocused = true
        }
    }

    private func statusName(_ status: TaskStatus) -> String {
        switch status {
        case .open: "未做"
        case .completed: "已完成"
        case .cancelled: "已取消"
        }
    }
}
