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
                    .disabled(isOperating || store.isBusy || store.isDeleteConfirmationPresented || store.isSavingReview)
                Button("从备份恢复…") { chooseRestoreFile() }
                    .disabled(isOperating || store.isBusy || store.isDeleteConfirmationPresented || store.isSavingReview)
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
                guard let url = pendingRestoreURL else {
                    notice = "未找到待恢复的备份文件路径，本次恢复未执行。"
                    noticeIsError = true
                    return
                }
                Task { await restore(from: url) }
            }
            .disabled(isOperating || store.isBusy || store.isDeleteConfirmationPresented || store.isSavingReview)
            Button("取消", role: .cancel) {
                pendingRestoreURL = nil
            }
        } message: {
            Text("将用所选备份替换当前库内容（整库回滚到备份时点），当前未备份的改动会被替换。")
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
        guard !isOperating, !store.isBusy, !store.isSavingReview, !store.isDeleteConfirmationPresented else {
            notice = "当前有操作正在进行或删除确认弹窗尚未处理，本次恢复未执行，请稍后重试。"
            noticeIsError = true
            return
        }
        isOperating = true
        store.isBusy = true
        defer {
            isOperating = false
            store.isBusy = false
            pendingRestoreURL = nil
        }
        do {
            let result = try await store.service.restoreBackup(fromFile: url.path)
            store.resetAfterBackupRestore()
            store.reviewDraft = ""
            store.reviewDraftPeriod = nil
            store.reviewDraftPeriodKey = nil
            let refreshed = await store.refresh()
            if refreshed != false, store.errorMessage == nil {
                notice = "已恢复：\(result.restoredFromFileName)"
                noticeIsError = false
            } else {
                notice = "已恢复：\(result.restoredFromFileName)，但当前视图刷新失败，请切换侧栏项目或按 ⌘R 重新读取"
                noticeIsError = true
            }
        } catch {
            notice = "恢复失败：\(error.localizedDescription)"
            noticeIsError = true
            await store.refresh()
        }
    }
}
