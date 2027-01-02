import LoveLifeCore
import SwiftUI

extension Notification.Name {
    static let loveLifeSaveActiveEditors = Notification.Name("LoveLife.SaveActiveEditors")
}

struct TaskDetailView: View {
    @Environment(PlannerStore.self) private var store
    let detail: TaskDetailState

    private enum ScheduleMode: String { case none, single, range }

    @State private var title = ""
    @State private var notes = ""
    @State private var originalTitle = ""
    @State private var originalNotes = ""
    @State private var scheduleMode: ScheduleMode = .none
    @State private var scheduleStart = Date()
    @State private var scheduleEnd = Date()
    @State private var selectedList: Int64 = -1
    @State private var weekEnabled = false
    @State private var weekDate = Date()
    @State private var monthEnabled = false
    @State private var month = ""
    @State private var newSubtask = ""
    @State private var showingGoals = false
    @State private var showingParentPicker = false

    private var task: TaskRecord { detail.task }
    private var hasUnsavedDetails: Bool { title != originalTitle || notes != originalNotes }
    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        List {
            Group {
                header
                detailsSection.disabled(isReadOnly)
                statusSection
                scheduleSection.disabled(isReadOnly)
                listSection.disabled(isReadOnly)
                relationSection.disabled(isReadOnly)
                subtasksSection.disabled(isReadOnly)
                historySection
                if hasUnsavedDetails {
                    Label("有未保存修改；切换任务不会自动写入标题或备注。", systemImage: "exclamationmark.circle")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .frame(minWidth: 320)
        .navigationTitle("任务详情")
        .onAppear(perform: resetDrafts)
        .onChange(of: task.id) { _, _ in resetDrafts() }
        .onChange(of: task.revision) { _, _ in
            if !hasUnsavedDetails { resetDrafts() }
        }
        .onExitCommand {
            if hasUnsavedDetails { resetDrafts() } else { store.setInspectorPresented(false) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .loveLifeSaveActiveEditors)) { _ in
            if hasUnsavedDetails { saveDetails() }
        }
        .sheet(isPresented: $showingGoals) {
            GoalPickerView(actionID: task.id, initialDay: task.scheduledStart ?? selectionDay) { goalID in
                await store.runMutation { _ = try await $0.setWeekGoal(taskID: task.id, goalID: goalID) }
            }
        }
        .sheet(isPresented: $showingParentPicker) {
            ParentTaskPickerSheet(taskID: task.id)
        }
    }

    private var header: some View {
        HStack {
            Label("任务 #\(task.id)", systemImage: "doc.text").font(.headline)
            Spacer()
            Button("关闭详情", systemImage: "xmark") { store.setInspectorPresented(false) }
                .labelStyle(.iconOnly)
                .help("关闭详情")
                .accessibilityLabel("关闭详情")
        }
    }

    private var detailsSection: some View {
        section("标题与备注") {
            TextField("任务标题", text: $title)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("任务标题")
            Text("备注（可多行，不必填）").font(.caption).foregroundStyle(.secondary)
            TextEditor(text: $notes)
                .frame(minHeight: 100)
                .padding(4)
                .background(.background, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(.secondary.opacity(0.25)))
                .accessibilityLabel("任务备注")
            if trimmedTitle.isEmpty { Text("标题不能只包含空白").font(.caption).foregroundStyle(.red) }
            Button("保存修改", action: saveDetails)
                .buttonStyle(.borderedProminent)
                .disabled(store.isBusy || trimmedTitle.isEmpty || !hasUnsavedDetails)
                .help("保存标题与备注 (⌘S)")
        }
    }

    private var statusSection: some View {
        section("状态与时间") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    statusBadge
                    Spacer()
                    if task.status == .open {
                        Button("完成") { mutate { _ = try await $0.complete(id: task.id) } }.disabled(store.isBusy)
                        Button("取消任务") { mutate { _ = try await $0.cancel(id: task.id) } }.disabled(store.isBusy)
                    } else {
                        Button("重新打开") { mutate { _ = try await $0.reopen(id: task.id) } }.disabled(store.isBusy)
                    }
                }
                LabeledContent("创建时间", value: dateTime(task.createdAt))
                LabeledContent("完成时间", value: task.completedAt.map(dateTime) ?? "—")
                LabeledContent("取消时间", value: task.cancelledAt.map(dateTime) ?? "—")
                LabeledContent("当前计划日期", value: DesktopDate.schedule(start: task.scheduledStart, end: task.scheduledEnd))
                if let week = task.weekKey { LabeledContent("所属周清单", value: DesktopDate.weekRange(week)) }
                if let month = task.monthKey { LabeledContent("所属月清单", value: DesktopDate.monthTitle(month)) }
            }
            .disabled(isReadOnly)
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                Text("永久删除").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Button("删除任务…", role: .destructive) {
                    store.requestDeleteConfirmation(ids: [task.id])
                }
                .disabled(store.isBusy || isReadOnly || store.isLoadingDetail)
                .accessibilityLabel("删除任务…")
                Text(deleteReasonText).font(.caption).foregroundStyle(.secondary)
                if let error = store.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)
                }
            }
        }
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

    private var scheduleSection: some View {
        section("排期") {
            Picker("排期方式", selection: $scheduleMode) {
                Text("不排日").tag(ScheduleMode.none)
                Text("单日").tag(ScheduleMode.single)
                Text("范围").tag(ScheduleMode.range)
            }
            .pickerStyle(.segmented)
            if scheduleMode != .none {
                DatePicker("开始", selection: $scheduleStart, displayedComponents: .date)
                if scheduleMode == .range {
                    DatePicker("结束", selection: $scheduleEnd, displayedComponents: .date)
                    if scheduleStart > scheduleEnd {
                        Text("开始日期不能晚于结束日期").font(.caption).foregroundStyle(.red)
                    }
                }
            }
            Button("保存排期") {
                let start = scheduleMode == .none ? nil : DesktopDate.day(from: scheduleStart)
                let end = scheduleMode == .range ? DesktopDate.day(from: scheduleEnd) : start
                mutate { _ = try await $0.reschedule(id: task.id, start: start, end: end) }
            }
            .disabled(store.isBusy || (scheduleMode == .range && scheduleStart > scheduleEnd))
        }
    }

    private var listSection: some View {
        section("归属清单") {
            Picker("清单", selection: $selectedList) {
                Text("未分类（收集箱）").tag(Int64(-1))
                ForEach(store.collections.filter { $0.kind == .list && (!$0.archived || $0.id == task.listID) }) { collection in
                    Text(collection.name + (collection.archived ? "（已归档）" : "")).tag(collection.id)
                }
            }
            .onChange(of: selectedList) { _, newValue in
                let listID = newValue == -1 ? nil : newValue
                guard listID != task.listID else { return }
                mutate { _ = try await $0.setTaskList(taskID: task.id, listID: listID) }
            }
            .disabled(store.isBusy)
        }
    }

    private var relationSection: some View {
        section("周目标与周期归属") {
            HStack {
                if let goalID = task.weekGoalID {
                    GoalTitleLabel(goalID: goalID)
                } else {
                    Text("未关联周目标").foregroundStyle(.secondary)
                }
                Spacer()
                Button(task.weekGoalID == nil ? "选择周目标…" : "更换周目标…") { showingGoals = true }
                    .disabled(store.isBusy)
            }
            if task.weekGoalID != nil {
                Button("解除关联") { mutate { _ = try await $0.setWeekGoal(taskID: task.id, goalID: nil) } }
                    .disabled(store.isBusy)
            }
            if !detail.goalActions.isEmpty {
                DisclosureGroup("此目标的关联日行动（\(detail.goalActions.count)）") {
                    ForEach(detail.goalActions) { action in
                        Button(action.title) { Task { await store.openRelatedTaskDetail(id: action.id) } }
                            .buttonStyle(.link)
                    }
                }
            }
            Divider()
            Toggle("属于周清单", isOn: $weekEnabled)
            if weekEnabled {
                DatePicker("周（任选周内一天）", selection: $weekDate, displayedComponents: .date)
            }
            Button("保存周清单归属") {
                let week = weekEnabled ? DesktopDate.monday(containing: DesktopDate.day(from: weekDate)) : nil
                mutate { _ = try await $0.setWeekList(taskID: task.id, weekKey: week) }
            }
            .disabled(store.isBusy)
            Toggle("属于月清单", isOn: $monthEnabled)
            if monthEnabled {
                TextField("月份（YYYY-MM）", text: $month).textFieldStyle(.roundedBorder)
            }
            Button("保存月清单归属") {
                mutate { _ = try await $0.setMonthList(taskID: task.id, monthKey: monthEnabled ? month : nil) }
            }
            .disabled(store.isBusy || (monthEnabled && month.isEmpty))
        }
    }

    private var subtasksSection: some View {
        section("子任务") {
            if let error = store.errorMessage {
                Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)
            }
            if let parentID = task.parentTaskID {
                HStack {
                    Text("父任务")
                    ParentTitleLabel(taskID: parentID)
                    Spacer()
                    Button("解除父子关系") { mutate { _ = try await $0.setParent(taskID: task.id, parentID: nil) } }
                        .disabled(store.isBusy)
                }
            } else {
                if detail.subtasks.isEmpty {
                    Text("暂无子任务。子任务独立勾选，父项状态不会连带改变。")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(detail.subtasks) { subtask in
                        HStack {
                            Button(subtask.status == .open ? "完成子任务" : "重开子任务", systemImage: subtask.status == .open ? "circle" : "checkmark.circle.fill") {
                                if subtask.status == .open {
                                    mutate { _ = try await $0.complete(id: subtask.id) }
                                } else {
                                    mutate { _ = try await $0.reopen(id: subtask.id) }
                                }
                            }
                            .labelStyle(.iconOnly)
                            .disabled(store.isBusy)
                            .help(subtask.status == .open ? "完成子任务" : "重新打开子任务")
                            .accessibilityLabel(subtask.status == .open ? "完成子任务" : "重新打开子任务")
                            Button(subtask.title) { Task { await store.openRelatedTaskDetail(id: subtask.id) } }.buttonStyle(.plain)
                            Spacer()
                            Button("解除父子关系", systemImage: "minus.circle") {
                                mutate { _ = try await $0.setParent(taskID: subtask.id, parentID: nil) }
                            }
                            .labelStyle(.iconOnly).help("解除父子关系").disabled(store.isBusy)
                        }
                    }
                }
                HStack {
                    TextField("新建独立子任务", text: $newSubtask)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(addSubtask)
                    Button("添加子任务", action: addSubtask)
                        .disabled(store.isBusy || newSubtask.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Button("关联已有任务为子任务…") { showingParentPicker = true }
                    .disabled(store.isBusy)
            }
        }
    }

    private var historySection: some View {
        section("历史记录") {
            if detail.history.isEmpty {
                Text("暂无历史").foregroundStyle(.secondary)
            } else {
                ForEach(detail.history) { event in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(dateTime(event.occurredAt)).font(.caption).foregroundStyle(.secondary)
                        Text(historyText(event)).font(.callout).textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if event.id != detail.history.last?.id { Divider() }
                }
            }
        }
    }

    private var statusBadge: some View {
        Text(statusName(task.status))
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(.teal.opacity(0.12), in: Capsule())
            .foregroundStyle(.teal)
    }

    private var isReadOnly: Bool {
        if case .list(let id) = store.selection { return store.collection(id: id)?.archived ?? false }
        return false
    }

    private var selectionDay: String? {
        switch store.selection {
        case .day(let day): day
        case .week(let week): week
        case .month(let month): month + "-01"
        case .inbox, .list: nil
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.22), in: RoundedRectangle(cornerRadius: 10))
    }

    private func resetDrafts() {
        originalTitle = task.title
        originalNotes = task.notes
        title = task.title
        notes = task.notes
        scheduleStart = DesktopDate.date(from: task.scheduledStart ?? store.todayKey)
        scheduleEnd = DesktopDate.date(from: task.scheduledEnd ?? task.scheduledStart ?? store.todayKey)
        scheduleMode = task.scheduledStart == nil ? .none : (task.scheduledStart == task.scheduledEnd ? .single : .range)
        selectedList = task.listID ?? -1
        weekEnabled = task.weekKey != nil
        weekDate = DesktopDate.date(from: task.weekKey ?? store.todayKey)
        monthEnabled = task.monthKey != nil
        month = task.monthKey ?? String(store.todayKey.prefix(7))
    }

    private func saveDetails() {
        guard !trimmedTitle.isEmpty, hasUnsavedDetails else { return }
        let newTitle = title
        let newNotes = notes
        Task {
            let succeeded = await store.runMutation { _ = try await $0.updateTask(id: task.id, title: newTitle, notes: newNotes) }
            if succeeded {
                originalTitle = newTitle
                originalNotes = newNotes
            }
        }
    }

    private func addSubtask() {
        let newTitle = newSubtask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newTitle.isEmpty else { return }
        store.clearError()
        Task {
            let succeeded = await store.runMutation { _ = try await $0.add(title: newTitle, parentTaskID: task.id) }
            if succeeded { newSubtask = "" }
        }
    }

    private func mutate(_ operation: @escaping (PlannerService) async throws -> Void) {
        Task { await store.runMutation(operation) }
    }

    private func dateTime(_ date: Date) -> String {
        date.formatted(date: .numeric, time: .shortened)
    }

    private func statusName(_ status: TaskStatus) -> String {
        switch status {
        case .open: "未做"
        case .completed: "已完成"
        case .cancelled: "已取消"
        }
    }

    private func statusName(_ raw: String?) -> String {
        switch raw {
        case "open": "未做"
        case "completed": "已完成"
        case "cancelled": "已取消"
        case nil: "无"
        default: raw ?? "无"
        }
    }

    private func historyText(_ event: TaskEvent) -> String {
        switch event.kind {
        case "created":
            "创建任务"
        case "rescheduled":
            "改期：\(DesktopDate.schedule(start: event.oldStart, end: event.oldEnd)) → \(DesktopDate.schedule(start: event.newStart, end: event.newEnd))"
        case "status_changed":
            "状态变更：\(statusName(event.oldValue)) → \(statusName(event.newValue))"
        case "details_updated":
            "修改标题或备注"
        case "list_changed":
            "所属清单：\(event.oldValue.map { "#\($0)" } ?? "收集箱") → \(event.newValue.map { "#\($0)" } ?? "收集箱")"
        case "goal_changed":
            "关联周目标：\(event.oldValue.map { "#\($0)" } ?? "无") → \(event.newValue.map { "#\($0)" } ?? "无")"
        case "parent_changed":
            "父任务：\(event.oldValue.map { "#\($0)" } ?? "无") → \(event.newValue.map { "#\($0)" } ?? "无")"
        default:
            event.kind
        }
    }
}

