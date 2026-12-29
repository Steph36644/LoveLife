import LoveLifeCore
import SwiftUI

private struct CollectionEditorState: Identifiable {
    enum Mode { case folder, list, rename }
    let id = UUID()
    let mode: Mode
    let collection: CollectionRecord?
    let parentID: Int64?
    var name: String
}

private struct CollectionMoveState: Identifiable {
    let collection: CollectionRecord
    var id: Int64 { collection.id }
}

struct SidebarView: View {
    @Environment(PlannerStore.self) private var store
    @State private var editor: CollectionEditorState?
    @State private var moving: CollectionMoveState?

    private var currentWeek: String { DesktopDate.monday(containing: store.todayKey) }
    private var nextWeek: String { DesktopDate.addingDays(currentWeek, 7) }
    private var currentMonth: String { String(store.todayKey.prefix(7)) }

    var body: some View {
        @Bindable var store = store
        List(selection: Binding<SidebarItem?>(
            get: { store.selection },
            set: { item in if let item { Task { await store.select(item) } } }
        )) {
            Section {
                Label("收集箱", systemImage: "tray.full")
                    .badge(store.inbox.count)
                    .tag(SidebarItem.inbox)
            }
            Section("日计划") {
                Label("今天", systemImage: "sun.max")
                    .tag(SidebarItem.day(store.todayKey))
                Label("明天", systemImage: "sunrise")
                    .badge(Text(DesktopDate.short(DesktopDate.addingDays(store.todayKey, 1))))
                    .tag(SidebarItem.day(DesktopDate.addingDays(store.todayKey, 1)))
                DatePicker("任意计划日", selection: Binding(
                    get: {
                        if case .day(let day) = store.selection { return DesktopDate.date(from: day) }
                        return DesktopDate.date(from: store.todayKey)
                    },
                    set: { date in Task { await store.select(.day(DesktopDate.day(from: date))) } }
                ), displayedComponents: .date)
                .labelsHidden()
            }
            Section("周计划") {
                Label("本周 · \(DesktopDate.weekRange(currentWeek))", systemImage: "target")
                    .tag(SidebarItem.week(currentWeek))
                Label("下一周 · \(DesktopDate.weekRange(nextWeek))", systemImage: "calendar")
                    .tag(SidebarItem.week(nextWeek))
                HStack {
                    Button("上一周") { selectWeek(-7) }
                    Button("下一周") { selectWeek(7) }
                    Spacer()
                    if case .week(let key) = store.selection {
                        Text(DesktopDate.weekRange(key)).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .font(.caption)
                DatePicker("选择周", selection: Binding(
                    get: {
                        if case .week(let week) = store.selection { return DesktopDate.date(from: week) }
                        return DesktopDate.date(from: currentWeek)
                    },
                    set: { date in Task { await store.select(.week(DesktopDate.monday(containing: DesktopDate.day(from: date)))) } }
                ), displayedComponents: .date)
                .labelsHidden()
            }
            Section("月计划") {
                Label("本月 · \(DesktopDate.monthTitle(currentMonth))", systemImage: "calendar.circle")
                    .tag(SidebarItem.month(currentMonth))
                HStack {
                    Button("上一月") { selectMonth(-1) }
                    Button("下一月") { selectMonth(1) }
                    Spacer()
                    if case .month(let month) = store.selection {
                        Text(DesktopDate.monthTitle(month)).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .font(.caption)
                DatePicker("选择月", selection: Binding(
                    get: {
                        if case .month(let month) = store.selection { return DesktopDate.date(from: month + "-01") }
                        return DesktopDate.date(from: currentMonth + "-01")
                    },
                    set: { date in Task { await store.select(.month(String(DesktopDate.day(from: date).prefix(7)))) } }
                ), displayedComponents: .date)
                .labelsHidden()
            }
            Section {
                ForEach(store.folderTree()) { node in
                    FolderNodeView(node: node, onEdit: { editor = $0 }, onMove: { moving = CollectionMoveState(collection: $0) })
                }
            } header: {
                HStack {
                    Text("文件夹与清单")
                    Spacer()
                    Menu("新建", systemImage: "plus") {
                        Button("新建根文件夹") { editor = CollectionEditorState(mode: .folder, collection: nil, parentID: nil, name: "") }
                        Button("新建根清单") { editor = CollectionEditorState(mode: .list, collection: nil, parentID: nil, name: "") }
                    }
                    .labelStyle(.iconOnly)
                    .menuStyle(.borderlessButton)
                    .help("新建文件夹或清单")
                    .accessibilityLabel("新建文件夹或清单")
                }
            }
        }
        .navigationSplitViewColumnWidth(min: 210, ideal: 250, max: 330)
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                ProtectionMenuView()
                Toggle("显示已归档", isOn: $store.includeArchivedCollections)
                    .font(.callout)
                    .onChange(of: store.includeArchivedCollections) { _, _ in Task { await store.refresh() } }
                Label(
                    store.errorMessage != nil ? "需要检查" : store.isLoaded ? "本机存储" : "正在读取",
                    systemImage: store.errorMessage != nil ? "exclamationmark.triangle" : "internaldrive"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(12)
        }
        .sheet(item: $editor) { state in
            CollectionEditorView(state: state)
        }
        .sheet(item: $moving) { state in
            CollectionMoveView(state: state)
        }
    }

    private func selectWeek(_ offset: Int) {
        let base: String
        if case .week(let week) = store.selection { base = week } else { base = currentWeek }
        Task { await store.select(.week(DesktopDate.addingDays(base, offset))) }
    }

    private func selectMonth(_ offset: Int) {
        let base: String
        if case .month(let month) = store.selection { base = month } else { base = currentMonth }
        Task { await store.select(.month(DesktopDate.addingMonths(base, offset))) }
    }
}

private struct FolderNodeView: View {
    @Environment(PlannerStore.self) private var store
    let node: FolderNode
    let onEdit: (CollectionEditorState) -> Void
    let onMove: (CollectionRecord) -> Void
    @State private var expanded = true

    var body: some View {
        if node.collection.kind == .folder {
            DisclosureGroup(isExpanded: $expanded) {
                ForEach(node.children) { child in
                    FolderNodeView(node: child, onEdit: onEdit, onMove: onMove)
                }
                if node.children.isEmpty {
                    Text("空文件夹").font(.caption).foregroundStyle(.secondary)
                }
            } label: {
                Label(node.collection.name + (node.collection.archived ? "（已归档）" : ""), systemImage: "folder")
                    .contextMenu { menu(node.collection) }
            }
        } else {
            Label(node.collection.name + (node.collection.archived ? "（已归档）" : ""), systemImage: "list.bullet")
                .tag(SidebarItem.list(node.collection.id))
                .contextMenu { menu(node.collection) }
        }
    }

    @ViewBuilder private func menu(_ collection: CollectionRecord) -> some View {
        if collection.kind == .folder {
            Button("新建子文件夹") {
                onEdit(CollectionEditorState(mode: .folder, collection: nil, parentID: collection.id, name: ""))
            }
            Button("新建清单") {
                onEdit(CollectionEditorState(mode: .list, collection: nil, parentID: collection.id, name: ""))
            }
        }
        Button("重命名") {
            onEdit(CollectionEditorState(mode: .rename, collection: collection, parentID: collection.parentID, name: collection.name))
        }
        Button("移动到文件夹…") { onMove(collection) }
        Button(collection.archived ? "取消归档" : "归档") {
            Task {
                await store.runMutation {
                    _ = try await $0.setCollectionArchived(id: collection.id, archived: !collection.archived)
                }
            }
        }
        .disabled(store.isBusy)
    }
}

private struct CollectionEditorView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let state: CollectionEditorState
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title).font(.title2.bold())
            TextField("名称", text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)
            Text("名称为单行文本；保存后可在目录树中继续移动或归档。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("取消") { dismiss() }
                Spacer()
                Button("保存", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isBusy || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 420)
        .onAppear { name = state.name }
        .onExitCommand { dismiss() }
    }

    private var title: String {
        switch state.mode {
        case .folder: "新建文件夹"
        case .list: "新建清单"
        case .rename: "重命名"
        }
    }

    private func save() {
        let newName = name
        Task {
            let succeeded = await store.runMutation { service in
                switch state.mode {
                case .folder:
                    _ = try await service.createCollection(kind: .folder, name: newName, parentID: state.parentID)
                case .list:
                    _ = try await service.createCollection(kind: .list, name: newName, parentID: state.parentID)
                case .rename:
                    guard let id = state.collection?.id else { return }
                    _ = try await service.renameCollection(id: id, name: newName)
                }
            }
            if succeeded { dismiss() }
        }
    }
}

private struct CollectionMoveView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let state: CollectionMoveState
    @State private var parent: Int64 = -1

    private var candidates: [CollectionRecord] {
        let excluded = store.descendants(of: state.collection.id)
        return store.collections.filter { $0.kind == .folder && !$0.archived && !excluded.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("移动“\(state.collection.name)”").font(.title2.bold())
            Picker("新父级", selection: $parent) {
                Text("根级").tag(Int64(-1))
                ForEach(candidates) { collection in
                    Text(collection.name).tag(collection.id)
                }
            }
            .pickerStyle(.radioGroup)
            Text("列表已排除自身与全部后代节点，避免形成目录环。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("取消") { dismiss() }
                Spacer()
                Button("移动") {
                    let parentID = parent == -1 ? nil : parent
                    Task {
                        let succeeded = await store.runMutation {
                            _ = try await $0.moveCollection(id: state.collection.id, newParentID: parentID)
                        }
                        if succeeded { dismiss() }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.isBusy)
            }
        }
        .padding(22)
        .frame(width: 430, height: 340)
        .onAppear { parent = state.collection.parentID ?? -1 }
        .onExitCommand { dismiss() }
    }
}
