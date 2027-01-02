import LoveLifeCore
import SwiftUI

struct TaskRowModel: Identifiable {
    let id: Int64
    let title: String
    let status: TaskStatus
    let scheduledStart: String?
    let scheduledEnd: String?
    let weekKey: String?
    let monthKey: String?
    let listID: Int64?
    let weekGoalID: Int64?
    let parentTaskID: Int64?
    let isOverdue: Bool

    init(_ task: PlannedTask) {
        id = task.id
        title = task.title
        status = task.status
        scheduledStart = task.scheduledStart
        scheduledEnd = task.scheduledEnd
        weekKey = task.weekKey
        monthKey = task.monthKey
        listID = task.listID
        weekGoalID = task.weekGoalID
        parentTaskID = task.parentTaskID
        isOverdue = task.isOverdue
    }

    init(_ task: TaskRecord, today: String) {
        id = task.id
        title = task.title
        status = task.status
        scheduledStart = task.scheduledStart
        scheduledEnd = task.scheduledEnd
        weekKey = task.weekKey
        monthKey = task.monthKey
        listID = task.listID
        weekGoalID = task.weekGoalID
        parentTaskID = task.parentTaskID
        isOverdue = task.status == .open && (task.scheduledEnd.map { $0 < today } ?? false)
    }
}

struct TaskRowView: View {
    @Environment(PlannerStore.self) private var store

    let task: TaskRowModel
    let scope: TaskScope
    let orderedIDs: [Int64]
    var allowsEditing = true
    var originalWeekKey: String? = nil

    @State private var showingSchedule = false
    @State private var showingLists = false
    @State private var showingGoals = false
    @FocusState private var isFocused: Bool

