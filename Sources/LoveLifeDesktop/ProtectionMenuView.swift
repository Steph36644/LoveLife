import AppKit
import SwiftUI

struct ProtectionMenuView: View {
    @Environment(PlannerStore.self) private var store
    @State private var pendingRestoreURL: URL? = nil
    @State private var showRestoreConfirm = false
    @State private var notice: String? = nil
    @State private var noticeIsError = false
    @State private var isOperating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Menu("本机保护") {
                Button("备份到本机目录…") { chooseBackupDirectory() }
                    .disabled(isOperating)
                Button("从备份恢复…") { chooseRestoreFile() }
                    .disabled(isOperating)
            }
            .help("本地备份与恢复")
            Text("数据仅存本机 · 未加密")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let notice {
                Text(notice)
                    .font(.caption)
                    .foregroundStyle(noticeIsError ? Color.red : Color.secondary)
                    .textSelection(.enabled)
            }
        }
        .confirmationDialog("用备份覆盖当前数据？", isPresented: $showRestoreConfirm) {
            Button("确认恢复", role: .destructive) {
                guard let url = pendingRestoreURL else { return }
                Task { await restore(from: url) }
            }
            .disabled(isOperating)
            Button("取消", role: .cancel) {
                pendingRestoreURL = nil
            }
        } message: {
            Text("将用所选备份替换当前库内容，当前未备份的改动会被替换。")
        }
    }

    private func chooseBackupDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await backUp(to: url) }
    }

    private func chooseRestoreFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        pendingRestoreURL = url
        showRestoreConfirm = true
    }

    @MainActor
    private func backUp(to directory: URL) async {
        guard !isOperating else { return }
        isOperating = true
        defer { isOperating = false }
        do {
            let info = try await store.service.makeBackup(toDirectory: directory.path)
            notice = "已备份：\(info.fileName)"
            noticeIsError = false
        } catch {
            notice = error.localizedDescription
            noticeIsError = true
        }
        await store.refresh()
    }

    @MainActor
    private func restore(from url: URL) async {
        guard !isOperating, !store.isBusy else { return }
        isOperating = true
        store.isBusy = true
        defer {
            isOperating = false
            store.isBusy = false
            pendingRestoreURL = nil
        }
        do {
            let result = try await store.service.restoreBackup(fromFile: url.path)
            store.selectedTaskID = nil
            store.selectedTaskDetail = nil
            store.setInspectorPresented(false)
            store.reviewDraft = ""
            store.reviewDraftPeriod = nil
            store.reviewDraftPeriodKey = nil
            await store.refresh()
            if store.errorMessage == nil {
                notice = "已恢复：\(result.restoredFromFileName)"
                noticeIsError = false
            } else {
                notice = "已恢复：\(result.restoredFromFileName)，但当前视图刷新失败，请切换侧栏项目或重试"
                noticeIsError = true
            }
        } catch {
            notice = error.localizedDescription
            noticeIsError = true
            await store.refresh()
        }
    }
}
