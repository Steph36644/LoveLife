import LoveLifeCore
import SwiftUI

struct ReviewEditorView: View {
    @Environment(PlannerStore.self) private var store

    private var isUnavailable: Bool {
        store.isBusy || store.isLoadingSelection || store.isSavingReview || store.reviewDraftPeriod == nil
    }

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: 10) {
            Label(reviewTitle, systemImage: "square.and.pencil")
                .font(.headline)
            Text("复盘可留空，不影响任务与数字。切换周期或任务前会自动保存未保存的复盘。")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextEditor(text: $store.reviewDraft)
                .font(.body)
                .frame(minHeight: 100)
                .padding(6)
                .background(.background, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.secondary.opacity(0.25)))
                .accessibilityLabel("复盘正文")
                .disabled(isUnavailable)
            HStack {
                if store.hasDirtyReview {
                    Label("有未保存复盘", systemImage: "circle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Spacer()
                Button("清空") {
                    Task { await store.clearReview() }
                }
                .disabled(isUnavailable)
                .help("立即清空并保存当前周期复盘")
                Button("保存复盘") {
                    Task { await store.saveReview() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isUnavailable)
                .help("保存当前周期复盘 (⌘S)")
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))
    }

    private var reviewTitle: String {
        switch store.currentPeriod?.type {
        case .day: "日复盘"
        case .week: "周复盘"
        case .month: "月复盘"
        case nil: "复盘"
        }
    }
}