    private var index: Int? { orderedIDs.firstIndex(of: task.id) }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Button {
                toggleStatus()
            } label: {
                Image(systemName: iconName)
                    .font(.title3)
                    .foregroundStyle(iconColor)
            }
            .buttonStyle(.plain)
            .disabled(store.isBusy || !allowsEditing || store.taskSelection.selectedIDs.count > 1)
            .help(statusHelp)
            .accessibilityLabel(statusHelp)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(task.title)
                        .strikethrough(task.status == .cancelled)
                        .foregroundStyle(task.status == .cancelled ? .secondary : .primary)
                    Text("#\(task.id)").font(.caption2).foregroundStyle(.tertiary)
                    if task.status == .cancelled { badge("已取消", color: .secondary) }
                }
                HStack(spacing: 6) {
                    if task.scheduledStart != nil {
                        Text(DesktopDate.schedule(start: task.scheduledStart, end: task.scheduledEnd))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if task.isOverdue {
                        badge("逾期（原定 \(DesktopDate.short(task.scheduledEnd)) 截止）", color: .orange)
                    }
                    if let originalWeekKey, task.weekKey != originalWeekKey, let taskWeek = task.weekKey {
                        badge("原属周 \(DesktopDate.weekRange(taskWeek))", color: .secondary)
                    }
                    if let goalID = task.weekGoalID {
                        GoalTitleLabel(goalID: goalID)
                    }
                }
            }
            Spacer()
            if let index {
                HStack(spacing: 2) {
                    Button("上移", systemImage: "arrow.up") { move(from: index, offset: -1) }
                        .labelStyle(.iconOnly)
                        .disabled(store.isBusy || !allowsEditing || index == 0 || store.taskSelection.selectedIDs.count > 1)
                        .help("上移任务 (⌘↑)")
                        .accessibilityLabel("上移任务")
                    Button("下移", systemImage: "arrow.down") { move(from: index, offset: 1) }
                        .labelStyle(.iconOnly)
                        .disabled(store.isBusy || !allowsEditing || index == orderedIDs.count - 1 || store.taskSelection.selectedIDs.count > 1)
                        .help("下移任务 (⌘↓)")
                        .accessibilityLabel("下移任务")
                }
            }
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 6)
        .background(store.taskSelection.selectedIDs.contains(task.id) ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
        .background(RowContextBridge(onRightClick: {
            store.handleRowRightClick(id: task.id, orderedIDs: orderedIDs)
        }))
        .focusable()
        .focused($isFocused)
        .onAppear {
            RowClickModifierTracker.shared.startMonitoringIfNeeded()
        }
        .onTapGesture {
            isFocused = true
            let flags = RowClickModifierTracker.shared.consumeClickModifiers()
            let shift = flags.contains(.shift)
            let command = flags.contains(.command)
            Task {
                await store.handleRowClick(
                    id: task.id, orderedIDs: orderedIDs, shift: shift, command: command
                )
            }
        }
        .onKeyPress(phases: .down) { press in
            guard isFocused else { return .ignored }
            if press.key == KeyEquivalent("a"), press.modifiers.contains(.command) {
                Task { await store.selectAllVisibleTasks(orderedIDs: orderedIDs) }
                return .handled
            }
            if press.key == .escape, store.taskSelection.selectedIDs.count > 1 {
                Task { await store.clearTaskSelection() }
                return .handled
            }
            guard allowsEditing, !store.isBusy,
                  store.taskSelection.selectedIDs.count <= 1,
                  press.modifiers.contains(.command), let index else { return .ignored }
            if press.key == .upArrow {
                move(from: index, offset: -1)
                return .handled
            }
            if press.key == .downArrow {
                move(from: index, offset: 1)
                return .handled
            }
            return .ignored
        }
        .contextMenu {
            let targetIDs = store.contextDeleteTargetIDs(clickedRowID: task.id, orderedIDs: orderedIDs)
            let isMultiSelecting = store.taskSelection.selectedIDs.count > 1
            Button("查看详情") {
                Task {
                    await store.handleRowClick(
                        id: task.id, orderedIDs: orderedIDs, shift: false, command: false
                    )
                }
            }
            Button("安排到日期…") { showingSchedule = true }.disabled(!allowsEditing || isMultiSelecting)
            Button("移动到清单…") { showingLists = true }.disabled(!allowsEditing || isMultiSelecting)
            Button("选择周目标…") { showingGoals = true }.disabled(!allowsEditing || isMultiSelecting)
            if case .week = scope {
                Button("移出本周清单") { removeFromPeriod(.week) }.disabled(!allowsEditing || isMultiSelecting)
            }
            if case .month = scope {
                Button("移出本月清单") { removeFromPeriod(.month) }.disabled(!allowsEditing || isMultiSelecting)
            }
            Divider()
            if task.status == .open {
                Button("取消任务") { mutate { _ = try await $0.cancel(id: task.id) } }
                    .disabled(store.isBusy || !allowsEditing || isMultiSelecting)
            } else {
                Button("重新打开") { mutate { _ = try await $0.reopen(id: task.id) } }
                    .disabled(store.isBusy || !allowsEditing || isMultiSelecting)
            }
            if let index {
                Button("上移") { move(from: index, offset: -1) }
                    .disabled(store.isBusy || !allowsEditing || isMultiSelecting || index == 0)
                Button("下移") { move(from: index, offset: 1) }
                    .disabled(store.isBusy || !allowsEditing || isMultiSelecting || index == orderedIDs.count - 1)
            }
            Divider()
            Button(
                allowsEditing
                    ? (targetIDs.count > 1 ? "删除 \(targetIDs.count) 个任务…" : "删除任务…")
                    : "删除任务…（已归档只读）",
                role: .destructive
            ) {
                store.requestDeleteConfirmation(ids: targetIDs)
            }
            .disabled(store.isBusy || !allowsEditing)
            .help(allowsEditing ? "永久删除任务（删除前自动生成整库备份）" : "已归档清单为只读视图，请取消归档后再删除")
        }
        .sheet(isPresented: $showingSchedule) {
            ScheduleEditorSheet(task: task)
        }
        .sheet(isPresented: $showingLists) {
            ListPickerSheet(taskID: task.id, selectedListID: task.listID)
        }
        .sheet(isPresented: $showingGoals) {
            GoalPickerView(actionID: task.id, initialDay: task.scheduledStart ?? currentSelectionDay) { goalID in
                await store.runMutation { _ = try await $0.setWeekGoal(taskID: task.id, goalID: goalID) }
            }
        }
    }

    private var iconName: String {
        switch task.status {
        case .open: "circle"
        case .completed: "checkmark.circle.fill"
        case .cancelled: "xmark.circle"
        }
    }

    private var iconColor: Color {
        switch task.status {
        case .open: .secondary
        case .completed: .teal
        case .cancelled: .secondary
        }
    }

    private var statusHelp: String {
        switch task.status {
        case .open: "标记为已完成"
        case .completed, .cancelled: "重新打开任务"
        }
    }

    private var currentSelectionDay: String? {
        switch store.selection {
        case .day(let day): day
        case .week(let week): week
        case .month(let month): month + "-01"
        case .inbox, .list: nil
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.12), in: Capsule())
            .foregroundStyle(color)
    }

    private func toggleStatus() {
        if task.status == .open {
            mutate { _ = try await $0.complete(id: task.id) }
        } else {
            mutate { _ = try await $0.reopen(id: task.id) }
        }
    }

    private func move(from index: Int, offset: Int) {
        guard store.taskSelection.selectedIDs.count <= 1 else { return }
        let destination = index + offset
        guard orderedIDs.indices.contains(destination) else { return }
        var ids = orderedIDs
        let id = ids.remove(at: index)
        ids.insert(id, at: destination)
        mutate { _ = try await $0.reorder(scope: scope, orderedIDs: ids) }
    }

    private func removeFromPeriod(_ type: PeriodType) {
        switch type {
        case .week:
            mutate { _ = try await $0.setWeekList(taskID: task.id, weekKey: nil) }
        case .month:
            mutate { _ = try await $0.setMonthList(taskID: task.id, monthKey: nil) }
        case .day:
            break
        }
    }

    private func mutate(_ operation: @escaping (PlannerService) async throws -> Void) {
        Task { await store.runMutation(operation) }
    }
}

