import LoveLifeCore
import SwiftUI

struct NumbersEditorView: View {
    @Environment(PlannerStore.self) private var store
    let type: PeriodType
    let key: String

    @State private var drafts: [String: String] = [:]
    @State private var errors: [String: String] = [:]
    @State private var newField = ""

    private var values: [String: Double] {
        let numbers = store.periodNumbers
        return numbers?.periodType == type && numbers?.periodKey == key ? numbers?.values ?? [:] : [:]
    }
    private var fields: [String] {
        Set(values.keys).union(drafts.keys).sorted()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("数字记录", systemImage: "number.square").font(.headline)
            Text("周与月相互独立；空白表示未填，0 会作为明确数值保存。")
                .font(.caption).foregroundStyle(.secondary)
            if fields.isEmpty {
                Text("尚未添加数字字段，可从“资金”“运动次数”等任意名称开始。")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                ForEach(fields, id: \.self) { field in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(field).frame(width: 110, alignment: .leading)
                            TextField("未填", text: Binding(
                                get: { drafts[field] ?? "" },
                                set: { drafts[field] = $0; errors[field] = nil }
                            ))
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel("数字字段 \(field)")
                            Button("保存本行") { save(field) }
                                .disabled(store.isBusy)
                        }
                        if let error = errors[field] {
                            Text(error).font(.caption).foregroundStyle(.red)
                        }
                    }
                }
            }
            HStack {
                TextField("新字段名", text: $newField)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addField)
                Button("添加数字字段", systemImage: "plus", action: addField)
                    .disabled(store.isBusy || newField.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Spacer()
                if !fields.isEmpty {
                    Button("保存数字") { saveAll() }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.isBusy)
                }
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))
        .onAppear(perform: resetDrafts)
        .onChange(of: key) { _, _ in resetDrafts() }
        .onChange(of: type) { _, _ in resetDrafts() }
        .onChange(of: store.periodNumbers) { _, _ in
            for field in values.keys where drafts[field] == nil {
                drafts[field] = format(values[field])
            }
        }
    }

    private func addField() {
        let field = newField.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !field.isEmpty else { return }
        drafts[field] = values[field].map(format) ?? ""
        errors[field] = nil
        newField = ""
    }

    private func saveAll() {
        for field in fields {
            let raw = drafts[field] ?? ""
            guard isValid(raw) else {
                errors[field] = "请输入有效数字，留空表示未填"
                continue
            }
        }
        guard fields.allSatisfy({ isValid(drafts[$0] ?? "") }) else { return }
        Task {
            for field in fields {
                await save(field)
                if store.errorMessage != nil { break }
            }
        }
    }

    private func save(_ field: String) {
        let raw = drafts[field] ?? ""
        guard isValid(raw) else {
            errors[field] = "请输入有效数字，留空表示未填"
            return
        }
        Task { await save(field) }
    }

    private func save(_ field: String) async {
        let raw = (drafts[field] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty {
            await store.runMutation { _ = try await $0.clearNumber(type: type, key: key, field: field) }
            if store.errorMessage == nil {
                drafts[field] = ""
                if !values.keys.contains(field) { drafts.removeValue(forKey: field) }
            }
        } else if let value = Double(raw), value.isFinite {
            await store.runMutation { _ = try await $0.setNumber(type: type, key: key, field: field, value: value) }
            if store.errorMessage == nil { drafts[field] = format(value) }
        }
    }

    private func isValid(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        return Double(trimmed).map(\.isFinite) ?? false
    }

    private func resetDrafts() {
        drafts = values.reduce(into: [:]) { result, entry in
            result[entry.key] = format(entry.value)
        }
        errors = [:]
    }

    private func format(_ value: Double?) -> String {
        guard let value else { return "" }
        if value.rounded() == value && abs(value) <= Double(Int.max) {
            return String(Int(value))
        }
        return String(value)
    }
}