private struct ParentTitleLabel: View {
    @Environment(PlannerStore.self) private var store
    let taskID: Int64

    var body: some View {
        Text(store.goalTitleCache[taskID] ?? "#\(taskID)")
            .task { if store.goalTitleCache[taskID] == nil { _ = await store.goalTitle(for: taskID) } }
    }
}

private struct ParentTaskPickerSheet: View {
    @Environment(PlannerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let taskID: Int64
    @State private var rawParentID = ""
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("关联已有任务为子任务").font(.title2.bold())
            Text("当前任务 #\(taskID) 将成为下方父任务的独立子任务。")
            TextField("父任务 ID", text: $rawParentID)
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)
            Text("服务端会拒绝自身、超一层或形成环的关联；失败原因显示在下方。")
                .font(.caption).foregroundStyle(.secondary)
            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red).textSelection(.enabled)
            }
            HStack {
                Button("取消") { dismiss() }
                Spacer()
                Button("关联", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isBusy || Int64(rawParentID) == nil)
            }
        }
        .padding(22)
        .frame(width: 440)
        .onAppear {
            errorMessage = nil
            store.clearError()
        }
        .onExitCommand { dismiss() }
    }

    private func save() {
        guard let parentID = Int64(rawParentID) else { return }
        errorMessage = nil
        store.clearError()
        Task {
            let succeeded = await store.runMutation { _ = try await $0.setParent(taskID: taskID, parentID: parentID) }
            if succeeded { dismiss() } else { errorMessage = store.errorMessage }
        }
    }
}