struct GoalTitleLabel: View {
    @Environment(PlannerStore.self) private var store
    let goalID: Int64

    var body: some View {
        Text("目标：\(store.goalTitleCache[goalID] ?? "#\(goalID)")")
            .font(.caption2)
            .foregroundStyle(.teal)
            .task {
                if store.goalTitleCache[goalID] == nil { _ = await store.goalTitle(for: goalID) }
            }
    }
}

struct ScheduleEditorSheet: View {
    @Environment(PlannerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let task: TaskRowModel

    private enum Mode: String, CaseIterable { case none, single, range }
    @State private var mode: Mode = .single
    @State private var start = Date()
    @State private var end = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("安排到日期").font(.title2.bold())
            Text(task.title).foregroundStyle(.secondary)
            Picker("排期方式", selection: $mode) {
                Text("不排日").tag(Mode.none)
                Text("单日").tag(Mode.single)
                Text("日期范围").tag(Mode.range)
            }
            .pickerStyle(.segmented)
            if mode != .none {
                DatePicker("开始日期", selection: $start, displayedComponents: .date)
                if mode == .range {
                    DatePicker("结束日期", selection: $end, displayedComponents: .date)
                    if start > end {
                        Text("开始日期不能晚于结束日期").foregroundStyle(.red).font(.caption)
                    }
                }
            }
            Text("改期保留任务 ID、所属清单、周月归属与目标关联。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("取消") { dismiss() }
                Spacer()
                Button("保存排期") { save() }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isBusy || (mode == .range && start > end))
            }
        }
        .padding(22)
        .frame(width: 440)
        .onAppear {
            if let day = task.scheduledStart {
                start = DesktopDate.date(from: day)
                end = DesktopDate.date(from: task.scheduledEnd ?? day)
                mode = task.scheduledEnd == day ? .single : .range
            } else {
                start = DesktopDate.date(from: store.todayKey)
                end = start
                mode = .single
            }
        }
        .onExitCommand { dismiss() }
    }

    private func save() {
        let startKey = mode == .none ? nil : DesktopDate.day(from: start)
        let endKey = mode == .range ? DesktopDate.day(from: end) : startKey
        Task {
            let succeeded = await store.runMutation { try await $0.reschedule(id: task.id, start: startKey, end: endKey) }
            if succeeded { dismiss() }
        }
    }
}

