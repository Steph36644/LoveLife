import LoveLifeCore
import SwiftUI

struct PlannerView: View {
    enum SectionID { case inbox, date }

    @State private var service = PlannerService()
    @State private var tasks: [TaskRecord] = []
    @State private var selection: SectionID? = .inbox
    @State private var date = Date()
    @State private var draft = ""
    @State private var busy = false
    @State private var errorMessage: String?
    @State private var loaded = false
    @Environment(\.scenePhase) private var phase
    @FocusState private var editing: Bool

    private var byDate: Bool { selection == .date }

    private var visibleTasks: [TaskRecord] {
        guard byDate else { return tasks }
        return tasks.filter { Calendar.current.isDate($0.createdAt, inSameDayAs: date) }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("按文件夹") {
                    Label("收集箱", systemImage: "tray")
                        .badge(tasks.count)
                        .tag(SectionID.inbox)
                }
                Section("按日期") {
                    Label("添加日期", systemImage: "calendar")
                        .tag(SectionID.date)
                }
            }
            .navigationSplitViewColumnWidth(min: 165, ideal: 188, max: 260)
            .safeAreaInset(edge: .bottom, alignment: .leading) {
                Label(
                    errorMessage != nil ? "需要检查" : loaded ? "本机存储" : "正在读取",
                    systemImage: errorMessage != nil ? "exclamationmark.triangle" : "internaldrive"
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding()
            }
        } detail: {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    Text(byDate ? "按添加日期查看" : "收集箱")
                        .font(.largeTitle.bold())
                    Spacer()
                    if loaded {
                        Text("\(visibleTasks.count) 条任务").foregroundStyle(.secondary)
                    }
                }
                if byDate {
                    DatePicker("添加于", selection: $date, displayedComponents: .date)
                        .fixedSize()
                } else {
                    composer
                }
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                }
                Divider()
                if loaded {
                    taskList
                } else {
                    Spacer()
                }
            }
            .padding(28)
            .toolbar {
                Button("刷新", systemImage: "arrow.clockwise") {
                    Task { await refresh() }
                }
                .keyboardShortcut("r")
                .help("重新读取本机任务 (⌘R)")
                .disabled(busy)
            }
        }
        .tint(.teal)
        .task { await refresh() }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active { Task { await refresh() } }
        }
    }

    private var composer: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus").foregroundStyle(.secondary)
            TextField("输入任务标题", text: $draft)
                .textFieldStyle(.plain)
                .font(.title3)
                .focused($editing)
                .onSubmit(submit)
            Button("添加", action: submit)
                .buttonStyle(.borderedProminent)
                .disabled(busy || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(10)
        .background(.background, in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(editing ? Color.teal : Color.secondary.opacity(0.3))
        }
    }

    @ViewBuilder private var taskList: some View {
        let items = visibleTasks
        if items.isEmpty {
            ContentUnavailableView {
                Label(byDate ? "这一天没有添加任务" : "收集箱还是空的",
                      systemImage: byDate ? "calendar" : "tray")
            } description: {
                Text(byDate ? "选择其他日期，或在收集箱中添加任务。" : "在上方输入第一条任务，按回车保存到本机。")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(verbatim: item.title)
                                .font(.title3)
                                .textSelection(.enabled)
                            Spacer()
                            Text(item.createdAt, format: .dateTime.year().month().day().hour().minute())
                                .foregroundStyle(.secondary)
                                .font(.callout)
                                .fixedSize()
                        }
                        .padding(.vertical, 12)
                        Divider()
                    }
                }
            }
        }
    }

    private func submit() {
        guard !busy else { return }
        let title = draft
        Task { await refresh(adding: title) }
    }

    private func refresh(adding title: String? = nil) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            if let title {
                _ = try await service.add(title: title)
                if draft == title { draft = "" }
                editing = true
            }
            tasks = try await service.list()
            loaded = true
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