struct ListPickerSheet: View {
    @Environment(PlannerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let taskID: Int64
    let selectedListID: Int64?

    @State private var selection: Int64 = -1

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("移动到清单").font(.title2.bold())
            Picker("所属清单", selection: $selection) {
                Text("未分类（收集箱）").tag(Int64(-1))
                ForEach(store.collections.filter { $0.kind == .list && !$0.archived }) { collection in
                    Text(collection.name).tag(collection.id)
                }
            }
            .pickerStyle(.radioGroup)
            Text("移动只改变所属清单，保留排期、目标、状态和历史。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("取消") { dismiss() }
                Spacer()
                Button("移动") {
                    let listID = selection == -1 ? nil : selection
                    Task {
                        let succeeded = await store.runMutation { _ = try await $0.setTaskList(taskID: taskID, listID: listID) }
                        if succeeded { dismiss() }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.isBusy)
            }
        }
        .padding(22)
        .frame(width: 420, height: 320)
        .onAppear { selection = selectedListID ?? -1 }
        .onExitCommand { dismiss() }
    }
}

@MainActor
private final class RowClickModifierTracker {
    static let shared = RowClickModifierTracker()

    private var monitor: Any? = nil
    private var pendingDownFlagsRaw: UInt = 0
    private var pendingDownTimestamp: TimeInterval = 0
    private var hasPendingDown = false
    private var completedTimestamp: TimeInterval = -1
    private var completedFlagsRaw: UInt = 0
    private var hasCompletedReceipt = false

    private init() {}

    func startMonitoringIfNeeded() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] event in
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.handleLocalEvent(event)
                }
            }
            return event
        }
    }

    private func handleLocalEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown {
            pendingDownFlagsRaw = event.modifierFlags.rawValue
            pendingDownTimestamp = event.timestamp
            hasPendingDown = true
            invalidateCompletedReceipt()
            return
        }
        guard event.type == .leftMouseUp, hasPendingDown else { return }
        guard event.timestamp >= pendingDownTimestamp else {
            hasPendingDown = false
            invalidateCompletedReceipt()
            return
        }
        hasPendingDown = false
        completedTimestamp = event.timestamp
        completedFlagsRaw = pendingDownFlagsRaw
        hasCompletedReceipt = true
        let stamp = completedTimestamp
        Task { @MainActor [weak self] in
            guard let self, self.hasCompletedReceipt, self.completedTimestamp == stamp else { return }
            self.invalidateCompletedReceipt()
        }
    }

    private func invalidateCompletedReceipt() {
        hasCompletedReceipt = false
        completedTimestamp = -1
        completedFlagsRaw = 0
    }

    func consumeClickModifiers() -> NSEvent.ModifierFlags {
        guard let current = NSApp.currentEvent,
              current.type == .leftMouseUp,
              hasCompletedReceipt else { return [] }
        let matched = abs(current.timestamp - completedTimestamp) <= 0.001
        let flags = matched ? NSEvent.ModifierFlags(rawValue: completedFlagsRaw) : NSEvent.ModifierFlags()
        invalidateCompletedReceipt()
        return flags
    }
}

private struct RowContextBridge: NSViewRepresentable {
    let onRightClick: @MainActor () -> Void

    func makeNSView(context: Context) -> RowContextBridgeNSView {
        let view = RowContextBridgeNSView()
        view.onRightClick = onRightClick
        return view
    }

    func updateNSView(_ nsView: RowContextBridgeNSView, context: Context) {
        nsView.onRightClick = onRightClick
    }

    static func dismantleNSView(_ nsView: RowContextBridgeNSView, coordinator: ()) {
        nsView.stopMonitoring()
    }
}

private final class RowContextBridgeNSView: NSView {
    var onRightClick: (@MainActor () -> Void)?
    private var monitor: Any?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { startMonitoring() } else { stopMonitoring() }
    }

    func startMonitoring() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown) { [weak self] event in
            if let self, Thread.isMainThread {
                MainActor.assumeIsolated {
                    self.handleRightMouseDown(event)
                }
            }
            return event
        }
    }

    func stopMonitoring() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    private func handleRightMouseDown(_ event: NSEvent) {
        guard let window, event.windowNumber == window.windowNumber else { return }
        let pointInView = convert(event.locationInWindow, from: nil)
        if bounds.contains(pointInView) { onRightClick?() }
    }
}
