# LoveLife 任务删除修复、右键删除与多选批量删除 TDD 实施计划（LL #23）

> - 日期：2027-01-02
> - 工单：GitHub Issue #23（`LL #23｜任务删除修复、右键删除与多选批量删除`）
> - 设计文档：`docs/superpowers/specs/2027-01-02-lovelife-task-delete-ux-batch-design.md`
> - 分支与工作区：分支 `Steph36644/ll-23-task-delete-batch`，第一阶段基线 `fa1d66edbeec4505d4f04fad32c8744db234a92a`；第一阶段（根因复现 + 两份文档）在本分支本地提交一个仅含两份文档的 commit；第二阶段在同一 Worktree、同一分支继续 TDD 实现
> - 文档审阅门禁状态：**待协调者 Siri 审阅定稿**；审阅定稿并经 Siri 发回明确开工通知前，禁止修改任何生产源码、测试断言或门禁脚本逻辑
> - 本计划 Worker 模型配置：`kimi-code/k3.2-flash`（Kimi K3.2 Flash）

## 执行上下文与前置门禁

### 第一阶段已完成（本计划写作时的真实状态）

- 已在 macOS 27.3（26C62）隔离临时库与虚构任务上完成根因实机复现，截图与证据在仓库外 `/tmp/ll23-doc-repro/evidence/`（根因结论详见设计文档 §3）。
- 基线 `swift build`、`swift test`、`Scripts/build-app.sh`、`Scripts/check.sh` 均通过；本阶段基线 `swift test` 实测 `Test run with 62 tests passed`。
- 本文全部 Core 接口、SQL helper、16 个测试完整源码、`90` CLI 脚本与桌面 6 个文件的改动代码，都已在仓库外 `/tmp` 临时副本/临时 SwiftPM 包中做过预验证（详见设计文档 §9.1「仓库外预验证结果」与本文 Interfaces 注记）：Core 16 测试在最终实现上实测全绿；Cycle 2 最小实现下测试 1/4/5 与 6 个多选测试绿、测试 2/3/7 精确以 `Caught error: storageUnavailable` 失败；`90` 在模拟新 CLI 契约（复用真实 Core 实现）下 exit 0 全绿、在基线 `lovelife` 下 exit 1 红；仅改 1 行的 `85` 在同一模拟新契约下 exit 0 全绿（本轮另在 `90` 的 `usage` 矩阵新增一行纯参数负例 `expect_err 2 usage delete 1 --fields id`，只测参数白名单、不改 Core 与测试数，由第二阶段 Task 6 实测）；完整 `LoveLifeDesktop`（含本文全部桌面改动代码）在 `/tmp` 完整 `swift build --product LoveLifeDesktop` 实测 **exit 0** 编译链接通过（注：桌面整包 `/tmp` 编译通过对应修订前方案；B1–B7/R 及后续文档修订的桌面代码增量尚未重跑 Swift 编译，由第二阶段 Step 7.2 及各编译门禁实测验证）。
- 预验证中桌面修补版 `.app` 启动到做新一轮整窗 AX 检查时，桌面会话屏幕已锁定（`CGSSessionScreenIsLocked = 1`、前置为 `loginwindow`，基线未改动 `.build/LoveLife.app` 同样如此），因此按规则未尝试解锁或向锁屏窗口注入事件；第二阶段所有 GUI 实测步骤必须先做锁屏检查（见 Task 11 Step 11.1）。

### 第二阶段开工前置门禁（必过才可动源码）

1. 收到协调者 Siri 的明确 `send` 通知确认设计文档与实施计划审阅定稿、可以开始实现。若 Siri 先发来文档修订意见：只改这两份文档（同步修改设计中所有共享签名/代码块/白名单/测试名并保持两份逐字一致），本地追加文档 commit，不开 PR，继续等待开工通知。
2. 核对当前目录与分支：`git rev-parse --show-toplevel` 为本 Worktree，`git rev-parse --abbrev-ref HEAD` 为 `Steph36644/ll-23-task-delete-batch`；确认用户正式 App（`/Applications/LoveLife.app`）不在任何测试目标的考虑范围内。
3. 确认没有 stash 遗留需要处理（不同 worktree 共享 stash，**严禁** `git stash pop`/`drop`/`clear`；需要临时保存只在本分支做 WIP commit）。

## Global Constraints（全局硬约束）

1. **TDD 铁律**：Core 与 CLI 的每条业务规则、边界条件、缺陷修复必须先写会失败的测试（红），运行并记录真实失败命令与特征，再写最小实现使其通过（绿），最后整理并跑全量回归。严禁先写实现后补测试，严禁为了凑「红」而写语法错误/缺括号的假测试，严禁通过放宽断言让测试变绿。对保护性不变量测试（如回滚不变量、性能完整性守护）若首跑即绿，必须如实写明首跑通过、不编造失败。
2. **版本号零改动**：`LoveLifeCLI.swift` 的 `private let version = "0.1.0"`、`Scripts/build-app.sh` 的 `CFBundleShortVersionString`（`0.1.0`）与 `CFBundleVersion`（`1`）保持不变；`Scripts/check.d/70-release-consistency.sh` 零改动通过（版本命名是 #24 范围）。
3. **Schema 与错误码边界**：不改 `Migrations.swift`（`schemaVersion`/`user_version` 保持 `2`、仍 5 张业务表）；`PlannerError` 保持 **18** 个 case 与既有 CLI 错误码/退出码映射不变；不改 `Models.swift`（`BatchOperation`/`BatchRequest` 不变）与 `applyBatch`。
4. **包与依赖边界**：不改 `Package.swift`，不加第三方依赖，不为桌面 UI 新建测试 target。`TaskSelectionState` 放 `Sources/LoveLifeCore/TaskSelectionState.swift`（仅 `import Foundation`，纯值类型 `public`），桌面摘要视图放 `Sources/LoveLifeDesktop/TaskSelectionSummaryView.swift`；SwiftPM 自动收纳新 `.swift` 文件。
5. **SQL 与并发边界**：领域 SQL 只写在 `Sources/LoveLifeCore/Store+Deletion.swift`，服务文件不含 SQL 字符串；所有 `IN` 列表按 **500** 个 ID 分块、全用 `?` 占位 + `sqlite3_bind_int64` 参数绑定；空数组 helper 直接返回绝不拼 `IN ()`；全部经 `withStatement`（内部已 `defer sqlite3_finalize`）执行；`deleteTasksIn` 在调用方 `withStoreTransaction` 单个 `BEGIN IMMEDIATE` 事务内执行、自身不嵌套 `BEGIN`（遵守 `SQLiteStore.withTransaction` 的 `precondition(!inTransaction)`）。
6. **测试隔离与日常库/正式 App 红线**：Core 测试只用 `PlannerService(environment: ["LOVELIFE_DATA_DIR": 临时目录.path], ...)` 与 raw `SQLiteStore`（临时目录用 `FileManager.default.temporaryDirectory` + UUID，`defer` 清理），**禁止 `setenv`**；`Scripts/check.d` 脚本只用 `mktemp -d` + `trap 'rm -rf "$scratch"' EXIT` 和 `export LOVELIFE_DATA_DIR="$scratch/..."`。桌面与脚本测试绝不打开、写入、删除 `~/Library/Application Support/LoveLife/LoveLife.sqlite`；绝不 `kill`、激活抢占、点击或修改 `/Applications/LoveLife.app` 及其进程；不运行 `Scripts/install-app.sh`（不安装到 `/Applications`）。GUI 驱动工具已内置「前台 PID == 目标 PID 且点击点最顶层窗口归属 == 目标 PID，否则 exit 3 中止点击」双保险，绝不可绕过或去掉该保护。
7. **Worker 实现内容红线**：代码与测试里绝不出现按标题（如 `task N`）自动清理日常库的逻辑；文档与提交内容绝不包含匹配 `/[U]sers/` 的个人目录绝对路径（文档中证据目录只写 `/tmp/...`）；截图、数据库、备份、`.build` 一律不 `git add`。脚本中不使用吞失败的 `||` 短路拼接以及 bash 数组（`check.d` 全部 POSIX `sh` 兼容，白名单 Python 核对脚本内含脚本短路拼接检查）。
8. **删除交互与状态铁律**：
   - 桌面所有删除 UI 入口（详情单条、多选摘要批量、行右键单条/批量）统一只调 `requestDeleteConfirmation(ids:)` 冻结快照；确认弹窗「永久删除」按钮在闭包内同步捕获 `let snapshot = store.pendingDeleteItems` 值类型副本并调用 `confirmPendingDelete(items: snapshot)`（`func confirmPendingDelete(items: [PendingDeleteItem]) async -> Bool`）。点击确认后沿用系统 `.confirmationDialog` 行为立即关闭弹窗并清理弹窗 UI 状态（`cancelPendingDelete()` 只清弹窗展示状态，绝不影响已传入参数的快照）。`PlannerStore` 不保留任何直接执行删除的旧包装方法（Core `PlannerService.deleteTask(id:)` 保留供 CLI 单 ID 分支使用）；全仓库桌面代码无任何对已删包装方法的调用点。
   - `confirmPendingDelete(items:)` 只读参数 `items` 与在任何 `await` 前生成的 `ids`（不回读 Store 的 `pendingDeleteItems`）。允许防御性 `guard` 但每个失败分支都必须有可见错误反馈（`setError` 或直接写 `errorMessage` 并在横幅显示），严禁无任何反馈的静默 `return`：
     - 空目标/忙碌/确认时只读：给专属错误文案返回 `false`（忙碌兜底文案为 `当前有操作正在进行，本次删除未执行，请稍后重试。`）。
     - 自动备份失败（fail closed，库内未变）：不调 `refresh()`，给带磁盘与 `Backups/AutoDelete` 权限/同名文件排障指引的固定提示加技术原因，原选中与详情保留。
     - 删除抛错（含 `notFound`，Core `deleteTasks(ids:)` 单事务整体 ROLLBACK 零提交）：先 `let refreshed = await refresh()`；仅 `refreshed == false`（真实刷新失败）写「永久删除失败，本次未删除任何任务；且列表刷新失败，当前列表可能仍含旧数据，请按 ⌘R 重新读取。」+ `detailText`；`refreshed` 为 `true` 或 `nil`（被更新刷新取代）写「永久删除失败，本次未删除任何任务：」+ `detailText`；两分支均直接写 `errorMessage` 而不用会覆盖 `isShowingStaleData` 的 `setError`。
   - 全局只保留 `PlannerView` `NavigationSplitView` 根上的一个删除 `.confirmationDialog`；`TaskDetailView` 与 `TaskSelectionSummaryView` 都不挂自己的删除确认弹窗。结果统一通过主区常驻横幅（刷新按钮文字为「重新读取」）与详情/摘要删除区就近红字反馈，失败可重新选择后再次发起。
   - 列表行选中 `taskSelection` 与详情展示分离：`openRelatedTaskDetail(id:)` 清空行选中展示关联详情（`refresh()` 不得清除该详情）；`select(_:)` 在第一个 `await` 前先关闭弹窗，保存复盘成功后同时清空行选中与旧详情并关闭 Inspector；普通 `refresh()` 与备份恢复（`resetAfterBackupRestore()`）语义严格区分。

## Interfaces（契约基准——以下共享代码块与白名单、测试名、文案与设计文档逐字一致）

> 说明：标记「共用块」的代码块与表格在两个文档中逐字相同（同一基准内容生成）。桌面 `PlannerStore`/`TaskDetailView`/`PlannerView` 等类内成员贴入时按所在文件统一缩进（成员 4 空格，`body` 内修饰链保持与替换目标一致的 8/12/20 空格），代码语句与字符串字面量逐字不变。

### Core 公开与内部签名（共用块）

```swift
// Sources/LoveLifeCore/PlannerService+Deletion.swift（extension PlannerService 内新增）
@discardableResult
public func deleteTasks(ids: [Int64]) throws -> [TaskRecord]

internal func deleteTasksIn(
    store: SQLiteStore,
    calendar: CivilCalendar,
    now: Int64,
    ids: [Int64]
) throws -> [TaskRecord]

@discardableResult
public func makeDeleteSafetyBackup(
    toDirectory directory: String? = nil,
    keepLast: Int = 20
) throws -> BackupInfo

// Sources/LoveLifeCore/PlannerService+Backup.swift（extension PlannerService 内新增 internal，既有公开签名不变）
internal func writeBackup(toDirectory directory: String, fileNamePrefix: String) throws -> BackupInfo
```

既有公开 `deleteTask(id:)` 与内部 `deleteTaskIn(store:calendar:now:id:)` 签名、返回类型与行为完全不变（CLI 单 ID 路径继续调用 `deleteTask(id:)`）。

### 存储层 `Store+Deletion.swift` 新增签名与 SQL 规则（共用块）

```swift
// Sources/LoveLifeCore/Store+Deletion.swift（extension SQLiteStore 内新增 internal 方法；既有
// deleteTaskEvents(taskID:) 与 deleteTaskRow(id:) 保留不动供 deleteTaskIn 使用）
internal func fetchTaskRows(ids: [Int64]) throws -> [TaskRecord]
internal func fetchTasksWithWeekGoalIDs(_ goalIDs: [Int64]) throws -> [TaskRecord]
internal func fetchTasksWithParentIDs(_ parentIDs: [Int64]) throws -> [TaskRecord]
internal func clearWeekGoalLinks(taskIDs: [Int64]) throws
internal func clearParentLinks(taskIDs: [Int64]) throws
internal func deleteTaskEvents(taskIDs: [Int64]) throws
internal func deleteTaskRows(ids: [Int64]) throws
```

| Helper | 精确 SQL（`placeholders` 为对应分块 `Array(repeating: "?", count: chunk.count).joined(separator: ",")`） | 绑定与结果规则 |
| --- | --- | --- |
| `fetchTaskRows(ids:)` | `SELECT \(SQLiteStore.taskSelectColumns) FROM tasks WHERE id IN (\(placeholders)) ORDER BY id ASC` | 每个 `?` 用 `sqlite3_bind_int64(statement, Int32(index), id)` 绑定且检查 `== SQLITE_OK`；`SQLITE_ROW` 调 `try makeTask(from: statement)` 追加，`SQLITE_DONE` 结束本块，其余 step 返回抛 `PlannerError.storageUnavailable`；跨块合并返回 |
| `fetchTasksWithWeekGoalIDs(_:)` | `SELECT \(SQLiteStore.taskSelectColumns) FROM tasks WHERE week_goal_id IN (\(placeholders)) ORDER BY id ASC` | 同上；一行只有一个 `week_goal_id` 故跨块不会重复；利用既有索引 `idx_tasks_goal` |
| `fetchTasksWithParentIDs(_:)` | `SELECT \(SQLiteStore.taskSelectColumns) FROM tasks WHERE parent_task_id IN (\(placeholders)) ORDER BY id ASC` | 同上；利用既有索引 `idx_tasks_parent` |
| `clearWeekGoalLinks(taskIDs:)` | `UPDATE tasks SET week_goal_id = NULL, revision = revision + 1 WHERE id IN (\(placeholders))` | 每块全部 `bind == SQLITE_OK` 且 `sqlite3_step == SQLITE_DONE`，与 `Store+Tasks.swift` `updateWeekGoal` 同语义（批量一次 `+1`） |
| `clearParentLinks(taskIDs:)` | `UPDATE tasks SET parent_task_id = NULL, revision = revision + 1 WHERE id IN (\(placeholders))` | 同上，对应 `updateParent` |
| `deleteTaskEvents(taskIDs:)` | `DELETE FROM task_events WHERE task_id IN (\(placeholders))` | 每块 `bind`/`step` 检查同上 |
| `deleteTaskRows(ids:)` | 先按块执行 `UPDATE tasks SET week_goal_id = NULL WHERE id IN (\(placeholders))` 与 `UPDATE tasks SET parent_task_id = NULL WHERE id IN (\(placeholders))`（仅清本批待删行自身的外键列、不增 `revision`、不动存活行），随后再按块执行 `DELETE FROM tasks WHERE id IN (\(placeholders))` | 为什么先清待删行自身外键：系统 SQLite 对 `ON DELETE RESTRICT` 在 `DELETE` 语句内**逐行即时检查**而非语句结束才检查——若批内行 C 的 `parent_task_id` 指向同批被删行 P 且原值未清，`DELETE` 扫到 P 时 C 可能还没删到，导致整批外键失败（方案冒烟已在 macOS 27.3 实测复现并验证本修复）。执行前置 `UPDATE` 后任何 `IN` 行序都不会残留指向被删 ID 的引用；不增 `revision`（行随即在同一事务物理删除）且 `snapshots` 早已在第 1 步读出不受影响；`UPDATE` 不触发仅针对 `scheduled_start, scheduled_end` 的触发器。每条 `DELETE` 后累加 `sqlite3_changes(db)`，结束后 `guard totalChanges == ids.count else { throw PlannerError.storageUnavailable }` |

所有 `IN` 列表统一按文件内 `private func llBatchChunks(_ ids: [Int64]) -> [[Int64]]`（固定每块 500 个 ID） 每 **500** 个 ID 分块；**任一数组参数为空时对应 helper 立即返回（查询返回 `[]`、写入直接 `return`），绝不执行 SQL、绝不生成 `IN ()`**。全部经 `withStatement` 执行（内部已 `defer { sqlite3_finalize(statement) }`，闭包内不再 finalize）；`Store+Deletion.swift` 顶部已有 `import SQLite3`，不使用 `Store+Tasks.swift` 的 `private bindText`（本文件 SQL 全部只绑定 `Int64`，不需要文本绑定）。

### 批量删除与自动备份服务层代码块（共用块）

服务层方法实现（`Store+Deletion.swift` 完整文件见 Task 2/3 各贴一次的完整文件；下面 `Store+Deletion` 的签名与规则见上两节）：

`PlannerService+Deletion.swift` 最终五步版 `deleteTasks`/`deleteTasksIn`（共用块；`Store+Deletion.swift` 各 Cycle 完整文件见 Task 2 与 Task 3）：

```swift
// Sources/LoveLifeCore/PlannerService+Deletion.swift
@discardableResult
public func deleteTasks(ids: [Int64]) throws -> [TaskRecord] {
    try withStoreTransaction { store, calendar, now in
        try deleteTasksIn(store: store, calendar: calendar, now: now, ids: ids)
    }
}

internal func deleteTasksIn(
    store: SQLiteStore,
    calendar: CivilCalendar,
    now: Int64,
    ids: [Int64]
) throws -> [TaskRecord] {
    var seen = Set<Int64>()
    let uniqueIDs = ids.filter { seen.insert($0).inserted }
    guard !uniqueIDs.isEmpty else { return [] }

    let rows = try store.fetchTaskRows(ids: uniqueIDs)
    let byID = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
    var snapshots: [TaskRecord] = []
    snapshots.reserveCapacity(uniqueIDs.count)
    for id in uniqueIDs {
        guard let row = byID[id] else { throw PlannerError.notFound }
        snapshots.append(row)
    }

    let deletingSet = Set(uniqueIDs)
    let goalActions = try store.fetchTasksWithWeekGoalIDs(uniqueIDs)
        .filter { !deletingSet.contains($0.id) }
        .sorted { $0.id < $1.id }
    if !goalActions.isEmpty {
        try store.clearWeekGoalLinks(taskIDs: goalActions.map(\.id))
        for action in goalActions {
            try store.insertEvent(
                taskID: action.id, occurredAt: now, kind: "goal_changed",
                oldValue: action.weekGoalID.map(String.init), newValue: nil
            )
        }
    }

    let subtasks = try store.fetchTasksWithParentIDs(uniqueIDs)
        .filter { !deletingSet.contains($0.id) }
        .sorted { $0.id < $1.id }
    if !subtasks.isEmpty {
        try store.clearParentLinks(taskIDs: subtasks.map(\.id))
        for subtask in subtasks {
            try store.insertEvent(
                taskID: subtask.id, occurredAt: now, kind: "parent_changed",
                oldValue: subtask.parentTaskID.map(String.init), newValue: nil
            )
        }
    }

    try store.deleteTaskEvents(taskIDs: uniqueIDs)
    try store.deleteTaskRows(ids: uniqueIDs)
    return snapshots
}
```

`PlannerService+Backup.swift` 重构块（共用块）：

```swift
// Sources/LoveLifeCore/PlannerService+Backup.swift
public func makeBackup(toDirectory directory: String) throws -> BackupInfo {
    try writeBackup(toDirectory: directory, fileNamePrefix: "LoveLife")
}

internal func writeBackup(toDirectory directory: String, fileNamePrefix: String) throws -> BackupInfo {
    guard directory.hasPrefix("/"), !directory.contains("\0") else {
        throw PlannerError.invalidDirectory
    }
    let fileManager = FileManager.default
    let directoryURL = URL(fileURLWithPath: directory, isDirectory: true)
    var isDirectory: ObjCBool = false
    if fileManager.fileExists(atPath: directory, isDirectory: &isDirectory) {
        guard isDirectory.boolValue, fileManager.isWritableFile(atPath: directory) else {
            throw PlannerError.storageUnavailable
        }
    } else {
        do {
            try fileManager.createDirectory(
                at: directoryURL, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } catch {
            throw PlannerError.storageUnavailable
        }
    }

    let createdAt = now()
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyyMMdd-HHmmss"
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = timeZone
    let targetURL = try reserveBackupFile(
        in: directoryURL, stamp: formatter.string(from: createdAt), fileNamePrefix: fileNamePrefix
    )

    do {
        let source = try openStore()
        try SQLiteStore.writeNewBackupFile(from: source.db, toFileURL: targetURL)
        try SQLiteStore.validateBackupFile(
            at: targetURL, expectedSchemaRange: 1...SQLiteStore.migrations.count
        )
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: targetURL.path)
        try removeEmptySidecars(at: targetURL.path)
        let sourceStatus = try source.status()
        let attributes = try fileManager.attributesOfItem(atPath: targetURL.path)
        let sizeBytes = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        return BackupInfo(
            fileName: targetURL.lastPathComponent, path: targetURL.path,
            sizeBytes: sizeBytes, schemaVersion: sourceStatus.schemaVersion,
            taskCount: sourceStatus.taskCount, createdAt: createdAt
        )
    } catch {
        removeBackupArtifacts(at: targetURL)
        throw PlannerError.storageUnavailable
    }
}

private func reserveBackupFile(
    in directory: URL, stamp: String, fileNamePrefix: String
) throws -> URL {
    var counter = 0
    while true {
        let suffix = counter == 0 ? "" : "-\(counter)"
        let target = directory.appendingPathComponent("\(fileNamePrefix)-\(stamp)\(suffix).sqlite")
        let descriptor = open(target.path, O_CREAT | O_EXCL | O_WRONLY, 0o600)
        if descriptor >= 0 {
            guard close(descriptor) == 0 else {
                removeBackupArtifacts(at: target)
                throw PlannerError.storageUnavailable
            }
            return target
        }
        if errno == EEXIST {
            counter += 1
            continue
        }
        throw PlannerError.storageUnavailable
    }
}

private func removeEmptySidecars(at path: String) throws {
    let fileManager = FileManager.default
    let walPath = path + "-wal"
    if fileManager.fileExists(atPath: walPath) {
        let attributes = try fileManager.attributesOfItem(atPath: walPath)
        guard (attributes[.size] as? NSNumber)?.int64Value == 0 else {
            throw PlannerError.storageUnavailable
        }
        try fileManager.removeItem(atPath: walPath)
    }
    if fileManager.fileExists(atPath: path + "-shm") {
        try fileManager.removeItem(atPath: path + "-shm")
    }
}
```

`makeDeleteSafetyBackup` 代码块（共用块）：

```swift
// Sources/LoveLifeCore/PlannerService+Deletion.swift
@discardableResult
public func makeDeleteSafetyBackup(
    toDirectory directory: String? = nil,
    keepLast: Int = 20
) throws -> BackupInfo {
    let directoryPath: String
    if let directory {
        guard directory.hasPrefix("/"), !directory.contains("\0") else {
            throw PlannerError.invalidDirectory
        }
        directoryPath = directory
    } else {
        let base = try databaseURL.get().deletingLastPathComponent()
        directoryPath = base
            .appendingPathComponent("Backups", isDirectory: true)
            .appendingPathComponent("AutoDelete", isDirectory: true)
            .path
    }

    let fileManager = FileManager.default
    let directoryURL = URL(fileURLWithPath: directoryPath, isDirectory: true)
    var isDirectory: ObjCBool = false
    if fileManager.fileExists(atPath: directoryPath, isDirectory: &isDirectory) {
        guard isDirectory.boolValue else { throw PlannerError.storageUnavailable }
    } else {
        do {
            try fileManager.createDirectory(
                at: directoryURL, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } catch {
            throw PlannerError.storageUnavailable
        }
    }
    do {
        try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directoryPath)
    } catch {
        throw PlannerError.storageUnavailable
    }

    let info = try writeBackup(toDirectory: directoryPath, fileNamePrefix: "LoveLife-AutoDelete")

    let prefix = "LoveLife-AutoDelete-"
    let keepCount = max(1, keepLast)
    let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey]
    if let urls = try? fileManager.contentsOfDirectory(
        at: directoryURL, includingPropertiesForKeys: Array(keys), options: []
    ) {
        var candidates: [(url: URL, date: Date)] = []
        for url in urls {
            let name = url.lastPathComponent
            guard name.hasPrefix(prefix), name.hasSuffix(".sqlite") else { continue }
            guard let values = try? url.resourceValues(forKeys: keys),
                  values.isRegularFile == true, values.isSymbolicLink != true else { continue }
            candidates.append((url, values.contentModificationDate ?? .distantPast))
        }
        candidates.sort { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date > rhs.date }
            return lhs.url.lastPathComponent > rhs.url.lastPathComponent
        }
        for old in candidates.dropFirst(keepCount) {
            guard old.url.path != info.path else { continue }
            try? fileManager.removeItem(at: old.url)
            try? fileManager.removeItem(atPath: old.url.path + "-wal")
            try? fileManager.removeItem(atPath: old.url.path + "-shm")
        }
    }
    return info
}
```

### `TaskSelectionState` 契约（共用块）

```swift
// Sources/LoveLifeCore/TaskSelectionState.swift（仅 import Foundation；public 供 LoveLifeDesktop 使用）
public struct TaskSelectionState: Equatable, Sendable {
    public private(set) var selectedIDs: Set<Int64>
    public private(set) var anchorID: Int64?

    public init(selectedIDs: Set<Int64> = [], anchorID: Int64? = nil)

    public mutating func selectSingle(id: Int64, orderedIDs: [Int64])
    public mutating func selectRange(to id: Int64, orderedIDs: [Int64])
    public mutating func toggle(id: Int64, orderedIDs: [Int64])
    public mutating func selectAll(orderedIDs: [Int64])
    public mutating func prune(keeping validIDs: Set<Int64>)
    public mutating func reset()
}
```

| 方法 | `selectedIDs` 变化 | `anchorID` 变化 | `id` 不在 `orderedIDs` / 边界规则 |
| --- | --- | --- | --- |
| `selectSingle` | 改为 `[id]` | 改为 `id` | `id ∉ orderedIDs` 时两者均不变 |
| `selectRange` | `anchorID` 有效时改为 `orderedIDs` 闭区间 `[min(i0, i1), max(i0, i1)]` 全部元素集合（替换原集合）；否则退化为 `[id]` | 有效原锚点时**保持不变**；退化单选时改为 `id` | `id ∉ orderedIDs` 时不生效；`anchorID == nil` 或 `anchorID ∉ orderedIDs` 时退化为 `selectSingle` |
| `toggle` | 已含 `id` 则移除，否则加入 | **始终设为 `id`**（即使刚取消选中该行） | `id ∉ orderedIDs` 时两者均不变 |
| `selectAll` | 改为 `Set(orderedIDs)`（仅传入的当前列表，绝不跨全库） | 原 `anchorID` 非 nil 且 `∈ orderedIDs` 则保留，否则改为 `orderedIDs.first`（空列表为 nil） | `orderedIDs` 为空时 `selectedIDs = []`、`anchorID = nil` |
| `prune(keeping:)` | `selectedIDs = selectedIDs.intersection(validIDs)` | 若 `anchorID == nil` 或 `anchorID ∉ validIDs` 改为 `nil`（不改指其他行） | 只移除不存在/失效 ID，绝不自动新增选中项 |
| `reset` | 改为 `[]` | 改为 `nil` | 无条件清空 |

**`selectAllVisibleTasks(orderedIDs:)` 的 `orderedIDs` 指当前列表已加载的全部任务 ID 数组（与行渲染传入 `TaskRowView` 的完整 `orderedIDs` 一致），不是仅屏幕内可见行；所有调用方一律传完整列表数组。**

完整实现：

```swift
import Foundation

public struct TaskSelectionState: Equatable, Sendable {
    public private(set) var selectedIDs: Set<Int64>
    public private(set) var anchorID: Int64?

    public init(selectedIDs: Set<Int64> = [], anchorID: Int64? = nil) {
        self.selectedIDs = selectedIDs
        self.anchorID = anchorID
    }

    public mutating func selectSingle(id: Int64, orderedIDs: [Int64]) {
        guard orderedIDs.contains(id) else { return }
        selectedIDs = [id]
        anchorID = id
    }

    public mutating func selectRange(to id: Int64, orderedIDs: [Int64]) {
        guard orderedIDs.contains(id) else { return }
        guard let anchor = anchorID,
              let startIndex = orderedIDs.firstIndex(of: anchor),
              let endIndex = orderedIDs.firstIndex(of: id) else {
            selectSingle(id: id, orderedIDs: orderedIDs)
            return
        }
        let lower = min(startIndex, endIndex)
        let upper = max(startIndex, endIndex)
        selectedIDs = Set(orderedIDs[lower...upper])
    }

    public mutating func toggle(id: Int64, orderedIDs: [Int64]) {
        guard orderedIDs.contains(id) else { return }
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
        anchorID = id
    }

    public mutating func selectAll(orderedIDs: [Int64]) {
        selectedIDs = Set(orderedIDs)
        if let anchor = anchorID, orderedIDs.contains(anchor) { return }
        anchorID = orderedIDs.first
    }

    public mutating func prune(keeping validIDs: Set<Int64>) {
        selectedIDs = selectedIDs.intersection(validIDs)
        if let anchor = anchorID, !validIDs.contains(anchor) {
            anchorID = nil
        }
    }

    public mutating func reset() {
        selectedIDs = []
        anchorID = nil
    }
}
```

### `PlannerStore` 状态、签名与实现代码（共用块）

```swift
// Sources/LoveLifeDesktop/PlannerStore.swift（PlannerStore 为 @MainActor @Observable final class，以下均为 internal）
struct PendingDeleteItem: Equatable, Sendable {
    let id: Int64
    let title: String
}

// PlannerStore 新增存储属性（本声明块只含存储属性；全部计算属性均带函数体在下方实现块给出，切勿把无函数体的计算属性当存储属性粘贴）
var taskSelection = TaskSelectionState()
var isLoadingDetail = false
var isDeleteConfirmationPresented = false
var pendingDeleteItems: [PendingDeleteItem] = []
var lastRenderedDeleteItems: [PendingDeleteItem] = []

// PlannerStore 新增/保留的方法签名（完整实现见下方实现块）
func handleRowClick(id: Int64, orderedIDs: [Int64], shift: Bool, command: Bool) async
func handleRowRightClick(id: Int64, orderedIDs: [Int64])
func contextDeleteTargetIDs(clickedRowID: Int64, orderedIDs: [Int64]) -> [Int64]
func selectAllVisibleTasks(orderedIDs: [Int64]) async
func clearTaskSelection() async
func openRelatedTaskDetail(id: Int64) async
func resetAfterBackupRestore()
func requestDeleteConfirmation(ids: [Int64])
func cancelPendingDelete()
@discardableResult func confirmPendingDelete(items: [PendingDeleteItem]) async -> Bool
func displayTitle(for id: Int64) -> String
func selectTask(_ id: Int64?) async
func select(_ item: SidebarItem) async
@discardableResult func refresh() async -> Bool?

// 私有辅助方法签名（私有收敛枚举与实现均在下方实现块完整给出）
private func clearDetailFields()
private func reconcileListSelectionDetail(previousCount: Int, reason: ListSelectionConvergence) async
private func performDetailLoad(id: Int64, generation: Int) async
private func taskTitleFallback(for id: Int64) -> String
```

列表行选中与详情展示的关系（唯一口径）：`taskSelection` 只表示**当前主列表行选中集合**（由 `refresh()` 的 `prune(keeping:)` 保证其 `selectedIDs` 始终为当前列表 `orderedIDs` 的子集），右侧详情展示由 `selectedTaskID`/`selectedTaskDetail`/`isLoadingDetail` 独立承载：（1）普通单击任务行、右键「查看详情」：设 `taskSelection = [id]` 并加载该 ID 详情（`isInspectorPresented = true`）；（2）从详情内部点关联日行动或子任务按钮（`TaskDetailView` 的关联行动/子任务标题按钮），或周/月展开区的关联行动按钮（`PeriodPlanView` 的关联行动按钮与右键「查看详情」）：统一调用 `openRelatedTaskDetail(id:)`，它先 `taskSelection.reset()`（允许此刻列表 0 行高亮而右侧显示关联任务详情）再加载该 ID 详情，后续按 `⌘R`、窗口重新激活触发的 `refresh()` 都**不会**因为 `taskSelection` 为空而清掉这个详情；（3）多选 >1 时 Inspector 优先显示 `TaskSelectionSummaryView` 多选摘要，详情字段清空；（4）单选 1 项时 Inspector 显示该 ID 的 `TaskDetailView`，但展示详情的依据是 `detail.task.id == selectedTaskID` 而非要求 `taskSelection` 非空。

```swift
// Sources/LoveLifeDesktop/PlannerStore.swift 成员实现块
// 私有收敛原因枚举（放在 PlannerStore 类内）：
private enum ListSelectionConvergence {
    case userGesture
    case prunedByRefresh
    case afterBatchDelete
}

// 计算属性（全部带完整计算闭包体）
var currentOrderedIDs: [Int64] {
    switch selection {
    case .inbox:
        return inbox.map(\.id)
    case .day(let key):
        guard let plan = dayPlan, plan.date == key else { return [] }
        return plan.items.map(\.id)
    case .week(let key):
        guard let plan = periodPlan, plan.periodType == .week, plan.periodKey == key else { return [] }
        return plan.items.map(\.id)
    case .month(let key):
        guard let plan = periodPlan, plan.periodType == .month, plan.periodKey == key else { return [] }
        return plan.items.map(\.id)
    case .list(let id):
        guard listItemsID == id else { return [] }
        return listItems.map(\.id)
    }
}

var isCurrentSelectionReadOnly: Bool {
    if case .list(let id) = selection { return collection(id: id)?.archived ?? false }
    return false
}

var batchDeleteTargetIDs: [Int64] {
    let selected = taskSelection.selectedIDs
    guard !selected.isEmpty else { return [] }
    let ordered = currentOrderedIDs.filter { selected.contains($0) }
    let remainder = selected.subtracting(Set(ordered)).sorted()
    return ordered + remainder
}

var selectedTaskIDs: Set<Int64> { taskSelection.selectedIDs }

var displayDeleteItems: [PendingDeleteItem] {
    pendingDeleteItems.isEmpty ? lastRenderedDeleteItems : pendingDeleteItems
}

private func clearDetailFields() {
    detailGeneration += 1
    isLoadingDetail = false
    selectedTaskID = nil
    selectedTaskDetail = nil
}

private func taskTitleFallback(for id: Int64) -> String {
    "任务 #\(id)"
}

func displayTitle(for id: Int64) -> String {
    if let detail = selectedTaskDetail, detail.task.id == id { return detail.task.title }
    if let hit = inbox.first(where: { $0.id == id }) { return hit.title }
    if let hit = listItems.first(where: { $0.id == id }) { return hit.title }
    if let hit = dayPlan?.items.first(where: { $0.id == id }) { return hit.title }
    if let hit = periodPlan?.items.first(where: { $0.id == id }) { return hit.title }
    return taskTitleFallback(for: id)
}

// 列表行选中操作：先改 taskSelection，再统一走唯一收敛入口
func handleRowClick(id: Int64, orderedIDs: [Int64], shift: Bool, command: Bool) async {
    let previousCount = taskSelection.selectedIDs.count
    if shift {
        taskSelection.selectRange(to: id, orderedIDs: orderedIDs)
    } else if command {
        taskSelection.toggle(id: id, orderedIDs: orderedIDs)
    } else {
        taskSelection.selectSingle(id: id, orderedIDs: orderedIDs)
    }
    await reconcileListSelectionDetail(previousCount: previousCount, reason: .userGesture)
}

func handleRowRightClick(id: Int64, orderedIDs: [Int64]) {
    guard !taskSelection.selectedIDs.contains(id) else { return }
    taskSelection.selectSingle(id: id, orderedIDs: orderedIDs)
    detailGeneration += 1
    let generation = detailGeneration
    isLoadingDetail = true
    selectedTaskID = id
    selectedTaskDetail = nil
    Task { await self.performDetailLoad(id: id, generation: generation) }
}

func contextDeleteTargetIDs(clickedRowID: Int64, orderedIDs: [Int64]) -> [Int64] {
    if taskSelection.selectedIDs.contains(clickedRowID) {
        let targets = batchDeleteTargetIDs
        return targets.isEmpty ? [clickedRowID] : targets
    }
    return [clickedRowID]
}

func selectAllVisibleTasks(orderedIDs: [Int64]) async {
    let previousCount = taskSelection.selectedIDs.count
    taskSelection.selectAll(orderedIDs: orderedIDs)
    await reconcileListSelectionDetail(previousCount: previousCount, reason: .userGesture)
}

func clearTaskSelection() async {
    taskSelection.reset()
    await selectTask(nil)
}

// 唯一列表选中 → 详情收敛入口（删除分散手工收敛）
private func reconcileListSelectionDetail(
    previousCount: Int,
    reason: ListSelectionConvergence
) async {
    let selected = taskSelection.selectedIDs
    switch reason {
    case .userGesture:
        if selected.count > 1 {
            clearDetailFields()
            isInspectorPresented = true
        } else if selected.count == 1 {
            if let soleID = selected.first { await selectTask(soleID) }
        } else {
            clearDetailFields()
            isInspectorPresented = false
        }
    case .prunedByRefresh:
        if selected.count > 1 {
            clearDetailFields()
        } else if selected.count == 1, previousCount > 1 {
            if let soleID = selected.first { await selectTask(soleID) }
        }
    case .afterBatchDelete:
        if selected.count > 1 {
            clearDetailFields()
            isInspectorPresented = true
        } else if selected.count == 1 {
            if let soleID = selected.first { await selectTask(soleID) }
        } else {
            clearDetailFields()
            isInspectorPresented = false
        }
    }
}

// 详情内关联跳转入口：清空列表行选中集合但保留右侧关联任务详情
func openRelatedTaskDetail(id: Int64) async {
    taskSelection.reset()
    await selectTask(id)
}

// 纯详情加载器：不修改 taskSelection（列表选中由调用方或 refresh 修剪负责）
func selectTask(_ id: Int64?) async {
    guard let id else {
        clearDetailFields()
        isInspectorPresented = false
        return
    }
    if id == selectedTaskID, selectedTaskDetail?.task.id == id, !isLoadingDetail {
        isInspectorPresented = true
        return
    }
    detailGeneration += 1
    let generation = detailGeneration
    isLoadingDetail = true
    isInspectorPresented = true
    selectedTaskID = id
    selectedTaskDetail = nil
    await performDetailLoad(id: id, generation: generation)
}

private func performDetailLoad(id: Int64, generation: Int) async {
    guard await saveDirtyReviewIfNeeded() else {
        if generation == detailGeneration { isLoadingDetail = false }
        return
    }
    guard generation == detailGeneration else { return }
    do {
        let detail = try await makeDetail(id: id)
        guard generation == detailGeneration else { return }
        selectedTaskID = id
        selectedTaskDetail = detail
        isLoadingDetail = false
    } catch PlannerError.notFound {
        guard generation == detailGeneration else { return }
        clearDetailFields()
        isInspectorPresented = false
    } catch {
        guard generation == detailGeneration else { return }
        isLoadingDetail = false
        setError(error.localizedDescription)
    }
}

// 侧栏切换：弹窗在第一个 await 前取消；复盘保存失败留原视图；成功后行选中与旧详情一并清空、Inspector 关闭
func select(_ item: SidebarItem) async {
    if isDeleteConfirmationPresented { cancelPendingDelete() }
    guard item != selection else { return }
    navigationGeneration += 1
    let generation = navigationGeneration
    guard await saveDirtyReviewIfNeeded(), generation == navigationGeneration else { return }
    taskSelection.reset()
    detailGeneration += 1
    isLoadingDetail = false
    selectedTaskID = nil
    selectedTaskDetail = nil
    isInspectorPresented = false
    selection = item
    isLoadingSelection = true
    await refresh()
}

// 备份恢复专用清理：在 restoreBackup 成功后、refresh() 前调用
func resetAfterBackupRestore() {
    detailGeneration += 1
    reviewSaveGeneration += 1
    isSavingReview = false
    cancelPendingDelete()
    lastRenderedDeleteItems = []
    taskSelection.reset()
    isLoadingDetail = false
    selectedTaskID = nil
    selectedTaskDetail = nil
    isInspectorPresented = false
    reviewDraft = ""
    reviewDraftPeriod = nil
    reviewDraftPeriodKey = nil
    reviewBaselineText = ""
}

func requestDeleteConfirmation(ids: [Int64]) {
    var seen = Set<Int64>()
    let unique = ids.filter { seen.insert($0).inserted }
    guard !unique.isEmpty else { return }
    pendingDeleteItems = unique.map { PendingDeleteItem(id: $0, title: displayTitle(for: $0)) }
    lastRenderedDeleteItems = pendingDeleteItems
    clearError()
    isDeleteConfirmationPresented = true
}

func cancelPendingDelete() {
    isDeleteConfirmationPresented = false
    pendingDeleteItems = []
}

@discardableResult
func confirmPendingDelete(items: [PendingDeleteItem]) async -> Bool {
    let ids = items.map(\.id)
    guard !items.isEmpty else {
        setError("没有可删除的目标任务，本次删除未执行。")
        return false
    }
    guard !isBusy else {
        setError("当前有操作正在进行，本次删除未执行，请稍后重试。")
        return false
    }
    guard !isCurrentSelectionReadOnly else {
        setError("当前视图已成为已归档清单只读视图，本次删除未执行，未删除任何任务。")
        return false
    }
    isBusy = true
    defer { isBusy = false }
    do {
        _ = try await service.makeDeleteSafetyBackup()
    } catch {
        setError("删除前自动备份失败，已中止本次删除（未删除任何任务）。请检查磁盘剩余空间，以及当前数据目录下 Backups/AutoDelete 目录的权限、是否被同名普通文件占用；处理后请重新发起删除。\n技术原因：\(error.localizedDescription)")
        return false
    }
    do {
        let deleted = try await service.deleteTasks(ids: ids)
        for item in deleted { goalTitleCache[item.id] = nil }
        let deletedIDs = Set(deleted.map(\.id))
        let countBeforeRefresh = taskSelection.selectedIDs.count
        let refreshed = await refresh()
        if refreshed == false {
            taskSelection.prune(keeping: taskSelection.selectedIDs.subtracting(deletedIDs))
        }
        await reconcileListSelectionDetail(previousCount: countBeforeRefresh, reason: .afterBatchDelete)
        if refreshed == false {
            errorMessage = "删除已完成，但列表即时刷新未完成，请按 ⌘R 重新读取最新列表（当前可能保留旧数据）。"
            isShowingStaleData = hasVisibleCache
        }
        return true
    } catch {
        let refreshed = await refresh()
        let detailText = error.localizedDescription
        if refreshed == false {
            errorMessage = "永久删除失败，本次未删除任何任务；且列表刷新失败，当前列表可能仍含旧数据，请按 ⌘R 重新读取。\(detailText)"
        } else {
            errorMessage = "永久删除失败，本次未删除任何任务：\(detailText)"
        }
        return false
    }
}
```

`refresh()` 完整方法替换代码（共用块，返回 `Bool?` 三态且 `@discardableResult`）：

```swift
// Sources/LoveLifeDesktop/PlannerStore.swift 中完整替换原 refresh() 方法（整段替换，保留其余属性与方法）：
@discardableResult
func refresh() async -> Bool? {
    refreshGeneration += 1
    let generation = refreshGeneration
    let refreshingSelection = selection
    let detailID = selectedTaskID
    let expectedDetailGeneration = detailGeneration
    let errorAtStart = errorMessage
    if loadedSelection != refreshingSelection { isLoadingSelection = true }
    do {
        let today = await service.todayString()
        let inbox = try await service.inboxTasks()
        let allCollections = try await service.listCollections(includeArchived: true)
        async let detail = loadDetail(id: detailID)

        var day: DayPlan?
        var period: PeriodPlan?
        var list: [TaskRecord] = []
        var review: PeriodRecord?
        var numbers: PeriodNumbers?

        switch refreshingSelection {
        case .inbox:
            break
        case .day(let key):
            day = try await service.dayPlan(date: key)
            review = try await service.periodRecord(type: .day, key: key)
        case .week(let key):
            period = try await service.weekPlan(containing: key)
            review = try await service.periodRecord(type: .week, key: key)
            numbers = try await service.periodNumbers(type: .week, key: key)
        case .month(let key):
            period = try await service.monthPlan(month: key)
            review = try await service.periodRecord(type: .month, key: key)
            numbers = try await service.periodNumbers(type: .month, key: key)
        case .list(let id):
            list = try await service.listTasks(listID: id)
        }

        let loadedDetail = try await detail
        guard generation == refreshGeneration else { return nil }
        todayKey = today
        self.inbox = inbox
        self.allCollections = allCollections
        collections = includeArchivedCollections ? allCollections : allCollections.filter { !$0.archived }
        dayPlan = day
        periodPlan = period
        listItems = list
        if case .list(let id) = refreshingSelection { listItemsID = id } else { listItemsID = nil }
        updateReview(record: review)
        periodReview = review
        periodNumbers = numbers
        if detailGeneration == expectedDetailGeneration, detailID == selectedTaskID,
           let loadedDetail {
            selectedTaskDetail = loadedDetail.value
            if loadedDetail.wasNotFound {
                selectedTaskID = nil
                isInspectorPresented = false
                isLoadingDetail = false
            }
        }
        goalTitleCache = [:]
        isLoaded = true
        loadedSelection = refreshingSelection
        isLoadingSelection = false
        if errorMessage == errorAtStart { errorMessage = nil }
        isShowingStaleData = false

        let validIDs: Set<Int64>
        switch refreshingSelection {
        case .inbox: validIDs = Set(inbox.map(\.id))
        case .day: validIDs = Set((day?.items ?? []).map(\.id))
        case .week, .month: validIDs = Set((period?.items ?? []).map(\.id))
        case .list: validIDs = Set(list.map(\.id))
        }
        let selectionCountBeforePrune = taskSelection.selectedIDs.count
        taskSelection.prune(keeping: validIDs)
        await reconcileListSelectionDetail(previousCount: selectionCountBeforePrune, reason: .prunedByRefresh)
        return true
    } catch {
        guard generation == refreshGeneration else { return nil }
        isLoadingSelection = false
        errorMessage = error.localizedDescription
        isShowingStaleData = hasVisibleCache
        return false
    }
}
```

刷新与删除结果的状态同步口径（C2 补充，代码审阅返修三态口径）：① `refresh()` 开头记录 `let errorAtStart = errorMessage`，成功路径末尾只在 `errorMessage == errorAtStart` 时清空错误（`if errorMessage == errorAtStart { errorMessage = nil }`），用意是刷新期间若刚写入了新的删除结果/失败错误，不被旧刷新的收尾无条件 `errorMessage = nil` 覆盖。② `refresh()` 返回 `Bool?` 三态：do 与 catch 中所有 `generation != refreshGeneration` 的提前返回均为 `return nil`（已被更新的刷新取代），成功末尾 `return true`，真实 catch 失败 `return false` 并置 `isShowingStaleData = hasVisibleCache`。③ 删除已提交成功但 `refresh()` 返回 `false`（仅真实刷新失败）时，先对当前 `taskSelection` 减去本次已删的 `deletedIDs`（`prune(keeping: Set<Int64>)` 参数类型匹配）剪掉已删项，再走 `.afterBatchDelete` 统一收敛，最后写「删除已完成，但列表即时刷新未完成，请按 ⌘R 重新读取最新列表（当前可能保留旧数据）。」到 `errorMessage` 并设置 `isShowingStaleData = hasVisibleCache`（放在收敛之后，避免收敛中的 `selectTask` 失败走 `setError` 清掉 stale 标志）；当 `refresh()` 返回 `nil`（已被更新的刷新取代）时不做该 `deletedIDs` prune、不写该橙色错误/陈旧横幅，交给更新的刷新自行管理状态。④ 删除抛错分支先 `let refreshed = await refresh()`：`confirmPendingDelete(items:)` 统一调用 `service.deleteTasks(ids:)`，Core 经 `withStoreTransaction`/`withTransaction` 在单个 `BEGIN IMMEDIATE` 事务内执行、任一抛错（含写前预检 `notFound` 与事务内 `notFound`）均 `ROLLBACK` 零提交，因此「本次未删除任何任务」对所有抛错路径成立。仅当 `refreshed == false`（真实刷新失败）时写 `永久删除失败，本次未删除任何任务；且列表刷新失败，当前列表可能仍含旧数据，请按 ⌘R 重新读取。\(detailText)`；`refreshed` 为 `true` 或 `nil` 时写 `永久删除失败，本次未删除任何任务：\(detailText)`（`detailText = error.localizedDescription`，`nil` 表示被更新刷新取代，不声称刷新失败）。两个分支均直接写 `errorMessage` 而不调用会把 `isShowingStaleData` 清 `false` 的 `setError`，保留真实失败时 `refresh()` 设置的 stale 状态，也不覆盖更新刷新的状态。⑤ `PlannerView` 顶部 stale 横幅 `Label` 改为优先显示 `store.errorMessage`（为空才回退通用文案），因此删除失败且 stale 横幅显示时，用户能在横幅看到具体删除结果文本而非只有通用橙字（G07 一并核对）。

### 桌面视图代码基准（共用块）

`TaskSelectionSummaryView.swift` 完整文件代码块：

```swift
// Sources/LoveLifeDesktop/TaskSelectionSummaryView.swift（新建完整文件）
import SwiftUI

struct TaskSelectionSummaryView: View {
    @Environment(PlannerStore.self) private var store

    private var targetIDs: [Int64] { store.batchDeleteTargetIDs }
    private var count: Int { targetIDs.count }
    private var isReadOnly: Bool { store.isCurrentSelectionReadOnly }

    var body: some View {
        List {
            Group {
                card("选中摘要") {
                    Text("已选中 \(count) 项任务").font(.title3.bold())
                    ForEach(Array(targetIDs.prefix(10)), id: \.self) { id in
                        Text("\(store.displayTitle(for: id))  #\(id)")
                            .font(.callout)
                            .lineLimit(1)
                    }
                    if count > 10 {
                        Text("… 以及另外 \(count - 10) 项")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                card("批量操作") {
                    Button("删除 \(count) 个任务…", role: .destructive) {
                        store.requestDeleteConfirmation(ids: targetIDs)
                    }
                    .disabled(store.isBusy || isReadOnly || targetIDs.isEmpty)
                    .accessibilityLabel("删除 \(count) 个任务…")
                    Text(deleteReasonText).font(.caption).foregroundStyle(.secondary)
                    Button("取消多选") { Task { await store.clearTaskSelection() } }
                        .disabled(store.isBusy)
                    if let error = store.errorMessage {
                        Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)
                    }
                }
            }
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .frame(minWidth: 320)
        .navigationTitle("多选任务")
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

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.22), in: RoundedRectangle(cornerRadius: 10))
    }
}
```

`TaskDetailView` 完整 `body` 与 `statusSection`/`deleteReasonText`（共用块）：

```swift
// Sources/LoveLifeDesktop/TaskDetailView.swift（以下完整 body 与 statusSection/deleteReasonText 修订前版本已在仓库外完整 swift build 验证，本轮微调行由实现阶段编译门禁复验；类内成员缩进按文件统一为 4 空格）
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
```

详情内关联任务跳转按钮精确替换代码（共用块）：

```swift
// Sources/LoveLifeDesktop/TaskDetailView.swift 内两处关联任务跳转按钮的精确替换：
// 1) relationSection 中 Button(action.title) 那一行（原：Task { await store.selectTask(action.id) }）：
Button(action.title) { Task { await store.openRelatedTaskDetail(id: action.id) } }
    .buttonStyle(.link)

// 2) subtasksSection 中子任务标题 Button(subtask.title) 那一行：
Button(subtask.title) { Task { await store.openRelatedTaskDetail(id: subtask.id) } }.buttonStyle(.plain)
```

`PlannerView` 的 `inspectorContent`（共用块）：

```swift
// Sources/LoveLifeDesktop/PlannerView.swift
// .inspector(isPresented:) 闭包内容：
inspectorContent
    .frame(minWidth: 320, alignment: .topLeading)
    .inspectorColumnWidth(min: 320, ideal: 360, max: 460)

// PlannerView 私有计算属性
@ViewBuilder private var inspectorContent: some View {
    if store.taskSelection.selectedIDs.count > 1 {
        TaskSelectionSummaryView()
    } else if store.isLoadingDetail {
        ProgressView("正在读取任务详情…")
    } else if let detail = store.selectedTaskDetail, detail.task.id == store.selectedTaskID {
        TaskDetailView(detail: detail)
    } else if let failedID = store.selectedTaskID {
        VStack(spacing: 12) {
            ContentUnavailableView(
                "任务详情未加载",
                systemImage: "exclamationmark.triangle",
                description: Text("任务 #\(failedID) 详情尚未就绪或读取失败，请点击重试。")
            )
            Button("重新读取详情") { Task { await store.selectTask(failedID) } }
                .disabled(store.isBusy)
        }
    } else {
        ContentUnavailableView(
            "未选择任务",
            systemImage: "checklist",
            description: Text("在左侧列表中点击任务查看详情，或用 Shift/⌘ 点击进行多选。")
        )
    }
}
```

`PlannerView` 窗口根 `.confirmationDialog` 与两个计算属性（共用块）：

```swift
// Sources/LoveLifeDesktop/PlannerView.swift
// A) 挂在 NavigationSplitView 根视图修饰链上（紧跟在 .tint(.teal) 之后，位于 body 内）：
.confirmationDialog(
    deleteConfirmationTitle,
    isPresented: Binding(
        get: { store.isDeleteConfirmationPresented },
        set: { newValue in if !newValue { store.cancelPendingDelete() } }
    ),
    titleVisibility: .visible
) {
    Button("永久删除", role: .destructive) {
        let snapshot = store.pendingDeleteItems
        Task { await store.confirmPendingDelete(items: snapshot) }
    }
    .disabled(store.isBusy)
    Button("取消", role: .cancel) {
        store.cancelPendingDelete()
    }
} message: {
    Text(deleteConfirmationMessage)
}

// B) 以下两个计算属性放在 struct PlannerView 内、body 外（普通计算属性，非 @ViewBuilder 闭包）：
private var deleteConfirmationTitle: String {
    let items = store.displayDeleteItems
    return items.count == 1
        ? "永久删除这个任务？"
        : "永久删除这 \(items.count) 个任务？"
}

private var deleteConfirmationMessage: String {
    let items = store.displayDeleteItems
    let idPreview = items.prefix(5).map { String($0.id) }.joined(separator: ", ")
        + (items.count > 5 ? ", …" : "")
    let firstParagraph: String
    if items.count == 1, let item = items.first {
        firstParagraph = "将永久删除任务 #\(item.id)「\(item.title)」。永久删除后不可恢复（取消任务仍会保留记录）。关联的日行动与子任务不会被删除，只会解除归属。"
    } else {
        firstParagraph = "将永久删除这 \(items.count) 个任务（ID：\(idPreview)）。永久删除后不可恢复（取消任务仍会保留记录）。关联的日行动与子任务不会被删除，只会解除归属。"
    }
    return firstParagraph + "\n\n确认后先在本机 Backups/AutoDelete 目录生成整库备份，备份失败则不删除。「本机保护 → 从备份恢复…」会把整个数据库回滚到备份时点，不是只找回被删任务；备份之后的其他新增和修改也会一并回退，恢复前会再次确认。"
}
```

确认弹窗的关闭与快照时序（消除「窗关了却什么都没删」竞态）：点击 `.confirmationDialog` 的「永久删除」按钮后，沿用 SwiftUI 系统行为**立即关闭弹窗**；按钮 action 闭包内第一行同步执行 `let snapshot = store.pendingDeleteItems` 捕获值类型数组副本，再排入 `Task { await store.confirmPendingDelete(items: snapshot) }`；随后系统关窗回调 `Binding.set(false)` → `cancelPendingDelete()` 把 Store 上的 `isDeleteConfirmationPresented` 置 false 并清空 `pendingDeleteItems`，这一 UI 状态清理**绝不影响**已经作为参数值传递出去的 `snapshot`（Swift 值语义数组拷贝）。`confirmPendingDelete(items:)` 全程只读参数 `items` 与函数开头计算出的局部常量 `ids`（在任何 `await` 之前生成），不回读 Store 的 `pendingDeleteItems`。`cancelPendingDelete()` 仅负责清理弹窗 UI 展示状态，由「取消」按钮与 `isPresented` 绑定 setter 调用，也可在恢复备份等清理流程中安全复用。点击确认后无论成功还是失败，结果都通过主区常驻错误/过期数据横幅反馈（Inspector 打开显示详情或摘要时，对应删除区下方也会同步显示 `store.errorMessage` 红字），失败可在重新选择目标后再次发起删除。弹窗 `title` 与 `message`（`deleteConfirmationTitle`/`deleteConfirmationMessage`）改用 `store.displayDeleteItems`（`pendingDeleteItems` 非空时取 `pendingDeleteItems`，为空时回退最近一次非空目标快照 `lastRenderedDeleteItems`）渲染，避免点击确认/取消后 `cancelPendingDelete()` 清空 `pendingDeleteItems` 时在系统关窗动画期间闪显「永久删除这 0 个任务？」或「0 个任务（ID：）」；「永久删除」按钮闭包仍原样为 `let snapshot = store.pendingDeleteItems` + `Task { await store.confirmPendingDelete(items: snapshot) }`，绝不回读 `displayDeleteItems`。

`PlannerView` 工具栏按钮（共用块）：

```swift
// Sources/LoveLifeDesktop/PlannerView.swift 工具栏「显示详情/隐藏详情」按钮内容调整为：
Button(store.isInspectorPresented ? "隐藏详情" : "显示详情", systemImage: "sidebar.trailing") {
    if store.isInspectorPresented {
        store.setInspectorPresented(false)
    } else if store.taskSelection.selectedIDs.count > 1 {
        store.setInspectorPresented(true)
    } else if store.selectedTaskID != nil {
        store.setInspectorPresented(true)
    } else if let id = store.taskSelection.selectedIDs.first ?? firstVisibleTaskID {
        Task { await store.selectTask(id) }
    }
}
.help("显示或隐藏任务详情")
.accessibilityLabel("显示或隐藏任务详情")
.disabled(!store.isInspectorPresented && store.selectedTaskID == nil && store.taskSelection.selectedIDs.isEmpty && firstVisibleTaskID == nil)
```

`TaskRowView` 行修饰链与菜单（共用块）：

```swift
// TaskRowView.swift 中从行背景到 .contextMenu 结束的完整修饰链（贴入时保持与上下修饰一致的缩进）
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
```

修饰键取值时刻与凭据规则说明（共用块）：

修饰键取值时刻与凭据规则：**以 `leftMouseDown`（按下鼠标瞬间）的修饰键 flags 为准**——先按住 Shift 或 ⌘ 再点击、鼠标按下后提前松开修饰键仍按点击瞬间修饰键生效；鼠标已经按下后才临时按下 Shift 不算 Shift 点击（忽略点击后补按的修饰键）。`RowClickModifierTracker` 同时监听 `.leftMouseDown` 与 `.leftMouseUp`（本地 monitor，`addLocalMonitorForEvents` 不用全局 monitor，闭包末尾原样 `return event` 不吞事件）：`leftMouseDown` 时暂存 `pendingDownFlagsRaw` 与 `pendingDownTimestamp` 并使任何旧完成凭据失效；`leftMouseUp` 时（要求存在匹配的 down 暂存且 `up.timestamp >= pendingDownTimestamp`）生成完成凭据 `(completedTimestamp = up.timestamp, completedFlagsRaw = pendingDownFlagsRaw)` 并清空 down 暂存。`consumeClickModifiers()` 仅在 `NSApp.currentEvent?.type == .leftMouseUp` 且完成凭据存在、且 `abs(current.timestamp - completedTimestamp) <= 0.001` 时返回 flags，并在读取后立即清空凭据字段（一次物理点击最多消费一次）；此外完成凭据在生成时排入 `Task { @MainActor ... }` 同时间戳校验清理任务：若本轮 runloop 事件同步派发阶段结束时（例如点击落在未触发行 tap 的空白/滚动条处）凭据仍未被消费，该 `@MainActor` 任务执行时按时间戳匹配自动作废，因此后续对某行触发无障碍动作（其 `currentEvent` 非本次 `leftMouseUp`）只会得到 `[]` 走纯单选，绝不继承残留 Shift/⌘。`startMonitoringIfNeeded()` 内部 `guard monitor == nil` 幂等，由 `TaskRowView` 的 `.onAppear` 调用（列表首屏渲染行时即启动监听），保证 App 冷启动后用户**第一次点击就是 Shift/⌘ 点击**也能被监听到。该凭据状态机依赖 AppKit `NSEvent` 实例与主 runloop，保留在桌面 `TaskRowView.swift` 私有类中，不新增第 17 个 Swift 测试名，由计划 G38（冷启动首次 Shift 点击 + 未触发 tap 点击后无障碍动作路径）与 G21b（早松修饰键）用真实事件验收。风险注记：本凭据机制依赖 `onTapGesture` 在 mouseUp 同一 runloop 事件派发内同步消费；若第二阶段 G21/G38 实测发现 `onTapGesture` 异步到下一 runloop 导致真实 Shift 点击取空，Worker 须立即 `send` 报告 Siri 调整凭据生命周期，不得放宽断言硬凑通过。

`TaskRowView.swift` 文件内私有 `RowClickModifierTracker` 与 `RowContextBridge`（共用块）：

```swift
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
```

`TaskRowView` 键盘处理与修饰键说明（共用块）：

键盘快捷键统一口径（避免文字框内 `⌘A`/`Esc` 被劫持，且让 `InboxView`/`ListTasksView`/`DayPlanView` 零改动）：

- **只在行级 `TaskRowView` 的 `.onKeyPress(phases: .down)` 处理 `⌘A` 与 `Esc`**（与既有 `⌘↑`/`⌘↓` 合并在同一个 handler 内，见行修饰链代码块）：handler 首行 `guard isFocused else { return .ignored }`，而 `.onTapGesture` 首先设置 `isFocused = true` 且行本身带 `.focusable().focused($isFocused)`，因此用户点击任一行后该行即持有键盘焦点，`⌘A` 全选该行所在列表的完整 `orderedIDs`。

- **文本输入框绝不触发**：顶部添加 `TextField`、复盘多行 `ReviewEditorView`、`TaskDetailView` 的标题/备注/子任务输入框聚焦时焦点都不在任务行上（行的 `isFocused == false`），行 `onKeyPress` 直接返回 `.ignored`，`⌘A` 全选文本完全归系统/文本控件处理。

- **Esc 子树机制精确口径**：行聚焦且 `selectedIDs.count <= 1` 时 `Esc` 返回 `.ignored` 不被行消费，也**不承诺跨子树触发 Inspector 详情面板的 `.onExitCommand`**（主区行列表与 `.inspector` 是兄弟子树，行上的键盘事件冒泡不会跨进 Inspector 子树）；只有键盘焦点位于详情内部控件时才走详情自身的 `.onExitCommand`（详情内未保存草稿还原或关闭详情）。多选 >1 时行聚焦按 `Esc` 清空多选（调 `clearTaskSelection`）并返回 `.handled`。删除确认弹窗打开时由弹窗自身消费 `Esc` 关闭弹窗（按 `.cancel` 按钮/系统 dismiss 语义执行 `cancelPendingDelete` 清理弹窗 UI 状态，不写库）。

`PeriodPlanView` 展开关联日行动行右键菜单（共用块）：

```swift
// Sources/LoveLifeDesktop/PeriodPlanView.swift 的 PeriodTaskRow 内 ForEach(actions) 单项完整替换代码：
// （关联行动按钮正文点击与右键「查看详情」都走 openRelatedTaskDetail；右键「删除任务…」锁定该行单条快照）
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
```

### 备份恢复入口清理代码与语义（共用块）

普通 `⌘R` 刷新与「从备份恢复…」的状态语义严格区分、互不混用：普通 `⌘R` 或 `scenePhase` 激活触发的 `refresh()` 保留待确认删除弹窗的展示状态与已捕获快照（G04 验证弹窗开着按 `⌘R` 后确认仍删锁定 ID），只修剪列表行选中集合中已不存在的 ID，且绝不清除 `openRelatedTaskDetail(id:)` 打开的关联任务详情；而备份恢复是整库回滚，成功后（`restoreBackup` 返回后、`refresh()` 前）必须调用 `store.resetAfterBackupRestore()`：递增 `detailGeneration` 使任何在途 `performDetailLoad` 代际失效、调 `cancelPendingDelete()` 关闭并清理删除确认弹窗（`pendingDeleteItems` 清空）并清空 `lastRenderedDeleteItems`（恢复场景弹窗已明确关闭，`displayDeleteItems` 同步为空）、重置 `taskSelection` 清空列表行高亮、清空详情字段并关闭 Inspector；同时 `resetAfterBackupRestore()` 递增 `reviewSaveGeneration` 作废任何在途复盘保存代际（旧回调命中 `guard generation == reviewSaveGeneration` 直接返回、不再回写草稿或 `isSavingReview`）、置 `isSavingReview = false`，并重置复盘草稿与基线（`reviewDraft = ""`、`reviewDraftPeriod = nil`、`reviewDraftPeriodKey = nil`、`reviewBaselineText = ""`），使 `hasDirtyReview` 立即为假。`ProtectionMenuView.restore` 在 `store.resetAfterBackupRestore()` 后再次把 `reviewDraft`/`reviewDraftPeriod`/`reviewDraftPeriodKey` 清空（幂等），随后 `await store.refresh()` 由 `updateReview(record:)` 从恢复后的库载入最新复盘文本写入 `reviewDraft` 与 `reviewBaselineText`（`preserveDraft` 因 `reviewDraftPeriod == nil` 必为假），保证恢复后的复盘内容与恢复库一致，且恢复前旧草稿绝不会在恢复后被当成脏草稿重新写回库（G39 验证）。同时备份/恢复菜单按钮与恢复确认按钮三处 `.disabled` 均为 `isOperating || store.isBusy || store.isDeleteConfirmationPresented || store.isSavingReview`（与恢复相关按钮禁用含 `isBusy`/`isSavingReview`/弹窗状态），`restore(from:)` 入口 Store 守卫为 `guard !isOperating, !store.isBusy, !store.isSavingReview, !store.isDeleteConfirmationPresented else`，命中时不静默返回，而是设置可见 `notice` 与 `noticeIsError = true` 后返回；`restore` 内刷新判断改为 `if refreshed != false, store.errorMessage == nil` 适配 `refresh() -> Bool?`：`refreshed` 为 `true`（刷新成功）或 `nil`（已被更新的刷新取代）时，只要 `store.errorMessage == nil` 就正常报「已恢复」成功提示，只有 `refreshed == false`（真实刷新失败）或 `store.errorMessage != nil`（存在真实错误）才进入 `else` 的刷新失败/异常提示。

```swift
// Sources/LoveLifeDesktop/ProtectionMenuView.swift
// 仅替换以下两个成员（其余成员 chooseBackupDirectory/chooseRestoreFile/backUp(to:) 保持基线不动）：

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
```

### 桌面文案与模板汇总表（共用块）

| 用途 | 精确文案 / 模板 |
| --- | --- |
| 详情删除按钮标题（AX label 同） | `删除任务…` |
| 行右键删除菜单标题（`allowsEditing` 为真且目标数 `n` 计算自 `contextDeleteTargetIDs`） | `n > 1` 时为 `删除 \(n) 个任务…`，否则 `删除任务…` |
| 已归档只读下禁用的行右键删除菜单标题（`allowsEditing` 为假时固定） | `删除任务…（已归档只读）` |
| 详情「永久删除」小标题 | `永久删除` |
| 删除禁用就近说明（`isReadOnly` 时，详情与多选摘要共用） | `当前为已归档清单只读视图，不能永久删除；请先在上方取消归档。` |
| 删除禁用就近说明（`store.isBusy \|\| store.isLoadingDetail` 时，详情与摘要共用） | `正在处理其他操作或读取任务详情，请稍候再试。` |
| 删除正常可用就近说明（详情与摘要共用） | `永久删除不可恢复（取消任务仍会保留记录）；只想停止做这件事请用上方「取消任务」。删除前会自动生成整库备份（恢复为整库回滚）。` |
| 多选摘要标题 | `已选中 \(count) 项任务`（`count` 取 `store.batchDeleteTargetIDs.count`） |
| 多选摘要预览超出提示 | `… 以及另外 \(overflow) 项`（`overflow = count - 10`，`count = store.batchDeleteTargetIDs.count`） |
| 多选摘要批量删除按钮标题 | `删除 \(count) 个任务…`（`count` 取 `store.batchDeleteTargetIDs.count`） |
| 多选摘要取消多选按钮标题 | `取消多选` |
| 确认弹窗标题（单条，`count == 1`） | `永久删除这个任务？` |
| 确认弹窗标题（批量，`count > 1`） | `永久删除这 \(count) 个任务？` |
| 确认弹窗 message 第一段（单条） | `将永久删除任务 #\(item.id)「\(item.title)」。永久删除后不可恢复（取消任务仍会保留记录）。关联的日行动与子任务不会被删除，只会解除归属。` |
| 确认弹窗 message 第一段（批量） | `将永久删除这 \(count) 个任务（ID：\(idPreview)）。永久删除后不可恢复（取消任务仍会保留记录）。关联的日行动与子任务不会被删除，只会解除归属。` |
| 确认弹窗 message 第二段（单/批量共用，以 `\n\n` 拼接） | `确认后先在本机 Backups/AutoDelete 目录生成整库备份，备份失败则不删除。「本机保护 → 从备份恢复…」会把整个数据库回滚到备份时点，不是只找回被删任务；备份之后的其他新增和修改也会一并回退，恢复前会再次确认。` |
| `idPreview` 规则 | `items.prefix(5).map { String($0.id) }.joined(separator: ", ") + (items.count > 5 ? ", …" : "")`（弹窗 title/message 的 `items` 取自 `store.displayDeleteItems` 防关窗动画闪烁；「永久删除」按钮闭包同步捕获 `store.pendingDeleteItems` 作为快照传给 `confirmPendingDelete`） |
| 确认弹窗确认按钮标题与角色 | `永久删除`，`role: .destructive`，`.disabled(store.isBusy)`，闭包内同步捕获 `snapshot` 后调 `confirmPendingDelete(items:)` |
| 确认弹窗取消按钮标题与角色 | `取消`，`role: .cancel`，动作 `store.cancelPendingDelete()` |
| 确认时目标快照为空（`items` 为空）错误文案 | `没有可删除的目标任务，本次删除未执行。` |
| 确认时 Store 忙碌兜底错误文案 | `当前有操作正在进行，本次删除未执行，请稍后重试。` |
| 确认时视图已变归档只读错误文案 | `当前视图已成为已归档清单只读视图，本次删除未执行，未删除任何任务。` |
| 自动备份失败固定提示（后接换行与 `技术原因：` + `error.localizedDescription`） | `删除前自动备份失败，已中止本次删除（未删除任何任务）。请检查磁盘剩余空间，以及当前数据目录下 Backups/AutoDelete 目录的权限、是否被同名普通文件占用；处理后请重新发起删除。` |
| 删除抛错且 `refresh()` 返回 `true` 或 `nil`（刷新成功或已被更新刷新取代）的统一文案（直接写 `errorMessage`，后接 `detailText` 即 `error.localizedDescription`；含 `notFound`，Core `deleteTasks` 单事务全回滚零提交） | `永久删除失败，本次未删除任何任务：` |
| 删除抛错且 `refresh()` 返回 `false`（真实刷新失败）的统一文案（直接写 `errorMessage` 保留 `isShowingStaleData`，后接 `detailText` 即 `error.localizedDescription`；G07 断言子串逐字一致） | `永久删除失败，本次未删除任何任务；且列表刷新失败，当前列表可能仍含旧数据，请按 ⌘R 重新读取。` |
| 删除已提交成功但 `refresh()` 返回 `false`（真实刷新失败）提示（写于收敛后并设 `isShowingStaleData = hasVisibleCache`；返回 `nil` 被更新刷新取代时不写） | `删除已完成，但列表即时刷新未完成，请按 ⌘R 重新读取最新列表（当前可能保留旧数据）。` |
| 顶部 stale 横幅文本规则 | `store.errorMessage ?? "刷新失败，当前显示上次读取结果"`（优先显示具体删除结果/错误文本而非只有通用橙字；按钮仍为「重新读取」） |
| 主区顶部调用 `store.refresh()` 的重试按钮标题（`PlannerView` 三处统一替换） | `重新读取`（替换原 `重试`，避免误导用户以为会重试删除） |
| 详情加载失败重试区标题与按钮 | `任务详情未加载`；按钮 `重新读取详情`（动作调 `selectTask(failedID)`） |
| 详情加载中进度文案 | `正在读取任务详情…` |

### CLI 分支与帮助文本（共用块）

```swift
// Sources/LoveLifeCLI/CLI+Tasks.swift（TaskCommands 内 switch 的 case "delete" 完整替换为）
case "delete":
    guard !options.positionalArgs.isEmpty else { options.usageError() }
    allow(options, values: [])
    let ids = options.positionalArgs.map { parseID($0, options) }
    if ids.count == 1 {
        let task = try await service.deleteTask(id: ids[0])
        try options.write(task, text: "已删除 #\(task.id) \(task.title)")
    } else {
        let tasks = try await service.deleteTasks(ids: ids)
        try options.write(tasks, text: tasks.map { "已删除 #\($0.id) \($0.title)" }.joined(separator: "\n"))
    }
```

`LoveLifeCLI.swift` 仅 `usage` 内 `delete` 行替换（`version` 常量行禁改），新行精确文本：

`  delete <id> [<id>...]               永久删除一个或多个任务（不可恢复；单 ID 返回删除前快照对象，多 ID 返回快照数组；Agent 删除前先 list/task 核对并确认）`

纯文本形式（不含 Markdown 行内代码反引号）：

```text
  delete <id> [<id>...]               永久删除一个或多个任务（不可恢复；单 ID 返回删除前快照对象，多 ID 返回快照数组；Agent 删除前先 list/task 核对并确认）
```

CLI 参数与输出契约补充：

- 语法：`lovelife [--json] delete <id> [<id>...]`。`--json` 在首个 `--` 前幂等；`--` 后全为字面位置参数。`positionalArgs.isEmpty` 报 `usage` exit 2；`allow(options, values: [])` 拒绝一切 `values`/`bools`（不改动 `valueFlags`/`booleanFlags`/`commands` 集合）；`options.positionalArgs.map { parseID($0, options) }` 在调用 Core 前一次性解析全部 token（任一非整数/空串/溢出立即 `usage` exit 2，例如 `delete 999999 abc` 报 `usage` 而非 `not_found` 且零写入）。
- 分支按位置 token 个数（**非**去重后个数）：`ids.count == 1` 走 `service.deleteTask(id:)`，JSON 输出**单个 `TaskRecord` 对象**、文本输出单行 `已删除 #<id> <title>`；`ids.count >= 2` 走 `service.deleteTasks(ids:)`，JSON 输出 **`[TaskRecord]` 数组**（按去重后首次出现顺序、长度等于实际删除的去重个数，故 `delete 5 5` 输出长度 1 的数组），文本输出 `tasks.map { "已删除 #\($0.id) \($0.title)" }.joined(separator: "\n")`（末尾由 `print` 补一个换行）。JSON 编码沿用 `writeStatic`（`.sortedKeys`、`.withoutEscapingSlashes`、ISO8601 日期；`nil` 可选字段键默认省略，测试脚本用 Python `.get()` 判断 `None`）。
- 错误：参数/flag 错误 → `usage` exit 2；任一 ID 不存在/为 0/已删/`-- -1` → `not_found` exit 2；所有 `not_found`/`storage_unavailable`（exit 3）/非 JSON `--json` 失败 stdout 必须为空（0 字节），`--json` 错误 stderr 为单行 `{"error":code,"message":...}`（`sortedKeys`），非 JSON stderr 为单行中文消息。所有错误均为整批 ROLLBACK（0 删除）。
- `applyBatch`/`BatchOperation` 不扩展：不把 `delete` 塞进 `batch`（不改 `Models.swift`、避免 `dryRun`/`bestEffort`/`expectedRevision` 矩阵混入物理删除）；Agent 安全用法：先 `lovelife --json list` / `list-tasks` / `task` 核对显式 ID 与标题（`task`/`list`/`list-tasks` 不支持 `--fields`；只有 `day`/`week`/`month`/`range`/`overdue` 支持 `--fields`，最小投影示例 `--fields id,title`） → 向用户展示清单并获确认 → 用参数数组调用 `["--json","delete", id1, id2, ...]` → 检查 exit 0 并核对返回数组 ID 集合；若遇 `not_found`（exit 2）先明白**整批一个都没删**，不要循环逐个硬删，先重读 `list`/`task` 确认外部变化再向用户说明重试。

### 文件白名单（共用块——见下方计数核对式与白名单表；其余只读禁改）

白名单计数核对式：23 = 5 新建 + 12 源码/脚本 + 6 文档（即新建 5 个、修改源码与脚本 12 个、修改文档 6 个，共 23 个允许路径）

### 允许新建（5 个）

| 路径 | 内容与说明 |
| --- | --- |
| `Sources/LoveLifeCore/TaskSelectionState.swift` | `public struct TaskSelectionState` 纯值状态机（仅 `import Foundation`） |
| `Sources/LoveLifeDesktop/TaskSelectionSummaryView.swift` | `TaskSelectionSummaryView` 多选摘要与批量删除入口视图（`List` `.listStyle(.plain)` + `.scrollContentBackground(.hidden)` 容器） |
| `Tests/LoveLifeCoreTests/BatchDeletionTests.swift` | `BatchDeletionTests` 10 个 Swift Testing `@Test` 函数 |
| `Tests/LoveLifeCoreTests/TaskSelectionStateTests.swift` | `TaskSelectionStateTests` 6 个 Swift Testing `@Test` 函数 |
| `Scripts/check.d/90-task-delete-batch.sh` | CLI 多 ID 删除与回归验收脚本（编号 **90**，`chmod +x`，POSIX `sh`） |

### 允许修改源码与脚本（12 个）

| 路径 | 允许修改范围（超出范围即违规） |
| --- | --- |
| `Sources/LoveLifeCore/PlannerService+Deletion.swift` | 新增 `deleteTasks`、`deleteTasksIn`、`makeDeleteSafetyBackup`（旧自动备份裁剪循环含 `guard old.url.path != info.path else { continue }`，绝不删本次刚生成备份）；既有 `deleteTask`/`deleteTaskIn` 不动 |
| `Sources/LoveLifeCore/Store+Deletion.swift` | 新增 7 个批量 SQL internal helper（含文件内 `private` 分块/绑定辅助）；保留原两个单行 helper |
| `Sources/LoveLifeCore/PlannerService+Backup.swift` | 提取 `internal writeBackup(toDirectory:fileNamePrefix:)` 与 `private reserveBackupFile(..., fileNamePrefix:)`、`removeEmptySidecars`；公开 `makeBackup` 委托 |
| `Sources/LoveLifeCLI/CLI+Tasks.swift` | 仅替换 `case "delete"` 分支；不改 `commands`/`valueFlags`/`booleanFlags`/其他命令 |
| `Sources/LoveLifeCLI/LoveLifeCLI.swift` | 仅替换 `usage` 字符串内 `delete` 帮助行；严禁改第 4 行 `private let version = "0.1.0"` 与 `main` |
| `Sources/LoveLifeDesktop/PlannerStore.swift` | 多选状态、`openRelatedTaskDetail`/`batchDeleteTargetIDs`/`reconcileListSelectionDetail` 统一收敛、`selectTask` 清旧详情、`refresh() async -> Bool?`（`nil` 被取代 / `true` 成功 / `false` 真实失败）、`select(_:)` 状态清空与先关弹窗、`resetAfterBackupRestore`、`confirmPendingDelete(items:)` 参数快照、`requestDeleteConfirmation`/`cancelPendingDelete`、`lastRenderedDeleteItems` 与 `displayDeleteItems` 弹窗渲染保护、`resetAfterBackupRestore()` 作废 `reviewSaveGeneration` 并重置复盘草稿基线；**删除**原 `deleteTask(id:)` 桌面包装方法（Core `PlannerService.deleteTask(id:)` 保留） |
| `Sources/LoveLifeDesktop/TaskDetailView.swift` | 根改 `List` `.listStyle(.plain)` + `.scrollContentBackground(.hidden)` 卡片行；删除入口移入 `statusSection` 独立 `Divider` 行；移除详情内 `.confirmationDialog` 与 `deleteSection` 改调 `requestDeleteConfirmation(ids: [task.id])`；关联日行动与子任务标题按钮改调 `openRelatedTaskDetail(id:)` |
| `Sources/LoveLifeDesktop/TaskRowView.swift` | 去标题 `.textSelection(.enabled)`、多选高亮、`consumeClickModifiers()` 与 `startMonitoringIfNeeded()`、`RowContextBridge` 右键选中桥与多选菜单、归档菜单项标题 `删除任务…（已归档只读）`、多选 >1 禁用重排/勾选/非删除写项、行级 `⌘A`/`Esc` |
| `Sources/LoveLifeDesktop/PlannerView.swift` | `inspectorContent` 分支、`NavigationSplitView` 根唯一 `.confirmationDialog`（快照传参 `confirmPendingDelete(items:)`）、工具栏「显示详情」多选兼容、三处 `store.refresh()` 按钮文字「重试」改「重新读取」、顶部 stale 横幅 `Label` 改为 `Label(store.errorMessage ?? "刷新失败，当前显示上次读取结果", systemImage: "exclamationmark.triangle.fill")`、弹窗 `deleteConfirmationTitle`/`deleteConfirmationMessage` 改读 `store.displayDeleteItems` |
| `Sources/LoveLifeDesktop/PeriodPlanView.swift` | `PeriodTaskRow` 展开「关联日行动」按钮点击与右键「查看详情」改调 `openRelatedTaskDetail(id:)`，并加 `.contextMenu` 单条 `删除任务…`；主周/月行复用 `TaskRowView` |
| `Scripts/check.d/85-task-delete.sh` | 仅限第 78 行由 `expect_err 2 usage delete 1 2` 改为 `expect_err 2 not_found delete 999991 999992`，其余零改动 |
| `Sources/LoveLifeDesktop/ProtectionMenuView.swift` | 仅限恢复状态清理调用 `store.resetAfterBackupRestore()`、与恢复相关按钮禁用含 `isBusy`/`isSavingReview`/弹窗状态（备份/恢复菜单按钮与恢复确认按钮 `.disabled` 均含 `isOperating`/`store.isBusy`/`store.isDeleteConfirmationPresented`/`store.isSavingReview`）、恢复弹窗路径/忙碌（含复盘保存中）守卫的非静默 `notice` 错误提示、恢复确认弹窗文案补「整库回滚到备份时点」、恢复后刷新判断适配 `refresh() -> Bool?`；不改其他逻辑 |

### 允许修改文档（6 个，含本任务 2 份）

| 路径 | 允许修改范围 |
| --- | --- |
| `README.md` | 按设计/计划的 README 回写精确约定更新第 25 行附近删除/右键/多选与多 ID CLI 说明、写入桌面与 CLI 备份边界两句原文、第 48 行附近测试数改为实测值并补 `90` 子脚本说明；`0.1.0` 版本号与其余段落不变 |
| `docs/architecture.md` | 更新 `@discardableResult` 原句为含 `deleteTasks`/`makeDeleteSafetyBackup` 的确定句；模型/职责说明补 `TaskSelectionState` 纯值选择模型说明；公开接口表补 `deleteTasks(ids:)` 与 `makeDeleteSafetyBackup`；备份小节补自动备份目录/前缀/20 份/整库回滚语义；CLI 表「删除」行改 `delete <id> [<id>...]`；`not_found` 行补批量缺失整批回滚；明确 `applyBatch` 不含 `delete` 与 `--fields` 仅适用 `day/week/month/range/overdue`；保持 18 个 `PlannerError` 映射与 0.1.0 不变；CLI 删除行 ID 退出码口径写准（`0`/`-- -1` 报 `not_found`，未加 `--` 的 `-1`、非整数/溢出/0 参/未知 flag 等报 `usage`） |
| `docs/roadmap.md` | 仅更新当前状态描述与 #23 增量交付记录（当前 `Scripts/check.d` 已包含 `90-task-delete-batch.sh`；详情与多选摘要根容器改用 `List`（任务行列表保持 `ScrollView + LazyVStack`）；如实写明 `swift test` 78 项全绿（含新增 16 项）、`Scripts/check.sh` 含 `80`/`85`/`90` 已在解锁会话完整一次运行 exit 0、R1–R4 用真实 `CGEvent` 实测通过、300 条批量性能表述（实测毫秒级）及 H0 `HostingScrollView.PlatformGroupContainer` 重写 `hitTest` 与约 53pt AX 几何偏移根因；明确脚本 D/G 全量合成事件矩阵未完整执行（D1–D15 与其余 G 场景脚本合成事件未全量跑完、未冒充脚本通过）、改由主公人工真实鼠标手测替代且主公人工手测全部通过（外部删除后按 `⌘R` 刷新属既定设计口径并已实测确认），并记录集中代码审阅与定点返修（`b333a6d`、`e9859f6`）及最终 `Scripts/check.sh` 完整复跑 exit 0 已完成）；#18 历史 `62` 项测试与当时 `10`–`85` 子脚本范围记录（第 29 行及返修收口历史行）不改写，不改动其他待办状态口径 |
| `docs/superpowers/specs/2027-01-01-lovelife-task-delete-design.md` | 仅在头部状态引用块加一行扩展说明（含指定扩展取代文案）链接本任务设计，不改动历史正文与历史验收记录 |
| `docs/superpowers/specs/2027-01-02-lovelife-task-delete-ux-batch-design.md` | 本设计文档：实现阶段仅在末尾新增「实现与偏差记录」节记录实测偏差与实测数据（若有），契约变更须先经协调者同意并同步实施计划 |
| `docs/superpowers/plans/2027-01-02-lovelife-task-delete-ux-batch-plan.md` | 本实施计划：实现阶段把已验证通过的 `- [ ]` 改为 `- [x]` 并回填真实红绿输出与测试实测数，不改契约内容 |

### 只读禁改（明确清单及原因）

| 路径 / 范围 | 禁改原因 |
| --- | --- |
| `Package.swift` | 不新增 target、不加第三方依赖、不为桌面 UI 新建测试 target；SwiftPM 自动收纳 `Sources`/`Tests` 下新 `.swift` 文件 |
| `Sources/LoveLifeCore/Models.swift` | `BatchOperation`/`BatchRequest`/`BatchResult`/`TaskRecord` 等模型与 JSON 结构不变 |
| `Sources/LoveLifeCore/Migrations.swift` | 迁移不追加，`schemaVersion`/`user_version` 保持 2、仍 5 张表 |
| `Sources/LoveLifeCore/PlannerError.swift` | `PlannerError` 保持 18 个 case 与既有错误码/退出码映射不变 |
| `Sources/LoveLifeCore/BatchOperations.swift` | `applyBatch` 不扩展 `delete` 或物理删除操作 |
| `Sources/LoveLifeCore/SQLiteStore.swift` | 复用 `withStatement`/`execute`/`withTransaction`，不改存储内核 |
| `Sources/LoveLifeCore/Store+Tasks.swift` | 只跨文件调用其 `internal` 成员（`taskSelectColumns`、`makeTask`、`insertEvent` 等），不改本文件 |
| `Sources/LoveLifeCore/Store+Collections.swift` | 不改目录/收集箱查询 SQL |
| `Sources/LoveLifeCore/Store+Backup.swift` | 只复用 `writeNewBackupFile`/`validateBackupFile`/`performOnlineBackup`，不改本文件 |
| `Sources/LoveLifeCore/Store+History.swift` | 复用 `fetchEvents`（`ORDER BY id ASC`），不改本文件 |
| `Sources/LoveLifeCore/PlannerService.swift` | 复用 `databaseURL`、`openStore`、`withStoreTransaction`，不改本文件 |
| `Sources/LoveLifeCore/PlannerService+Scheduling.swift` | 不改排期与 `history(taskID:)` |
| `Sources/LoveLifeCore/PlannerService+Organization.swift` | 不改目录与清单归属接口 |
| `Sources/LoveLifeCore/PlannerService+Periods.swift` | 不改复盘与数字接口 |
| `Tests/LoveLifeCoreTests/DeletionTests.swift` | #20 既有 10 项测试断言与辅助零改动 |
| `Tests/LoveLifeCoreTests/ProtectionTests.swift` | 既有备份/恢复测试零改动（`makeBackup` 公开行为不变由其继续验证） |
| `Scripts/check.sh` | `check.d/*.sh` glob 自动发现新脚本，主脚本零改动 |
| `Scripts/build-app.sh` | `CFBundleShortVersionString = 0.1.0`、`CFBundleVersion = 1` 与其他打包逻辑均不动（版本命名归 #24） |
| `Scripts/install-app.sh` | 安装脚本不动，本任务不运行安装到 `/Applications` |
| `Scripts/check.d/70-release-consistency.sh` | 版本一致性与发布验收脚本零改动通过 |
| `LoveLifeCLI.swift 中的 `private let version = "0.1.0"` 行` | 版本常量行禁改（允许修改仅限同文件 `usage` 字符串的 `delete` 行） |
| `根目录、`Sources/LoveLifeCore/`、`Sources/LoveLifeCLI/`、`Sources/LoveLifeDesktop/` 的 `AGENTS.md`` | 协作原则文件，本任务不改变原则与目录职责，无需修改 |
| `Sources/LoveLifeDesktop/SidebarView.swift` | 侧栏结构不改；「本机保护」入口沿用 |
| `Sources/LoveLifeDesktop/GoalPickerView.swift` | 周目标选择弹窗不改 |
| `Sources/LoveLifeDesktop/ReviewEditorView.swift` | 复盘编辑器不改（行级修饰键 tracker 不干扰复盘输入） |
| `Sources/LoveLifeDesktop/NumbersEditorView.swift` | 数字编辑器不改 |
| `Sources/LoveLifeDesktop/LoveLifeDesktop.swift` | App 入口与窗口场景不改 |
| `Assets/Icon/** 与 `docs/decision.md`` | 图标资产与决策记录不动 |
| `其他既有设计/计划文档（除 #20 设计头部加扩展注记外）` | 不篡改历史文档验收记录 |
| `除上述两个新建测试文件外的全部既有 `Tests/` 文件` | 不改既有测试断言以适配新行为；仅允许 `85` 指定一行与新建测试文件 |
| `Sources/LoveLifeDesktop/InboxView.swift` | 已核实零改动即可生效：向 `TaskRowView` 传 `task`/`scope: .inbox`/`orderedIDs: store.inbox.map(\.id)` 已齐全，多选/右键/行级 `⌘A` 全在 `TaskRowView` 内完成 |
| `Sources/LoveLifeDesktop/ListTasksView.swift` | 已核实零改动即可生效：既有 `allowsEditing: !isArchived` 与 `orderedIDs` 传递已直接驱动归档只读禁用与多选，无需改本文件 |
| `Sources/LoveLifeDesktop/DayPlanView.swift` | 已核实零改动即可生效：既有 `TaskRowView(task:scope:orderedIDs:originalWeekKey:)` 传参已足够，外层含 `ReviewEditorView` 不改可避免任何复盘键盘冲突 |
| `所有 `.sqlite*` 数据库文件、备份文件与截图产物` | 不入库、不 `git add`；测试与截图全部在仓库外临时目录 |

### 测试函数名基准（共用块）

`BatchDeletionTests.swift`（10 个）：

1. `batchDeleteRemovesAllTargetsAtomicallyAndPersistsAcrossInstances`（Cycle 2）
2. `batchDeleteDetachesSurvivingGoalAndParentLinksWithOrderedEventsAndRevision`（Cycle 3）
3. `batchDeleteWithinBatchParentAndGoalLinksDoesNotLeaveDanglingOrTouchDeletedRows`（Cycle 3）
4. `batchDeleteDuplicateIDsAreDeduplicatedPreservingFirstOrderAndEmptyReturnsEmpty`（Cycle 2）
5. `batchDeleteMissingAnyIDThrowsNotFoundAndRollsBackEntireBatchWithoutSideEffects`（Cycle 2）
6. `batchDeleteFailureRollsBackUnlinkEventsRevisionsAndTasks`（Cycle 4）
7. `batchDeleteKeepsCollectionsPeriodRecordsNumbersPositionsAndSchemaVersion`（Cycle 3）
8. `batchDeleteLargeBatchPerformanceAndSQLiteIntegrity`（Cycle 4）
9. `deleteSafetyBackupDefaultsAndRetentionKeepLatest20OnlyMatchingPrefix`（Cycle 5）
10. `deleteSafetyBackupIsValidForRestoreAndRecoversDeletedTasksAndHasNoNonEmptyWAL`（Cycle 5）

`TaskSelectionStateTests.swift`（6 个）：

1. `selectSingleSetsSelectionAndAnchorAndIgnoresOutOfOrderIDs`（Cycle 1）
2. `selectRangeSelectsForwardAndReverseContiguousSpanAcrossOffscreenIDsAndKeepsAnchor`（Cycle 1）
3. `selectRangeFallsBackToSingleWhenAnchorMissingOrOutsideCurrentOrderedIDs`（Cycle 1）
4. `toggleAddsRemovesAndUpdatesAnchorEvenWhenRemovingLastSelected`（Cycle 1）
5. `selectAllUsesOnlyGivenOrderedIDsAndKeepsOrRepairsAnchor`（Cycle 1）
6. `pruneRemovesMissingIDsAndClearsInvalidAnchorAndResetClearsAll`（Cycle 1）

新增 16 项测试后，`swift test` 预期由基线 62 项变为 **78 项**（各 Cycle 中间预期值：Cycle 1 后 68、Cycle 2 后 71、Cycle 3 后 74、Cycle 4 后 76、Cycle 5 后 78——均注明「预期值，以实测输出为准回填文档」，不把预期当已完成实测结果）。


---

## Task 1：多选纯状态机 `TaskSelectionState`（Cycle 1，6 个测试）

**涉及文件**：新建 `Tests/LoveLifeCoreTests/TaskSelectionStateTests.swift`、新建 `Sources/LoveLifeCore/TaskSelectionState.swift`（均在白名单新建类）。不改 `Package.swift`。

### - [x] Step 1.1（红：先写 6 个失败测试）

新建 `Tests/LoveLifeCoreTests/TaskSelectionStateTests.swift`，**完整文件内容**逐字如下（6 个 `@Test` 函数名与 Interfaces「测试函数名基准」完全一致；本源码已在 `/tmp` 预验证通过）：

```swift
import Foundation
import Testing
import LoveLifeCore

struct TaskSelectionStateTests {
    private let order: [Int64] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]

    @Test func selectSingleSetsSelectionAndAnchorAndIgnoresOutOfOrderIDs() {
        var state = TaskSelectionState()
        state.selectSingle(id: 3, orderedIDs: order)
        #expect(state.selectedIDs == [3])
        #expect(state.anchorID == 3)

        state.selectSingle(id: 7, orderedIDs: order)
        #expect(state.selectedIDs == [7])
        #expect(state.anchorID == 7)

        state.selectSingle(id: 99, orderedIDs: order)
        #expect(state.selectedIDs == [7])
        #expect(state.anchorID == 7)

        state.selectSingle(id: 2, orderedIDs: [])
        #expect(state.selectedIDs == [7])
        #expect(state.anchorID == 7)
    }

    @Test func selectRangeSelectsForwardAndReverseContiguousSpanAcrossOffscreenIDsAndKeepsAnchor() {
        var state = TaskSelectionState()
        state.selectSingle(id: 4, orderedIDs: order)
        state.selectRange(to: 9, orderedIDs: order)
        #expect(state.selectedIDs == Set(4...9))
        #expect(state.anchorID == 4)

        state.selectRange(to: 6, orderedIDs: order)
        #expect(state.selectedIDs == Set(4...6))
        #expect(state.anchorID == 4)

        state.selectRange(to: 1, orderedIDs: order)
        #expect(state.selectedIDs == Set(1...4))
        #expect(state.anchorID == 4)

        state.selectRange(to: 12, orderedIDs: order)
        #expect(state.selectedIDs == Set(4...12))
        #expect(state.anchorID == 4)

        state.selectRange(to: 999, orderedIDs: order)
        #expect(state.selectedIDs == Set(4...12))
        #expect(state.anchorID == 4)
    }

    @Test func selectRangeFallsBackToSingleWhenAnchorMissingOrOutsideCurrentOrderedIDs() {
        var nilAnchor = TaskSelectionState(selectedIDs: [2, 5], anchorID: nil)
        nilAnchor.selectRange(to: 6, orderedIDs: order)
        #expect(nilAnchor.selectedIDs == [6])
        #expect(nilAnchor.anchorID == 6)

        let filtered: [Int64] = [1, 2, 3]
        var outsideAnchor = TaskSelectionState(selectedIDs: [10], anchorID: 10)
        outsideAnchor.selectRange(to: 3, orderedIDs: filtered)
        #expect(outsideAnchor.selectedIDs == [3])
        #expect(outsideAnchor.anchorID == 3)

        outsideAnchor.selectRange(to: 77, orderedIDs: filtered)
        #expect(outsideAnchor.selectedIDs == [3])
        #expect(outsideAnchor.anchorID == 3)
    }

    @Test func toggleAddsRemovesAndUpdatesAnchorEvenWhenRemovingLastSelected() {
        var state = TaskSelectionState()
        state.toggle(id: 1, orderedIDs: order)
        #expect(state.selectedIDs == [1] && state.anchorID == 1)

        state.toggle(id: 3, orderedIDs: order)
        #expect(state.selectedIDs == [1, 3] && state.anchorID == 3)

        state.toggle(id: 2, orderedIDs: order)
        #expect(state.selectedIDs == [1, 2, 3] && state.anchorID == 2)

        state.toggle(id: 1, orderedIDs: order)
        #expect(state.selectedIDs == [2, 3] && state.anchorID == 1)

        state.toggle(id: 2, orderedIDs: order)
        state.toggle(id: 3, orderedIDs: order)
        #expect(state.selectedIDs.isEmpty)
        #expect(state.anchorID == 3)

        state.toggle(id: 99, orderedIDs: order)
        #expect(state.selectedIDs.isEmpty)
        #expect(state.anchorID == 3)
    }

    @Test func selectAllUsesOnlyGivenOrderedIDsAndKeepsOrRepairsAnchor() {
        var state = TaskSelectionState(selectedIDs: [999], anchorID: 999)
        state.selectAll(orderedIDs: [5, 10, 15])
        #expect(state.selectedIDs == [5, 10, 15])
        #expect(state.anchorID == 5)

        var anchored = TaskSelectionState(selectedIDs: [10], anchorID: 10)
        anchored.selectAll(orderedIDs: [5, 10, 15, 20])
        #expect(anchored.selectedIDs == [5, 10, 15, 20])
        #expect(anchored.anchorID == 10)

        state.selectAll(orderedIDs: [])
        #expect(state.selectedIDs.isEmpty)
        #expect(state.anchorID == nil)
    }

    @Test func pruneRemovesMissingIDsAndClearsInvalidAnchorAndResetClearsAll() {
        var state = TaskSelectionState(selectedIDs: [1, 2, 3, 4], anchorID: 4)
        state.prune(keeping: [2, 4, 9])
        #expect(state.selectedIDs == [2, 4])
        #expect(state.anchorID == 4)

        state.prune(keeping: [2, 3])
        #expect(state.selectedIDs == [2])
        #expect(state.anchorID == nil)

        var nilAnchor = TaskSelectionState(selectedIDs: [5], anchorID: nil)
        nilAnchor.prune(keeping: [5, 6])
        #expect(nilAnchor.selectedIDs == [5])
        #expect(nilAnchor.anchorID == nil)

        state.reset()
        #expect(state.selectedIDs.isEmpty)
        #expect(state.anchorID == nil)
    }
}

```

### - [x] Step 1.2（运行确认红）

命令（在 Worktree 根目录执行）：

```sh
swift test --filter TaskSelectionStateTests
```

预期红特征：编译失败、进程 exit 1，编译错误包含 `cannot find 'TaskSelectionState' in scope`（或 `cannot find type 'TaskSelectionState' in scope`），因为 `Sources/LoveLifeCore/TaskSelectionState.swift` 尚未创建。若报的是别的错误（例如括号不匹配、参数标签写错），说明测试文件抄写有误，先核对是否逐字等于 Step 1.1 源码再重跑确认是「缺类型」红；把真实红输出关键行记录下来供第二阶段 PR「验收与测试」引用。此时禁止改生产代码以外的其他文件，也禁止先写实现后补测试。

### - [x] Step 1.3（最小实现：`TaskSelectionState.swift`）

新建 `Sources/LoveLifeCore/TaskSelectionState.swift`，逐字复制 Interfaces『`TaskSelectionState` 契约』节 Swift 围栏内的完整实现文本（从首行 `import Foundation` 到最后一个 `}`，不含 Markdown 围栏标记本身；该实现已实测通过全部 6 个单元测试）。

### - [x] Step 1.4（运行确认绿与全量回归）

```sh
swift build --target LoveLifeCore
swift test --filter TaskSelectionStateTests
swift test
```

预期绿：`swift build --target LoveLifeCore` exit 0；`swift test --filter TaskSelectionStateTests` exit 0 且 6 个测试全通过（`Test run with 6 tests passed`）；全量 `swift test` exit 0，测试数预期 **68**（62+6，输出形如 `Test run with 68 tests passed`，以实测输出为准记录到本 Step 下方执行记录区）。

---

## Task 2：Core 批量删除基础原子性、去重/空数组/严格缺失回滚（Cycle 2，测试 1/4/5）

**涉及文件**：新建 `Tests/LoveLifeCoreTests/BatchDeletionTests.swift`；修改 `Sources/LoveLifeCore/Store+Deletion.swift`、`Sources/LoveLifeCore/PlannerService+Deletion.swift`（只新增，不改既有 `deleteTask`/`deleteTaskIn` 与既有单行 SQL helper）。本 Cycle 最小实现**故意不解除 goal/parent 引用**，测试 1/4/5 的数据只用无关联普通任务以保证正确切分红绿。

### - [x] Step 2.1（红：新建 `BatchDeletionTests.swift` 骨架 + 测试 1/4/5）

新建 `Tests/LoveLifeCoreTests/BatchDeletionTests.swift`，先写下面**完整文件**（含 `BatchClockBox`、6 个测试函数之一切分骨架与底部 helpers；本 Cycle 已包含测试 1、4、5 三个完整 `@Test` 函数，后续 Cycle 3/4/5 只在类内 `// MARK: 测试插入点` 这一行的**下方**追加各自测试函数，不改动 helpers 与已写测试）：

```swift
import Foundation
import SQLite3
import Testing
@testable import LoveLifeCore

private final class BatchClockBox: @unchecked Sendable {
    var value: Date

    init(_ value: Date) {
        self.value = value
    }

    func advance(by seconds: TimeInterval) {
        value = value.addingTimeInterval(seconds)
    }
}

final class BatchDeletionTests {
    // MARK: 测试插入点（Cycle 3/4/5 在本行下方追加对应 @Test 函数；不改下方 helpers 与已写测试）

    @Test func batchDeleteRemovesAllTargetsAtomicallyAndPersistsAcrossInstances() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let t1 = try await service.add(title: "普通删除甲", notes: "备注甲")
        let t2 = try await service.add(
            title: "排期删除乙", start: "2027-03-01", end: "2027-03-02",
            weekKey: "2027-03-01", monthKey: "2027-03"
        )
        let t3Base = try await service.add(title: "完成删除丙")
        let t3 = try await service.complete(id: t3Base.id)
        let keep = try await service.add(title: "保留任务一")

        var snapshots: [Int64: TaskRecord] = [:]
        for id in [t1.id, t2.id, t3.id] { snapshots[id] = try await service.task(id: id) }
        #expect(t3.revision == t3Base.revision + 1)

        let inputIDs: [Int64] = [t3.id, t1.id, t2.id]
        let deleted = try await service.deleteTasks(ids: inputIDs)
        #expect(deleted.map { $0.id } == inputIDs)
        for item in deleted { #expect(item == snapshots[item.id]) }
        #expect(try await service.status().taskCount == 1)
        #expect(try await service.list().map { $0.id } == [keep.id])
        #expect(Set(try await service.inboxTasks().map { $0.id }) == [keep.id])
        #expect(try await service.dayPlan(date: "2027-03-01").items.isEmpty)
        for id in inputIDs {
            await #expect(throws: PlannerError.notFound) { try await service.task(id: id) }
        }

        let reopened = makeService(directory: directory, clock: clock)
        #expect(try await reopened.status().taskCount == 1)
        #expect(try await reopened.task(id: keep.id) == keep)
        await #expect(throws: PlannerError.notFound) { try await reopened.task(id: t1.id) }

        let single = try await reopened.add(title: "单条对照")
        let batchOne = try await reopened.add(title: "批量一条对照")
        let singleSnapshot = try await reopened.task(id: single.id)
        let batchSnapshot = try await reopened.task(id: batchOne.id)
        #expect(try await reopened.deleteTask(id: single.id) == singleSnapshot)
        #expect(try await reopened.deleteTasks(ids: [batchOne.id]) == [batchSnapshot])
    }

    @Test func batchDeleteDuplicateIDsAreDeduplicatedPreservingFirstOrderAndEmptyReturnsEmpty() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let a = try await service.add(title: "A")
        let b = try await service.add(title: "B")
        let c = try await service.add(title: "C")
        let d = try await service.add(title: "D")
        let countBefore = try await service.status().taskCount
        let eventsBefore = try eventCount(directory: directory)

        let emptyResult = try await service.deleteTasks(ids: [])
        #expect(emptyResult.isEmpty)
        #expect(try await service.status().taskCount == countBefore)
        #expect(try eventCount(directory: directory) == eventsBefore)

        let result = try await service.deleteTasks(ids: [b.id, a.id, b.id, d.id, a.id])
        #expect(result.map { $0.id } == [b.id, a.id, d.id])
        #expect(result.count == 3)
        #expect(try await service.status().taskCount == countBefore - 3)
        #expect(try await service.task(id: c.id).title == "C")
        for id in [b.id, a.id, d.id] {
            await #expect(throws: PlannerError.notFound) { try await service.task(id: id) }
        }
        await #expect(throws: PlannerError.notFound) {
            try await service.deleteTasks(ids: [b.id])
        }
        #expect(try await service.deleteTasks(ids: [Int64]()).isEmpty)
        #expect(try await service.status().taskCount == 1)
    }

    @Test func batchDeleteMissingAnyIDThrowsNotFoundAndRollsBackEntireBatchWithoutSideEffects() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let a = try await service.add(title: "保留甲")
        let b = try await service.add(title: "保留乙")
        let cBase = try await service.add(title: "保留丙完成")
        _ = try await service.complete(id: cBase.id)
        let gone = try await service.add(title: "预先删除项")
        _ = try await service.deleteTask(id: gone.id)

        let beforeA = try await service.task(id: a.id)
        let beforeB = try await service.task(id: b.id)
        let beforeC = try await service.task(id: cBase.id)
        let countBefore = try await service.status().taskCount
        let eventsBefore = try eventCount(directory: directory)

        let cases: [[Int64]] = [
            [a.id, 999_999_999],
            [999_999_999, b.id],
            [a.id, 0],
            [b.id, gone.id],
            [-1],
        ]
        for ids in cases {
            await #expect(throws: PlannerError.notFound) {
                try await service.deleteTasks(ids: ids)
            }
            #expect(try await service.task(id: a.id) == beforeA)
            #expect(try await service.task(id: b.id) == beforeB)
            #expect(try await service.task(id: cBase.id) == beforeC)
            #expect(try await service.status().taskCount == countBefore)
            #expect(try eventCount(directory: directory) == eventsBefore)
        }
    }

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("LoveLife batch deletion \(UUID().uuidString)", isDirectory: true)
    }

    private func makeService(directory: URL, clock: BatchClockBox) -> PlannerService {
        PlannerService(
            environment: ["LOVELIFE_DATA_DIR": directory.path],
            timeZone: TimeZone(identifier: "Asia/Shanghai")!,
            now: { clock.value }
        )
    }

    private func openRawStore(directory: URL) throws -> SQLiteStore {
        try SQLiteStore(url: StoreLocation.databaseURL(environment: ["LOVELIFE_DATA_DIR": directory.path]))
    }

    private func eventCount(directory: URL) throws -> Int {
        let raw = try openRawStore(directory: directory)
        return try raw.integer("SELECT count(*) FROM task_events")
    }

    private func foreignKeyViolationCount(directory: URL) throws -> Int {
        let raw = try openRawStore(directory: directory)
        return try raw.integer("SELECT count(*) FROM pragma_foreign_key_check")
    }

    private func integrityCheckResult(directory: URL) throws -> String {
        let raw = try openRawStore(directory: directory)
        return try raw.withStatement("PRAGMA integrity_check") { statement in
            guard sqlite3_step(statement) == SQLITE_ROW,
                  let text = sqlite3_column_text(statement, 0) else {
                throw PlannerError.storageUnavailable
            }
            return String(cString: text)
        }
    }

    private func posixMode(_ path: String) throws -> Int? {
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        return (attributes[.posixPermissions] as? NSNumber)?.intValue
    }

    private func matchingAutoBackupNames(in directoryPath: String) throws -> [String] {
        let url = URL(fileURLWithPath: directoryPath, isDirectory: true)
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
        let children = try FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: Array(keys), options: []
        )
        var names: [String] = []
        for child in children {
            let name = child.lastPathComponent
            guard name.hasPrefix("LoveLife-AutoDelete-"), name.hasSuffix(".sqlite") else { continue }
            guard let values = try? child.resourceValues(forKeys: keys),
                  values.isRegularFile == true, values.isSymbolicLink != true else { continue }
            names.append(name)
        }
        return names.sorted()
    }
}

```

### - [x] Step 2.2（运行确认红）

```sh
swift test --filter BatchDeletionTests
```

预期红特征：编译失败 exit 1，错误包含 `value of type 'PlannerService' has no member 'deleteTasks'`（因为 `deleteTasks` 尚未实现）。同时确认 `swift test --filter TaskSelectionStateTests` 仍全绿（6 项）。记录真实红输出关键行。

### - [x] Step 2.3（最小实现：基础 SQL helper 与基础 `deleteTasks`/`deleteTasksIn`）

1. 把 `Sources/LoveLifeCore/Store+Deletion.swift` **整体替换**为下面完整文件（保留原 `deleteTaskEvents(taskID:)`/`deleteTaskRow(id:)`，新增 `fetchTaskRows(ids:)`、`deleteTaskEvents(taskIDs:)`、`deleteTaskRows(ids:)` 三个批量 helper 及文件内 `private` 分块/执行辅助；其中 `deleteTaskRows` 已包含「先清本批待删行自身外键列再 DELETE」的正确写法，与最终版一致）。文件内两个私有辅助 `selectBatchTasks` 与 `executeBatchWrite` 均被本步批量 helper 调用：

```swift
// 完整文件内容（已在本阶段仓库外临时包中编译并测试通过）
import Foundation
import SQLite3

extension SQLiteStore {
    internal func deleteTaskEvents(taskID: Int64) throws {
        try withStatement("DELETE FROM task_events WHERE task_id = ?") { statement in
            guard sqlite3_bind_int64(statement, 1, taskID) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func deleteTaskRow(id: Int64) throws {
        try withStatement("DELETE FROM tasks WHERE id = ?") { statement in
            guard sqlite3_bind_int64(statement, 1, id) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE,
                  sqlite3_changes(db) == 1 else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func fetchTaskRows(ids: [Int64]) throws -> [TaskRecord] {
        guard !ids.isEmpty else { return [] }
        var result: [TaskRecord] = []
        for chunk in llBatchChunks(ids) {
            let sql = "SELECT \(SQLiteStore.taskSelectColumns) FROM tasks WHERE id IN (\(llBatchPlaceholders(chunk.count))) ORDER BY id ASC"
            result.append(contentsOf: try selectBatchTasks(sql: sql, chunk: chunk))
        }
        return result
    }

    internal func deleteTaskEvents(taskIDs: [Int64]) throws {
        guard !taskIDs.isEmpty else { return }
        for chunk in llBatchChunks(taskIDs) {
            let sql = "DELETE FROM task_events WHERE task_id IN (\(llBatchPlaceholders(chunk.count)))"
            _ = try executeBatchWrite(sql: sql, chunk: chunk)
        }
    }

    internal func deleteTaskRows(ids: [Int64]) throws {
        guard !ids.isEmpty else { return }
        for chunk in llBatchChunks(ids) {
            let placeholders = llBatchPlaceholders(chunk.count)
            _ = try executeBatchWrite(
                sql: "UPDATE tasks SET week_goal_id = NULL WHERE id IN (\(placeholders))",
                chunk: chunk
            )
            _ = try executeBatchWrite(
                sql: "UPDATE tasks SET parent_task_id = NULL WHERE id IN (\(placeholders))",
                chunk: chunk
            )
        }
        var totalChanges = 0
        for chunk in llBatchChunks(ids) {
            let sql = "DELETE FROM tasks WHERE id IN (\(llBatchPlaceholders(chunk.count)))"
            totalChanges += try executeBatchWrite(sql: sql, chunk: chunk)
        }
        guard totalChanges == ids.count else { throw PlannerError.storageUnavailable }
    }
}

private func llBatchChunks(_ ids: [Int64]) -> [[Int64]] {
    var chunks: [[Int64]] = []
    var start = 0
    while start < ids.count {
        let end = min(start + 500, ids.count)
        chunks.append(Array(ids[start..<end]))
        start = end
    }
    return chunks
}

private func llBatchPlaceholders(_ count: Int) -> String {
    Array(repeating: "?", count: count).joined(separator: ",")
}

private extension SQLiteStore {
    func selectBatchTasks(sql: String, chunk: [Int64]) throws -> [TaskRecord] {
        try withStatement(sql) { statement in
            for (index, id) in chunk.enumerated() {
                guard sqlite3_bind_int64(statement, Int32(index + 1), id) == SQLITE_OK else {
                    throw PlannerError.storageUnavailable
                }
            }
            var rows: [TaskRecord] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW:
                    rows.append(try self.makeTask(from: statement))
                case SQLITE_DONE:
                    return rows
                default:
                    throw PlannerError.storageUnavailable
                }
            }
        }
    }

    func executeBatchWrite(sql: String, chunk: [Int64]) throws -> Int {
        try withStatement(sql) { statement in
            for (index, id) in chunk.enumerated() {
                guard sqlite3_bind_int64(statement, Int32(index + 1), id) == SQLITE_OK else {
                    throw PlannerError.storageUnavailable
                }
            }
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
            return Int(sqlite3_changes(db))
        }
    }
}
```

2. 在 `Sources/LoveLifeCore/PlannerService+Deletion.swift` 的 `extension PlannerService` 闭合 `}` 之前插入下面两个方法（既有 `deleteTask(id:)` 与 `deleteTaskIn(store:calendar:now:id:)` 逐字不动）。这是 **Cycle 2 最小实现**（暂不做 goal/parent 解引用，Cycle 3 才会把 `deleteTasksIn` 替换为完整五步版）：

```swift
@discardableResult
public func deleteTasks(ids: [Int64]) throws -> [TaskRecord] {
    try withStoreTransaction { store, calendar, now in
        try deleteTasksIn(store: store, calendar: calendar, now: now, ids: ids)
    }
}

internal func deleteTasksIn(
    store: SQLiteStore,
    calendar: CivilCalendar,
    now: Int64,
    ids: [Int64]
) throws -> [TaskRecord] {
    var seen = Set<Int64>()
    let uniqueIDs = ids.filter { seen.insert($0).inserted }
    guard !uniqueIDs.isEmpty else { return [] }

    let rows = try store.fetchTaskRows(ids: uniqueIDs)
    let byID = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
    var snapshots: [TaskRecord] = []
    snapshots.reserveCapacity(uniqueIDs.count)
    for id in uniqueIDs {
        guard let row = byID[id] else { throw PlannerError.notFound }
        snapshots.append(row)
    }

    try store.deleteTaskEvents(taskIDs: uniqueIDs)
    try store.deleteTaskRows(ids: uniqueIDs)
    return snapshots
}
```

### - [x] Step 2.4（运行确认绿）

```sh
swift build
swift test --filter BatchDeletionTests
swift test
```

预期绿：`BatchDeletionTests` 3 个测试（测试 1、4、5）全部通过、`Test run with 3 tests passed`（预验证已在临时包实测通过）；全量 `swift test` exit 0，预期 **71** 项（62+6+3，记录实测值）。

---

## Task 3：批量解除 goal/parent 引用、批内互引顺序与非干扰（Cycle 3，测试 2/3/7）

**涉及文件**：修改 `Tests/LoveLifeCoreTests/BatchDeletionTests.swift`（仅追加测试）、`Sources/LoveLifeCore/Store+Deletion.swift`、`Sources/LoveLifeCore/PlannerService+Deletion.swift`。

### - [x] Step 3.1（红：追加测试 2、3、7）

在 `BatchDeletionTests.swift` 的 `final class BatchDeletionTests` 内、紧接 `// MARK: 测试插入点` 行下方插入以下 **3 个**完整 `@Test` 函数（保持现有 helpers 与测试 1/4/5 不变，花括号必须都在类内）：

```swift
    @Test func batchDeleteDetachesSurvivingGoalAndParentLinksWithOrderedEventsAndRevision() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let g1 = try await service.add(title: "目标一")
        let g2 = try await service.add(title: "目标二")
        let xBoth = try await service.add(
            title: "双关联存活行动", start: "2027-03-03",
            weekGoalID: g1.id, parentTaskID: g2.id
        )
        let aGoal = try await service.add(title: "仅目标关联", weekGoalID: g1.id)
        let sSub = try await service.add(title: "仅父子关联", parentTaskID: g2.id)
        let u = try await service.add(title: "无关对照任务")

        let ids = [xBoth.id, aGoal.id, sSub.id, u.id]
        var before: [Int64: TaskRecord] = [:]
        for id in ids { before[id] = try await service.task(id: id) }

        clock.advance(by: 60)
        let deleted = try await service.deleteTasks(ids: [g2.id, g1.id])
        #expect(deleted.map { $0.id } == [g2.id, g1.id])
        #expect(try await service.status().taskCount == 4)

        let nowX = try await service.task(id: xBoth.id)
        let expectedX = try #require(before[xBoth.id])
        #expect(nowX.weekGoalID == nil && nowX.parentTaskID == nil)
        #expect(nowX.revision == expectedX.revision + 2)
        #expect(nowX.status == expectedX.status && nowX.position == expectedX.position)
        #expect(nowX.scheduledStart == expectedX.scheduledStart)
        let tailX = Array(try await service.history(taskID: xBoth.id).suffix(2))
        #expect(tailX.map { $0.kind } == ["goal_changed", "parent_changed"])
        #expect(tailX[0].oldValue == String(g1.id) && tailX[0].newValue == nil)
        #expect(tailX[1].oldValue == String(g2.id) && tailX[1].newValue == nil)
        #expect(tailX.allSatisfy {
            Int64($0.occurredAt.timeIntervalSince1970) == Int64(clock.value.timeIntervalSince1970)
        })

        let nowGoalOnly = try await service.task(id: aGoal.id)
        #expect(nowGoalOnly.weekGoalID == nil && nowGoalOnly.parentTaskID == nil)
        #expect(nowGoalOnly.revision == before[aGoal.id]!.revision + 1)
        #expect(try await service.history(taskID: aGoal.id).last?.kind == "goal_changed")
        #expect(try await service.history(taskID: aGoal.id).last?.oldValue == String(g1.id))

        let nowSubOnly = try await service.task(id: sSub.id)
        #expect(nowSubOnly.parentTaskID == nil)
        #expect(nowSubOnly.revision == before[sSub.id]!.revision + 1)
        #expect(try await service.history(taskID: sSub.id).last?.kind == "parent_changed")
        #expect(try await service.history(taskID: sSub.id).last?.oldValue == String(g2.id))

        #expect(try await service.task(id: u.id) == before[u.id])

        let aSingle = try await service.add(title: "单删对照行动", weekGoalID: u.id)
        let aSingleBefore = try await service.task(id: aSingle.id)
        _ = try await service.deleteTask(id: u.id)
        let aSingleAfter = try await service.task(id: aSingle.id)
        #expect(aSingleAfter.weekGoalID == nil && aSingleAfter.revision == aSingleBefore.revision + 1)
        #expect(try await service.history(taskID: aSingle.id).last?.kind == "goal_changed")
        #expect(try await service.history(taskID: aSingle.id).last?.oldValue == String(u.id))
    }

    @Test func batchDeleteWithinBatchParentAndGoalLinksDoesNotLeaveDanglingOrTouchDeletedRows() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let g1 = try await service.add(title: "待删目标G1")
        let p1 = try await service.add(title: "待删父P1")
        let pChild = try await service.add(title: "批内子任务PChild", weekGoalID: g1.id, parentTaskID: p1.id)

        let extSub = try await service.add(title: "外部子任务", parentTaskID: p1.id)
        let extAct = try await service.add(title: "外部行动", weekGoalID: g1.id)
        let extBoth = try await service.add(title: "外部双关联", weekGoalID: g1.id, parentTaskID: p1.id)

        let keepGoal = try await service.add(title: "保留目标K")
        let keepSub = try await service.add(title: "保留目标关联K", weekGoalID: keepGoal.id)

        let beforeExtSub = try await service.task(id: extSub.id)
        let beforeExtAct = try await service.task(id: extAct.id)
        let beforeExtBoth = try await service.task(id: extBoth.id)
        let beforeKeepSub = try await service.task(id: keepSub.id)
        let hSubBefore = try await service.history(taskID: extSub.id).count
        let hActBefore = try await service.history(taskID: extAct.id).count
        let hBothBefore = try await service.history(taskID: extBoth.id).count
        let hKeepBefore = try await service.history(taskID: keepSub.id).count

        clock.advance(by: 120)
        let nowSeconds = Int64(clock.value.timeIntervalSince1970)
        let deletedIDs = [g1.id, p1.id, pChild.id]
        let deleted = try await service.deleteTasks(ids: deletedIDs)
        #expect(deleted.map { $0.id } == deletedIDs)
        #expect(try await service.status().taskCount == 5)
        for id in deletedIDs {
            await #expect(throws: PlannerError.notFound) { try await service.task(id: id) }
        }

        let nowExtBoth = try await service.task(id: extBoth.id)
        #expect(nowExtBoth.weekGoalID == nil && nowExtBoth.parentTaskID == nil)
        #expect(nowExtBoth.revision == beforeExtBoth.revision + 2)
        #expect(beforeExtSub.parentTaskID == p1.id && beforeExtAct.weekGoalID == g1.id)

        #expect(try await service.task(id: extSub.id).parentTaskID == nil)
        #expect(try await service.task(id: extSub.id).revision == beforeExtSub.revision + 1)
        #expect(try await service.task(id: extAct.id).weekGoalID == nil)
        #expect(try await service.task(id: extAct.id).revision == beforeExtAct.revision + 1)
        #expect(try await service.task(id: keepSub.id) == beforeKeepSub)

        #expect(try await service.history(taskID: extSub.id).count == hSubBefore + 1)
        #expect(try await service.history(taskID: extAct.id).count == hActBefore + 1)
        #expect(try await service.history(taskID: extBoth.id).count == hBothBefore + 2)
        #expect(try await service.history(taskID: keepSub.id).count == hKeepBefore)
        let tail = Array(try await service.history(taskID: extBoth.id).suffix(2))
        #expect(tail.map { $0.kind } == ["goal_changed", "parent_changed"])
        #expect(tail[0].oldValue == String(g1.id) && tail[1].oldValue == String(p1.id))

        // 本事务存活关联行净新增事件精确为 2 条 goal_changed + 2 条 parent_changed，且被删行事件全部清除。
        do {
            let raw = try openRawStore(directory: directory)
            #expect(try raw.integer(
                "SELECT count(*) FROM task_events WHERE occurred_at = \(nowSeconds) AND kind = 'goal_changed'"
            ) == 2)
            #expect(try raw.integer(
                "SELECT count(*) FROM task_events WHERE occurred_at = \(nowSeconds) AND kind = 'parent_changed'"
            ) == 2)
        }
        #expect(try foreignKeyViolationCount(directory: directory) == 0)
    }

    @Test func batchDeleteKeepsCollectionsPeriodRecordsNumbersPositionsAndSchemaVersion() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let folder = try await service.createCollection(kind: .folder, name: "目录F")
        let listL = try await service.createCollection(kind: .list, name: "清单L", parentID: folder.id)
        let l1 = try await service.add(
            title: "清单内待删1", listID: listL.id,
            start: "2027-04-05", weekKey: "2027-04-05", monthKey: "2027-04"
        )
        let l2 = try await service.add(
            title: "清单内保留2", listID: listL.id,
            start: "2027-04-06", weekKey: "2027-04-06", monthKey: "2027-04"
        )
        let l3 = try await service.add(title: "清单内待删3", listID: listL.id)
        let act = try await service.add(
            title: "关联存活行动", listID: listL.id, start: "2027-04-05", weekGoalID: l1.id
        )

        let reviewBefore = try await service.setReview(type: .week, key: "2027-04-05", text: "保留的周复盘")
        let monthReviewBefore = try await service.setReview(type: .month, key: "2027-04", text: "保留的月复盘")
        _ = try await service.setNumber(type: .week, key: "2027-04-05", field: "阅读时长", value: 3.5)
        _ = try await service.setNumber(type: .week, key: "2027-04-05", field: "零值", value: 0)
        let numbersBefore = try await service.periodNumbers(type: .week, key: "2027-04-05")
        let numbersMonthBefore = try await service.periodNumbers(type: .month, key: "2027-04")
        let l2Before = try await service.task(id: l2.id)
        let actBefore = try await service.task(id: act.id)
        let collectionsBefore = try await service.listCollections(includeArchived: true)
        let statusBefore = try await service.status()

        let deleted = try await service.deleteTasks(ids: [l3.id, l1.id])
        #expect(deleted.map { $0.id } == [l3.id, l1.id])

        #expect(try await service.listCollections(includeArchived: true) == collectionsBefore)
        #expect(try await service.task(id: l2.id) == l2Before)
        let nowAct = try await service.task(id: act.id)
        #expect(nowAct.weekGoalID == nil && nowAct.revision == actBefore.revision + 1)
        #expect(nowAct.listID == listL.id && nowAct.position == actBefore.position && nowAct.status == actBefore.status)
        #expect(Set(try await service.listTasks(listID: listL.id).map { $0.id }) == [l2.id, act.id])
        #expect(Set(try await service.dayPlan(date: "2027-04-05").items.map { $0.id }) == [act.id])
        #expect(try await service.periodRecord(type: .week, key: "2027-04-05") == reviewBefore)
        #expect(try await service.periodRecord(type: .month, key: "2027-04") == monthReviewBefore)
        #expect(try await service.periodNumbers(type: .week, key: "2027-04-05") == numbersBefore)
        #expect(try await service.periodNumbers(type: .month, key: "2027-04") == numbersMonthBefore)
        #expect(try await service.status().schemaVersion == 2)
        #expect(try await service.status().taskCount == statusBefore.taskCount - 2)

        do {
            let raw = try openRawStore(directory: directory)
            #expect(try raw.integer("PRAGMA user_version") == 2)
            #expect(try raw.integer(
                "SELECT count(*) FROM sqlite_master WHERE type = 'table' AND name IN ('tasks','task_events','collections','period_records','period_numbers')"
            ) == 5)
        }

        let fresh = try await service.add(title: "新建不复用旧ID")
        #expect(fresh.id > max(l1.id, l3.id))
    }
```

### - [x] Step 3.2（运行确认红：RESTRICT 外键失败）

```sh
swift test --filter BatchDeletionTests
```

预期红特征：编译通过但运行期测试失败，exit 1；此时 `BatchDeletionTests` 共 6 个测试，其中测试 1/4/5 继续通过，测试 **2、3、7 恰好 3 项失败**，每项错误信息均为 `Caught error: storageUnavailable`（因为 Cycle 2 最小实现未解除 `week_goal_id`/`parent_task_id` 外键引用，删除行触发 `ON DELETE RESTRICT` 被存储层映射为 `PlannerError.storageUnavailable`）。本特征已在 `/tmp` 预验证中逐字实测吻合（预验证同轮另含 6 个多选测试合计 12 项，输出 `with 3 issues`，本步单跑 `BatchDeletionTests` 应为 6 项测试 3 项失败）。记录真实输出；若失败的不是这 3 个或错误码不是 `storageUnavailable`，先定位实现/测试是否抄写偏差再往下走。

### - [x] Step 3.3（最小实现：补 4 个引用 SQL helper 与完整五步 `deleteTasksIn`）

1. 把 `Sources/LoveLifeCore/Store+Deletion.swift` **整体替换**为 Interfaces 中的 **`Store+Deletion.swift` 完整最终文件代码块** 全文（内容就是下面这份完整代码，与最终 `Store+Deletion.swift` 逐字一致，新增 `fetchTasksWithWeekGoalIDs`、`fetchTasksWithParentIDs`、`clearWeekGoalLinks`、`clearParentLinks` 共 4 个引用 helper）：

```swift
// 完整文件内容（已在本阶段仓库外临时包中编译并测试通过）
import Foundation
import SQLite3

extension SQLiteStore {
    internal func deleteTaskEvents(taskID: Int64) throws {
        try withStatement("DELETE FROM task_events WHERE task_id = ?") { statement in
            guard sqlite3_bind_int64(statement, 1, taskID) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func deleteTaskRow(id: Int64) throws {
        try withStatement("DELETE FROM tasks WHERE id = ?") { statement in
            guard sqlite3_bind_int64(statement, 1, id) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE,
                  sqlite3_changes(db) == 1 else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func fetchTaskRows(ids: [Int64]) throws -> [TaskRecord] {
        guard !ids.isEmpty else { return [] }
        var result: [TaskRecord] = []
        for chunk in llBatchChunks(ids) {
            let sql = "SELECT \(SQLiteStore.taskSelectColumns) FROM tasks WHERE id IN (\(llBatchPlaceholders(chunk.count))) ORDER BY id ASC"
            result.append(contentsOf: try selectBatchTasks(sql: sql, chunk: chunk))
        }
        return result
    }

    internal func deleteTaskEvents(taskIDs: [Int64]) throws {
        guard !taskIDs.isEmpty else { return }
        for chunk in llBatchChunks(taskIDs) {
            let sql = "DELETE FROM task_events WHERE task_id IN (\(llBatchPlaceholders(chunk.count)))"
            _ = try executeBatchWrite(sql: sql, chunk: chunk)
        }
    }

    internal func deleteTaskRows(ids: [Int64]) throws {
        guard !ids.isEmpty else { return }
        for chunk in llBatchChunks(ids) {
            let placeholders = llBatchPlaceholders(chunk.count)
            _ = try executeBatchWrite(
                sql: "UPDATE tasks SET week_goal_id = NULL WHERE id IN (\(placeholders))",
                chunk: chunk
            )
            _ = try executeBatchWrite(
                sql: "UPDATE tasks SET parent_task_id = NULL WHERE id IN (\(placeholders))",
                chunk: chunk
            )
        }
        var totalChanges = 0
        for chunk in llBatchChunks(ids) {
            let sql = "DELETE FROM tasks WHERE id IN (\(llBatchPlaceholders(chunk.count)))"
            totalChanges += try executeBatchWrite(sql: sql, chunk: chunk)
        }
        guard totalChanges == ids.count else { throw PlannerError.storageUnavailable }
    }

    internal func fetchTasksWithWeekGoalIDs(_ goalIDs: [Int64]) throws -> [TaskRecord] {
        guard !goalIDs.isEmpty else { return [] }
        var result: [TaskRecord] = []
        for chunk in llBatchChunks(goalIDs) {
            let sql = "SELECT \(SQLiteStore.taskSelectColumns) FROM tasks WHERE week_goal_id IN (\(llBatchPlaceholders(chunk.count))) ORDER BY id ASC"
            result.append(contentsOf: try selectBatchTasks(sql: sql, chunk: chunk))
        }
        return result
    }

    internal func fetchTasksWithParentIDs(_ parentIDs: [Int64]) throws -> [TaskRecord] {
        guard !parentIDs.isEmpty else { return [] }
        var result: [TaskRecord] = []
        for chunk in llBatchChunks(parentIDs) {
            let sql = "SELECT \(SQLiteStore.taskSelectColumns) FROM tasks WHERE parent_task_id IN (\(llBatchPlaceholders(chunk.count))) ORDER BY id ASC"
            result.append(contentsOf: try selectBatchTasks(sql: sql, chunk: chunk))
        }
        return result
    }

    internal func clearWeekGoalLinks(taskIDs: [Int64]) throws {
        guard !taskIDs.isEmpty else { return }
        for chunk in llBatchChunks(taskIDs) {
            let sql = "UPDATE tasks SET week_goal_id = NULL, revision = revision + 1 WHERE id IN (\(llBatchPlaceholders(chunk.count)))"
            _ = try executeBatchWrite(sql: sql, chunk: chunk)
        }
    }

    internal func clearParentLinks(taskIDs: [Int64]) throws {
        guard !taskIDs.isEmpty else { return }
        for chunk in llBatchChunks(taskIDs) {
            let sql = "UPDATE tasks SET parent_task_id = NULL, revision = revision + 1 WHERE id IN (\(llBatchPlaceholders(chunk.count)))"
            _ = try executeBatchWrite(sql: sql, chunk: chunk)
        }
    }
}

private func llBatchChunks(_ ids: [Int64]) -> [[Int64]] {
    var chunks: [[Int64]] = []
    var start = 0
    while start < ids.count {
        let end = min(start + 500, ids.count)
        chunks.append(Array(ids[start..<end]))
        start = end
    }
    return chunks
}

private func llBatchPlaceholders(_ count: Int) -> String {
    Array(repeating: "?", count: count).joined(separator: ",")
}

private extension SQLiteStore {
    func selectBatchTasks(sql: String, chunk: [Int64]) throws -> [TaskRecord] {
        try withStatement(sql) { statement in
            for (index, id) in chunk.enumerated() {
                guard sqlite3_bind_int64(statement, Int32(index + 1), id) == SQLITE_OK else {
                    throw PlannerError.storageUnavailable
                }
            }
            var rows: [TaskRecord] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW:
                    rows.append(try self.makeTask(from: statement))
                case SQLITE_DONE:
                    return rows
                default:
                    throw PlannerError.storageUnavailable
                }
            }
        }
    }

    func executeBatchWrite(sql: String, chunk: [Int64]) throws -> Int {
        try withStatement(sql) { statement in
            for (index, id) in chunk.enumerated() {
                guard sqlite3_bind_int64(statement, Int32(index + 1), id) == SQLITE_OK else {
                    throw PlannerError.storageUnavailable
                }
            }
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
            return Int(sqlite3_changes(db))
        }
    }
}
```

2. 在 `Sources/LoveLifeCore/PlannerService+Deletion.swift` 中，把 Cycle 2 插入的 `deleteTasks` 与 `deleteTasksIn` 两个函数整体替换为下面完整五步版（`deleteTasks` 不变，`deleteTasksIn` 更新为五步版）——即 Interfaces 中的**完整五步版**（保持 `public func deleteTasks(ids:)`、`internal func deleteTasksIn(...)` 签名与下面代码完全一致；既有 `deleteTask(id:)`/`deleteTaskIn` 仍不动）：

```swift
// Sources/LoveLifeCore/PlannerService+Deletion.swift
@discardableResult
public func deleteTasks(ids: [Int64]) throws -> [TaskRecord] {
    try withStoreTransaction { store, calendar, now in
        try deleteTasksIn(store: store, calendar: calendar, now: now, ids: ids)
    }
}

internal func deleteTasksIn(
    store: SQLiteStore,
    calendar: CivilCalendar,
    now: Int64,
    ids: [Int64]
) throws -> [TaskRecord] {
    var seen = Set<Int64>()
    let uniqueIDs = ids.filter { seen.insert($0).inserted }
    guard !uniqueIDs.isEmpty else { return [] }

    let rows = try store.fetchTaskRows(ids: uniqueIDs)
    let byID = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
    var snapshots: [TaskRecord] = []
    snapshots.reserveCapacity(uniqueIDs.count)
    for id in uniqueIDs {
        guard let row = byID[id] else { throw PlannerError.notFound }
        snapshots.append(row)
    }

    let deletingSet = Set(uniqueIDs)
    let goalActions = try store.fetchTasksWithWeekGoalIDs(uniqueIDs)
        .filter { !deletingSet.contains($0.id) }
        .sorted { $0.id < $1.id }
    if !goalActions.isEmpty {
        try store.clearWeekGoalLinks(taskIDs: goalActions.map(\.id))
        for action in goalActions {
            try store.insertEvent(
                taskID: action.id, occurredAt: now, kind: "goal_changed",
                oldValue: action.weekGoalID.map(String.init), newValue: nil
            )
        }
    }

    let subtasks = try store.fetchTasksWithParentIDs(uniqueIDs)
        .filter { !deletingSet.contains($0.id) }
        .sorted { $0.id < $1.id }
    if !subtasks.isEmpty {
        try store.clearParentLinks(taskIDs: subtasks.map(\.id))
        for subtask in subtasks {
            try store.insertEvent(
                taskID: subtask.id, occurredAt: now, kind: "parent_changed",
                oldValue: subtask.parentTaskID.map(String.init), newValue: nil
            )
        }
    }

    try store.deleteTaskEvents(taskIDs: uniqueIDs)
    try store.deleteTaskRows(ids: uniqueIDs)
    return snapshots
}
```

实现要点核对（不得偏离）：
- 去重 `uniqueIDs` 保序、空返回 `[]`；第 1 步 `fetchTaskRows` 后用 `byID` 字典按 `uniqueIDs` 顺序组装 `snapshots`，**写任何数据前**缺任一 ID 就 `throw PlannerError.notFound`（严格全删或全不删）。
- `goalActions`/`subtasks` 先用 `.filter { !deletingSet.contains($0.id) }` 排除同在删除集合中的行，再按 `id` 升序排序；先批量 `clearWeekGoalLinks`/`clearParentLinks`（`UPDATE ... IN` 一次 `revision = revision + 1`），再按升序逐行 `insertEvent`（`goal_changed` 全部在前、`parent_changed` 在后；同一存活行两者都有时 `revision` 恰 `+2`、末尾事件依次 `goal_changed`→`parent_changed`，`oldValue` 取该行各自的 `weekGoalID`/`parentTaskID` 字符串而非统一某一个被删 ID，`newValue` 为 `nil`，`occurredAt` 全事务同一 `now`）。
- `deleteTaskRows` 内部先清本批待删行自身外键再 `DELETE`，消除批内父子互指在 `ON DELETE RESTRICT` 逐行即时检查下的顺序敏感（设计文档 §7.2 与 `Store+Deletion` SQL 与绑定规则表 已详述）。

### - [x] Step 3.4（运行确认绿与非破坏检查）

```sh
swift build
swift test --filter BatchDeletionTests
swift test
swift build --product lovelife
sh Scripts/check.d/85-task-delete.sh "$(swift build --show-bin-path)/lovelife"
```

预期绿：`BatchDeletionTests` 当前 6 项全通过；全量 `swift test` exit 0 预期 **74** 项（以实测为准）；`85` **此时尚未修改**，单跑应 **exit 0 全绿**（证明 Core 批量新增没有破坏 #20 单条删除与 CLI 单 ID 契约）。注意此时不要跑 `Scripts/check.sh` 全量之外的不必要命令——若跑 `Scripts/check.sh` 也应全绿（因为 CLI 还没改、`85` 还没改）。

---

## Task 4：故障注入整批回滚与 300/600 规模性能完整性（Cycle 4，测试 6、8）

**涉及文件**：仅修改 `Tests/LoveLifeCoreTests/BatchDeletionTests.swift`（追加测试 6、8）；除非测试暴露真实实现缺陷，本 Cycle 不需要改生产代码（若需改实现须最小且保持 TDD）。

### - [x] Step 4.1（追加测试 6、8）

在 `BatchDeletionTests.swift` 类内 `// MARK: 测试插入点` 行下方插入以下 **2 个**完整 `@Test` 函数：

```swift
    @Test func batchDeleteFailureRollsBackUnlinkEventsRevisionsAndTasks() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let g = try await service.add(title: "回滚目标G")
        let p = try await service.add(title: "回滚父P")
        let x = try await service.add(title: "双关联X", weekGoalID: g.id, parentTaskID: p.id)
        let y = try await service.add(title: "仅目标Y", weekGoalID: g.id)
        let keep = try await service.add(title: "无关K")

        let tracked = [g.id, p.id, x.id, y.id, keep.id]
        var snapshots: [Int64: TaskRecord] = [:]
        var historyCounts: [Int64: Int] = [:]
        for id in tracked {
            snapshots[id] = try await service.task(id: id)
            historyCounts[id] = try await service.history(taskID: id).count
        }
        let countBefore = try await service.status().taskCount
        let eventsBefore = try eventCount(directory: directory)

        clock.advance(by: 300)
        let triggers = [
            (name: "fail_del_p", sql: "CREATE TRIGGER fail_del_p BEFORE DELETE ON tasks WHEN OLD.id = \(p.id) BEGIN SELECT RAISE(ABORT, 'injected delete failure'); END;"),
            (name: "fail_goal_unlink", sql: "CREATE TRIGGER fail_goal_unlink BEFORE UPDATE OF week_goal_id ON tasks WHEN NEW.week_goal_id IS NULL BEGIN SELECT RAISE(ABORT, 'injected goal unlink failure'); END;"),
            (name: "fail_parent_unlink", sql: "CREATE TRIGGER fail_parent_unlink BEFORE UPDATE OF parent_task_id ON tasks WHEN NEW.parent_task_id IS NULL BEGIN SELECT RAISE(ABORT, 'injected parent unlink failure'); END;"),
        ]
        for trigger in triggers {
            do {
                let raw = try openRawStore(directory: directory)
                try raw.execute(trigger.sql)
            }
            await #expect(throws: PlannerError.storageUnavailable) {
                try await service.deleteTasks(ids: [g.id, p.id])
            }
            for id in tracked {
                #expect(try await service.task(id: id) == snapshots[id])
                #expect(try await service.history(taskID: id).count == historyCounts[id])
            }
            #expect(try await service.status().taskCount == countBefore)
            #expect(try eventCount(directory: directory) == eventsBefore)
            #expect(try foreignKeyViolationCount(directory: directory) == 0)
            do {
                let raw = try openRawStore(directory: directory)
                try raw.execute("DROP TRIGGER \(trigger.name)")
            }
        }

        _ = try await service.deleteTasks(ids: [g.id, p.id])
        #expect(try await service.status().taskCount == countBefore - 2)
        #expect(try await service.task(id: x.id).weekGoalID == nil)
        #expect(try await service.task(id: x.id).parentTaskID == nil)
    }

    @Test func batchDeleteLargeBatchPerformanceAndSQLiteIntegrity() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        var targetIDs: [Int64] = []
        var survivorIDs: [Int64] = []
        let baseSeconds = Int64(clock.value.timeIntervalSince1970)
        do {
            let raw = try openRawStore(directory: directory)
            for i in 0..<300 {
                targetIDs.append(try raw.insert(title: "压测目标 \(i)", at: baseSeconds).id)
            }
            for i in 0..<200 {
                let action = try raw.insert(title: "压测关联行动 \(i)", at: baseSeconds).id
                survivorIDs.append(action)
                try raw.execute("UPDATE tasks SET week_goal_id = \(targetIDs[i]) WHERE id = \(action)")
                if i < 100 {
                    try raw.execute("UPDATE tasks SET parent_task_id = \(targetIDs[i]) WHERE id = \(action)")
                }
            }
        }

        let t0 = Date()
        let deleted = try await service.deleteTasks(ids: targetIDs)
        let elapsed = Date().timeIntervalSince(t0)
        print("LL23_PERF batch300_ms=\(Int(elapsed * 1000))")
        #expect(deleted.count == 300 && deleted.map { $0.id } == targetIDs)
        #expect(elapsed < 3.0, "300 条批量删除耗时 \(elapsed) 秒超过上限")
        #expect(try await service.status().taskCount == 200)
        #expect(Set(try await service.list().map { $0.id }) == Set(survivorIDs))
        #expect(try await service.task(id: survivorIDs[0]).revision > 1)
        #expect(try await service.task(id: survivorIDs[0]).weekGoalID == nil)
        #expect(try await service.task(id: survivorIDs[0]).parentTaskID == nil)
        #expect(try await service.task(id: survivorIDs[150]).weekGoalID == nil)
        #expect(try foreignKeyViolationCount(directory: directory) == 0)
        #expect(try integrityCheckResult(directory: directory) == "ok")

        // 超过单块 500 参数上限的 600 条跨分块正确性核对：
        var ids600: [Int64] = []
        do {
            let raw = try openRawStore(directory: directory)
            for i in 0..<600 {
                ids600.append(try raw.insert(title: "跨块目标 \(i)", at: baseSeconds + 10).id)
            }
        }
        #expect(try await service.status().taskCount == 800)
        let eventsBeforeSecondBatch = try eventCount(directory: directory)
        let reversedIDs = Array(ids600.reversed())
        let deletedSecond = try await service.deleteTasks(ids: reversedIDs)
        #expect(deletedSecond.count == 600)
        #expect(deletedSecond.map { $0.id } == reversedIDs)
        #expect(try await service.status().taskCount == 200)
        // 新增的 600 个任务自带 600 条 created 事件，删除后事件总数应回到第二批之前的值。
        #expect(try eventCount(directory: directory) == eventsBeforeSecondBatch - 600)
        #expect(try foreignKeyViolationCount(directory: directory) == 0)
        #expect(try integrityCheckResult(directory: directory) == "ok")
    }
```

### - [x] Step 4.2（运行并如实记录首跑结果——保护性测试不编造红）

```sh
swift test --filter BatchDeletionTests
```

说明与纪律：测试 6 注入三类触发器（`BEFORE DELETE ON tasks`、`BEFORE UPDATE OF week_goal_id` 在解引用第一步失败、`BEFORE UPDATE OF parent_task_id` 在目标解引用与 `goal_changed` 事件已写入事务之后失败），验证三种失败点都整批回滚到调用前状态并在撤掉触发器后正对照成功；测试 8 验证 300 规模性能 `< 3.0` 秒（本阶段预验证实测约 **9–15ms** 量级）与 600 跨 500 分块、外键/完整性/事件精确清理。这两个测试保护的是完整实现已经建立的不变量，**首跑即绿是合理且预期的结果**；若首跑全绿，直接记录「保护性测试首跑通过（附真实输出）」，**严禁**把代码改坏去伪造一次失败。若意外失败，先分析是测试环境/抄写问题还是实现 bug，若是实现 bug 则最小修正实现后重跑至绿。

再单独跑一次性能测试以便在日志里看到 日志前缀 LL23_PERF 实测毫秒数（Swift Testing 会在测试输出中打印该行，本阶段预验证日志第 33 行实测为 `LL23_PERF batch300_ms=15`）：

```sh
swift test --filter batchDeleteLargeBatchPerformanceAndSQLiteIntegrity
```

### - [x] Step 4.3（确认绿与全量回归）

```sh
swift test --filter BatchDeletionTests
swift test
```

预期绿：`BatchDeletionTests` 此时 8 个测试全绿；全量 `swift test` exit 0，预期 **76** 项（62+6+8，以实测为准记录）。

---

## Task 5：删除前自动安全备份、保留策略与恢复兼容（Cycle 5，测试 9、10）

**涉及文件**：修改 `Tests/LoveLifeCoreTests/BatchDeletionTests.swift`（追加测试 9、10）；修改 `Sources/LoveLifeCore/PlannerService+Backup.swift`（提取 `writeBackup` 与文件名前缀参数、补 `removeEmptySidecars`，公开 `makeBackup` 委托且文件名前缀仍为 `LoveLife-`）；修改 `Sources/LoveLifeCore/PlannerService+Deletion.swift`（追加 `makeDeleteSafetyBackup`）。

### - [x] Step 5.1（红：追加测试 9、10）

在 `BatchDeletionTests.swift` 类内 `// MARK: 测试插入点` 行下方插入以下 **2 个**完整 `@Test` 函数：

```swift
    @Test func deleteSafetyBackupDefaultsAndRetentionKeepLatest20OnlyMatchingPrefix() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)
        _ = try await service.add(title: "备份样本任务")
        let fileManager = FileManager.default

        let defaultInfo = try await service.makeDeleteSafetyBackup()
        let expectedDefaultDir = directory
            .appendingPathComponent("Backups", isDirectory: true)
            .appendingPathComponent("AutoDelete", isDirectory: true)
            .path
        #expect(defaultInfo.path.hasPrefix(expectedDefaultDir + "/"))
        #expect(defaultInfo.fileName.hasPrefix("LoveLife-AutoDelete-"))
        #expect(defaultInfo.fileName.hasSuffix(".sqlite"))
        #expect(try posixMode(expectedDefaultDir) == 0o700)
        #expect(try posixMode(defaultInfo.path) == 0o600)

        await #expect(throws: PlannerError.invalidDirectory) {
            try await service.makeDeleteSafetyBackup(toDirectory: "relative/auto", keepLast: 20)
        }
        await #expect(throws: PlannerError.invalidDirectory) {
            try await service.makeDeleteSafetyBackup(toDirectory: "/tmp/bad\0dir", keepLast: 20)
        }

        let customDir = directory.appendingPathComponent("custom-auto", isDirectory: true).path
        var originalURLs: [URL] = []
        for _ in 0..<23 {
            let info = try await service.makeDeleteSafetyBackup(toDirectory: customDir, keepLast: 100)
            originalURLs.append(URL(fileURLWithPath: info.path))
        }
        #expect(Set(originalURLs.map(\.path)).count == 23)
        for (index, url) in originalURLs.enumerated() {
            try fileManager.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 1_700_000_000 + Double(index))],
                ofItemAtPath: url.path
            )
        }

        let decoyOldURL = URL(fileURLWithPath: customDir).appendingPathComponent("LoveLife-AutoDelete-20000101-000000.sqlite")
        try Data("decoy".utf8).write(to: decoyOldURL)
        try fileManager.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_600_000_000)], ofItemAtPath: decoyOldURL.path
        )
        let manualBackupURL = URL(fileURLWithPath: customDir).appendingPathComponent("LoveLife-20200101-000000.sqlite")
        try Data("manual".utf8).write(to: manualBackupURL)
        let textURL = URL(fileURLWithPath: customDir).appendingPathComponent("notes.txt")
        try Data("notes".utf8).write(to: textURL)

        let fakeDirURL = URL(fileURLWithPath: customDir)
            .appendingPathComponent("LoveLife-AutoDelete-19990101-000000.sqlite", isDirectory: true)
        try fileManager.createDirectory(at: fakeDirURL, withIntermediateDirectories: false)
        try Data("inside".utf8).write(to: fakeDirURL.appendingPathComponent("keep.txt"))

        let sentinelURL = directory.appendingPathComponent("sentinel-outside.sqlite")
        try Data("sentinel-payload".utf8).write(to: sentinelURL)
        let symlinkURL = URL(fileURLWithPath: customDir)
            .appendingPathComponent("LoveLife-AutoDelete-19990102-000000.sqlite")
        try fileManager.createSymbolicLink(atPath: symlinkURL.path, withDestinationPath: sentinelURL.path)

        #expect(try matchingAutoBackupNames(in: customDir).count == 24)

        let triggerInfo = try await service.makeDeleteSafetyBackup(toDirectory: customDir, keepLast: 20)
        let remaining = try matchingAutoBackupNames(in: customDir)
        #expect(remaining.count == 20)
        let expectedKept = Set(
            [triggerInfo.fileName] + originalURLs[4...22].map { $0.lastPathComponent }
        )
        #expect(Set(remaining) == expectedKept)
        for old in originalURLs[0...3] { #expect(!fileManager.fileExists(atPath: old.path)) }
        #expect(!fileManager.fileExists(atPath: decoyOldURL.path))

        #expect(fileManager.fileExists(atPath: manualBackupURL.path))
        #expect(fileManager.fileExists(atPath: textURL.path))
        #expect(fileManager.fileExists(atPath: fakeDirURL.appendingPathComponent("keep.txt").path))
        #expect(try fileManager.destinationOfSymbolicLink(atPath: symlinkURL.path) == sentinelURL.path)
        #expect(String(decoding: try Data(contentsOf: sentinelURL), as: UTF8.self) == "sentinel-payload")

        // keepLast 传 0 时也至少保留刚生成的 1 份，且只保留最新 1 份：
        let keepOneInfo = try await service.makeDeleteSafetyBackup(toDirectory: customDir, keepLast: 0)
        let finalNames = try matchingAutoBackupNames(in: customDir)
        #expect(finalNames == [keepOneInfo.fileName])
        #expect(fileManager.fileExists(atPath: manualBackupURL.path))
        #expect(try fileManager.destinationOfSymbolicLink(atPath: symlinkURL.path) == sentinelURL.path)
    }

    @Test func deleteSafetyBackupIsValidForRestoreAndRecoversDeletedTasksAndHasNoNonEmptyWAL() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)
        let fileManager = FileManager.default

        let g = try await service.add(title: "自动备份目标G")
        let act = try await service.add(
            title: "自动备份关联行动", start: "2027-05-10", weekGoalID: g.id
        )
        let plain = try await service.add(title: "普通保留项", notes: "备注原样")
        let reviewBefore = try await service.setReview(type: .week, key: "2027-05-10", text: "备份前复盘")
        _ = try await service.setNumber(type: .week, key: "2027-05-10", field: "步数", value: 42)
        let numbersBefore = try await service.periodNumbers(type: .week, key: "2027-05-10")

        let gBefore = try await service.task(id: g.id)
        let actBefore = try await service.task(id: act.id)
        let plainBefore = try await service.task(id: plain.id)
        let statusBefore = try await service.status()

        let info = try await service.makeDeleteSafetyBackup()
        #expect(info.fileName.hasPrefix("LoveLife-AutoDelete-"))
        #expect(info.schemaVersion == 2)
        #expect(info.taskCount == statusBefore.taskCount)
        #expect(try posixMode(info.path) == 0o600)
        let autoDir = URL(fileURLWithPath: info.path).deletingLastPathComponent().path
        #expect(try posixMode(autoDir) == 0o700)
        #expect(!fileManager.fileExists(atPath: info.path + "-wal"))
        #expect(!fileManager.fileExists(atPath: info.path + "-shm"))

        _ = try await service.deleteTasks(ids: [g.id, plain.id])
        _ = try await service.setReview(type: .week, key: "2027-05-10", text: "备份后改动复盘")
        _ = try await service.setNumber(type: .week, key: "2027-05-10", field: "步数", value: 99)
        #expect(try await service.status().taskCount == statusBefore.taskCount - 2)
        await #expect(throws: PlannerError.notFound) { try await service.task(id: g.id) }

        let restored = try await service.restoreBackup(fromFile: info.path)
        #expect(restored.status.schemaVersion == 2)
        #expect(restored.status.taskCount == statusBefore.taskCount)
        #expect(restored.restoredFromFileName == info.fileName)
        #expect(try await service.task(id: g.id) == gBefore)
        #expect(try await service.task(id: plain.id) == plainBefore)
        #expect(try await service.task(id: act.id) == actBefore)
        #expect(try await service.periodRecord(type: .week, key: "2027-05-10") == reviewBefore)
        #expect(try await service.periodNumbers(type: .week, key: "2027-05-10") == numbersBefore)
        #expect(try foreignKeyViolationCount(directory: directory) == 0)
        #expect(try integrityCheckResult(directory: directory) == "ok")
    }
```

### - [x] Step 5.2（运行确认红）

```sh
swift test --filter BatchDeletionTests
```

预期红特征：编译失败 exit 1，编译错误包含 `value of type 'PlannerService' has no member 'makeDeleteSafetyBackup'`。此时已写的测试 1–8 源码未变。记录真实红输出。

### - [x] Step 5.3（最小实现：`writeBackup` 提取与 `makeDeleteSafetyBackup`）

1. 重构 `Sources/LoveLifeCore/PlannerService+Backup.swift`：按 Interfaces「批量删除与自动备份服务层代码块」小节中的**备份重构四个函数代码块**逐字替换/新增 `makeBackup`、`writeBackup`、`reserveBackupFile`、`removeEmptySidecars` 四个函数（把该代码块中四个函数的 Swift 代码直接放进 `extension PlannerService` 内替换原 `makeBackup` 与原 `private func reserveBackupFile`；原 `restoreBackup`、`restoreFromTempCopy`、`removeBackupArtifacts` 与文件顶部 `import Darwin`/`import Foundation`/`import SQLite3` 保留不动）。公开 `makeBackup(toDirectory:)` 文件名仍为 `LoveLife-yyyyMMdd-HHmmss[-N].sqlite`、权限 `0600`、目录 `0700` 与恢复函数行为不变。

2. 在 `Sources/LoveLifeCore/PlannerService+Deletion.swift` 的 `extension PlannerService` 闭合 `}` 前插入下面的 `makeDeleteSafetyBackup` 完整方法（保留文件顶部 `import Foundation`、既有 `deleteTask`/`deleteTaskIn` 以及 Cycle 3 已写入的 `deleteTasks`/`deleteTasksIn` 五步实现——后者从 Interfaces 同一小节的 `deleteTasks`/`deleteTasksIn` 完整五步代码块逐字复制，本 Step 不再重复粘贴）：

```swift
// Sources/LoveLifeCore/PlannerService+Deletion.swift
@discardableResult
public func makeDeleteSafetyBackup(
    toDirectory directory: String? = nil,
    keepLast: Int = 20
) throws -> BackupInfo {
    let directoryPath: String
    if let directory {
        guard directory.hasPrefix("/"), !directory.contains("\0") else {
            throw PlannerError.invalidDirectory
        }
        directoryPath = directory
    } else {
        let base = try databaseURL.get().deletingLastPathComponent()
        directoryPath = base
            .appendingPathComponent("Backups", isDirectory: true)
            .appendingPathComponent("AutoDelete", isDirectory: true)
            .path
    }

    let fileManager = FileManager.default
    let directoryURL = URL(fileURLWithPath: directoryPath, isDirectory: true)
    var isDirectory: ObjCBool = false
    if fileManager.fileExists(atPath: directoryPath, isDirectory: &isDirectory) {
        guard isDirectory.boolValue else { throw PlannerError.storageUnavailable }
    } else {
        do {
            try fileManager.createDirectory(
                at: directoryURL, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } catch {
            throw PlannerError.storageUnavailable
        }
    }
    do {
        try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directoryPath)
    } catch {
        throw PlannerError.storageUnavailable
    }

    let info = try writeBackup(toDirectory: directoryPath, fileNamePrefix: "LoveLife-AutoDelete")

    let prefix = "LoveLife-AutoDelete-"
    let keepCount = max(1, keepLast)
    let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey]
    if let urls = try? fileManager.contentsOfDirectory(
        at: directoryURL, includingPropertiesForKeys: Array(keys), options: []
    ) {
        var candidates: [(url: URL, date: Date)] = []
        for url in urls {
            let name = url.lastPathComponent
            guard name.hasPrefix(prefix), name.hasSuffix(".sqlite") else { continue }
            guard let values = try? url.resourceValues(forKeys: keys),
                  values.isRegularFile == true, values.isSymbolicLink != true else { continue }
            candidates.append((url, values.contentModificationDate ?? .distantPast))
        }
        candidates.sort { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date > rhs.date }
            return lhs.url.lastPathComponent > rhs.url.lastPathComponent
        }
        for old in candidates.dropFirst(keepCount) {
            guard old.url.path != info.path else { continue }
            try? fileManager.removeItem(at: old.url)
            try? fileManager.removeItem(atPath: old.url.path + "-wal")
            try? fileManager.removeItem(atPath: old.url.path + "-shm")
        }
    }
    return info
}
```

核对点：默认目录用 `databaseURL.get().deletingLastPathComponent()` 拼接 `Backups`/`AutoDelete`（不拼数据库绝对路径字面量给用户文案）；目录 `0700`（已存在也强制设 `0700`）、文件 `0600`；前缀严格 `LoveLife-AutoDelete-`（不匹配手动备份 `LoveLife-`）；只清非递归顶层普通文件非符号链接、按 `(contentModificationDate, fileName)` 降序保留 `max(1, keepLast)` 份（清理循环首行 `guard old.url.path != info.path else { continue }` 跳过本次刚生成备份路径）；清理旧文件用 `try?` 尽力而为不影响新备份；`removeEmptySidecars` 确保不残留非空 `-wal` 并清掉 0 字节 `-wal`/`-shm`，与 `restoreBackup`/`validateBackupFile` 完全兼容（恢复为整库回滚语义）。

### - [x] Step 5.4（运行确认绿与备份/保护回归）

```sh
swift build
swift test --filter BatchDeletionTests
swift test
swift build --product lovelife
sh Scripts/check.d/60-protection.sh "$(swift build --show-bin-path)/lovelife"
sh Scripts/check.d/85-task-delete.sh "$(swift build --show-bin-path)/lovelife"
```

预期绿：`BatchDeletionTests` 10 个测试全绿（预验证含此 10 项在内全部 16 个新测试实测一次通过：`Test run with 16 tests passed`）；全量 `swift test` exit 0，预期 **78** 项（记录实测行与测试数）；`60-protection.sh` 与 `85-task-delete.sh` 均 exit 0（验证 `makeBackup` 手动备份文件名前缀与 `restore` 零回归，且此时 `85` 仍未改）。把实测 `swift test` 总数与备份相关实测值记录到本计划执行记录（将在 Task 10 回写 `README.md`/`docs/roadmap.md` 时引用）。


---

## Task 6：CLI `delete <id> [<id>...]` 多 ID 与跨进程脚本（Cycle 6）

**涉及文件**：新建 `Scripts/check.d/90-task-delete-batch.sh`；修改 `Scripts/check.d/85-task-delete.sh`（仅限指定 1 行）；修改 `Sources/LoveLifeCLI/CLI+Tasks.swift`（仅 `case "delete"`）；修改 `Sources/LoveLifeCLI/LoveLifeCLI.swift`（仅 `usage` 的 `delete` 行，版本常量禁改）。

**为什么 `85` 的一行修改放在 Step 6.3（与 CLI 实现同一步）而不是先改完跑红：**
- 基线 `85` 第 78 行是 `expect_err 2 usage delete 1 2`。若在实现 CLI 之前先把它改成 `expect_err 2 not_found delete 999991 999992` 再跑 `85`，旧 CLI 对 2 个位置参数走 `singleID` 返回的是 `usage` 而非 `not_found`，会让 `85` 提前红，混淆「新 `90` 因未实现而红」与「`85` 被提前改坏而红」。
- 若实现 CLI 后不改 `85` 第 78 行，旧断言 `expect_err 2 usage delete 1 2` 在新契约下 `delete 1 2` 已是合法多 ID 语法（库中不存在 1/2 → Core 返回 `not_found`）也会失败。
- 因此精确顺序定为：先写 `90` 确认红（不改 `85`，且此时旧 `85` 仍绿）→ 同一实现步骤内改 CLI 分支、`usage` 行并同步 `85` 第 78 行那一行 → 跑 `90`、`85`、`70` 与 `Scripts/check.sh` 全绿。

### - [x] Step 6.1（红准备：新建完整 `Scripts/check.d/90-task-delete-batch.sh`）

把下面脚本全文原样写入 `Scripts/check.d/90-task-delete-batch.sh` 并执行 `chmod +x Scripts/check.d/90-task-delete-batch.sh`。此步**不修改 `85`**、不改任何 Swift 文件。脚本为 POSIX `sh`（`set -eu` + `set -f` 防通配展开，无数组、无吞失败短路拼接），自检使用独立 `mktemp -d` 与隔离 `LOVELIFE_DATA_DIR` 及 `trap` 清理，覆盖帮助/版本（含 `delete 1 --fields id` 纯参数 `usage` 负例）、单 ID 向后兼容、多 ID JSON 顺序与文本行、重复 ID 去重、`usage` 负例零写入、`not_found` 严格原子回滚（含关联行 revision 与事件总数不变）、批量解除引用事件顺序与 `oldValue`、非干扰与完整性、手动 `backup`/`restore` 前缀回归与 120 条一次批量清理恢复初始基线。

```sh
#!/bin/sh
set -eu
set -f
cli="$1"
case "$cli" in /*) ;; *) cli="$(pwd)/$cli" ;; esac
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export LOVELIFE_DATA_DIR="$scratch/data"

expect_err() {
  want_exit="$1"; want_code="$2"; shift 2
  actual=0
  "$cli" --json "$@" >"$scratch/out" 2>"$scratch/err" || actual=$?
  [ "$actual" -eq "$want_exit" ]
  [ ! -s "$scratch/out" ]
  [ "$(plutil -extract error raw -o - "$scratch/err")" = "$want_code" ]
  [ "$(wc -l < "$scratch/err" | tr -d ' ')" = "1" ]
}

task_count() {
  "$cli" --json status | plutil -extract taskCount raw -o - -
}

# 1. Help usage and unchanged release version.
"$cli" --help >"$scratch/help.txt"
grep -F 'delete <id> [<id>...]' "$scratch/help.txt" >/dev/null
test "$("$cli" --json version | plutil -extract version raw -o - -)" = "0.1.0"

# 2. Single-ID backward compatibility: JSON object, exact text line, not_found after.
s1=$("$cli" --json add "单删对象甲" --notes "备注一" --date 2027-06-01)
s1id=$(printf '%s' "$s1" | plutil -extract id raw -o - -)
"$cli" --json delete "$s1id" >"$scratch/s1.json"
/usr/bin/python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert isinstance(d,dict) and d["id"]==int(sys.argv[2]) and d["title"]=="单删对象甲" and d["notes"]=="备注一" and d["scheduledStart"]=="2027-06-01"' "$scratch/s1.json" "$s1id"
expect_err 2 not_found task "$s1id"

s2=$("$cli" --json add "文本单删乙" | plutil -extract id raw -o - -)
txt=$("$cli" delete "$s2" 2>"$scratch/s2.err")
test ! -s "$scratch/s2.err"
test "$txt" = "已删除 #$s2 文本单删乙"

# 3. Multi-ID JSON snapshot array in first-seen input order; non-targets survive.
m1=$("$cli" --json add "批量甲" | plutil -extract id raw -o - -)
m2=$("$cli" --json add "批量乙" | plutil -extract id raw -o - -)
m3=$("$cli" --json add "批量丙" | plutil -extract id raw -o - -)
m4=$("$cli" --json add "批量丁保留" | plutil -extract id raw -o - -)
m5=$("$cli" --json add "批量戊保留" | plutil -extract id raw -o - -)
tc_m_before=$(task_count)
"$cli" --json delete "$m3" "$m1" "$m2" >"$scratch/m.json" 2>"$scratch/m.err"
test ! -s "$scratch/m.err"
/usr/bin/python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); ids=[int(x) for x in sys.argv[2:5]]; assert isinstance(d,list) and [x["id"] for x in d]==ids and [x["title"] for x in d]==["批量丙","批量甲","批量乙"]' "$scratch/m.json" "$m3" "$m1" "$m2"
test "$(task_count)" = "$((tc_m_before - 3))"
for gone in "$m3" "$m1" "$m2"; do expect_err 2 not_found task "$gone"; done
test "$("$cli" --json task "$m4" | plutil -extract title raw -o - -)" = "批量丁保留"
test "$("$cli" --json task "$m5" | plutil -extract title raw -o - -)" = "批量戊保留"

# 4. Multi-ID plain text exact newline-joined lines.
n1=$("$cli" --json add "文本批一" | plutil -extract id raw -o - -)
n2=$("$cli" --json add "文本批二" | plutil -extract id raw -o - -)
n3=$("$cli" --json add "文本批三" | plutil -extract id raw -o - -)
ntxt=$("$cli" delete "$n3" "$n1" "$n2" 2>"$scratch/n.err")
test ! -s "$scratch/n.err"
expected_txt=$(printf '已删除 #%s 文本批三\n已删除 #%s 文本批一\n已删除 #%s 文本批二' "$n3" "$n1" "$n2")
test "$ntxt" = "$expected_txt"

# 5. Duplicate IDs deduplicate to one deletion (array branch for >=2 tokens).
dup=$("$cli" --json add "重复参数项" | plutil -extract id raw -o - -)
tc_dup_before=$(task_count)
"$cli" --json delete "$dup" "$dup" "$dup" >"$scratch/dup.json"
/usr/bin/python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert isinstance(d,list) and len(d)==1 and d[0]["id"]==int(sys.argv[2])' "$scratch/dup.json" "$dup"
test "$(task_count)" = "$((tc_dup_before - 1))"
expect_err 2 not_found task "$dup"

# 6. usage negative matrix: exit 2 usage, empty stdout, DB byte-identical unchanged.
tc_u_before=$(task_count)
list_u_before=$("$cli" --json list)
expect_err 2 usage delete
expect_err 2 usage delete --
expect_err 2 usage delete abc
expect_err 2 usage delete 1.5
expect_err 2 usage delete 99999999999999999999999999
expect_err 2 usage delete -1
expect_err 2 usage delete -- ""
expect_err 2 usage delete 999999 abc
expect_err 2 usage delete 1 --unknown-flag
expect_err 2 usage delete 1 --title 改名
expect_err 2 usage delete 1 --notes x
expect_err 2 usage delete 1 --clear
expect_err 2 usage delete 1 --clear-notes
expect_err 2 usage delete 1 --fields id
test "$(task_count)" = "$tc_u_before"
test "$("$cli" --json list)" = "$list_u_before"

# 7. Strict not_found atomic rollback, including links and mixed existing/missing.
export LOVELIFE_DATA_DIR="$scratch/data-notfound"
rl=$("$cli" --json collection-add --kind list --name "回滚保护清单" | plutil -extract id raw -o - -)
rg=$("$cli" --json add "前置目标根" | plutil -extract id raw -o - -)
rt1=$("$cli" --json add "回滚目标一" --list "$rl" --goal "$rg" --date 2027-06-10 | plutil -extract id raw -o - -)
rt2=$("$cli" --json add "回滚目标二" | plutil -extract id raw -o - -)
surv=$("$cli" --json add "存活关联者" --goal "$rt1" --parent "$rt1" | plutil -extract id raw -o - -)
keep=$("$cli" --json add "完全无关任务" | plutil -extract id raw -o - -)
already_del=$("$cli" --json add "预先删除项" | plutil -extract id raw -o - -)
"$cli" delete "$already_del" >/dev/null

rt1_before=$("$cli" --json task "$rt1")
rt2_before=$("$cli" --json task "$rt2")
surv_before=$("$cli" --json task "$surv")
keep_before=$("$cli" --json task "$keep")
tc_nf=$(task_count)
db_nf="$LOVELIFE_DATA_DIR/LoveLife.sqlite"
events_nf=$(sqlite3 "$db_nf" 'SELECT count(*) FROM task_events')

assert_nf_unchanged() {
  test "$("$cli" --json task "$rt1")" = "$rt1_before"
  test "$("$cli" --json task "$rt2")" = "$rt2_before"
  test "$("$cli" --json task "$surv")" = "$surv_before"
  test "$("$cli" --json task "$keep")" = "$keep_before"
  test "$(task_count)" = "$tc_nf"
  test "$(sqlite3 "$db_nf" 'SELECT count(*) FROM task_events')" = "$events_nf"
}

expect_err 2 not_found delete 999999
assert_nf_unchanged
expect_err 2 not_found delete 0
assert_nf_unchanged
expect_err 2 not_found delete 999991 999992
assert_nf_unchanged
expect_err 2 not_found delete -- -1
assert_nf_unchanged
expect_err 2 not_found delete "$rt2" 999999
assert_nf_unchanged
expect_err 2 not_found delete 999999 "$rt1"
assert_nf_unchanged
expect_err 2 not_found delete "$rt1" 0
assert_nf_unchanged
expect_err 2 not_found delete "$rt1" "$already_del"
assert_nf_unchanged
expect_err 2 not_found delete "$surv" "$rt1" 999999
assert_nf_unchanged

# 8. Batch unlink, revision/event order, non-cascade, non-interference, integrity.
export LOVELIFE_DATA_DIR="$scratch/data-links"
list_l=$("$cli" --json collection-add --kind list --name "批量清单" | plutil -extract id raw -o - -)
g1=$("$cli" --json add "周目标G1" | plutil -extract id raw -o - -)
p1=$("$cli" --json add "父任务P1" | plutil -extract id raw -o - -)
inbatch=$("$cli" --json add "批内子任务同删" --goal "$g1" --parent "$p1" --list "$list_l" | plutil -extract id raw -o - -)
xboth=$("$cli" --json add "存活双关联X" --goal "$g1" --parent "$p1" --list "$list_l" | plutil -extract id raw -o - -)
ogoal=$("$cli" --json add "仅目标行动" --goal "$g1" | plutil -extract id raw -o - -)
osub=$("$cli" --json add "仅父子任务" --parent "$p1" | plutil -extract id raw -o - -)
unrel=$("$cli" --json add "无关保留项" --list "$list_l" | plutil -extract id raw -o - -)

"$cli" --json review-set week 2027-06-07 "保留周复盘" >/dev/null
"$cli" --json number-set week 2027-06-07 score 12.5 >/dev/null
"$cli" --json number-set week 2027-06-07 zero 0 >/dev/null
rv_before=$("$cli" --json review week 2027-06-07)
num_before=$("$cli" --json numbers week 2027-06-07)
col_before=$("$cli" --json collections --all)
list_before_l=$("$cli" --json list-tasks "$list_l")

"$cli" --json delete "$g1" "$p1" "$inbatch" >"$scratch/links-del.json"
/usr/bin/python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); ids=[int(x) for x in sys.argv[2:5]]; assert isinstance(d,list) and [x["id"] for x in d]==ids' "$scratch/links-del.json" "$g1" "$p1" "$inbatch"

for gone in "$g1" "$p1" "$inbatch"; do
  expect_err 2 not_found task "$gone"
done
test "$("$cli" --json task "$unrel" | plutil -extract title raw -o - -)" = "无关保留项"

"$cli" --json task "$xboth" >"$scratch/xboth.json"
"$cli" --json history "$xboth" >"$scratch/xboth-h.json"
/usr/bin/python3 -c 'import json,sys
t=json.load(open(sys.argv[1])); h=json.load(open(sys.argv[2]))
assert t.get("weekGoalID") is None and t.get("parentTaskID") is None
assert len(h) >= 2
tail=h[-2:]
assert [e["kind"] for e in tail]==["goal_changed","parent_changed"]
assert tail[0]["oldValue"]==sys.argv[3] and tail[1]["oldValue"]==sys.argv[4]
assert all(e.get("newValue") is None and e["occurredAt"]==tail[0]["occurredAt"] for e in tail)' "$scratch/xboth.json" "$scratch/xboth-h.json" "$g1" "$p1"

"$cli" --json task "$ogoal" >"$scratch/og.json"
"$cli" --json history "$ogoal" >"$scratch/ogh.json"
/usr/bin/python3 -c 'import json,sys; t=json.load(open(sys.argv[1])); h=json.load(open(sys.argv[2])); assert t.get("weekGoalID") is None and h[-1]["kind"]=="goal_changed" and h[-1]["oldValue"]==sys.argv[3] and h[-1].get("newValue") is None' "$scratch/og.json" "$scratch/ogh.json" "$g1"

"$cli" --json task "$osub" >"$scratch/os.json"
"$cli" --json history "$osub" >"$scratch/osh.json"
/usr/bin/python3 -c 'import json,sys; t=json.load(open(sys.argv[1])); h=json.load(open(sys.argv[2])); assert t.get("parentTaskID") is None and h[-1]["kind"]=="parent_changed" and h[-1]["oldValue"]==sys.argv[3] and h[-1].get("newValue") is None' "$scratch/os.json" "$scratch/osh.json" "$p1"

test "$("$cli" --json review week 2027-06-07)" = "$rv_before"
test "$("$cli" --json numbers week 2027-06-07)" = "$num_before"
test "$("$cli" --json collections --all)" = "$col_before"
list_after_l=$("$cli" --json list-tasks "$list_l")
/usr/bin/python3 -c 'import json,sys; a=json.loads(sys.argv[1]); ids=sorted(x["id"] for x in a); assert ids==sorted([int(sys.argv[2]),int(sys.argv[3])]) and all(x["id"]!=int(sys.argv[4]) for x in a)' "$list_after_l" "$xboth" "$unrel" "$inbatch"
db_links="$LOVELIFE_DATA_DIR/LoveLife.sqlite"
test "$(sqlite3 "$db_links" 'PRAGMA integrity_check')" = "ok"
test -z "$(sqlite3 "$db_links" 'PRAGMA foreign_key_check')"
test "$(sqlite3 "$db_links" 'PRAGMA user_version')" = "2"
test "$(sqlite3 "$db_links" "SELECT count(*) FROM task_events WHERE task_id IN ($g1,$p1,$inbatch)")" = "0"

# 9. Manual backup prefix and restore unchanged; CLI delete does not create desktop auto-backup dir.
bdir="$scratch/manual-bkp"
bpath=$("$cli" --json backup --to "$bdir" | plutil -extract path raw -o - -)
bname=$(basename "$bpath")
case "$bname" in
  LoveLife-AutoDelete-*) exit 1 ;;
  LoveLife-*.sqlite) ;;
  *) exit 1 ;;
esac
test ! -e "$LOVELIFE_DATA_DIR/Backups/AutoDelete"
"$cli" --json restore --from "$bpath" | plutil -extract status.schemaVersion raw -o - - | grep -qx 2

# 10. 120 explicit IDs one-shot batch restores initial status.taskCount and exact baseline list.
export LOVELIFE_DATA_DIR="$scratch/data-large"
"$cli" --json add "日常保留基线甲" >/dev/null
"$cli" --json add "日常保留基线乙" >/dev/null
initial_count=$(task_count)
base_list=$("$cli" --json list)
ids=""
i=1
while [ "$i" -le 120 ]; do
  nid=$("$cli" --json add "虚构批量清理 $i" | plutil -extract id raw -o - -)
  ids="$ids $nid"
  i=$((i + 1))
done
test "$(task_count)" = "$((initial_count + 120))"
"$cli" --json delete $ids >"$scratch/large.json"
/usr/bin/python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); want=sorted(int(x) for x in sys.argv[2:]); assert isinstance(d,list) and sorted(x["id"] for x in d)==want and len(d)==len(want)==120' "$scratch/large.json" $ids
test "$(task_count)" = "$initial_count"
test "$("$cli" --json list)" = "$base_list"
db_large="$LOVELIFE_DATA_DIR/LoveLife.sqlite"
test "$(sqlite3 "$db_large" 'PRAGMA integrity_check')" = "ok"
test -z "$(sqlite3 "$db_large" 'PRAGMA foreign_key_check')"

echo "LL #23 batch delete CLI checks passed."

```

脚本编号核实：`Scripts/check.d/` 现有文件编号为 `10, 20, 30, 40, 60, 70, 80, 85`，无 `90`；`Scripts/check.sh` 用 `for script in Scripts/check.d/*.sh` 自动执行，`Scripts/check.sh` 零改动。

### - [x] Step 6.2（运行确认红，并确认未改 `85` 仍绿）

```sh
swift build
cli_bin="$(swift build --show-bin-path)/lovelife"
sh Scripts/check.d/90-task-delete-batch.sh "$cli_bin"
```

预期红特征：`90` 非零退出（预期 exit 1，因 `set -e` 在第一处失败断言终止），失败点在第 1 节 `"$cli" --help` 后的 `grep -F 'delete <id> [<id>...]'`：基线 `--help` 只有 `delete <id>` 没有 `[<id>...]`，grep 不匹配直接终止（stdout 正常打印、stderr 为空或只有后续命令错误；记录 `echo $?` 实测非零值）。本阶段在基线 `.build/debug/lovelife` 上预验证 `90` 实测结果即为 **exit 1（红）**。

紧接着确认既有未改 `85` 此刻仍绿（证明失败来自新功能未实现而非环境损坏）：

```sh
sh Scripts/check.d/85-task-delete.sh "$cli_bin"
```

预期：未修改的 `85` exit 0 全绿（在 `90` 独立临时库之外运行，`90` 已清理自己的临时目录）。两者结果都记录到 PR「验收与测试」。

### - [x] Step 6.3（最小实现：CLI `delete` 分支、帮助行与 `85` 指定单行同步）

1. `Sources/LoveLifeCLI/CLI+Tasks.swift`：仅把 `case "delete":` 分支替换为下面的完整分支代码（与 Interfaces CLI 分支代码块逐字相同，已在此内联方便直接对照），不改 `valueFlags`、`booleanFlags`、`commands` 或任何其他命令分支：

```swift
// Sources/LoveLifeCLI/CLI+Tasks.swift（TaskCommands 内 switch 的 case "delete" 完整替换为）
case "delete":
    guard !options.positionalArgs.isEmpty else { options.usageError() }
    allow(options, values: [])
    let ids = options.positionalArgs.map { parseID($0, options) }
    if ids.count == 1 {
        let task = try await service.deleteTask(id: ids[0])
        try options.write(task, text: "已删除 #\(task.id) \(task.title)")
    } else {
        let tasks = try await service.deleteTasks(ids: ids)
        try options.write(tasks, text: tasks.map { "已删除 #\($0.id) \($0.title)" }.joined(separator: "\n"))
    }
```

2. `Sources/LoveLifeCLI/LoveLifeCLI.swift`：只把 `usage` 多行字符串中 `  delete <id>                         永久删除任务...` 那一整行替换为下面这一行（含精确前导两空格与列对齐空格；**严禁**触碰第 4 行 `private let version = "0.1.0"`）：

```text
  delete <id> [<id>...]               永久删除一个或多个任务（不可恢复；单 ID 返回删除前快照对象，多 ID 返回快照数组；Agent 删除前先 list/task 核对并确认）
```

3. `Scripts/check.d/85-task-delete.sh`：仅把第 78 行 `expect_err 2 usage delete 1 2` 一行改为下面这一行，其余字节（包括第 21 行 `grep -q 'delete <id>'` 及其余全部正负例）零改动：

```sh
expect_err 2 not_found delete 999991 999992
```

同步理由（与设计文档 §8.5 一致）：`delete 1 2` 在新契约下属于合法多 ID 语法而非语法错误，换成两个确定不存在的正整数 ID `999991 999992` 继续覆盖「多 ID 参数合法但目标不存在 → Core 严格校验抛 `not_found` exit 2、stdout 为空、`--json` stderr 单行 `not_found` JSON」的语义；语法 `usage` 负例已由 `85` 第 73–77、79–84 行及 `90` 的完整 `usage` 矩阵双重覆盖。`85` 单行改动已在本阶段预验证中与 CLI 新契约联跑全绿（exit 0）。

### - [ ] Step 6.4（运行确认绿与全量脚本门禁）

```sh
swift build
cli_bin="$(swift build --show-bin-path)/lovelife"
sh Scripts/check.d/90-task-delete-batch.sh "$cli_bin"
sh Scripts/check.d/85-task-delete.sh "$cli_bin"
sh Scripts/check.d/70-release-consistency.sh "$cli_bin"
sh Scripts/check.d/60-protection.sh "$cli_bin"
Scripts/check.sh
```

> 阶段 A 执行注记（2027-01-02）：上方 `swift build`、`90`、`85`、`70`、`60` 以及纯 CLI 子脚本 `10`/`20`/`30`/`40` 均已单独实测 exit 0（全量 `swift test` 78 项通过）；但本 Step 最后一行 `Scripts/check.sh` 会运行 `80-desktop-icon-launcher.sh` 启动沙箱 App。因当前执行会话屏幕锁定（`CGSSessionScreenIsLocked=1`），按硬规则未在锁屏下启动 GUI，故 `Scripts/check.sh` 完整一次全绿顺延至解锁会话执行，未跑通前本 Step 保持未勾选。

> 最终门禁注记（2027-01-02）：上方阶段 A 注记为锁屏时历史记录。最终文档回填提交上 `Scripts/check.sh`（含 `80`/`85`/`90` 全部子脚本）与 `swift build` 已完整实跑 exit 0，`90`/`85`/`70`/`60` 亦均实测 exit 0；本 Step 勾选框按本轮「仅补勾已机器实测通过的静态/白名单检查步骤（Step 10.3）」纪律保持 `- [ ]` 不变。

预期绿：`90` exit 0 并打印 `LL #23 batch delete CLI checks passed.`；`85` exit 0；`70` exit 0（`version == 0.1.0` 与 `CFBundleShortVersionString = 0.1.0` 均原样通过）；`60` exit 0；脚本吞失败短路拼接检查由白名单 Python 核对脚本覆盖；`Scripts/check.sh` exit 0（内部执行 `swift build`、`swift test`、全部 `check.d/*.sh` 子脚本含新 `90` 与 `85`、末尾 `git diff --check` 与 `git diff --cached --check`）。记录各项实测结果。


---

## Task 7：桌面 Store 与相关视图完整闭环改造（保证本 Task 结束即可编译链接通过）

**桌面验证口径**：按根 `AGENTS.md`，桌面无独立测试 target 且不改 `Package.swift`，采用「第一阶段已实机取得的基线红证据 + `swift build --product LoveLifeDesktop` 编译门禁 + 隔离临时库真实鼠标/键盘交互核对清单 + CLI/数据库交叉核对」，不伪造桌面单元测试证据。基线红证据（截图 01–03、09、15、16 等）已在第一阶段同一基线 commit 上取得并记录在设计 §3。

**为什么本 Task 一次性把 `PlannerStore`、`TaskDetailView`、`PlannerView`、`TaskSelectionSummaryView`、`ProtectionMenuView` 一起改：**
由于审阅定稿彻底删除了桌面旧的单条删除包装方法，`TaskDetailView` 若还留到下一个 Task 才改就会残留对已删方法的调用导致中间编译失败。因此本 Task 把 Store 与所有调用方一次改齐，保证 Step 7.2 的 `swift build --product LoveLifeDesktop` 立即通过；Task 8 再做完整详情交互矩阵核对与视觉微调。

**涉及文件**：修改 `Sources/LoveLifeDesktop/PlannerStore.swift`、`Sources/LoveLifeDesktop/TaskDetailView.swift`、`Sources/LoveLifeDesktop/PlannerView.swift`、`Sources/LoveLifeDesktop/ProtectionMenuView.swift`；新建 `Sources/LoveLifeDesktop/TaskSelectionSummaryView.swift`（全部在白名单允许范围内）。不改 `Package.swift`。

### - [x] Step 7.1（最小实现：四个既有视图/Store 文件与一个新文件）

严格按 Interfaces 中对应的共用代码块逐字落地（类/结构体内成员缩进按文件统一为 4 空格，代码语句与字符串字面量逐字不变）：

1. `Sources/LoveLifeDesktop/PlannerStore.swift`：
   - 按 Interfaces「`PlannerStore` 状态、签名与实现代码」小节的**存储属性与方法签名代码块**：在 `@MainActor` 前加入 `PendingDeleteItem` 结构体；在 `includeArchivedCollections` 后加入 5 个存储属性（`taskSelection`、`isLoadingDetail`、`isDeleteConfirmationPresented`、`pendingDeleteItems`、`lastRenderedDeleteItems`）。注意该声明块刻意只放存储属性——不要自行添加任何无函数体的 `var currentOrderedIDs`/`var isCurrentSelectionReadOnly` 声明。
   - 在类内加入 Interfaces「`PlannerStore` 成员完整实现代码块（从 `private enum ListSelectionConvergence` 起）」中的**全部内容**：私有枚举 `ListSelectionConvergence`、全部带函数体的计算属性（`currentOrderedIDs`、`isCurrentSelectionReadOnly`、`batchDeleteTargetIDs`、`selectedTaskIDs`、`displayDeleteItems`）与全部方法实现（含 `reconcileListSelectionDetail`、`openRelatedTaskDetail`、`resetAfterBackupRestore`、`confirmPendingDelete(items:)` 等）。原有基线 `setError`/`clearError`/`runMutation`/`saveReview`/`folderTree` 等方法保留不动（`runMutation` 内 `await refresh()` 忽略 `Bool?` 返回值由 `@discardableResult` 兼容）。
   - 用 Interfaces「`refresh()` 完整方法替换代码」块**整体替换原 `refresh()` 方法**（返回 `Bool?` 三态（被取代 `nil` / 成功 `true` / 真实失败 `false`）、`@discardableResult`、包含 `prune` 与 `.prunedByRefresh` 收敛、`wasNotFound` 分支清 `isLoadingDetail`）。
   - 用新 `select(_ item:)`、`selectTask(_:)` 替换基线 `select`/`selectTask` 并新增 `performDetailLoad`（它们已包含在成员实现代码块内——粘贴时替换基线旧函数，不要重复粘贴出两份 `selectTask` 或 `select`）；**删除基线桌面 `PlannerStore` 旧的单条删除包装方法**（Core `PlannerService.deleteTask(id:)` 保留给 CLI，不在本文件）。
   - 检查 `PlannerStore.swift` 中不再存在任何不带 `items` 参数的旧确认删除方法或直接执行删除的旧包装方法，且 `saveDirtyReviewIfNeeded`、`makeDetail`、`loadDetail`、`updateReview` 等基线私有辅助保留（新 `refresh()` 与 `performDetailLoad` 会调用它们）。
2. `Sources/LoveLifeDesktop/TaskSelectionSummaryView.swift`（新建）：内容逐字取 Interfaces「`TaskSelectionSummaryView.swift` 完整文件代码块」（含 `.listStyle(.plain)`、`.scrollContentBackground(.hidden)`、复用 `store.batchDeleteTargetIDs` 与统一 `deleteReasonText`，不带任何自己的删除确认弹窗）。
3. `Sources/LoveLifeDesktop/TaskDetailView.swift`：
   - 删除 `@State private var showingDeleteConfirmation = false`、原 `deleteSection` 计算属性与详情内原 `.confirmationDialog` 修饰块。
   - 用 Interfaces『桌面视图代码基准』小节中的 `TaskDetailView` `body` 与 `statusSection`/`deleteReasonText` 代码块替换原 `body` 与原 `statusSection`（该代码块中的 `body` 已是含 `.onAppear`/`.onChange`/`.onExitCommand`/`.onReceive`/两个 `.sheet` 全部尾部修饰的完整 `body`，含 `.listStyle(.plain)` 与 `.scrollContentBackground(.hidden)`，整段替换原 `body` 即可）。
   - 按 Interfaces「`TaskDetailView` 关联跳转按钮精确替换代码」块替换 `relationSection` 的关联行动按钮与 `subtasksSection` 的子任务标题按钮为 `openRelatedTaskDetail(id:)`（其余「完成子任务」「解除父子关系」等按钮不动）。
   - `isReadOnly` 计算属性保持基线原样。
4. `Sources/LoveLifeDesktop/PlannerView.swift`：
   - `.inspector(isPresented:)` 闭包体按 Interfaces `inspectorContent` 代码块顶部注释替换为 `inspectorContent` 加 `.frame`/`.inspectorColumnWidth`，并在 `struct PlannerView` 内加入 Interfaces `inspectorContent` 完整计算属性。
   - 工具栏「显示详情/隐藏详情」按钮整段替换为 Interfaces 工具栏按钮代码块。
   - 在 `NavigationSplitView` 根 `.tint(.teal)` 之后紧跟 Interfaces 窗口根确认弹窗代码块的 A 块（确认按钮为同步捕获 `let snapshot = store.pendingDeleteItems` 后调 `confirmPendingDelete(items: snapshot)`），并在 `struct PlannerView` 内加入同块 B 的两个计算属性（`deleteConfirmationTitle`/`deleteConfirmationMessage` 均读 `store.displayDeleteItems` 防关窗动画闪烁，`deleteConfirmationMessage` 第二段为指定整库回滚文案）。
   - 把 `PlannerView.swift` 中三处 `Button("重试") { Task { await store.refresh() } }` 全部改为 `Button("重新读取") { Task { await store.refresh() } }`（其它文件如 `GoalPickerView.swift` 不动），并把顶部 stale 横幅的 Label 替换为下方替换块第 2 项的新 `Label`（优先显示 `store.errorMessage`）。
5. `Sources/LoveLifeDesktop/ProtectionMenuView.swift`：只把该文件的 `body` 与 `private func restore(from:)` 替换为 Interfaces「备份恢复入口清理代码与语义」小节中 `ProtectionMenuView` 代码块给出的两个成员（其余 `chooseBackupDirectory`/`chooseRestoreFile`/`backUp(to:)` 保持基线不动）。

`PlannerView` 刷新按钮与 stale 横幅 `Label` 精确替换行如下（替换按钮原三处文字见首项，stale 横幅 Label 行见次项；动作均为 `store.refresh()`，按钮仍为「重新读取」）：

```text
PlannerView.swift 两处行替换（均为精确整行/子串替换，动作与修饰不变）：

1) 刷新按钮文字（PlannerView.swift 中共 3 处调 store.refresh() 的按钮）：
原：Button("重试") { Task { await store.refresh() } }
新：Button("重新读取") { Task { await store.refresh() } }

2) 顶部 stale 横幅 Label 优先显示具体 errorMessage（动作按钮仍为「重新读取」）：
原：Label("刷新失败，当前显示上次读取结果", systemImage: "exclamationmark.triangle.fill")
新：Label(store.errorMessage ?? "刷新失败，当前显示上次读取结果", systemImage: "exclamationmark.triangle.fill")
```

### - [x] Step 7.2（静态调用点检查 + 编译门禁与全量测试）

```sh
python3 - <<'PY'
from pathlib import Path
td = Path("Sources/LoveLifeDesktop/TaskDetailView.swift").read_text()
assert "showingDeleteConfirmation" not in td and "deleteSection" not in td
assert ".confirmationDialog" not in td
assert ("store." + "deleteTask(") not in "".join(p.read_text() for p in Path("Sources/LoveLifeDesktop").glob("*.swift"))
assert "openRelatedTaskDetail(id: action.id)" in td and "openRelatedTaskDetail(id: subtask.id)" in td
ps = Path("Sources/LoveLifeDesktop/PlannerStore.swift").read_text()
assert "func confirmPendingDelete(items: [PendingDeleteItem]) async -> Bool" in ps
assert "func refresh() async -> Bool?" in ps and "func refresh() async -> Bool {" not in ps and "resetAfterBackupRestore()" in ps and "openRelatedTaskDetail(id: Int64)" in ps and "lastRenderedDeleteItems" in ps and "displayDeleteItems" in ps
pv = Path("Sources/LoveLifeDesktop/PlannerView.swift").read_text()
assert 'Button("重试") { Task { await store.refresh() } }' not in pv
assert pv.count('Button("重新读取") { Task { await store.refresh() } }') == 3
assert "let snapshot = store.pendingDeleteItems" in pv
assert "store.confirmPendingDelete(items: snapshot)" in pv and "let items = store.displayDeleteItems" in pv
print("STATIC_TASK7_CHECKS_OK")
PY
swift build --product LoveLifeDesktop
swift build
swift test
```

预期：Python 静态检查打印 `STATIC_TASK7_CHECKS_OK`；`swift build --product LoveLifeDesktop` 与 `swift build` exit 0（证明删除桌面旧包装方法后全桌面零悬挂调用点、Task 7 内即可完整编译链接通过）；`swift test` exit 0 且测试数为 Task 5 实测值（预期 78 项）。若 Swift 编译报属性/并发或类型推断错误，先核对是否把 Interfaces 代码块重复粘贴了旧函数、是否误把无函数体的签名清单粘成了存储属性，或 `TaskDetailView` `body` 尾部修饰漏接，**不得通过放宽契约或保留旧包装方法来消编译错**。

---

## Task 8：详情容器视觉核对与完整详情真实事件 GUI 矩阵（D1–D15）

**定位**：Task 7 已完成 `TaskDetailView` 代码改造。本 Task 在隔离临时库上核对 `List` 卡片容器视觉（含 `listRowInsets` 是否需微调）并执行**完整详情真实鼠标/键盘交互矩阵**，验证模式 6 小样之外的全部生产详情控件。

### - [ ] Step 8.1（前置条件、隔离启动与两种尺寸首屏位置记录）

> 最终验收注记（2027-01-02）：本 Step 脚本化 GUI 核对未全量执行；首屏详情删除入口可达性与最小窗口布局已由主公人工真实鼠标验收通过替代，脚本未全量执行。`listRowInsets` 保持 `top: 8, leading: 16, bottom: 8, trailing: 16` 未微调，本 Step 保持 `- [ ]` 不勾选。

前置条件（硬规则）：**先完成 Step 11.1 第 1–4 步工具准备与编译（含 axact）并确认 `axq session` 输出 `locked=0 trusted=1`（若屏幕仍锁定则跳过本 GUI 子步骤并向 Siri 报告等待解锁，严禁锁屏下跑鼠标脚本）**。然后按 Step 11.2 的直接子进程启动代码块（含固定虚构种子数据与精确 `$LL_PID` 路径断言）启动本工作区 `.build/LoveLife.app`，再补充虚构关联数据（给一个任务加 2 个子任务、给一个目标加 2 个关联日行动、准备一个未归档清单和一个已归档清单），全部用仓库外临时 `LOVELIFE_DATA_DIR`。

视觉核对：记录 `1120×700` 与 `920×560` 两种窗口尺寸下「删除任务…」按钮在首屏（「状态与时间」区内）的 AX 矩形与实际可点中心坐标（`axq find <pid> 删除任务…` 打印值记入执行记录；基线同按钮初始 AX `y=1343` 在视口外，修复后应在首屏 `y` 远小于窗口底边且无需长滚动）。若圆角卡片上下间距或边距与原视觉差距明显，可在 `TaskDetailView.swift` 白名单范围内微调 `listRowInsets` 的 `top`/`bottom`/`leading`/`trailing` 数值（如改为 `top: 9, bottom: 9` 或 `top: 10, bottom: 10`），**每次改数值后必须同步更新设计与实施计划中的 `listRowInsets` 数值说明（在两份文档该处同步改为同一数值并在偏差记录注明），并重新执行本 Task 与 Task 11 全部相关 GUI 项**。未微调则在偏差记录写明「insets 保持 `top: 8, leading: 16, bottom: 8, trailing: 16`」。

### - [ ] Step 8.2（编译门禁 + D1–D15 完整详情真实事件核对清单）

> 最终验收注记（2027-01-02）：D1–D15 脚本合成事件全量矩阵未完整执行（编译门禁已 exit 0），已由主公人工真实鼠标验收通过替代，脚本未全量执行。主公人工手测已覆盖首屏详情删除入口、右键取消与单条确认删除（含关窗不闪 0 文案检查）、`List` 内 Toggle/Picker/DatePicker/弹窗可点、输入框 `⌘A` 不抢焦点、关联跳转刷新不误清、归档只读提示与最小窗口布局等并通过（不写成 D1–D15 脚本全部通过），本 Step 保持 `- [ ]` 不勾选。

若 Step 8.1 微调过代码或尚未打包，先运行 `swift build --product LoveLifeDesktop && Scripts/build-app.sh`（并在改代码后重开测试实例再核对）。桌面与根因证据的三层边界（两份文档统一如实口径）：① **基线根因复现证据已齐**：在解锁会话中对未改动的基线 App 用隔离临时库完成了真实鼠标/键盘事件、AX 读取、`NSWindow.sendEvent` spy、纯坐标 `hitTest` 与 `hitTest` 单变量可逆替换实验及截图 00–21（详见 §3）；② **小样验证边界**：`List` `.listStyle(.plain)` 卡片小样（模式 6）已编译并验证卡片内输入框与单个按钮可真实点击，窗口根确认弹窗小样只验证了**同步提交与简化绑定 setter**，模式 6 只证明基础卡片容器可行、小样弹窗未验证生产的异步 `Task` 闭包、值类型快照传参与生产完整 `TaskDetailView` 多控件矩阵；③ **完整桌面补丁整窗 GUI 复核尚未完成**：因当时桌面锁屏，完整桌面补丁的整窗真实事件矩阵**尚未实测通过**，必须在第二阶段实现后、屏幕解锁且 `axq session` 输出 `locked=0 trusted=1` 时跑通 D 子清单、R 子清单与 G01–G34、G36–G39（含 G21b 与 G38 子项；G35 编号留空未使用，共 39 项场景条目） 全部真实事件核对，未跑通前不得写成已实测通过。

下表所有被测按钮、勾选、开关、菜单、文本框焦点/选字与键盘输入均用 `gui_driver`/`gcheck.py` 真实 `CGEvent` 鼠标与键盘事件驱动（禁止用 `AXPress` 触发被测控件）。表格中 `g` 指 `python3 /tmp/ll23-gui-tools/gcheck.py`（用法见 Step 11.2）。

| 编号 | 真实事件步骤 | 精确预期观察与交叉核对 |
| --- | --- | --- |
| D1 | 收集箱选中任务 A，窗口 `1120×700` 不滚动详情，直接真实点击详情首屏 `删除任务…`（`g click =删除任务… AXButton`） | 首屏按钮可见可点（记录的实际 `y` 位置在首屏视口内），弹出唯一窗口根弹窗 `永久删除这个任务？`；message 第一段含 `任务 #<idA>`、标题、`永久删除后不可恢复（取消任务仍会保留记录）` 与「解除归属」说明，第二段含 `整库`、`回滚到备份时点` 与 `其他新增和修改也会`（用 `g must "回滚到备份时点"` 与 `g must "其他新增和修改也会"` 核对同一 message 文本）；截图 `D01-first-screen-delete-dialog` |
| D2 | 接 D1：真实点击弹窗 `取消` → 再开弹窗按 `Esc` → 再开弹窗按弹窗 `永久删除` | 前两次均关闭弹窗、Inspector 保持打开（`任务 #<idA>` 详情仍在）、任务 A `task` exit 0；第三次确认后弹窗关闭、列表移除 A、`taskCount` 减 1、CLI `task <idA>` exit 2 `not_found`，且因删除后选中集为 0（`.afterBatchDelete` 约定）详情字段清空并**关闭 Inspector**；`Backups/AutoDelete` 生成 `0700` 目录与 `0600` 自洽备份文件（无 `-wal`） |
| D3 | 详情 `任务标题` TextField 真实点击聚焦后输入修改标题 → 按 `⌘S`（`g key 1 cmd`）保存；再修改一次不保存 | 点击 AX 中心能聚焦输入框（`g focused AXTextField`），`⌘S` 保存后 CLI `task` 显示新标题；存在未保存标题草稿时详情出现橙色未保存提示，按 `Esc`（焦点在详情输入控件内，走详情 `.onExitCommand`）草稿还原为已保存标题 |
| D4 | 对可丢弃虚构任务在「状态与时间」HStack 分别真实点击 `完成` 按钮，再真实点击 `重新打开`（或先 `取消任务` 再 `重新打开`） | 多按钮 HStack 中各按钮分别响应真实点击（不是只激活容器）：点 `完成` 后 `status` 变 `completed`（CLI `task` 核对 `status == "completed"`），再点 `重新打开` 恢复 `open`；另测 `取消任务` 后 `status` 变 `cancelled` 并保留记录（再次 `重新打开` 恢复 `open` 供后续用） |
| D5 | 详情 `备注（可多行）` 多行 `TextEditor`：真实点击聚焦、键盘输入多行文本、鼠标按住拖动选中其中一行文字、按 `⌘S` 保存 | `TextEditor` 内光标定位与拖动选字正常（不出现容器级点击吞掉或行选中切换）；输入文本经 `⌘S` 后 CLI `task` 的 `notes` 精确等于输入文本 |
| D6 | 已归档清单只读视图打开只读详情 | 详情 `删除任务…` 禁用（`g disabled`），就近显示 `当前为已归档清单只读视图，不能永久删除；请先在上方取消归档。`；CLI 核对 0 删除；截图 `D06-archived-detail-reason` |
| D7 | 详情「排期」卡片 segmented `Picker`（`排期方式`：不排日 / 单日 / 范围）：真实点击 `单日` → 调 `DatePicker`（点击日期或键盘改值）→ 点 `保存排期`；再切 `范围` 设起止日期后保存；最后切回 `不排日` 保存 | segmented `Picker` 三个分段各自可点切换且 `DatePicker` 按选择显隐；`保存排期` 按钮真实点击后 CLI `task` 的 `scheduledStart`/`scheduledEnd` 与所选日期一致（`不排日` 时均为 null），起止倒置时出现红字且保存按钮禁用 |
| D8 | 详情 `Toggle`（`属于周清单`、`属于月清单`）：真实点击开关切换开启/关闭，填周日期或月份文本后点 `保存周清单归属`/`保存月清单归属` | `Toggle` 真实点击切换开关状态并展开对应子控件（周日期 `DatePicker` 或月份 `TextField`）；保存按钮点击后 CLI 核对 `weekKey`/`monthKey` 归属字段按预期变更（测试后可再保存清空恢复） |
| D9 | 详情「归属清单」`Picker` 与「周目标与周期归属」按钮（`选择周目标…` 打开弹窗后取消）真实鼠标点击 | 下拉/选择器点击正常弹出或切换（改选一个不破坏测试主线的选项后立即改回，核对任务仍在）；`选择周目标…` 按钮点击弹出目标选择 sheet，`取消`/Esc 关闭正常且不写库 |
| D10 | 详情 `relationSection` 的 `DisclosureGroup("此目标的关联日行动…")`：点击展开箭头展开与收起，展开后点击内部一个关联日行动标题按钮（该行动不在当前主列表中），随后修改标题保存、按 `⌘R`（`g key 15 cmd`）并让窗口重新激活触发刷新 | `DisclosureGroup` 展开/收起动画与内容显隐正常；点击关联行动标题走 `openRelatedTaskDetail`（右侧详情切到该关联行动 ID，`任务 #<行动id>` header 出现，列表主行选中集合已 `reset` 允许不高亮）；保存修改、按 `⌘R`、窗口切后台再回前台（激活 Finder 后再激活测试 App，或 `open` 仅激活本测试 App——统一用 `osascript` 激活本测试 PID 并记录）后详情**仍存在且 ID 正确**（即计划 G36 断言在详情内同步验证通过） |
| D11 | 详情「子任务」区点击一个不在当前列表中的子任务标题按钮，随后按 `⌘R` 与窗口重新激活 | 与 D10 同口径走 `openRelatedTaskDetail`：详情切到该子任务且 `⌘R`/重新激活后详情 ID 保持正确，不被 `prune` 误清（G36 子项） |
| D12 | 点击各圆角卡片空白处（卡片标题右侧空白、卡片内边距空白，避开按钮/输入框/链接）连续 5 次并观察界面 | 卡片空白处点击不产生 macOS `List` 默认的蓝色表格行选中背景残留（`.listRowBackground(Color.clear)` 生效），也不误触发任何按钮或修改任务状态；行列表选中集不被无故改变；截图 `D12-card-blank-no-selection-tint` |
| D13 | 把窗口尺寸调为最小 `920×560`（`$AXQ_BIN setsize "$LL_PID" 80 60 920 560`），在详情 `List` 上用真实滚轮事件或滚动条从顶到底滚动 3 个来回，并滚动「历史记录」「子任务」区域 | 最小窗口下详情滚动顺畅、无滚动卡死、无横向滚动条/横向溢出（检查 `AXScrollArea` frame 宽度不超过窗口/Inspector 宽度且内容不被裁切）；首屏「状态与时间」区删除按钮在首屏可达（或就近在首屏滚动少量即可见，记录 `920×560` 下实际可点中心坐标与首屏可见性；本设计要求移入「状态与时间」后首屏即可见）；截图 `D13-minwindow-920x560` |
| D14 | 恢复窗口为 `1120×700`，打开一个详情标题/备注有未保存草稿的任务，再点详情内另一关联行动跳转或切侧栏（验证既有草稿提示/复盘保存逻辑未被容器改造破坏），并测试详情右上角「关闭详情」按钮真实鼠标点击 | 详情内「关闭详情」按钮真实点击可关闭 Inspector（基线 `ScrollView` 内点不动现象消失，修复后可正常关闭）；未保存草稿按原逻辑保留橙色提示或按 `Esc`（焦点在详情内）还原，不误写其他任务 |
| D15 | 多选 3 个任务出现 `TaskSelectionSummaryView` 后，对摘要列表滚动、`取消多选` 按钮真实点击，以及摘要内删除按钮取消确认 | 摘要 `List` 滚动顺畅、无蓝色选中条残留；`取消多选` 真实点击后多选清空（`taskSelection.reset()`）且详情清空/Inspector 按收敛规则关闭；摘要批量删除按钮点 `取消` 后 0 删除；截图 `D15-summary-list-scroll-and-cancel` |

## Task 9：`TaskRowView` 右键删除、多选手势、修饰键凭据与命中修复，`PeriodPlanView` 关联行动右键/跳转

**涉及文件**：修改 `Sources/LoveLifeDesktop/TaskRowView.swift` 与 `Sources/LoveLifeDesktop/PeriodPlanView.swift`；确认 `InboxView.swift`、`ListTasksView.swift`、`DayPlanView.swift` **零改动**。

### - [x] Step 9.1（最小实现）

1. `Sources/LoveLifeDesktop/TaskRowView.swift`：
   - 删除标题 `Text(task.title)` 上的 `.textSelection(.enabled)` 那一行（保留 `.strikethrough` 与 `.foregroundStyle`）。
   - 左侧状态勾选按钮 `.disabled` 改为 `.disabled(store.isBusy || !allowsEditing || store.taskSelection.selectedIDs.count > 1)`；行内上移、下移按钮 `.disabled` 分别加 `store.taskSelection.selectedIDs.count > 1` 条件。
   - `move(from:offset:)` 函数首行加 `guard store.taskSelection.selectedIDs.count <= 1 else { return }`。
   - 用 Interfaces「`TaskRowView` 行修饰链与右键菜单完整代码块」整段替换原 `body` 中从 `.background(` 到 `.contextMenu` 结束的修饰段（代码块已含 `.onAppear` 调 `startMonitoringIfNeeded()`、`onTapGesture` 调 `consumeClickModifiers()`、「查看详情」调 `handleRowClick(..., shift: false, command: false)`、归档禁用标题 `删除任务…（已归档只读）` 以及 `contextDeleteTargetIDs`/`batchDeleteTargetIDs` 目标来源）。
   - 在 `TaskRowView.swift` 文件末尾原样追加 Interfaces「修饰键凭据类与右键桥辅助类型代码块」中的三个私有类型（`RowClickModifierTracker`、`RowContextBridge`、`RowContextBridgeNSView`；文件级 `private`，只依赖现有 `import LoveLifeCore` 与 `import SwiftUI`）。注意不要把旧的直接读取单点时间 flags 的 tracker 方法或写法留下（避免新旧两套修饰键方法混用）——以 Interfaces 该代码块逐字为准。
2. `Sources/LoveLifeDesktop/PeriodPlanView.swift`：把 `PeriodTaskRow` 的 `ForEach(actions)` 内整个关联行动 `Button(...).buttonStyle(.plain)` 单项替换为 Interfaces「`PeriodTaskRow` 关联行动 `ForEach` 单项完整代码块」（按钮正文点击与右键「查看详情」均调 `openRelatedTaskDetail(id: action.id)`，并带 `.contextMenu` 单条 `删除任务…`）。主周/月行已是 `TaskRowView` 无需改。

### - [ ] Step 9.2（静态检查 + 编译门禁 + 隔离库右键/命中子清单 R1–R6）

> 最终验收注记（2027-01-02）：本 Step 静态 Python 检查（`STATIC_TASK9_CHECKS_OK`）与编译门禁、R1–R4 真实 `CGEvent` 脚本已实测通过；R5–R6 等剩余脚本合成事件子矩阵未全量跑完，已由主公人工真实鼠标验收通过替代，脚本未全量执行（右键批量删除与计数一致、多选保护、关联/父子归属解除不连带删日行动与子任务等核心项经主公手测确认）。因 R1–R6 脚本未全量执行，本 Step 保持 `- [ ]` 不勾选。

前置条件：同 Task 8 Step 8.1 的硬规则——**先完成 Step 11.1 第 1–4 步工具准备与编译（含 axact）并确认 `axq session` 输出 `locked=0 trusted=1`（若屏幕仍锁定则跳过 GUI 子步骤并向 Siri 报告等待解锁，严禁锁屏下跑鼠标脚本）**；测试 App 启动方式统一用 Step 11.2 的直接子进程启动代码块（不用 LaunchServices 复用实例，启动后核对精确 `$LL_PID` 命令路径）。

先执行静态与编译门禁：

```sh
python3 - <<'PY'
from pathlib import Path
tr = Path("Sources/LoveLifeDesktop/TaskRowView.swift").read_text()
assert ".textSelection(.enabled)" not in tr.split("struct GoalTitleLabel")[0], "标题或行内仍残留 textSelection(.enabled)"
assert "startMonitoringIfNeeded()" in tr and "consumeClickModifiers()" in tr
assert ("current" + "ClickModifiers") not in tr
assert "删除任务…（已归档只读）" in tr
pv = Path("Sources/LoveLifeDesktop/PeriodPlanView.swift").read_text()
assert pv.count("openRelatedTaskDetail(id: action.id)") >= 2
for f in ("InboxView.swift", "ListTasksView.swift", "DayPlanView.swift"):
    import subprocess
    d = subprocess.check_output(["git", "diff", "HEAD", "--", "Sources/LoveLifeDesktop/" + f], text=True)
    assert d == "", f + " 必须零改动"
print("STATIC_TASK9_CHECKS_OK")
PY
swift build --product LoveLifeDesktop
Scripts/build-app.sh
```

> 阶段 A 执行注记（2027-01-02）：本 Step 的非 GUI 部分已实测通过——Python 静态断言打印 `STATIC_TASK9_CHECKS_OK`（`InboxView.swift`/`ListTasksView.swift`/`DayPlanView.swift` 零改动），`swift build --product LoveLifeDesktop` 与 `Scripts/build-app.sh` 均 exit 0；后续 R1–R6 真实鼠标/右键菜单矩阵因屏幕锁定（`CGSSessionScreenIsLocked=1`）顺延至解锁会话执行，未跑通前本 Step 保持未勾选。

> 阶段 A 执行注记（2027-01-02）：当前会话 `axq session` 实测 `locked=1 trusted=1`（屏幕锁定），按硬规则未编译 GUI 投递工具、未投递任何鼠标键盘事件；Step 8.1 视觉/首屏 AX 坐标实测与 Step 8.2 D1–D15 顺延至解锁会话执行，未跑通前保持未勾选（`listRowInsets` 代码当前保持 `top: 8, leading: 16, bottom: 8, trailing: 16`，待解锁视觉核对后再决定是否微调）。

预期：Python 打印 `STATIC_TASK9_CHECKS_OK`；两个编译/打包命令 exit 0。随后在全新隔离库上执行下面 R1–R6（被测项全部用 `gui_driver`/`gcheck.py` 真实鼠标点击/修饰键点击；右键菜单弹出后菜单项从 `axq` 读 `AXMenuItem` 屏幕矩形中心点击，操作位置选在使菜单落在主窗口矩形内）：

| 编号 | 操作 | 预期观察 |
| --- | --- | --- |
| R1 | 收集箱连续对 5 个不同任务行的标题文字中心真实点击 | 5/5 次详情 header 立即变为对应 `任务 #<id>` 且 `taskSelection` 恰为该行（`taskSelection` 驱动行高亮） |
| R2 | 右键收集箱第 2 行弹出菜单，用 `axq find` 读菜单项 | 菜单含原有项、`取消任务`、末尾分组分隔后的 `删除任务…`（`取消任务` 与删除项分组区分）；点击菜单 `删除任务…` 弹窗口根确认框（未点菜单项前 `taskCount` 不变） |
| R3 | 取消上述弹窗后再右键 → 点 `删除任务…` → 弹窗确认 `永久删除` | 只删该行，`task` exit 2 `not_found`，`Backups/AutoDelete` 新增自洽备份；删除后选中集与详情按 `.afterBatchDelete` 收敛 |
| R4 | 依次在清单、日计划、周计划、月计划各选一行右键核对 | 五类主任务行右键都含 `删除任务…`；周/月 `DisclosureGroup` label 行点击标题/`#id` 或右键正常选中/弹菜单且不强制展开折叠组 |
| R5 | 周/月计划展开 `DisclosureGroup` 箭头，对展开的「关联日行动」行右键点 `删除任务…` 确认；再对另一行动按钮正文真实点击 | 关联行动右键含 `查看详情` 与固定文案 `删除任务…`（不受外层多选影响 N）；确认只删该行动、父目标保留（CLI 核对）；正文点击走 `openRelatedTaskDetail` 打开该行动详情且外层行选中集按规则清空 |
| R6 | 多选 3 行后核对行勾选、行上移/下移按钮与右键菜单项 `en=` 并按 `⌘↑` | 三行同步高亮；勾选与上下移按钮禁用；右键菜单中「取消任务/安排到日期/移动到清单/上移/下移」均禁用，`删除 3 个任务…` 可用；按 `⌘↑` 后 CLI 核对顺序与 `position` 不变；多选时 `g disabled` 摘要/入口状态一致 |

## Task 10：文档回写、全量自动门禁与白名单/禁改文件机器核对

**涉及文件**：只允许修改 `README.md`、`docs/architecture.md`、`docs/roadmap.md`、`docs/superpowers/specs/2027-01-01-lovelife-task-delete-design.md`（仅头部加一行扩展说明）与本任务两份设计/计划文档。文档内测试数一律用**实际 `swift test` 输出值**（预期 78，未实测前不得写死）。

### - [x] Step 10.1（回写三份既有主文档与 #20 设计扩展注记）

以下文档回写的公共定句（README 桌面/CLI 两句边界、`architecture.md` 的 `@discardableResult` 确定句与纯值模型注记、`--fields` 适用范围、#20 注记整行、以及 `docs/roadmap.md` 的回写范围句）在两份文档中逐字相同，按下面整段执行：

文档回写的精确公共口径（README、`architecture.md` 与 #20 注记共用以下定句，Plan Step 10.1 与本表一致执行）：

- README 删除与备份说明必须把桌面和 CLI 明确拆成两句（紧接删除/多选说明后原样写入）：「桌面所有永久删除均有确认弹窗并在删除前自动备份（恢复为整库回滚）。」「CLI `delete` 为供脚本/Agent 使用的非交互命令，不弹确认也不自动写备份，重要批量清理前请先执行 `lovelife backup`。」同时把第 25 行旧的「详情面板底部」与「循环逐个 `delete`」改为详情「状态与时间」区/右键删除、Shift/⌘ 多选与当前列表 `⌘A`、多 ID `delete <id> [<id>...]` 严格原子契约（任一缺失 `not_found` 整批回滚），`0.1.0` 版本号不改。

- `architecture.md`：将 `docs/architecture.md` 第 26 行那句「以下方法均属于 public actor PlannerService；add、reschedule 与 deleteTask 带 discardableResult」（原文已核对：`docs/architecture.md` 第 26 行）整句替换为下面这一行精确 Markdown 文本：

```markdown
以下方法均属于 `public actor PlannerService`；`add`、`reschedule`、`deleteTask`、`deleteTasks` 与 `makeDeleteSafetyBackup` 带 `@discardableResult`。
```

- `architecture.md`：在 Core 模型/职责说明处补一句：`TaskSelectionState` 是仅依赖 Foundation 的纯值选择模型（持有选中 ID 集合与范围选择锚点），不含 SwiftUI、SQLite 或 `PlannerService` 写规则。

- `architecture.md` 删除空数组契约写「`deleteTasks(ids: [])` 返回 `[]`、零业务数据写入（不写任务与事件行）」，CLI 说明中 `--fields` 适用范围写准：`task`/`list`/`list-tasks` 不支持 `--fields`，只有 `day`/`week`/`month`/`range`/`overdue` 支持 `--fields`（示例 `--fields id,title`）。 删除行 ID 退出码规则同步写准：`0`（如 `delete 0`）或经 `--` 传入的负数（如 `delete -- -1`）传给 Core 因目标不存在报 `not_found` exit 2（与 #20 原行为一致）；未加 `--` 的负数形式（如 `delete -1`）因 `-` 前缀被 CLI 当非法 flag 报 `usage` exit 2；非整数/小数/Int64 溢出、0 个位置参数、未知 flag 或不支持的 `--fields` 等参数错误均报 `usage` exit 2。

- #20 设计（`docs/superpowers/specs/2027-01-01-lovelife-task-delete-design.md`）仅在头部状态引用块新增下面一行完整 Markdown 文本（说明句遵循审阅定稿措辞）：

```markdown
> - 扩展说明（2027-01-02，LL #23）：本文桌面详情删除入口位置、详情滚动容器、确认弹窗挂载方式及右键菜单/多选范围口径均由该设计（[LL #23 设计文档](2027-01-02-lovelife-task-delete-ux-batch-design.md)，文件名 `2027-01-02-lovelife-task-delete-ux-batch-design.md`）扩展取代；历史验收记录正文保持不变。
```

- `roadmap.md`：仅更新当前状态描述与 #23 增量交付记录（当前 `Scripts/check.d` 已包含 `90-task-delete-batch.sh`；详情与多选摘要根容器改用 `List`（任务行列表保持 `ScrollView + LazyVStack`）；如实写明 `swift test` 78 项全绿（含新增 16 项）、`Scripts/check.sh` 含 `80`/`85`/`90` 已在解锁会话完整一次运行 exit 0、R1–R4 用真实 `CGEvent` 实测通过、300 条批量性能表述（实测毫秒级）及 H0 `HostingScrollView.PlatformGroupContainer` 重写 `hitTest` 与约 53pt AX 几何偏移根因；明确脚本 D/G 全量合成事件矩阵未完整执行（D1–D15 与其余 G 场景脚本合成事件未全量跑完、未冒充脚本通过）、改由主公人工真实鼠标手测替代且主公人工手测全部通过（外部删除后按 `⌘R` 刷新属既定设计口径并已实测确认），并记录集中代码审阅与定点返修（`b333a6d`、`e9859f6`）及最终 `Scripts/check.sh` 完整复跑 exit 0 已完成）；#18 历史 `62` 项测试与当时 `10`–`85` 子脚本范围记录（第 29 行及返修收口历史行）不改写，不改动其他待办状态口径。

补充各文件的落位与一致性细节：

1. `README.md`：第 25 行附近替换旧删除描述（不再说「详情面板底部」或建议循环逐个 `delete`）为上方的右键/详情「状态与时间」区删除、Shift/⌘/`⌘A` 多选（`⌘A` 限当前列表完整数组，输入框聚焦时不抢文本全选）、一次确认弹窗（含整库备份与整库回滚提示文案含义）与 CLI `lovelife [--json] delete <id> [<id>...]` 契约；紧接写入上方指定的桌面与 CLI 备份边界两句原文（明确桌面恢复为整库回滚，CLI 不弹确认也不自动写备份、先 `lovelife backup`）。第 48 行附近 `swift test` 测试数改为本次实测值（预期 78），子脚本说明补上 `90-task-delete-batch.sh`（保留 `80`/`85` 提及可并列写 `80`/`85`/`90`）；`0.1.0` 版本号与其他段落不改。
2. `docs/architecture.md`（保留 `## CLI` 标题与锚点、18 个 `PlannerError` 映射总数与 `version` 0.1.0 说明不变）：
   - 执行上方指定的 `@discardableResult` 整句替换与 `TaskSelectionState` 纯值选择模型注记。
   - 公开接口表「删除」行保留 `deleteTask(id:)` 并补 `deleteTasks(ids:)`：单事务严格原子、按输入首次出现顺序去重并返回删除前快照数组、空数组返回 `[]` 且**零业务数据写入（不写任务与事件行）**、任一 ID 不存在抛 `notFound` 整批回滚；解除引用顺序为先全部存活行 goal 解引用写 `goal_changed`（按存活 taskID 升序）后全部存活行 parent 解引用写 `parent_changed`（按存活 taskID 升序），`revision` 各 +1（同一行双解除 +2），被删行自身事件删除后删行；不级联删子任务/行动，不动清单/复盘/数字。「本地保护」行补 `makeDeleteSafetyBackup(toDirectory:keepLast:)`。
   - 备份与恢复小节补：桌面所有永久删除前自动在 `<数据目录>/Backups/AutoDelete/` 生成 Online Backup 一致性整库备份（`LoveLife-AutoDelete-` 前缀、`0700`/`0600`、自洽单文件无残留非空 `-wal`，与 `validateBackupFile`/`restore` 预检完全兼容）；只清该目录内该完整前缀普通非符号链接文件并保留最近 20 份（裁剪循环 `guard old.url.path != info.path else { continue }` 绝不删本次刚生成的当前备份），绝不清手动备份或其他目录文件；备份失败桌面中止删除（fail closed）。明确恢复语义是**整库回滚到备份时点**（不是单任务撤销，备份后其他新增/修改也会回退，恢复前仍有二次确认）；CLI `delete` 本身不自动写备份（与 README 两句一致，CLI 重要清理前显式 `lovelife backup`）。
   - CLI 命令表「删除」行改 `delete <id> [<id>...]` 并写清单 ID 单对象/多 ID 数组、去重保序、严格 `not_found` 整批回滚、`usage`/`not_found`/`storage_unavailable` 退出码与 stdout 空规则及 Agent 先读后确认纪律（ID 退出码写准：`delete 0`/`delete -- -1` 报 `not_found` exit 2，`delete -1` 因 `-` 前缀被当非法 flag 报 `usage` exit 2）（写明 `--fields` 只适用 `day`/`week`/`month`/`range`/`overdue`，示例 `--fields id,title`）；`not_found` 行补批量删除部分 ID 缺失整批回滚；批量确认小节明确 `applyBatch`/`BatchOperation` 不含 `delete`。
3. `docs/roadmap.md`：严格按上方指定的 `roadmap.md` 回写范围句执行（当前状态行的测试数改实测预期 78、新增 #23 增量记录写明当前 `Scripts/check.d` 含 `90-task-delete-batch.sh`，**第 29、50 行历史 #18 实测记录保留 62 与当时子脚本范围不改写**），并写明根因修复与桌面 GUI 验收证据（区分已自动实测与隔离库真实事件核对结果，不夸大未验证项）。
4. `docs/superpowers/specs/2027-01-01-lovelife-task-delete-design.md`：仅在文件顶部状态引用块新增上方 markdown 代码块中给出的那一整行扩展说明，其他历史正文与「实现与偏差记录」逐字不动。

### - [x] Step 10.2（回写本任务设计/计划的勾选与实测记录）

- 把本文中**已实际执行并验证通过**的 Step 勾选框从 `- [ ]` 改为 `- [x]`；未执行或未通过的 Step 保持 `- [ ]` 并在下方如实说明原因（严禁把未验证项勾成已完成）。
- 在本文末尾追加「## 执行记录（实现阶段回填）」小节，逐 Cycle 粘贴真实红命令与失败关键行、绿命令与 `swift test` 实测行（含最终测试数与性能实测 ms）、`Scripts/check.sh` 与 `90/85/70` 结果、GUI 核对通过编号与截图目录（仓库外 `/tmp` 路径）。
- 在设计文档末尾新增「## 实现与偏差记录（实现阶段回填）」，记录相对设计的任何合理偏差（如 `listRowInsets` 视觉微调数值）及原因；若契约无偏差明确写「契约无偏差，全部签名/CLI/白名单/测试名按契约实现」。

### - [x] Step 10.3（全量门禁、白名单与禁改文件机器核对）

先运行全量命令：

```sh
swift build
swift test
Scripts/check.sh
swift build --product LoveLifeDesktop
Scripts/build-app.sh
git diff --check
git diff --cached --check
test "$("$PWD/.build/debug/lovelife" --json version | plutil -extract version raw -o - -)" = "0.1.0"
grep -A1 CFBundleShortVersionString Scripts/build-app.sh | grep -q '0.1.0'
! grep -R -nE '/[U]sers/' README.md docs/architecture.md docs/roadmap.md docs/superpowers/specs/2027-01-01-lovelife-task-delete-design.md docs/superpowers/specs/2027-01-02-lovelife-task-delete-ux-batch-design.md docs/superpowers/plans/2027-01-02-lovelife-task-delete-ux-batch-plan.md
```

> 阶段 A 执行注记（2027-01-02）：下方 Python 白名单/禁改脚本（输出 `WHITELIST_OK`）、“6 份文档不含本机用户目录绝对路径”检查（正则见 Step 10.3 命令，此处避免直接嵌入该字面串）、`git diff --check`、`git diff --cached --check`、`0.1.0`/`CFBundleShortVersionString` 版本断言均已实测 exit 0；`swift build`、`swift test`（78 项）、`swift build --product LoveLifeDesktop`、`Scripts/build-app.sh` 均 exit 0。`Scripts/check.sh`（含 `80` GUI 启动）因屏幕锁定顺延至解锁会话执行，未跑通前本 Step 保持未勾选。

> 最终实测注记（2027-01-02）：上方阶段 A 注记为锁屏时历史记录。最终文档回填提交上已机器实测通过：`Scripts/check.sh` 完整一次 exit 0（含 `swift build`、`swift test` `Test run with 78 tests passed`、全部 `check.d` 子脚本含 `80`/`85`/`90` 及总结行 `CLI JSON, persistence, integrity and exit codes passed.`），`swift build` exit 0，下方 `WHITELIST_OK` 白名单/禁改 Python 核对、Step 7.2/9.2 静态 Python 检查、`git diff --check fa1d66e HEAD` 与 `! grep -R -F '|| true' Scripts/check.d` 均 exit 0 通过，故补勾 `- [x]`。

白名单计数核对式：23 = 5 新建 + 12 源码/脚本 + 6 文档（即新建 5 个、修改源码与脚本 12 个、修改文档 6 个，共 23 个允许路径）

「重试」按钮改名依赖核查（本轮已实测只读 Grep）：`Scripts/` 目录含「重试」匹配 **0** 处、`Tests/` 目录含「重试」匹配 **0** 处（无任何脚本/测试断言依赖该按钮文字）；`docs/` 白名单外只有 2026-12-27 历史计划/技术设计文档散文提及早期「重试」按钮（3 处散文描述、非可执行断言，本次不改历史文档）。因此按钮文字改为「重新读取」无断言破坏。

再执行下面这段 Python 核对脚本（直接贴到 `python3 - <<'PY' ... PY` 执行；`ALLOWED` 集合与本文 Interfaces 白名单三类完全一致，共 **23** 个允许路径）：

```python
import re
import subprocess

ALLOWED_LIST = ['README.md', 'Scripts/check.d/85-task-delete.sh', 'Scripts/check.d/90-task-delete-batch.sh', 'Sources/LoveLifeCLI/CLI+Tasks.swift', 'Sources/LoveLifeCLI/LoveLifeCLI.swift', 'Sources/LoveLifeCore/PlannerService+Backup.swift', 'Sources/LoveLifeCore/PlannerService+Deletion.swift', 'Sources/LoveLifeCore/Store+Deletion.swift', 'Sources/LoveLifeCore/TaskSelectionState.swift', 'Sources/LoveLifeDesktop/PeriodPlanView.swift', 'Sources/LoveLifeDesktop/PlannerStore.swift', 'Sources/LoveLifeDesktop/PlannerView.swift', 'Sources/LoveLifeDesktop/ProtectionMenuView.swift', 'Sources/LoveLifeDesktop/TaskDetailView.swift', 'Sources/LoveLifeDesktop/TaskRowView.swift', 'Sources/LoveLifeDesktop/TaskSelectionSummaryView.swift', 'Tests/LoveLifeCoreTests/BatchDeletionTests.swift', 'Tests/LoveLifeCoreTests/TaskSelectionStateTests.swift', 'docs/architecture.md', 'docs/roadmap.md', 'docs/superpowers/plans/2027-01-02-lovelife-task-delete-ux-batch-plan.md', 'docs/superpowers/specs/2027-01-01-lovelife-task-delete-design.md', 'docs/superpowers/specs/2027-01-02-lovelife-task-delete-ux-batch-design.md']
ALLOWED = set(ALLOWED_LIST)
BASELINE = 'fa1d66edbeec4505d4f04fad32c8744db234a92a'
assert len(ALLOWED) == 23

def git(*args):
    return subprocess.check_output(["git"] + list(args), text=True).strip()

committed = set(filter(None, git("diff", "--name-only", BASELINE, "HEAD").splitlines()))
uncommitted = set(filter(None, git("diff", "--name-only", "HEAD").splitlines())) | set(
    filter(None, git("ls-files", "--others", "--exclude-standard").splitlines())
)
changed = committed | uncommitted
extra = changed - ALLOWED
assert not extra, f"越界改动文件: {sorted(extra)}"
for p in changed:
    assert not p.endswith((".sqlite", ".png", ".jpg", ".icns")), f"二进制/数据库产物入变更: {p}"

cli_path = "Sources/LoveLifeCLI/LoveLifeCLI.swift"
src = open(cli_path).read()
assert 'private let version = "0.1.0"' in src, "version 常量行被删改"
for rng in (["HEAD"], [BASELINE, "HEAD"]):
    d = subprocess.check_output(["git", "diff", "-U0", *rng, "--", cli_path], text=True)
    for line in d.splitlines():
        if line.startswith(("+++", "---")):
            continue
        if line.startswith(("+", "-")):
            assert "delete" in line, f"LoveLifeCLI.swift 非 delete 帮助行被改动: {line}"

p85 = "Scripts/check.d/85-task-delete.sh"
for rng in (["HEAD"], [BASELINE, "HEAD"]):
    d = subprocess.check_output(["git", "diff", "-U0", *rng, "--", p85], text=True)
    minus = [l for l in d.splitlines() if l.startswith("-") and not l.startswith("---")]
    plus = [l for l in d.splitlines() if l.startswith("+") and not l.startswith("+++")]
    assert minus in ([], ["-expect_err 2 usage delete 1 2"]), f"85 删除行异常: {minus}"
    assert plus in ([], ["+expect_err 2 not_found delete 999991 999992"]), f"85 新增行异常: {plus}"

explicit_forbidden = [
    "Package.swift", "Sources/LoveLifeCore/Models.swift", "Sources/LoveLifeCore/Migrations.swift",
    "Sources/LoveLifeCore/PlannerError.swift", "Sources/LoveLifeCore/BatchOperations.swift",
    "Scripts/build-app.sh", "Scripts/check.sh", "Scripts/install-app.sh",
    "Scripts/check.d/70-release-consistency.sh",
    "Sources/LoveLifeDesktop/InboxView.swift", "Sources/LoveLifeDesktop/ListTasksView.swift",
    "Sources/LoveLifeDesktop/DayPlanView.swift", "Tests/LoveLifeCoreTests/DeletionTests.swift",
]
assert not (set(explicit_forbidden) & changed), f"禁改文件被改: {set(explicit_forbidden) & changed}"

pe = open("Sources/LoveLifeCore/PlannerError.swift").read()
cases = re.findall(r"^    case [A-Za-z0-9]+$", pe, flags=re.M)
assert len(cases) == 18, f"PlannerError case 数 = {len(cases)} != 18"

bad_pair = "||" + " true"
import glob as _glob
for _sp in _glob.glob("Scripts/check.d/*.sh"):
    assert bad_pair not in open(_sp).read(), f"脚本含吞失败拼接: {_sp}"
print("WHITELIST_OK", len(changed), "changed paths, all within 23 allowed paths")

```

预期：白名单脚本输出 WHITELIST_OK 字样 且退出码为 0；任何越界路径、`PlannerError` 数量非 18、版本行被改、`85` 超 1 行改动、`LoveLifeCLI.swift` 改动超 `delete` 帮助行都会抛出断言失败使脚本非零退出。若因误改禁改文件导致失败，用 `git checkout -- <误改路径>`（仅限明确是你本阶段误改且确认无他人未保存改动的禁改文件——按 AGENTS 禁止覆盖他人改动，先 `git diff` 确认内容确属你的改动）或 `git restore` 精确还原误改后重跑至通过，绝不把误改带进提交。


---

## Task 11：完整隔离库 GUI 验收矩阵（真实事件）、截图回填、Draft PR 与停止

**涉及文件**：仓库内只更新白名单内需要回填实测值的文档/计划勾选（见 Step 10.2，若已在 Task 10 回填则本步只核对无新增未验证夸大）；所有 GUI 工具、截图、临时数据库与 PR 正文草稿一律写在仓库外 `/tmp` 临时目录，**绝不 `git add` 仓库外文件、绝不把截图或 `.sqlite` 放进仓库**。

### - [ ] Step 11.1（安全闸：屏幕解锁与权限检查 + 编译 GUI 工具到 `/tmp`）

> 最终验收注记（2027-01-02）：R1–R4 脚本实测期间已在解锁会话使用编译至 `/tmp` 的 GUI 驱动工具；本 Step 作为完整脚本化 GUI 矩阵前置步骤保持 `- [ ]` 不勾选，后续完整矩阵的桌面交互验收已由主公人工真实鼠标验收通过替代，脚本未全量执行。

屏幕锁定下 AX 只能读到锁屏代理元素（本阶段收尾实测当屏幕锁定 `CGSSessionScreenIsLocked=1`、`loginwindow` 前置时，连未改动的基线 App 也读不到窗口内容）。因此编译 `gui_driver`、`axq`、`axact` 三个 Swift 工具并准备 `gcheck.py`（`axact.swift` 为本轮新增源码，以本步骤 `swiftc` 编译通过为准，其余三个工具源码已在第一阶段验证；`axq` **刻意不提供 `AXPress`/`press` 子命令**，从工具层面防止用 `AXPress` 冒充被测鼠标点击）：

1. 把 `gui_driver.swift` 源码（下方）写入 `/tmp/ll23-gui-tools/gui_driver.swift`。
2. 把 `axq.swift` 源码（下方）写入 `/tmp/ll23-gui-tools/axq.swift`。
3. 把 `gcheck.py`（下方）写入 `/tmp/ll23-gui-tools/gcheck.py` 并 `chmod +x`；同时把 `axact.swift`（下方紧接的工具源码）用 Write 工具写入 `/tmp/ll23-gui-tools/axact.swift`。
4. 执行编译与安全检查：

`axact.swift` 完整源码（提供 `actions` 只读 `AXUIElementCopyActionNames` 检查与 `press` 明确对指定链层执行 `AXUIElementPerformAction` 并报告 `error_raw`/`is_kAXErrorSuccess`）：

```swift
import Cocoa
import ApplicationServices

// Read-only AX action inspector + explicit AXPress runner (lives in /tmp only, never committed).
// Usage:
//   axact actions <pid> <labelSubstring>        -> prints chain actions via AXUIElementCopyActionNames and HAS_AX_PRESS / FIRST_PRESS_IDX
//   axact press <pid> <labelSubstring> <chainIdx> -> calls AXUIElementPerformAction("AXPress") on that exact chain level and prints error_raw / is_kAXErrorSuccess

func copyAttr(_ el: AXUIElement, _ key: String) -> Any? {
    var v: CFTypeRef?
    guard AXUIElementCopyAttributeValue(el, key as CFString, &v) == .success else { return nil }
    return v
}

func labelOf(_ el: AXUIElement) -> String {
    if let s = copyAttr(el, kAXValueAttribute as String) as? String, !s.isEmpty { return s }
    if let s = copyAttr(el, kAXTitleAttribute as String) as? String { return s }
    return ""
}

func collectTexts(_ el: AXUIElement, depth: Int, out: inout [AXUIElement]) {
    if depth > 35 { return }
    let role = copyAttr(el, kAXRoleAttribute as String) as? String ?? ""
    if role == "AXStaticText" { out.append(el) }
    if let kids = copyAttr(el, kAXChildrenAttribute as String) as? [AXUIElement] {
        for k in kids { collectTexts(k, depth: depth + 1, out: &out) }
    }
}

func chainFor(_ pid: pid_t, _ needle: String) -> [AXUIElement] {
    let app = AXUIElementCreateApplication(pid)
    var texts: [AXUIElement] = []
    collectTexts(app, depth: 0, out: &texts)
    var matches: [(CGFloat, CGFloat, AXUIElement)] = []
    for t in texts where labelOf(t).contains(needle) {
        var pos = CGPoint.zero
        if let pObj = copyAttr(t, kAXPositionAttribute as String) {
            AXValueGetValue(pObj as! AXValue, .cgPoint, &pos)
        }
        matches.append((pos.y, pos.x, t))
    }
    matches.sort { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }
    guard let first = matches.first?.2 else { return [] }
    var chain: [AXUIElement] = [first]
    var cur = first
    var n = 0
    while n < 8, let pObj = copyAttr(cur, kAXParentAttribute as String) {
        let parent = pObj as! AXUIElement
        let role = copyAttr(parent, kAXRoleAttribute as String) as? String ?? ""
        chain.append(parent)
        if role == "AXWindow" || role == "AXApplication" { break }
        cur = parent
        n += 1
    }
    return chain
}

func actionNames(_ el: AXUIElement) -> [String] {
    var names: CFArray?
    guard AXUIElementCopyActionNames(el, &names) == .success, let arr = names as? [String] else { return [] }
    return arr
}

let args = CommandLine.arguments
guard args.count >= 4, let pid = pid_t(args[2]) else { exit(2) }
let chain = chainFor(pid, args[3])
guard !chain.isEmpty else { print("TARGET_NOT_FOUND"); exit(3) }

switch args[1] {
case "actions":
    var firstPress = -1
    for (idx, el) in chain.enumerated() {
        let role = copyAttr(el, kAXRoleAttribute as String) as? String ?? ""
        let names = actionNames(el)
        print("idx=\(idx) role=\(role) actions=\(names.joined(separator: ","))")
        if firstPress == -1 && names.contains("AXPress") { firstPress = idx }
    }
    print("HAS_AX_PRESS=\(firstPress >= 0 ? 1 : 0) FIRST_PRESS_IDX=\(firstPress)")
case "press":
    guard args.count >= 5, let idx = Int(args[4]), chain.indices.contains(idx) else {
        print("BAD_CHAIN_INDEX")
        exit(2)
    }
    let err = AXUIElementPerformAction(chain[idx], "AXPress" as CFString)
    let raw = Int(err.rawValue)
    let ok = (err == .success)
    let sym = ok ? "kAXErrorSuccess" : (raw == -25206 ? "kAXErrorActionUnsupported" : "OTHER_AX_ERROR")
    print("error_raw=\(raw) is_kAXErrorSuccess=\(ok ? 1 : 0) symbolic=\(sym)")
default:
    exit(2)
}
```

```sh
mkdir -p /tmp/ll23-gui-tools
swiftc -O /tmp/ll23-gui-tools/gui_driver.swift -o /tmp/ll23-gui-tools/gui_driver
swiftc -O /tmp/ll23-gui-tools/axq.swift -o /tmp/ll23-gui-tools/axq
swiftc -O /tmp/ll23-gui-tools/axact.swift -o /tmp/ll23-gui-tools/axact
export AXQ_BIN=/tmp/ll23-gui-tools/axq
export GUI_DRIVER_BIN=/tmp/ll23-gui-tools/gui_driver
export AXACT_BIN=/tmp/ll23-gui-tools/axact
"$AXQ_BIN" session
```

安全闸规则：`"$AXQ_BIN" session` 必须输出 `locked=0 trusted=1`。**若 `locked=1` 或 `trusted=0`**：
- 立刻停止一切 GUI 鼠标/键盘步骤，**严禁**尝试解锁屏幕、绕过锁屏、向 `loginwindow` 或密码框发送任何事件，也严禁退回用 `AXPress` 冒充被测点击伪造 GUI 证据。
- Core/CLI/`Scripts/check.sh` 等不依赖 GUI 的验收照常完成并如实记录；随后通过 `orca orchestration ask --from <你的 session id> --question '...'` 向协调者 Siri 说明「桌面会话当前锁屏（或缺 AX 权限），完整 GUI 矩阵已就绪但需解锁后执行」，结束回合等待唤醒；或在收到明确指示后再继续 GUI 部分。

`gui_driver.swift` 关键锁屏自检与鼠标键盘投递函数及 `key` 分支代码段（与下方完整源码逐字对应，也与设计文档 §9.3 中的该代码段逐字一致）：

```swift
// 以下函数与 key 分支摘自本计划/设计所列 gui_driver.swift 完整源码（逐字对应；所有鼠标 down/up 走同一个 postMouse，所有键盘事件走 postKeyEvent）
func isScreenLocked() -> Bool {
    guard let d = CGSessionCopyCurrentDictionary() as? [String: Any] else { return true }
    guard let v = d["CGSSessionScreenIsLocked"] else { return false }
    if let n = v as? NSNumber { return n.intValue != 0 }
    if let b = v as? Bool { return b }
    return true
}

func guardScreenUnlocked() {
    if isScreenLocked() {
        FileHandle.standardError.write("ABORT_SCREEN_LOCKED screen is locked, no event posted\n".data(using: .utf8)!)
        exit(4)
    }
}

func postKeyEvent(_ code: CGKeyCode, _ down: Bool, _ flags: CGEventFlags) {
    guardScreenUnlocked()
    let ev = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
    ev.flags = flags
    ev.post(tap: .cghidEventTap)
}

func postMouse(_ type: CGEventType, _ pt: CGPoint, _ button: CGMouseButton, _ flags: CGEventFlags) {
    guardScreenUnlocked()
    let src = CGEventSource(stateID: .hidSystemState)
    let ev = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: pt, mouseButton: button)!
    ev.setIntegerValueField(.mouseEventClickState, value: 1)
    ev.flags = flags
    ev.post(tap: .cghidEventTap)
}

case "key":
    guard args.count >= 4, let code = UInt16(args[3]) else { exit(2) }
    guardScreenUnlocked()
    activatePid(pid)
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
        FileHandle.standardError.write("ABORT_KEY frontmost mismatch\n".data(using: .utf8)!)
        exit(3)
    }
    let flags = parseFlags(args.dropFirst(4))
    if flags.contains(.maskShift) {
        postKeyEvent(56, true, [.maskShift])
    }
    if flags.contains(.maskCommand) {
        postKeyEvent(55, true, flags)
    }
    usleep(40_000)
    postKeyEvent(CGKeyCode(code), true, flags)
    usleep(40_000)
    postKeyEvent(CGKeyCode(code), false, flags)
    if flags.contains(.maskShift) {
        postKeyEvent(56, false, flags.subtracting(.maskShift))
    }
    if flags.contains(.maskCommand) {
        postKeyEvent(55, false, [])
    }
    usleep(150_000)
    print("KEY_OK code=\(code) flags=\(flags.rawValue)")
```


`gui_driver.swift` 全文（已包含统一 `clickState=1`、修饰键释放 flags 与每次投递前锁屏自检）：

```swift
import Cocoa
import CoreGraphics

// LoveLife #23 GUI verification helper (lives outside the repo; never committed).
// Safety: screen-lock check before EVERY CGEvent post; click/rclick check frontmost PID and top layer-0 window owner;
// nclick (non-frontmost test only) skips activation/frontmost check but still requires top layer-0 window owner == target pid.
// Usage:
//   gui_driver windows <pid>
//   gui_driver click <pid> <x> <y> [shift] [cmd]
//   gui_driver rclick <pid> <x> <y>
//   gui_driver nclick <pid> <x> <y>
//   gui_driver key <pid> <keyCode> [cmd] [shift]
//   gui_driver shot <windowID> <out.png>

let args = CommandLine.arguments
guard args.count >= 3, let pid = pid_t(args[2]) else {
    FileHandle.standardError.write("usage error\n".data(using: .utf8)!)
    exit(2)
}
let cmd = args[1]

func windowsOnScreen() -> [[String: Any]] {
    (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
}

func topOwnerPid(at point: CGPoint) -> Int? {
    for w in windowsOnScreen() {
        guard let boundsDict = w[kCGWindowBounds as String] as? [String: CGFloat],
              let b = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
              let layer = w[kCGWindowLayer as String] as? Int, layer == 0,
              let owner = w[kCGWindowOwnerPID as String] as? Int else { continue }
        if b.contains(point) { return owner }
    }
    return nil
}

func activatePid(_ target: pid_t) {
    guard let app = NSRunningApplication(processIdentifier: target) else { return }
    app.activate()
    usleep(250_000)
}

func parseFlags(_ list: ArraySlice<String>) -> CGEventFlags {
    var flags: CGEventFlags = []
    if list.contains("shift") { flags.insert(.maskShift) }
    if list.contains("cmd") { flags.insert(.maskCommand) }
    return flags
}

// [HELPERS-BEGIN]
func isScreenLocked() -> Bool {
    guard let d = CGSessionCopyCurrentDictionary() as? [String: Any] else { return true }
    guard let v = d["CGSSessionScreenIsLocked"] else { return false }
    if let n = v as? NSNumber { return n.intValue != 0 }
    if let b = v as? Bool { return b }
    return true
}

func guardScreenUnlocked() {
    if isScreenLocked() {
        FileHandle.standardError.write("ABORT_SCREEN_LOCKED screen is locked, no event posted\n".data(using: .utf8)!)
        exit(4)
    }
}

func postKeyEvent(_ code: CGKeyCode, _ down: Bool, _ flags: CGEventFlags) {
    guardScreenUnlocked()
    let ev = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
    ev.flags = flags
    ev.post(tap: .cghidEventTap)
}

func postMouse(_ type: CGEventType, _ pt: CGPoint, _ button: CGMouseButton, _ flags: CGEventFlags) {
    guardScreenUnlocked()
    let src = CGEventSource(stateID: .hidSystemState)
    let ev = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: pt, mouseButton: button)!
    ev.setIntegerValueField(.mouseEventClickState, value: 1)
    ev.flags = flags
    ev.post(tap: .cghidEventTap)
}
// [HELPERS-END]

switch cmd {
case "windows":
    for w in windowsOnScreen() {
        guard let owner = w[kCGWindowOwnerPID as String] as? Int, owner == Int(pid) else { continue }
        let num = w[kCGWindowNumber as String] as? Int ?? 0
        let title = w[kCGWindowName as String] as? String ?? ""
        let boundsDict = w[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
        let b = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) ?? .zero
        print("wid=\(num) title=\(title) rect=\(Int(b.origin.x)),\(Int(b.origin.y)),\(Int(b.width))x\(Int(b.height))")
    }
case "click", "rclick", "nclick":
    guard args.count >= 5, let x = Double(args[3]), let y = Double(args[4]) else { exit(2) }
    guardScreenUnlocked()
    let pt = CGPoint(x: x, y: y)
    if cmd != "nclick" {
        activatePid(pid)
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
            FileHandle.standardError.write("ABORT_CLICK frontmost mismatch\n".data(using: .utf8)!)
            exit(3)
        }
    }
    let frontBefore = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1
    guard let top = topOwnerPid(at: pt), top == Int(pid) else {
        FileHandle.standardError.write("ABORT_CLICK point \(pt) topOwner=\(String(describing: topOwnerPid(at: pt))) expected=\(pid)\n".data(using: .utf8)!)
        exit(3)
    }
    let flags = parseFlags(args.dropFirst(5))
    CGWarpMouseCursorPosition(pt)
    usleep(60_000)
    guardScreenUnlocked()
    if cmd == "rclick" {
        postMouse(.rightMouseDown, pt, .right, flags)
        usleep(70_000)
        postMouse(.rightMouseUp, pt, .right, flags)
    } else {
        postMouse(.leftMouseDown, pt, .left, flags)
        usleep(70_000)
        postMouse(.leftMouseUp, pt, .left, flags)
    }
    usleep(120_000)
    let frontAfter = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1
    if cmd == "nclick" {
        print("NCLICK_OK \(pt) frontBefore=\(frontBefore) frontAfter=\(frontAfter) flags=\(flags.rawValue)")
    } else {
        print("CLICK_OK \(pt) flags=\(flags.rawValue)")
    }
case "key":
    guard args.count >= 4, let code = UInt16(args[3]) else { exit(2) }
    guardScreenUnlocked()
    activatePid(pid)
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
        FileHandle.standardError.write("ABORT_KEY frontmost mismatch\n".data(using: .utf8)!)
        exit(3)
    }
    let flags = parseFlags(args.dropFirst(4))
    if flags.contains(.maskShift) {
        postKeyEvent(56, true, [.maskShift])
    }
    if flags.contains(.maskCommand) {
        postKeyEvent(55, true, flags)
    }
    usleep(40_000)
    postKeyEvent(CGKeyCode(code), true, flags)
    usleep(40_000)
    postKeyEvent(CGKeyCode(code), false, flags)
    if flags.contains(.maskShift) {
        postKeyEvent(56, false, flags.subtracting(.maskShift))
    }
    if flags.contains(.maskCommand) {
        postKeyEvent(55, false, [])
    }
    usleep(150_000)
    print("KEY_OK code=\(code) flags=\(flags.rawValue)")
case "shot":
    guard args.count >= 4 else { exit(2) }
    let wid = args[2]
    let out = args[3]
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    p.arguments = ["-x", "-o", "-l", wid, out]
    try p.run()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { exit(Int32(p.terminationStatus)) }
    print("SHOT_OK \(out)")
default:
    exit(2)
}
```

`axq.swift` 全文：

```swift
import Cocoa
import ApplicationServices

// LL #23 read-only AX helper (built into /tmp only, never committed).
// Intentionally has NO press/AXPress command: tested controls must be driven by real CGEvents via gui_driver.
// Usage:
//   axq session
//   axq find <pid> <substring>
//   axq setsize <pid> <x> <y> <w> <h>
//   axq focused <pid>

func copyAttr(_ el: AXUIElement, _ key: String) -> Any? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(el, key as CFString, &value) == .success else { return nil }
    return value
}

func clean(_ s: String) -> String {
    s.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "|", with: "/")
}

func labelOf(_ el: AXUIElement, role: String) -> String {
    let keys = role == "AXStaticText"
        ? [kAXValueAttribute as String, kAXTitleAttribute as String]
        : [kAXTitleAttribute as String, kAXValueAttribute as String, kAXDescriptionAttribute as String]
    for key in keys {
        if let s = copyAttr(el, key) as? String, !s.isEmpty { return clean(s) }
    }
    return ""
}

func rectOf(_ el: AXUIElement) -> CGRect? {
    guard let pObj = copyAttr(el, kAXPositionAttribute),
          let sObj = copyAttr(el, kAXSizeAttribute),
          CFGetTypeID(pObj as CFTypeRef) == AXValueGetTypeID(),
          CFGetTypeID(sObj as CFTypeRef) == AXValueGetTypeID() else { return nil }
    var p = CGPoint.zero
    var sz = CGSize.zero
    AXValueGetValue(pObj as! AXValue, .cgPoint, &p)
    AXValueGetValue(sObj as! AXValue, .cgSize, &sz)
    return CGRect(x: p.x, y: p.y, width: sz.width, height: sz.height)
}

let interesting: Set<String> = [
    "AXButton", "AXStaticText", "AXTextField", "AXTextArea",
    "AXMenuItem", "AXMenu", "AXWindow", "AXSheet", "AXCheckBox"
]

func collectLines(_ el: AXUIElement, depth: Int, out: inout [String]) {
    if depth > 35 { return }
    let role = copyAttr(el, kAXRoleAttribute) as? String ?? ""
    if interesting.contains(role) {
        let en = (copyAttr(el, kAXEnabledAttribute) as? Bool) ?? true
        let rectStr = rectOf(el).map { String(format: "%.1f,%.1f,%.1fx%.1f", $0.origin.x, $0.origin.y, $0.size.width, $0.size.height) } ?? "0,0,0x0"
        out.append("\(role) | en=\(en ? 1 : 0) | \(rectStr) | \(labelOf(el, role: role))")
    }
    if let kids = copyAttr(el, kAXChildrenAttribute) as? [AXUIElement] {
        for k in kids { collectLines(k, depth: depth + 1, out: &out) }
    }
}

func mainWindow(_ pid: pid_t) -> AXUIElement? {
    let app = AXUIElementCreateApplication(pid)
    if let wins = copyAttr(app, kAXWindowsAttribute) as? [AXUIElement], !wins.isEmpty {
        return wins.first { (copyAttr($0, kAXRoleAttribute) as? String) == "AXWindow" } ?? wins[0]
    }
    return nil
}

guard CommandLine.arguments.count >= 2 else { exit(2) }
let args = CommandLine.arguments
switch args[1] {
case "session":
    var locked = false
    if let d = CGSessionCopyCurrentDictionary() as? [String: Any], let v = d["CGSSessionScreenIsLocked"] as? Bool {
        locked = v
    }
    print("locked=\(locked ? 1 : 0) trusted=\(AXIsProcessTrusted() ? 1 : 0)")
case "find":
    guard args.count >= 4, let pid = pid_t(args[2]) else { exit(2) }
    let needle = args[3]
    var lines: [String] = []
    collectLines(AXUIElementCreateApplication(pid), depth: 0, out: &lines)
    for line in lines where needle.isEmpty || line.range(of: needle, options: .caseInsensitive) != nil {
        print(line)
    }
case "setsize":
    guard args.count >= 7, let pid = pid_t(args[2]), let win = mainWindow(pid) else { exit(2) }
    var pos = CGPoint(x: Double(args[3])!, y: Double(args[4])!)
    var sz = CGSize(width: Double(args[5])!, height: Double(args[6])!)
    if let pVal = AXValueCreate(.cgPoint, &pos) { AXUIElementSetAttributeValue(win, kAXPositionAttribute as CFString, pVal) }
    if let sVal = AXValueCreate(.cgSize, &sz) { AXUIElementSetAttributeValue(win, kAXSizeAttribute as CFString, sVal) }
    print("setsize done")
case "focused":
    guard args.count >= 3, let pid = pid_t(args[2]) else { exit(2) }
    let app = AXUIElementCreateApplication(pid)
    if let fObj = copyAttr(app, kAXFocusedUIElementAttribute) {
        let f = fObj as! AXUIElement
        let role = copyAttr(f, kAXRoleAttribute) as? String ?? ""
        print("\(role) | \(labelOf(f, role: role))")
    } else {
        print("none")
    }
default:
    exit(2)
}
```

`gcheck.py` 全文：

```python
#!/usr/bin/python3
"""LL #23 GUI acceptance helper (written under /tmp only, never committed).
Requires env LL_PID (test app pid). Uses axq (read-only AX) and gui_driver (PID-guarded CGEvents).
Usage: gcheck.py <subcommand> ...
"""
import json
import os
import re
import subprocess
import sys

AXQ = os.environ.get("AXQ_BIN", "/tmp/ll23-gui-tools/axq")
DRIVER = os.environ.get("GUI_DRIVER_BIN", "/tmp/ll23-gui-tools/gui_driver")
CLI = os.environ.get("LL_CLI", "")
SHOT_DIR = os.environ.get("LL_SHOT_DIR", "/tmp/ll23-gui-shots")
PID = os.environ.get("LL_PID", "")

def die(msg):
    sys.stderr.write("GCHECK_FAIL " + msg + "\n")
    sys.exit(1)

def run_out(args):
    r = subprocess.run(args, capture_output=True, text=True, timeout=30)
    return r.returncode, r.stdout, r.stderr

def ax_find(needle):
    rc, out, err = run_out([AXQ, "find", PID, needle])
    items = []
    for line in out.splitlines():
        parts = [p.strip() for p in line.split(" | ")]
        if len(parts) != 4:
            continue
        role, en_s, rect_s, label = parts
        m = re.match(r"^(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?),(\d+(?:\.\d+)?)x(\d+(?:\.\d+)?)$", rect_s)
        if not m:
            continue
        x, y, w, h = map(float, m.groups())
        items.append({"role": role, "en": en_s == "en=1", "x": x, "y": y, "w": w, "h": h,
                      "cx": x + w / 2, "cy": y + h / 2, "label": label, "raw": line})
    return items

def pick(needle, role=None, enabled_only=False):
    items = ax_find(needle)
    if needle.startswith("="):
        exact = needle[1:]
        items = [it for it in items if it["label"] == exact]
    else:
        items = [it for it in items if needle in it["label"] or needle in it["raw"]]
    if role:
        items = [it for it in items if it["role"] == role]
    if enabled_only:
        items = [it for it in items if it["en"]]
    items.sort(key=lambda it: (it["y"], it["x"]))
    return items

def need_pid():
    if not PID:
        die("LL_PID env is empty")

def main():
    need_pid()
    cmd = sys.argv[1]
    os.makedirs(SHOT_DIR, exist_ok=True)
    if cmd == "click":
        needle = sys.argv[2]
        role = sys.argv[3] if len(sys.argv) > 3 and not sys.argv[3].startswith("--") else None
        mods = [a for a in sys.argv[3:] if a in ("shift", "cmd")]
        hits = pick(needle, role, enabled_only=True)
        if not hits:
            die(f"no enabled target for click {needle!r} role={role}")
        it = hits[0]
        rc, out, err = run_out([DRIVER, "click", PID, str(round(it["cx"])), str(round(it["cy"]))] + mods)
        print(it["raw"])
        print(out.strip())
        if rc != 0:
            die(err.strip())
    elif cmd == "rclick":
        needle = sys.argv[2]
        role = sys.argv[3] if len(sys.argv) > 3 else None
        hits = pick(needle, role)
        if not hits:
            die(f"no target for rclick {needle!r}")
        it = hits[0]
        rc, out, err = run_out([DRIVER, "rclick", PID, str(round(it["cx"])), str(round(it["cy"]))])
        print(it["raw"])
        print(out.strip())
        if rc != 0:
            die(err.strip())
    elif cmd == "clickat":
        x, y = sys.argv[2], sys.argv[3]
        mods = [a for a in sys.argv[4:] if a in ("shift", "cmd")]
        rc, out, err = run_out([DRIVER, "click", PID, x, y] + mods)
        print(out.strip())
        if rc != 0:
            die(err.strip())
    elif cmd == "rclickat":
        rc, out, err = run_out([DRIVER, "rclick", PID, sys.argv[2], sys.argv[3]])
        print(out.strip())
        if rc != 0:
            die(err.strip())
    elif cmd == "key":
        code = sys.argv[2]
        mods = [a for a in sys.argv[3:] if a in ("shift", "cmd")]
        rc, out, err = run_out([DRIVER, "key", PID, code] + mods)
        print(out.strip())
        if rc != 0:
            die(err.strip())
    elif cmd == "find":
        for it in pick(sys.argv[2]):
            print(it["raw"])
    elif cmd == "count":
        print(len(pick(sys.argv[2])))
    elif cmd == "must":
        hits = pick(sys.argv[2])
        if not hits:
            die(f"expected AX item missing: {sys.argv[2]}")
        print("MUST_OK", len(hits), hits[0]["raw"])
    elif cmd == "must_not":
        hits = pick(sys.argv[2])
        if hits:
            die(f"expected absent AX item still present ({len(hits)}): {sys.argv[2]}\n" + hits[0]["raw"])
        print("MUST_NOT_OK", sys.argv[2])
    elif cmd == "disabled":
        hits = pick(sys.argv[2])
        if not hits or any(it["en"] for it in hits):
            die(f"expected all disabled for {sys.argv[2]}: {[h['raw'] for h in hits]}")
        print("DISABLED_OK", len(hits))
    elif cmd == "enabled":
        hits = pick(sys.argv[2], enabled_only=True)
        if not hits:
            die(f"expected enabled item missing for {sys.argv[2]}")
        print("ENABLED_OK", len(hits))
    elif cmd == "focused":
        rc, out, err = run_out([AXQ, "focused", PID])
        print(out.strip())
        if len(sys.argv) > 2 and sys.argv[2] not in out:
            die(f"focus mismatch, expected substring {sys.argv[2]} in {out}")
    elif cmd == "shot":
        name = sys.argv[2]
        rc, out, err = run_out([DRIVER, "windows", PID])
        m = re.search(r"wid=(\d+)", out)
        if not m:
            die("no window id for screenshot: " + out)
        path = os.path.join(SHOT_DIR, name + ".png")
        rc, out, err = run_out([DRIVER, "shot", m.group(1), path])
        if rc != 0:
            die(err.strip())
        print(path)
    elif cmd == "cli":
        cli_bin = CLI or die("LL_CLI env empty")
        args = [cli_bin, "--json"] + sys.argv[2:]
        r = subprocess.run(args, capture_output=True, text=True, timeout=30)
        print("rc=", r.returncode)
        if r.stdout.strip():
            print(r.stdout.strip())
        if r.stderr.strip():
            print("stderr:", r.stderr.strip())
    elif cmd == "cli_rc":
        cli_bin = CLI or die("LL_CLI env empty")
        want = int(sys.argv[2])
        args = [cli_bin, "--json"] + sys.argv[3:]
        r = subprocess.run(args, capture_output=True, text=True, timeout=30)
        if r.returncode != want or (want != 0 and r.stdout.strip()):
            die(f"cli {args} rc={r.returncode} want={want} stdout={r.stdout[:200]} stderr={r.stderr[:200]}")
        print(f"CLI_RC_OK {want} {sys.argv[3:]}")
    else:
        die("unknown subcommand " + cmd)

if __name__ == "__main__":
    main()

```

### - [ ] Step 11.2（隔离库构建首启、停止/启动当前目录块与生命周期规则）

> 最终验收注记（2027-01-02）：脚本化矩阵的固定生命周期块未全量执行（主公手测使用按 `e9859f6` 独立构建签名的隔离副本 `LL23手测副本`、独立 Bundle ID `local.lovelife.manualtest` 与完全隔离的临时数据目录），已由主公人工真实鼠标验收通过替代，脚本未全量执行，本 Step 保持 `- [ ]` 不勾选。

统一启停规则：所有 GUI 测试实例的初始首启、同库重启、换库测试与收尾进程终止，都严格按下方四个块及组合规则执行（与设计文档 §9.3 中的这一套块和散文**逐字相同**）。执行前先按 Step 11.1 导出 `AXQ_BIN`、`GUI_DRIVER_BIN` 与 `AXACT_BIN`。

**初始构建与全新环境首启块**（首次构建与准备全新隔离库并首启一次）：

```sh
# 初始构建与全新隔离环境首启块（含固定种子数据写入，启动前只写库一次）：
Scripts/build-app.sh
swift build --product lovelife
APP_BUNDLE="$PWD/.build/LoveLife.app"
APP_EXEC="$APP_BUNDLE/Contents/MacOS/LoveLifeDesktop"
test -x "$APP_EXEC"
case "$APP_EXEC" in /Applications/*) exit 1 ;; esac

LL_ROOT_TMP="$(mktemp -d /tmp/ll23-gui-accept.XXXXXX)"
LL_DATA_DIR="$LL_ROOT_TMP/data"
LL_SHOT_DIR="$LL_ROOT_TMP/shots"
mkdir -p "$LL_SHOT_DIR"
export LOVELIFE_DATA_DIR="$LL_DATA_DIR"
export LL_DATA_DIR LL_SHOT_DIR LL_ROOT_TMP
export LL_CLI="$PWD/.build/debug/lovelife"

for i in $(seq 1 30); do "$LL_CLI" --json add "收集箱虚构 $i" >/dev/null; done
TODAY=$(date +%F)
for i in $(seq 1 8); do "$LL_CLI" --json add "日计划种子 $i" --date "$TODAY" >/dev/null; done
"$LL_CLI" --json review-set week 2027-06-07 "虚构周复盘保留" >/dev/null
"$LL_CLI" --json number-set week 2027-06-07 keepnum 7 >/dev/null

LOVELIFE_DATA_DIR="$LL_DATA_DIR" "$APP_EXEC" &
LL_PID=$!
export LL_PID
sleep 3
ACTUAL_CMD=$(ps -ww -p "$LL_PID" -o command= | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
test "$ACTUAL_CMD" = "$APP_EXEC"
test -f "$LL_DATA_DIR/LoveLife.sqlite"
"$AXQ_BIN" setsize "$LL_PID" 80 60 1120 700
```

**停止当前测试实例块**（不改 `LL_DATA_DIR`、不启动新进程）：

```sh
OLD_CMD=$(ps -ww -p "$LL_PID" -o command= | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
test "$OLD_CMD" = "$APP_EXEC"
kill -TERM "$LL_PID"
i=0
while [ "$i" -lt 30 ] && kill -0 "$LL_PID" 2>/dev/null; do
  sleep 0.2
  i=$((i + 1))
done
if kill -0 "$LL_PID" 2>/dev/null; then
  echo "test instance still running after SIGTERM" >&2
  exit 1
fi
```

**启动当前 `LL_DATA_DIR` 块**（只启动与断言，不换目录、不造数）：

```sh
export LL_DATA_DIR
export LOVELIFE_DATA_DIR="$LL_DATA_DIR"
LOVELIFE_DATA_DIR="$LL_DATA_DIR" "$APP_EXEC" &
LL_PID=$!
export LL_PID
sleep 3
ACTUAL_CMD=$(ps -ww -p "$LL_PID" -o command= | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
test "$ACTUAL_CMD" = "$APP_EXEC"
test -f "$LL_DATA_DIR/LoveLife.sqlite"
"$AXQ_BIN" setsize "$LL_PID" 80 60 1120 700
```

生命周期启停组合规则（停止块与启动当前目录块都不改 `LL_DATA_DIR` 语义、不自带造数，按场景组合）：

1. **同库重启（G32）**：先执行上方「停止当前测试实例块」并确认退出码为 0（旧进程已退出）；保持 `LL_DATA_DIR` 完全不变，紧接着执行「启动当前 `LL_DATA_DIR` 块」。**不得新建目录、不得重跑含种子写入的第一块（初始构建首启块）**。
2. **换全新库（G06）**：先执行「停止当前测试实例块」；再执行下面换目录造数与故障就位片段；**最后**执行「启动当前 `LL_DATA_DIR` 块」。App 全程只启动一次且在故障文件就位之后：

```sh
LL_DATA_DIR="$(mktemp -d /tmp/ll23-gui-g06.XXXXXX)"
export LL_DATA_DIR
export LOVELIFE_DATA_DIR="$LL_DATA_DIR"
"$LL_CLI" --json add "G06保留任务甲" >/dev/null
"$LL_CLI" --json add "G06保留任务乙" >/dev/null
test -f "$LL_DATA_DIR/LoveLife.sqlite"
touch "$LL_DATA_DIR/Backups"
test -f "$LL_DATA_DIR/Backups"
```

   G06 清理故障恢复重启时同样**先执行「停止当前测试实例块」、再清理故障文件（删除普通文件 `Backups` 并恢复目录可用）、最后执行「启动当前 `LL_DATA_DIR` 块」，不换目录**。
3. **G38-a 专用冷启动数据准备**：先执行「停止当前测试实例块」；再执行下面 G38-a 专用片段（新建隔离 `LL_DATA_DIR`、export 后用 CLI 造当天 `.day(today)` 可见的 8 条日计划任务）；随后执行「启动当前 `LL_DATA_DIR` 块」。`setsize` 已在启动块内完成，启动之后**不做任何普通鼠标点击**，第一个鼠标动作直接对第 4 行标题做 Shift 点击：

```sh
LL_DATA_DIR="$(mktemp -d /tmp/ll23-gui-g38a.XXXXXX)"
export LL_DATA_DIR
export LOVELIFE_DATA_DIR="$LL_DATA_DIR"
TODAY=$(date +%F)
for i in $(seq 1 8); do "$LL_CLI" --json add "G38日计划虚构 $i" --date "$TODAY" >/dev/null; done
```

4. 测试全部结束后的收尾进程清理：执行上方「停止当前测试实例块」（核路径后 `kill -TERM` 并断言退出）来终止当前 `$LL_PID`；不按进程名杀进程、不碰其他路径进程，临时截图目录 `$LL_SHOT_DIR` 保留供审阅。

`gcheck.py` 用法速查（下文表格命令前缀 `g` 代指 `python3 /tmp/ll23-gui-tools/gcheck.py`，依赖当前 shell 已 `export` 的 `LL_PID`、`LOVELIFE_DATA_DIR`、`AXQ_BIN`、`GUI_DRIVER_BIN` 与 `LL_CLI`）：

- `g click <文本>`（默认找第一个 `label` 含文本的可用控件）/`g click =删除任务… AXButton`（`=文本` 前缀表示精确等于 label）/`g rclick <文本>`：用只读 `axq` 读 AX 屏幕矩形中心后调 `gui_driver click/rclick`（真实 `CGEvent`，内部统一 `clickState=1`，投递前自检屏幕未锁，并校验前台 PID 与点击点最上层窗口 owner PID）。
- 非激活点击（专供非前置窗口 G34 使用）：直接调 `"$GUI_DRIVER_BIN" nclick "$LL_PID" <x> <y>`（不执行 `activatePid`，但仍校验点击点最上层 `layer==0` 窗口 owner 是本测试 PID，每次投递前自检屏幕未锁且 `clickState=1`）。
- `g clickat <x> <y> [shift] [cmd]` / `g rclickat <x> <y>`：在指定屏幕坐标点击；修饰键用 `CGEvent.flags` 投递（§4.3 实测有效；G21b 另测真人 `flagsChanged` 早松路径）。
- `g key <keyCode> [cmd] [shift]`：常用键码：`0` = A（`cmd` 组合即 `⌘A`）、`1` = S（`cmd` 组合即 `⌘S`）、`53` = Esc、`48` = Tab（配 `shift` 为 `Shift+Tab`）、`49` = Space、`36` = Return、`126` = ↑（`cmd` 组合 `⌘↑`）、`15` = R（`cmd` 组合 `⌘R`）。`gui_driver key` 对修饰键 down/up 均设明确剩余 flags（释放 Shift 去掉 `.maskShift`，最后释放 Command 置 `[]`）。
- `g must <文本>`（断言存在）、`g must_not <文本>`（断言不存在）、`g count <文本>`（打印匹配数）、`g find <文本>`（打印匹配行 `role | en= | x,y,wxh | label`）、`g enabled <文本>`、`g disabled <文本>`（断言匹配控件全部 `en=0`）、`g focused <期望子串>`（断言焦点元素，如 `AXTextField`）。
- `g shot <文件名前缀>`：用非交互 `screencapture -x -o -l <wid>` 截取本测试 PID 窗口存到 `$LL_SHOT_DIR/<前缀>.png`（严禁 `-W`）。
- `g cli <lovelife参数...>` / `g cli_rc <期望exit码> <lovelife参数...>`：用同一 `LOVELIFE_DATA_DIR` 调 CLI 交叉核对（`cli_rc` 在非零 exit 时同时断言 stdout 为空）。

右键菜单注意：右键打开菜单后用 `g find 删除` 查看 `AXMenuItem` 坐标；右键操作选在使弹出菜单完整落在主窗口 `(80,60,1120,700)` 矩形内的位置（`gui_driver` 的 `topOwnerPid` 只统计 `layer==0` 窗口，点击点在该矩形内时最上层普通窗口仍属本测试 PID，PID 保护稳定通过）。菜单弹出动画后稍候约 0.3–0.4 秒再读 AX。

### - [ ] Step 11.3（完整 GUI 核对矩阵——全部通过才可写「GUI 全过」）

> 最终验收注记（2027-01-02）：G01–G34、G36–G39 脚本合成事件全量矩阵未完整执行（不写为「G01–G39 脚本全部通过」），已由主公人工真实鼠标验收通过替代，脚本未全量执行。主公人工手测全部通过（覆盖 Shift/⌘ 组合与时机、右键/批量删除、自动备份与整库恢复回滚、关联保护、归档只读、最小窗口等核心项；外部删除后按 `⌘R` 刷新属既定设计口径并已实测确认），本 Step 保持 `- [ ]` 不勾选。

前置：本矩阵所有项都必须在屏幕解锁且 `axq session` 输出 `locked=0 trusted=1` 时执行（锁屏安全闸未过则停在此处向 Siri 报告，绝不锁屏注入事件或退回 `AXPress` 冒充）。Task 8 的 D1–D15 完整详情控件子矩阵在本矩阵验收中同样必须复跑通过（视为 G01/G08 的组成部分）。执行下表时逐项记录「通过 / 未通过及原因」，并把要求的截图存进 `$LL_SHOT_DIR`。表中的「删前记录」指先用 `g cli status` 记录 `taskCount`、用 `g cli task <id>` 确认目标存在。任何一步与预期不符立即停止后续破坏性断言，先定位原因回到对应 TDD 任务修复后从失败项重测。

矩阵编号范围说明：G01–G34、G36–G39（含 G21b 与 G38 子项；G35 编号留空未使用，共 39 项场景条目）（34 个 G01–G34 正编号 + G36–G39 四个正编号 + 1 个 G21b = 39 项场景条目；G38-a 与 G38-b 为 G38 内子项）。

> G38-b（非鼠标路径不取残留修饰键）：先普通点击第 1 行建立单选与锚点；随后用 `gui_driver` 带 Shift 的真实点击（`click` 支持 flags 参数时）或脚本先按住 Shift 点击确认不触发行 tap 的非行空白区域再松开（确保这一步确实产生了 Shift 的 down/up 鼠标事件、且未改变当前选中行，仍停在第 1 行）；紧接着通过 `AXUIElementCopyActionNames` 只读检查第 5 行目标链（`AXStaticText` 文本元素及其祖先容器）上哪些元素实际声明支持 `AXPress`：
>
> - **若存在支持 `AXPress` 的元素**：只对声明支持的元素调用 `AXUIElementPerformAction(..., "AXPress")` 并断言返回 `kAXErrorSuccess`，再核对界面收敛为第 5 行单选（详情为第 5 行、无多选摘要）。
> - **若自绘行链没有任何元素支持 `AXPress`**：如实记录「自绘行 tap 未暴露 AXPress 动作」；调用 `AXUIElementPerformAction` 预期返回非 `kAXErrorSuccess`（如 `actionUnsupported`），并断言界面仍停留第 1 行、无多选摘要；同时以代码审查核对 `consumeClickModifiers()` 的 `currentEvent.type == .leftMouseUp` 守卫、读后即清与 runloop 过期清理逻辑，作为非鼠标路径不读取残留凭据的依据。
>
> 两种分支都不得把「AX 动作不支持」误判为修饰键凭据泄漏，也不得在未实际触发第 5 行选中时声称已触发。执行工具统一使用本计划在 Step 11.1 定义的 `axact` 小工具（源码与 `swiftc` 编译命令已在 Step 11.1 写明，不使用任何未定义子命令）：先运行 `"$AXACT_BIN" actions "$LL_PID" "<第5行标题>"` 输出目标链各元素的 `AXActionNames` 与 `HAS_AX_PRESS`/`FIRST_PRESS_IDX`，按对应分支只对声明支持的 `FIRST_PRESS_IDX` 层或链上索引 0 层调用 `"$AXACT_BIN" press "$LL_PID" "<第5行标题>" <索引>`，读取其打印的 `error_raw`/`is_kAXErrorSuccess` 判定结果，再按上面分支核对界面选中与详情。

| 编号 | 场景与真实事件步骤（`g` = `gcheck.py`） | 精确预期观察与交叉核对 |
| --- | --- | --- |
| G01 | 进入收集箱，单击选中一行（详情显示 `任务 #<id>`），不滚动详情列表，`g click =删除任务… AXButton`（真实鼠标点击 AX 中心） | `g must "永久删除这个任务？"`；用 `g find` 核对弹窗 message 同一段文本包含 `永久删除后不可恢复`、`解除归属`，以及第二段三个关键短语 **`整库`、`回滚到备份时点`、`其他新增和修改也会`**（依次执行 `g must "回滚到备份时点"` 与 `g must "其他新增和修改也会"`）；`g shot G01-detail-real-click-dialog` 截图 |
| G02 | 接 G01 弹窗：`g click =取消`（若菜单同名先限定弹窗区域坐标用 `clickat` 点弹窗「取消」按钮中心）后 `g must_not "永久删除这个任务？"` 且 `g must "任务 #<id>"`；再 `g click =删除任务… AXButton` 开弹窗后 `g key 53`（Esc） | 两次都关闭弹窗且 Inspector 保持打开（`任务 #<id>` 仍在，Esc 未连带关 Inspector）；`g cli_rc 0 task <id>`（0 删除） |
| G03 | 再开弹窗，`g find 永久删除` 找到弹窗内 `永久删除` 按钮坐标并 `g clickat <cx> <cy>` 真实点击 | 点击后弹窗立即关闭；任务 #id 被删、列表移除该行、`taskCount` 减 1；`g cli_rc 2 task <id>`（stdout 为空）；因删除后选中集为 0（`.afterBatchDelete` 约定）详情字段清空且 **Inspector 关闭**（`g must_not "任务 #<id>"` 且工具栏回到显示「显示详情」入口状态）；`ls "$LL_DATA_DIR/Backups/AutoDelete/"` 有 `LoveLife-AutoDelete-*.sqlite` 且目录 `0700`、文件 `0600`、旁边无 `-wal`；截图 `G03-after-confirm-deleted` |
| G04 | 另选任务 C 开弹窗后按 `g key 15 cmd`（`⌘R` 刷新，非归档视图）→ 点弹窗 `永久删除` | 弹窗目标不受刷新影响：C 被删除，`pendingDeleteItems` 锁定正确（弹窗标题/正文 ID 从打开到点击不变） |
| G05 | **A3 复现场景（原静默吞点击）**：在未归档清单 `L3` 选中任务 D 打开删除弹窗 → 外部 shell（同 `LOVELIFE_DATA_DIR`）用 CLI `collection-archive <L3>` 归档该清单 → 弹窗开着按 `g key 15 cmd`（`⌘R`）刷新 → `g disabled 删除任务…`（详情入口因只读禁用）→ 真实点击弹窗内 `永久删除` | **绝不无反馈吞点击**：点击后系统弹窗立即关闭，主区顶部常驻错误横幅出现精确文案「当前视图已成为已归档清单只读视图，本次删除未执行，未删除任何任务。」（用 `g find "当前视图已成为已归档清单只读视图"` 核对横幅文本），`g cli_rc 0 task <D>`（任务 D 未删仍在库），任务与数据零副作用；截图 `G05-readonly-flip-explicit-error` |
| G06 | **备份失败 fail closed（先停止 → 换目录造故障 → 最后启动一次）**：严格按上方共享组合规则第 2 条执行——先跑「停止当前测试实例块」（确认退出码 0）→ 执行共享 G06 换目录造数与故障片段（新 `LL_DATA_DIR` export、用 `$LL_CLI` 造 2 个任务建库、`touch "$LL_DATA_DIR/Backups"` 普通文件就位）→ **最后**跑「启动当前 `LL_DATA_DIR` 块」（App 全程只启动一次且在故障就位后，`LL_PID` 已由启动块更新 export）→ 选中任务 F（确认行高亮与详情 F）开删除弹窗点 `永久删除`。测完恢复时同样先停止块 → 删除普通文件 `Backups` 清故障 → 启动当前 `LL_DATA_DIR` 块（不换目录） | fail closed 中止、0 删除：点击后系统弹窗立即关闭，主区顶部横幅显示 R3 固定提示（`g find "请检查磁盘剩余空间"` 与 `g find "Backups/AutoDelete"` 命中，且含 `删除前自动备份失败，已中止本次删除（未删除任何任务）`、`权限`、`请重新发起删除` 与 `技术原因：`）；`g cli_rc 0 task <F>` 任务仍在，原行选中高亮与详情 F 保留（`g must "任务 #<F>"`）；整个流程没有重复启动出第二个测试实例；截图 `G06-fail-closed-backup-error` |
| G07 | **外部先删 + 确认失败刷新与 stale 横幅文本核对**：选任务 E 开弹窗 → 外部 CLI `delete <E>` 先删它 → 回桌面点弹窗 `永久删除` | 点击后弹窗立即关闭（关窗动画期间标题/正文经 `displayDeleteItems` 保持原目标任务数，不闪「0 个任务」）；正常无锁刷新成功（`refreshed == true`）时主区横幅显示 `永久删除失败，本次未删除任何任务：` 开头接技术原因（Core `deleteTasks` 单事务对含 `notFound` 的所有抛错均整体 ROLLBACK 零提交，故统一「本次未删除任何任务」；列表已刷新移除残留行，`g must_not` 残留行标题）。`refreshed == false`（真实刷新失败）分支静态核对：G07 断言子串 `永久删除失败，本次未删除任何任务；且列表刷新失败，当前列表可能仍含旧数据，请按 ⌘R 重新读取。` 为代码字符串逐字前缀子串（同时 G07 代码核对 `deletedIDs` 修剪仅在删除成功且 `refreshed == false` 执行、抛错分支直接写 `errorMessage` 保留 `isShowingStaleData`、`refreshed == nil` 被更新刷新取代时不写失败横幅也不覆盖 `isShowingStaleData`）。另补 G 核对：删除失败且 stale 横幅显示时，横幅 Label 因取 `store.errorMessage` 能显示具体删除结果文本而非只有通用橙字（`g find` 具体错误子串命中 stale 横幅区域）；截图 `G07-external-deleted-error-and-refreshed` |
| G08 | **C2 旧详情驻留防护**：日计划视图在复盘编辑器输入一段未保存复盘文字（点击复盘区输入或粘贴虚构字符），快速连续点击不同任务行标题（行 A → 行 B） | 每次点击行后第一时间 Inspector 进入加载占位 `正在读取任务详情…` 或对应新任务加载完成态；用 `g find 删除任务…` 确认**加载期间不存在残留旧任务的 `删除任务…` 可点按钮**（多选 >1 或加载态均不渲染旧 `TaskDetailView`） |
| G09 | **标题命中回归（对照基线 15/15 失败）**：收集箱依次点击 10 个不同任务行的标题文字中心（用 `g click "收集箱虚构 <i>" AXStaticText` 或 `clickat` 精确点文字中心），每次点击后 `g must "任务 #<对应id>"` | 10/10 次都选中了被点标题对应任务（详情 header `任务 #<id>` 精确匹配）；截图 `G09-title-click-selects-reliably` |
| G10 | 选中任务后真实点击详情 `任务标题` TextField 中心（`g click 任务标题 AXTextField` 或 `clickat`）→ `g focused AXTextField` → 键盘按 `⌘A`（`g key 0 cmd`） | 焦点在 `AXTextField`；`⌘A` 选中输入框文字而非把列表任务多选（`g must_not "已选中 "` 多选摘要标题）；用 Esc 取消草稿或切行不保存备注，确认详情标题未意外篡改其他任务 |
| G11 | 收集箱某行右键（`g rclick` 该行标题或 `#id`），菜单弹出后 `g find "取消任务"` 与 `g find "删除任务…"` | 菜单同时含 `取消任务` 与 `删除任务…`（`AXMenuItem`），`删除任务…` 位于末尾分组（与「取消任务」之间有分隔）；右键菜单弹出本身未写库（点击菜单项前 `taskCount` 不变） |
| G12 | **右键多选集外单行**：普通点击选中第 1 行，右键第 5 行（不在选中集）→ `g find 删除` 查看菜单文案 | 菜单删除项文案为 `删除任务…`（**不是** `删除 5 个任务…`）；点击该菜单项弹确认，确认后只删右键那一行，`taskCount` 恰减 1，其他行全保留 |
| G13 | **右键多选集内整组**：先普通点第 1 行再 Shift 点第 4 行形成 4 项多选 → 右键这 4 行中的任意一行 → `g must "删除 4 个任务…"` → 点该菜单项开弹窗 → 先点 `取消` 确认 0 删除 → 再重复右键 → 点 `删除 4 个任务…` → 弹窗确认 `永久删除` | 菜单文案带数量 4；第一次取消后 4 个 ID 全部仍在（CLI `task` exit 0）；第二次确认后这 4 个 ID 恰好全部 `task` exit 2 `not_found`、其余非选中任务一个不少（`taskCount` 减少量恰为 4） |
| G14 | 多选 5 项后右键第 8 行（集外）并直接确认删除，随后观察选中集与详情 | 只删除第 8 行（快照锁定 `ids: [第8行]`）；其余 5 个原多选项仍在库且未被误删（`taskCount` 只减 1） |
| G15 | 未归档清单视图 `ListTasksView` 中选一行右键删除确认；再选 3 行 Shift 多选右键 `删除 3 个任务…` | 清单右键与多选批量删除均生效；剩余清单内任务数与 CLI `list-tasks <listID>` 长度一致；截图 `G15-list-view-delete` |
| G16 | **已归档清单只读一致**：进入已归档清单视图 → 右键任一行弹出菜单 → 用 `g find "删除任务…（已归档只读）"` 找到菜单项并用 `g disabled "删除任务…（已归档只读）"` 断言禁用（随后按 Esc 关菜单）→ 选中单行看详情 `g disabled 删除任务…` 与 `g must "当前为已归档清单只读视图，不能永久删除；请先在上方取消归档。"` → 多选 3 行看摘要 `g disabled` 批量删除按钮与同一就近只读文案 | 右键菜单项标题直接可见为 `删除任务…（已归档只读）` 且 `en=0`；详情与多选摘要删除按钮均禁用且显示同一精确就近原因文案；CLI 核对归档清单任务 0 删除；截图 `G16-archived-readonly-three-entries` |
| G17 | **视图级 `isReadOnly` 口径验证**：制造一个属于已归档清单但在日计划（非只读视图）中出现的虚构任务（例如创建任务排到今天/某日、加入清单后归档该清单，任务仍在日计划列表显示——先用 CLI `day <日期>` 确认它确实在该日计划返回列表里）→ 在**日计划**视图对该行右键删除并确认 | 允许删除并确认成功（与 #20 §6.4 视图级口径一致）：CLI `task <id>` `not_found`；截图 `G17-archived-list-task-deletable-in-day` |
| G18 | 日计划视图：选一行右键删除确认；再选两行 Shift 多选删除确认 | 日计划任务从 `day` 列表消失，CLI `day <日期>` 数组 ID 同步减少 |
| G19 | 周计划 `DisclosureGroup` 行：普通点击行标题与 `#id`、Shift 连选 3 行、右键单行删除确认 | 点击 `TaskRowView` 区域正常选中/多选且行高亮一致；点击标题/`#id` 不强制展开折叠组（箭头只由箭头区控制）；右键菜单含 `删除任务…` 可正常删除 |
| G20 | 月计划（及周计划抽查）：展开某目标 `DisclosureGroup`（点箭头坐标），对展开关联日行动行右键 → 核对菜单只有针对该行动的 `查看详情` 与固定文案 `删除任务…` → 确认删除 | 关联行动行右键文案是 `删除任务…`（不随外层多选显示 N 个）；确认后该行动被删（`task <actionID>` `not_found`），其所属目标仍保留（`task <goalID>` exit 0）；外层多选锚点未被该行动行污染（随后对主列表两行 Shift 点仍按主列表 `orderedIDs` 计算） |
| G21 | **Shift 正向范围**：点第 2 行（普通点击）设锚点 → Shift 点第 7 行（`g click <第7行标题> AXStaticText shift` 或 `clickat <cx> <cy> shift`） | 选中集合为第 2..7 行共 **6** 项：这 6 行高亮、其余行不高亮；Inspector 显示 `g must "已选中 6 项任务"`，显示 `删除 6 个任务…` 按钮且无单任务标题编辑框；截图 `G21-shift-range-6` |
| G21b | **真人早松修饰键路径抽查（对应设计 §4.3 `mouseDown` tracker）**：先用普通键盘 `flagsChanged` 按下 Shift（keycode 56，`CGEvent` keyDown 置 `.maskShift`）→ 发鼠标 down → 发 Shift keyUp → 再发鼠标 up（用一个 10 行内联 Swift 小脚本直接 `post(tap: .cghidEventTap)`，同样检查目标窗口归属本测试 PID）模拟「按下 Shift、提前松开 Shift 再松鼠标」 | 行仍按 Shift 范围选择处理（tracker 记录的是 `mouseDown` flags，不受 `mouseUp` 时修饰键已松开影响）；记录实测选中数量 |
| G22 | **Shift 反向与锚点不动**：在 G21 锚点为第 2 行基础上 Shift 点第 4 行 → 再 Shift 点第 9 行 | 第一次后集合变为第 2..4 行（**替换**而非并集 2..7），数量 3；第二次因锚点仍是第 2 行而扩到第 2..9 行（8 项），而不是从 4 扩到 9（6 项）；`g must "已选中 8 项任务"` |
| G23 | **跨滚动位置范围选择**：收集箱确保 >50 项任务（不够则用 CLI 补虚构任务后 `⌘R`）→ 点列表第一行设锚点 → 鼠标滚轮或滚动条把列表滚到底部 → Shift 点击当前可见的最后一行 | 多选数量等于首尾闭区间在**完整 `orderedIDs`** 中的全部任务数（不是仅屏幕可见的十几行）：用行总数 N 和首行位置计算预期闭区间长度 k，`g must "已选中 k 项任务"`；截图 `G23-cross-scroll-range` |
| G24 | **⌘ 跳选与取消**：普通点第 2 行 → ⌘ 点第 5 行、⌘ 点第 9 行 → `g must "已选中 3 项任务"` → ⌘ 再点第 5 行取消 → `g must "已选中 2 项任务"`（第 2、第 9 行仍高亮）→ 依次 ⌘ 点第 2、第 9 行全部取消 | 最终选中数为 0（不再有多选摘要 `已选中`），详情面板收起或不显示任何可删单任务详情；未发生任何误删（`taskCount` 不变） |
| G25 | **Shift+⌘ 同按优先级**：先选第 3 行，按住 `shift cmd` 同按点击第 6 行（`g click <第6行> AXStaticText shift cmd`） | 按 **Shift 优先**处理为范围选择（选中第 3..6 共 4 项而非只 toggle 单项） |
| G26 | **⌘A 仅限当前列表且绝不跨全库 + 不抢文本框 ⌘A**：确认库内收集箱有 `N_inbox` 项、某清单 `L` 另有 `N_list` 个不在收集箱的任务 → 在收集箱点任一行后 `g key 0 cmd` → `g must "已选中 N_inbox 项任务"`（若 `N_inbox > 1`）→ 确认弹窗核对目标数恰为 `N_inbox` 后点取消（保留数据做后续用或确认删除后核对清单任务 0 被删）；切到清单 `L` 点一行按 `⌘A` → 选中数为 `N_list`；再在顶部「添加」TextField 点击聚焦后按 `⌘A` | 每次全选只含当前列表 `orderedIDs`；收集箱全选删除确认即使执行也只删收集箱项，清单任务 0 删除（抽查确认取消路径或独立临时库执行确认路径）；TextField 聚焦时 `⌘A` 不改变任务选中数（`g focused AXTextField`）；截图 `G26-cmdA-scope-and-textfield-safe` |
| G27 | **多选 >1 详情与兼容禁用矩阵**：多选 12 项（不足则补数据） | `g must "已选中 12 项任务"`；`g must "… 以及另外 2 项"`（前 10 预览 + 超出提示）；不存在 `任务标题` TextField（`g count 任务标题` 或 `AXTextField` 行查为 0）；行勾选/行内上下移按钮 `g disabled`；按 `⌘↑` 后 `g cli list-tasks` 或列表顺序不变；右键「安排到日期…/移动到清单…/选择周目标…/取消任务/上移/下移」均禁用（`g disabled`），仅「查看详情」与「删除 12 个任务…」可用；截图 `G27-multiselect-summary-and-disabled-matrix` |
| G28 | **切侧栏 `select(_:)` 收敛与外部删项 `⌘R` 修剪**：(a) 未开弹窗时多选 6 项（列表行高亮且右侧摘要打开），点击侧栏另一项切换视图；(b) 未开弹窗多选 5 项后外部 CLI `delete` 删掉其中 2 项 → 桌面按 `⌘R`（`g key 15 cmd`） | (a) 切侧栏成功后 `taskSelection` 清空、所有行高亮消失、旧详情一并清空且 **Inspector 关闭**（B2 规则：不再出现行高亮没了但右侧还留着可编辑旧详情的情况）；(b) `prune` 移除外部已删的 2 个 ID 后剩余 3 项（`previousCount` 5 > 1 且收缩后仍 >1），`g must "已选中 3 项任务"`、无已删行残留。另在代码审查核对 `select(_:)` 中 `cancelPendingDelete()` 位于第一个 `await` 之前（复盘保存失败停留原视图时弹窗也已关闭）；截图 `G28-sidebar-switch-and-prune` |
| G29 | **多选弹窗一次确认、N/ID 预览与整库备份提示**：选 7 个任务（含一个带子任务/关联日行动的目标）多选 → 点摘要 `删除 7 个任务…` | 只弹 1 个确认框（`g count "永久删除这 7 个任务？"` 为 1）；标题 `永久删除这 7 个任务？`；正文含 `将永久删除这 7 个任务（ID：`、前 5 个 ID 用 `, ` 连接且末尾 `, …`、第一段 `永久删除后不可恢复（取消任务仍会保留记录）` 与「解除归属」，第二段含 **`整库`、`回滚到备份时点`、`其他新增和修改也会`**（同 G01 两个 `g must` 核对）；点 `永久删除` 一次确认 → 弹窗立即关闭，`taskCount` 恰减 7、7 个 ID `task` 全部 `not_found`，其子任务/关联日行动仍存在但关联字段解除（CLI `task` 核对 `weekGoalID`/`parentTaskID` 为 null），剩余选中为 0 时 Inspector 按 `.afterBatchDelete` 关闭；截图 `G29-batch-dialog-7-preview` |
| G30 | **数据库层面非干扰与完整性总核对**（在 G29 批量删除后或专门构造关联批次后） | 用 CLI 与 `sqlite3 "$LL_DATA_DIR/LoveLife.sqlite"` 交叉核对：`PRAGMA integrity_check` = `ok`、`PRAGMA foreign_key_check` 空、`PRAGMA user_version` = 2；`status` `schemaVersion` = 2；`collections --all` 清单未删；`review week <key>` 复盘文本与 `numbers week <key>` 数字与删前完全一致（除被删任务外，存活未关联任务 `revision` 不变）；`history <存活关联行>` 末尾事件 `kind`/`oldValue` 符合契约 |
| G31 | **自动备份保留 20 份与「从备份恢复…」整库回滚闭环**：在专用隔离临时库先手动备份一份到另一目录 `$LL_ROOT_TMP/manual-bkp`；然后连续做 22 次桌面删除（单条/小批量混合，均真实点入口与确认，每次都会自动备份并裁剪）→ 检查保留份数；随后再选一份较早自动备份 `B_old`（记下它的文件名/时间点），并在现在库内新增一个标题为 `备份后新增标记任务` 的虚构任务（CLI 确认它存在）→ 桌面「本机保护 → 从备份恢复…」选择 `B_old` 并在恢复确认弹窗确认恢复 | `<数据目录>/Backups/AutoDelete` 下匹配 `LoveLife-AutoDelete-*.sqlite` 的普通文件数量**恰为 20**，`$LL_ROOT_TMP/manual-bkp` 手动备份未被清理；执行恢复后核对**整库回滚到备份时点**语义：备份时点已存在的任务按备份时点恢复，而备份之后才新增的 `备份后新增标记任务` 也随整库回滚一并消失（用 `lovelife --json list` 输出 Python 断言无任何标题等于 `备份后新增标记任务` 的行）——实证恢复不是单任务找回而是整库回退；截图 `G31-auto-backups-20-and-whole-rollback` |
| G32 | **同库重启持久化（不得新建目录或重跑种子块）**：在隔离库确认若干任务已删、若干保留 → 先跑「停止当前测试实例块」并确认退出码 0 → 保持 `LL_DATA_DIR` 完全不变 → 紧接着跑「启动当前 `LL_DATA_DIR` 块」 | 新 `$LL_PID` 进程路径断言通过且读取的是**同一个** `$LL_DATA_DIR/LoveLife.sqlite`：已删任务在 UI 与 CLI 均未复活（`task` 仍 `not_found`），保留任务、复盘与数字完整（绝不出现新建空库导致任务全丢或重跑种子多出 30 条）；测试收尾进程清理执行「停止当前测试实例块」（核路径后 `kill -TERM` 并确认退出），不按进程名杀进程 |
| G33 | **纯键盘焦点遍历与 Space/Return 激活对照（补齐键盘证据，不用 AXFocused/AXPress）**：确认 `$AXQ_BIN session` 输出 `locked=0 trusted=1` 后，在隔离库选中一任务打开详情（详情首屏即有 `删除任务…`），用真实键盘 `Tab`（keycode 48）与 `Shift+Tab`（`g key 48 shift`）在详情控件间移动焦点，每次按键后用 `axq focused <pid>` 观察 `AXFocusedUIElement` 角色与标签（如 `AXButton`（标签 `删除任务…`）），同时记录系统「全键盘控制」状态（只读查看 `defaults read NSGlobalDomain AppleKeyboardUIMode` 值作为环境说明，不修改用户全局设置）；当焦点确认落在 `删除任务…` 按钮上时，分别测试真实按 Space（keycode 49）或 Return（keycode 36）；若因当前系统键盘导航策略 Tab 不到按钮，也可在另一台或记录当前 `AppleKeyboardUIMode` 下如实记录「Tab 序列未覆盖按钮（附实际经过的控件序列）」，再用鼠标点击一次使按钮相关焦点链明确后记录对比 | 预期（按设计修复目标）：纯键盘焦点到达 `删除任务…` 后按 Space/Return 应能打开同一个 `永久删除这个任务？` 弹窗（弹窗键盘快捷键与按钮键盘激活可用，且不依赖鼠标 `hitTest` 本身——若键盘可激活而鼠标不可点，进一步佐证 H0 为鼠标分发层问题；若键盘也不触发，则单独记录为额外发现并排查 SwiftUI 按钮键盘绑定）。记录实际 `AppleKeyboardUIMode` 值、Tab 焦点序列（各 `AXFocusedUIElement` 标签）、Space/Return 后弹窗是否出现与 `taskCount` 是否不变（确认前必须 0 删除），截图 `G33-keyboard-focus-and-space` |
| G34 | **非前置窗口点击与剪贴板 `changeCount` 干扰核对**（用不带激活的 `nclick` 子命令）：把测试窗口放在 `(80,60,1120,700)` 后用 `osascript -e 'tell application "Finder" to activate'`（只激活系统 Finder，**绝不激活或触碰 `/Applications/LoveLife.app`**）让测试 App 失去前置（核对 `NSWorkspace.frontmostApplication` 不是测试 PID），用 `g find 删除任务…` 读取按钮屏幕矩形算中心 `(cx,cy)`，并用 `$AXQ_BIN session` 确认仍解锁；先只读记录 `NSPasteboard.general.changeCount` 初始值 `C0`（用 `swift -e 'import AppKit; print(NSPasteboard.general.changeCount)'`），然后**不调激活**地执行 `"$GUI_DRIVER_BIN" nclick "$LL_PID" <cx> <cy>`（该命令不做 `activatePid`，仅校验点击点最顶层 `layer==0` 窗口 owner 是本测试 PID，若是遮挡/非本 PID 直接 exit 3 拒绝点击）→ 记录 `frontBefore`/`frontAfter` 以及弹窗是否打开 → 再执行一次 `"$GUI_DRIVER_BIN" nclick "$LL_PID" <cx> <cy>` 记录第二次点击的 `frontBefore`/`frontAfter` 与弹窗是否打开 → 最后只读再查 `changeCount` 并核对与 `C0` 相等；结束时若弹窗开着用 `g clickat` 点「取消」或 Esc 关闭 | 预期：非前置第 1 次点击若只把窗口激活而未触发按钮动作，输出会显示 `frontBefore != 测试PID`、`frontAfter == 测试PID` 且弹窗未开；第 2 次点击（已前置）按修复后行为应正常打开确认弹窗——如实区分「首次激活窗口的 click-through 系统行为」与「详情按钮是否可点」，不能把仅首次激活误判为按钮失效；剪贴板 `changeCount` 前后严格相等（点击路径不读写剪贴板），未确认前 `taskCount` 0 变化；截图 `G34-nonfrontmost-and-clipboard` |

| G36 | **关联详情在保存、⌘R 与窗口重新激活后仍保留（B3/G36）**：在当前主列表不包含某关联子任务/关联行动的前提下（例如收集箱主列表不显示挂在日计划目标下的某子任务，或直接用详情内不在当前列表的关联日行动），从详情内点关联行动/子任务标题按钮（走 `openRelatedTaskDetail(id:)`）打开关联详情 → 在详情标题 TextField 修改标题并按 `⌘S` 保存 → 按 `⌘R`（`g key 15 cmd`）→ 用 `osascript` 先激活 `Finder` 再激活本测试 App PID 触发窗口重新激活刷新 | 点击关联按钮后列表主行选中集合被 `reset`（允许 0 行高亮），但详情展示目标关联任务 `任务 #<关联id>`；保存后 CLI `task` 标题已更新；按 `⌘R` 与窗口重新激活后 `g must "任务 #<关联id>"` 详情**仍存在且 ID 正确**（未因 `prune` 把 `taskSelection` 清空而误清详情，也未跳回原任务）；截图 `G36-related-detail-survives-refresh` |
| G37 | **选中集收缩到 1 与清空到 0 的详情收敛（B3/G37）**：(a) 多选 5 项（右侧显示多选摘要）→ 外部 CLI `delete` 删掉其中 4 个（库里只剩这 5 个选中项中的 1 个）→ 桌面按 `⌘R`；(b) 再选中 3 行多选 → 右键 `删除 3 个任务…` → 弹窗确认 `永久删除` | (a) `refresh` 的 `prune` 后 `selectedIDs.count == 1` 且 `previousCount > 1` → 自动 `selectTask(soleID)`：右侧**自动展示唯一剩余项详情**（`g must "任务 #<唯一剩余id>"`）而非停在「未选择任务」空态；(b) 批量删除全部选中项后剩余 0：清空详情字段且 **Inspector 关闭**（`g must_not "任务 #"` 详情 header、工具栏为可重新打开详情的入口状态），CLI 核对 3 个 ID 均 `not_found`；截图 `G37-shrink-to-one-and-empty-close` |
| G38 | **冷启动首击 Shift 与非鼠标路径凭据守卫（含 G38-a/G38-b 子项）**：G38-a 严格按上方共享规则第 3 条——先跑「停止当前测试实例块」→ 跑 G38-a 专用准备片段（新 `LL_DATA_DIR` export、`TODAY=$(date +%F)` 与 `seq 1 8` 写入 8 条当天 `.day(today)` 任务）→ 跑「启动当前 `LL_DATA_DIR` 块」（`setsize` 已在块内完成）。启动后**不做任何普通鼠标点击**，第一个鼠标动作直接对第 4 行标题 Shift 点击，随后再 Shift 点第 7 行。G38-b 按表格上方共用 G38-b 规则块逐条执行 | G38-a：首次 Shift 点击因 `anchorID == nil` 按 `TaskSelectionState` 规则退化单选第 4 行 1 项（锚点为 4、详情为第 4 行、0 误删），第二次 Shift 点击第 7 行围绕锚点 4 选中第 4…7 行共 4 项（`g must "已选中 4 项任务"`）。G38-b：先用 `AXUIElementCopyActionNames`（经 `"$AXACT_BIN" actions`）检查 `AXPress` 支持，支持分支只对声明支持元素执行并断言 `kAXErrorSuccess` 后收敛第 5 行单选；不支持分支记录「自绘行 tap 未暴露 AXPress 动作」，确认 `AXUIElementPerformAction` 返回非 `kAXErrorSuccess`（如 `actionUnsupported`）且界面仍第 1 行无多选摘要，并审查 `consumeClickModifiers()` 守卫与清理逻辑；截图 `G38-cold-shift-and-axpress-clean` |
| G39 | **备份恢复清理多选/弹窗/加载与入口禁用（B5/G39）**：(1) 先在隔离库备份一份文件（记下备份时点存在的任务 ID）；(2) 选中备份内仍存在的 3 个任务形成多选（行高亮、摘要显示 `已选中 3 项任务`），打开删除确认弹窗（不确认），用真实鼠标尝试点击侧栏底部「本机保护」菜单或用只读检查核对弹窗期间入口受 `.disabled` 四条件（`isOperating`、`store.isBusy`、`store.isDeleteConfirmationPresented`、`store.isSavingReview` 任一为真即禁用）约束且模态弹窗阻挡菜单操作，未弹出恢复文件选择面板；随后点 `取消` 关闭删除弹窗；(3) 保持或重新选中 3 行多选 → 通过「本机保护 → 从备份恢复…」选择先前那份备份并在恢复确认弹窗真实点击 `确认恢复` → 等恢复与刷新完成 | (2) 删除确认弹窗展示期间删除/恢复交叉入口受禁用保护，不进入恢复面板（同时代码核对 `.disabled` 四条件（含 `store.isSavingReview`）与 `restore` 非静默守卫 `notice`）；(3) 恢复成功后、`refresh()` 前执行了 `resetAfterBackupRestore()`：`taskSelection.selectedIDs` 为空、列表**无任何行高亮**、无 `已选中` 摘要、删除确认弹窗关闭、**Inspector 关闭**（无残留旧详情 header）；随后再普通单选一行（正常显示详情）与 Shift 连选 3 行（正常显示 `已选中 3 项任务`）验证恢复后交互完全正常；代码核对 `resetAfterBackupRestore()` 递增 `reviewSaveGeneration` 并清空 `reviewBaselineText`/`reviewDraftPeriod`/`reviewDraftPeriodKey`，恢复库复盘由随后 `refresh()` 载入且旧草稿不会被写回；截图 `G39-restore-clears-all-and-recovers-ui` |

以上 G01–G34、G36–G39（含 G21b 与 G38 子项；G35 编号留空未使用，共 39 项场景条目）全部执行完毕后，在计划中记录每项结果与 `$LL_SHOT_DIR` 实际路径；若有任何项未通过，修复并复测对应项，未通过项不得写成通过。确认用户正式 App 仍在运行且日常库未被改动（只读查看 `ls -l` mtime，不对日常库执行任何写 SQL）。

### - [ ] Step 11.4（提交、按授权推送/Draft PR、发送 `worker_done` 并停止）

> 最终验收注记（2027-01-02）：本地实现提交与 Draft PR #25（`https://github.com/Steph36644/LoveLife/pull/25`）已建立，主公手测定稿代码 HEAD 为 `e9859f6a2238dc5d3973a5dce4fe72ebeef2f1d3`（其后仅有文档验收回填提交），主公人工手测与集中代码审阅/返修均已完成；相关剩余桌面交互已由主公人工真实鼠标验收通过替代，脚本未全量执行。按本轮纪律未执行 push、未转 Ready、未合并、未关 Issue #23，脚本截图补齐与推送/合并留待主公另行决定，本 Step 保持 `- [ ]` 不勾选。

1. 提交前自检（在仓库根目录执行）：

```sh
git status --short
git diff --check
git diff --cached --check
swift build
swift test
Scripts/check.sh
```

确认 `git status --short` 中除白名单文件外无任何改动（`git status` 输出中不应有 `.sqlite`、截图、临时日志或 `/tmp` 路径被加入仓库）；把需要提交的变更 `git add <白名单路径...>`（**不要 `git add .` 或 `git add -A` 误带产物**）后执行 `git diff --cached --check` 并完整阅读 `git diff --cached` 与 `git diff --cached --stat`，然后本地提交：

```sh
git commit -m "feat: LL #23 任务删除修复、右键删除与多选批量删除"
git rev-parse HEAD
```

2. 推送与 Draft PR（依据主公第一阶段派工说明「推远端放在后续实现阶段统一做」与仓库 AGENTS「自测后提交草稿 PR」流程；**若协调者 Siri 在开工 `send` 中对是否 push/何时开 PR 另有最新指令，以协调者最新指令为准**）：

```sh
git push -u origin Steph36644/ll-23-task-delete-batch
```

用 Write 工具把 PR 正文写到仓库外临时文件（如 `/tmp/ll23-pr-body.md`），正文**第一行单独**写 `Closes #23`（与 `.github/pull_request_template.md` 第 2 行 `Closes #编号` 对应，先例 PR #21 正文第一行即 `Closes #20`），随后严格使用模板四个二级标题（标题文字逐字为 `## 变更`、`## 验收与测试`、`## 界面实际效果`、`## 风险`，不多不少）：

```markdown
Closes #23

## 变更
- Core：新增 `PlannerService.deleteTasks(ids:)`（单 `BEGIN IMMEDIATE` 严格原子、去重保序、空数组返回 `[]`、任一缺失 `notFound` 整批回滚）与 `makeDeleteSafetyBackup`；`Store+Deletion` 增加 500 分块参数绑定批量 SQL helper；`PlannerService+Backup` 提取内部 `writeBackup` 保持公开 `makeBackup` 不变；`TaskSelectionState` 纯状态机。`PlannerError` 仍 18 个 case、schema/user_version 仍 2、不改 `applyBatch`。
- CLI：`lovelife [--json] delete <id> [<id>...]`（单 ID 原样对象/单行文本；多 ID 快照数组/逐行文本；`--help` 更新；`85` 仅同步第 78 行；新增 `90`）。`version` 保持 `0.1.0`。
- 桌面：修复 Inspector `ScrollView` 内 `PlatformGroupContainer` 拦截真实鼠标 `hitTest` 根因（`TaskDetailView` 与摘要改 `List` `.listStyle(.plain)` + `.scrollContentBackground(.hidden)` 卡片容器），详情删除入口移入「状态与时间」区独立行并带就近三态说明；五类列表右键 `删除任务…`（归档显示 `删除任务…（已归档只读）`）、Shift/⌘ 多选、`⌘A` 当前列表全选与多选摘要（数量与目标同源于 `batchDeleteTargetIDs`）；窗口根唯一确认弹窗在按钮闭包内同步捕获值快照调 `confirmPendingDelete(items:)`，点击确认后系统弹窗立即关闭、所有防御/失败分支经主区常驻横幅给出明确文案（无静默早退，刷新按钮文字为「重新读取」）；`selectTask` 加载即清旧详情、`openRelatedTaskDetail` 与 `reconcileListSelectionDetail` 统一收敛、`refresh()` 返回 `Bool?` 三态区分成功/真实失败/被取代；修饰键 tracker 监听 down/up 一次凭据并 `onAppear` 启动；删除前自动整库备份（保留 20 份、fail closed），恢复走 `resetAfterBackupRestore()` 清理多选/弹窗/详情。`PlannerStore` 旧单条删除包装方法已删除；`InboxView`/`ListTasksView`/`DayPlanView` 零改动。
- 文档：`README.md`、`docs/architecture.md`、`docs/roadmap.md`、#20 设计扩展注记及本任务两份文档同步回写；版本 0.1.0 不变（版本命名留 #24）。日常库存量测试残留清理不在代码内，合并安装后按运营流程由 Siri 经主公确认处理。

## 验收与测试
（逐条粘贴：白名单计数核对式：23 = 5 新建 + 12 源码/脚本 + 6 文档（即新建 5 个、修改源码与脚本 12 个、修改文档 6 个，共 23 个允许路径）；设计审阅定稿依据；各 TDD Cycle 真实红命令与失败特征、绿命令输出；最终 `swift test` 实测测试数与行原文；`Scripts/check.sh`、`90`、`85`、`70`、`60` exit 0 结果；桌面 GUI 在解锁且 `locked=0 trusted=1` 后用真实 `CGEvent` 鼠标/键盘（被测入口非 `AXPress`）在隔离临时库完成的 D1–D15、R1–R6 与 G01–G34、G36–G39（含 G21b 与 G38 子项；G35 编号留空未使用，共 39 项场景条目） 核对编号、CLI/数据库交叉核对结果与未验证项如实说明；白名单 23 路径（= 5 新建 + 12 修改源码与脚本 + 6 修改文档）核对通过、禁改文件零 diff 核对。）

## 界面实际效果
（按仓库先例不在 PR 中提交二进制截图文件：说明使用虚构数据在隔离临时库实测，列出关键场景前后观察值——基线真实鼠标点不动/15/15 标题不选中 vs 修复后首屏真实鼠标点击弹窗、确认/取消/Esc 实测、右键/Shift/⌘/⌘A 实测、归档只读就近禁用、外部归档/先删与备份失败 fail closed 实测；注明脱敏虚构截图存放目录 `$LL_SHOT_DIR` 与协调者跟踪事项附件。示意图不得冒充实测截图。）

## 风险
（说明：自动备份恢复为整库回滚，非单任务撤销——恢复会把整个数据库回滚到备份时点，备份之后的其他新增和修改也会一并回退，且恢复前仍有二次确认；确认弹窗点击「永久删除」后系统弹窗立即关闭，任何失败结果通过主区常驻横幅与详情/摘要红字反馈，失败需重新选择发起；Core 放纯 Foundation `TaskSelectionState` 供桌面与既有测试 target 复用；归档只读延续视图级口径；备份失败 fail closed 中止删除；多选 >1 时聚焦删除故重排/批量改期/移动禁用；备份与数据库当前未加密、只在本地数据目录；合并与 Issue 关闭须由负责人决定。）
```

执行（不带 `--body` 内联大段引号，使用 `--body-file`）：

```sh
gh pr create --repo Steph36644/LoveLife --draft --base main \
  --title "LL #23｜任务删除修复、右键删除与多选批量删除" \
  --body-file /tmp/ll23-pr-body.md
```

3. **硬性停止红线**：
   - **绝不**合并 PR、**绝不**把 Draft 转为 Ready for review、**绝不**开启 auto-merge、**绝不**关闭 Issue #23（`Closes #23` 只在负责人将来合并时由 GitHub 自动触发，Worker 不手动关）、**绝不**删除分支、**绝不**清理 Worktree 或操作共享 stash、**绝不**强推或运行 `Scripts/install-app.sh` 覆盖 `/Applications/LoveLife.app`。
   - 确认所有白名单内改动已提交、工作树无意外未保存文件（`git status --short` 干净或仅有明确不需提交的 `.gitignore` 忽略产物），保留工作区原样。
4. 向协调者 Siri 发送**唯一一次** `worker_done`（使用本派工前导给出的 `--from`、`--task-id`、`--dispatch-id`，`--outcome succeeded`；建议用 Python `subprocess.run` 列表传参避免引号转义问题）：正文三句话概括（1）做了什么：按定稿文档 TDD 完成 Core/CLI/桌面实现与文档回写、本地 commit SHA、分支与 Draft PR URL、实际模型配置名 `kimi-code/k3.2-flash`；（2）发现了什么/验证结果：实测 `swift test` 测试数与通过行、`Scripts/check.sh`/`70`/`85`/`90` 结果、TDD 各 Cycle 真实红绿摘要、桌面真实鼠标键盘 GUI 矩阵实测结果与截图目录（仓库外路径）；（3）剩余与边界：哪些项未验证（如有如实列出）、需主公/Siri 在合并安装后处理的日常库残留运营清理、明确声明未合并未转 Ready 未关 Issue 且工作区保留。发出后立即结束回合回到空闲，不轮询 `orca orchestration check`、不做其他工作。

---

## 执行记录（实现阶段回填）

> 本小节于阶段 A（锁屏会话 `CGSSessionScreenIsLocked=1`）回填；所有命令均在仓库根目录前台执行，手动 `lovelife` 与 `swift test` 一律显式带隔离临时 `LOVELIFE_DATA_DIR`，绝不触碰默认日常库。

### 逐 Cycle 红→绿与自动门禁实测汇总

| Cycle | 红命令与真实退出码 | 红失败特征（真实产生） | 绿命令与实测结果 |
| --- | --- | --- | --- |
| Cycle 1（`TaskSelectionState`） | `swift test --filter TaskSelectionStateTests` → exit **1** | 编译失败：`cannot find 'TaskSelectionState' in scope` | 最小实现块 6 后 `swift test --filter TaskSelectionStateTests` 6 项通过；全量 `swift test` exit 0，**68 tests passed** |
| Cycle 2（基础原子删除，测试 1/4/5） | `swift test --filter BatchDeletionTests` → exit **1** | 编译失败：`value of type 'PlannerService' has no member 'deleteTasks'` | 块 27+28 实现后过滤测试 3 项通过；全量 `swift test` exit 0，**71 tests passed** |
| Cycle 3（goal/parent 解引用，测试 2/3/7） | `swift test --filter BatchDeletionTests` → exit **1** | 运行期失败：6 项中恰好测试 2/3/7 共 3 项报 `Caught error: storageUnavailable`（外键 `ON DELETE RESTRICT`），测试 1/4/5 仍绿 | 块 32+33 五步解引用实现后过滤 6 项通过；全量 `swift test` **74 tests passed**；`swift build --product lovelife` exit 0；未改 `85` exit 0 |
| Cycle 4（保护性不变量，测试 6/8） | 按计划保护性测试**首跑即绿，不编造红**（未改生产代码） | 无失败（如实记录首跑通过） | `swift test --filter BatchDeletionTests` 8 项通过，`LL23_PERF batch300_ms=11`；全量 `swift test` **76 tests passed**（全量输出 `LL23_PERF batch300_ms=29`） |
| Cycle 5（自动安全备份，测试 9/10） | `swift test --filter BatchDeletionTests` → exit **1** | 编译失败：`value of type 'PlannerService' has no member 'makeDeleteSafetyBackup'` | 块 3+块 41 实现后过滤 10 项通过；全量 `swift test` **78 tests passed**（基线 62 项断言零改动）；`swift build --product lovelife`、`60-protection.sh`、`85-task-delete.sh` 均 exit 0 |
| Cycle 6（CLI 多 ID 与脚本 `90`/`85`） | 未改 CLI/`85` 时 `sh Scripts/check.d/90-task-delete-batch.sh "$BIN"` → exit **1**（`set -eu` 静默 grep，`sh -x` 确认卡在 `--help` 的 `grep -F 'delete <id> [<id>...]'`）；对照未改 `85` exit 0 | `--help` 尚无 `delete <id> [<id>...]`，`90` exit 1（stdout/stderr 空） | 块 46+47+48 最小实现后 `90`/`85`/`70`/`60` 全部 exit 0；另逐个实测 `10`/`20`/`30`/`40` 均 exit 0；`85` 仅第 78 行 1 行 diff |

### 关键原始日志摘录（工作区绝对路径已脱敏为 `<repo>/`）

```text
<repo>/Tests/LoveLifeCoreTests/BatchDeletionTests.swift:41:41: error: value of type 'PlannerService' has no member 'deleteTasks'
    |                                         `- error: value of type 'PlannerService' has no member 'deleteTasks'
<repo>/Tests/LoveLifeCoreTests/BatchDeletionTests.swift:62:36: error: value of type 'PlannerService' has no member 'deleteTasks'
    |                                    `- error: value of type 'PlannerService' has no member 'deleteTasks'
<repo>/Tests/LoveLifeCoreTests/BatchDeletionTests.swift:78:45: error: value of type 'PlannerService' has no member 'deleteTasks'
    |                                             `- error: value of type 'PlannerService' has no member 'deleteTasks'
<repo>/Tests/LoveLifeCoreTests/BatchDeletionTests.swift:83:40: error: value of type 'PlannerService' has no member 'deleteTasks'
    |                                        `- error: value of type 'PlannerService' has no member 'deleteTasks'
/Users
✘ Test batchDeleteDetachesSurvivingGoalAndParentLinksWithOrderedEventsAndRevision() recorded an issue at BatchDeletionTests.swift:21:6: Caught error: storageUnavailable
✘ Test batchDeleteDetachesSurvivingGoalAndParentLinksWithOrderedEventsAndRevision() failed after 0.077 seconds with 1 issue.
✘ Test batchDeleteWithinBatchParentAndGoalLinksDoesNotLeaveDanglingOrTouchDeletedRows() recorded an issue at BatchDeletionTests.swift:83:6: Caught error: storageUnavailable
✘ Test batchDeleteWithinBatchParentAndGoalLinksDoesNotLeaveDanglingOrTouchDeletedRows() failed after 0.087 seconds with 1 issue.
✘ Test batchDeleteKeepsCollectionsPeriodRecordsNumbersPositionsAndSchemaVersion() recorded an issue at BatchDeletionTests.swift:151:6: Caught error: storageUnavailable
✘ Test batchDeleteKeepsCollectionsPeriodRecordsNumbersPositionsAndSchemaVersion() failed after 0.094 seconds with 1 issue.
✘ Test run with 6 tests failed after 0.123 seconds with 3 issues.
<repo>/Tests/LoveLifeCoreTests/BatchDeletionTests.swift:29:45: error: value of type 'PlannerService' has no member 'makeDeleteSafetyBackup'
    |                                             `- error: value of type 'PlannerService' has no member 'makeDeleteSafetyBackup'
<repo>/Tests/LoveLifeCoreTests/BatchDeletionTests.swift:41:31: error: value of type 'PlannerService' has no member 'makeDeleteSafetyBackup'
    |                               `- error: value of type 'PlannerService' has no member 'makeDeleteSafetyBackup'
<repo>/Tests/LoveLifeCoreTests/BatchDeletionTests.swift:44:31: error: value of type 'PlannerService' has no m
+ set -eu
+ set -f
+ cli=<repo>/.build/arm64-apple-macosx/debug/lovelife
+ case "$cli" in
++ mktemp -d
+ scratch=/var/folders/wn/pf5dt_fs2wgbchjsv5vckj_h0000gn/T/tmp.mbbWxXsxE2
+ trap 'rm -rf "$scratch"' EXIT
✔ Test run with 78 tests passed after 3.003 seconds.
```

### 非 GUI 门禁与待解锁项状态

- 已实测 exit 0：`swift build`、`swift test`（`✔ Test run with 78 tests passed`）、`swift build --product lovelife`、`swift build --product LoveLifeDesktop`、`Scripts/build-app.sh`（生成并签名 `.build/LoveLife.app`，未启动未安装）。
- 已实测 exit 0 的 `check.d` 子脚本：`10`、`20`、`30`、`40`、`60`、`70`、`85`、`90`；`Scripts/check.d` 目录 `grep -R -F '|| true'` 0 匹配。
- 静态断言：`STATIC_TASK7_CHECKS_OK` 与 `STATIC_TASK9_CHECKS_OK` 均打印并 exit 0；`InboxView.swift`、`ListTasksView.swift`、`DayPlanView.swift` 零改动。
- **未执行/未通过项（保持 `- [ ]` 未勾选）**：`Scripts/check.sh` 完整一次全绿（含 `80-desktop-icon-launcher.sh` 启动沙箱 App）与全部真实鼠标键盘 GUI 验收（Step 8.1/8.2 的 D1–D15、Step 9.2 的 R1–R6、Step 11.2/11.3 的 G01–G34 与 G36–G39 含 G21b 与 G38 子项共 39 项场景条目，以及 Step 11.4 的截图、推送与 Draft PR）。原因：阶段 A 会话 `axq session` 实测 `locked=1 trusted=1`（`CGSSessionScreenIsLocked=1`），按安全闸硬规则锁屏下严禁投递任何鼠标键盘事件或做 GUI 点击验收。证据路径（均在仓库外 `/tmp`）：`/tmp/ll23-tdd-evidence.md`、`/tmp/ll23-deviations.md`、`/tmp/ll23-stage-a-report.md`；解锁后 GUI 证据将写入 `/tmp/ll23-gui-evidence/`、`/tmp/ll23-gui-matrix-results.md` 与 `/tmp/ll23-pr-shots/`。

### 代码审阅收尾返修记录（2027-01-02，无 GUI 定点返修）

- 性能口径补充：300 条批量删除实测毫秒级（断言阈值 `< 3` 秒，历次实测约 11–48 ms）（阶段 A Cycle 4 原始 `LL23_PERF batch300_ms` 日志数值与本次返修单次 48 ms 均为真实运行记录，不随单次波动改写区间上限）。
- 定点返修 6 项均只落在 23 个白名单路径内：① 删除 `TaskSelectionStateTests.swift` 末尾多余空行（不改测试代码与断言）；② `PlannerStore.refresh()` 返回类型改 `Bool?`（`generation != refreshGeneration` 处 `return nil`，成功 `true`，真实失败 `false`），`confirmPendingDelete` 删除成功仅在 `refreshed == false` 时 prune 已删 ID 与写 stale 横幅、抛错仅在 `refreshed == false` 写「永久删除失败，本次未删除任何任务；且列表刷新失败，当前列表可能仍含旧数据，请按 ⌘R 重新读取。」+ `detailText`、其余（`true`/`nil`）写「永久删除失败，本次未删除任何任务：」+ `detailText`（均直接写 `errorMessage`；Core `deleteTasks` 单事务整体 ROLLBACK 含 `notFound` 零提交已读码确认），`ProtectionMenuView.restore` 刷新判断改 `if refreshed != false, store.errorMessage == nil`（`true`/`nil` 均不误报刷新失败，后续补充 commit 已由 `== true` 细化为 `!= false`）；③ `PlannerStore` 增 `lastRenderedDeleteItems` 与 `displayDeleteItems`，`PlannerView` 弹窗 title/message 读 `store.displayDeleteItems`，确认按钮闭包仍为 `let snapshot = store.pendingDeleteItems`；④ 三处 `.disabled` 与 `restore` 守卫加 `store.isSavingReview`，`resetAfterBackupRestore()` 递增 `reviewSaveGeneration`、复位 `isSavingReview = false` 并清空复盘草稿/周期键/`reviewBaselineText`，`restore` 随后 `refresh()` 从恢复库载入复盘、无旧草稿回写风险；⑤ `makeDeleteSafetyBackup` 清理循环加 `guard old.url.path != info.path else { continue }`；⑥ `architecture.md` 删除行 `0`/`-- -1`（`not_found`）与 `delete -1`（`usage`）规则修正、`roadmap.md` #23 实测与未手测口径更新（保留 #18 历史 `62` 与当时 `10`–`85` 行不改）。
- 同步更新了 Step 7.1/7.2 静态断言（`func refresh() async -> Bool?` 且不存在 `func refresh() async -> Bool {`，并校验 `displayDeleteItems`/`lastRenderedDeleteItems`）、G07/G39 文本、白名单表行与 Step 10.1 回写口径；设计与计划 22 个共享 Swift 代码块同步更新且逐字一致。
- 返修验证纪律：未启动任何 GUI App，未运行 `Scripts/build-app.sh`/`Scripts/install-app.sh`/`Scripts/check.sh`/`80` 或任何鼠标键盘/截图/AX 写操作；`swift build`、`swift test`、`lovelife` CLI 脚本全部显式使用隔离临时 `LOVELIFE_DATA_DIR` 并在测后清理。Step 10.3 的 `WHITELIST_OK` Python 白名单核对、Step 7.2/9.2 Python 静态检查均在提交后实跑通过；`Scripts/check.sh` 含 `80` 的一次完整 exit 0 为解锁会话既有实测记录（本次返修按纪律未重跑 GUI `80`/`check.sh`）。

### 主公人工桌面验收与代码审阅收尾结论（2027-01-02）

- **定稿版本与代码集中审阅返修**：代码集中审阅与定点返修已完成，主公手测定稿代码 commit 为 `e9859f6a2238dc5d3973a5dce4fe72ebeef2f1d3`（返修 commit `b333a6d`、`e9859f6` 已修完 `git diff --check` 空白门禁、`refresh() -> Bool?` 取代态误报、弹窗 `displayDeleteItems` 关窗渲染保护、恢复复盘竞态保护、备份裁剪跳过当前份与文档口径）。此后仅有文档验收结果回填提交，无产品代码改动；版本保持 `0.1.0`、`schemaVersion`/`user_version` 保持 2、`PlannerError` 保持 18 个 case。
- **自动门禁结果**：全量 `swift test` 78 项通过（原基线 62 项零改动 + 新增 16 项），纯 CLI 子脚本 `60`/`70`/`85`/`90` 通过，桌面真实鼠标脚本已测通过 R1–R4（标题连续点击、右键菜单、单条确认删除+自动备份、五类视图右键），`git diff --check fa1d66e HEAD` exit 0、23 路径白名单核对通过。最终文档回填提交上完整实跑 `Scripts/check.sh` exit 0（日志含 `Test run with 78 tests passed` 与末尾总结行 `CLI JSON, persistence, integrity and exit codes passed.`），`swift build` exit 0，Step 7.2/9.2/10.3 静态与白名单 Python 检查均 exit 0，`! grep -R -F '|| true' Scripts/check.d` 通过（Step 10.3 据此补勾 `- [x]`）。
- **主公人工桌面手测环境与结论**：主公人工手测全部通过（覆盖清单中的 Shift/⌘ 组合、右键/批量删除、自动备份恢复、关联保护、归档只读、最小窗口等核心项）；外部删除后按 `⌘R` 刷新属既定设计口径并已实测确认。实测时间为 2027-01-02 上午约 09:16–09:40；环境为主公使用协调者按 `e9859f6` 构建并独立签名的隔离测试副本（独立 Bundle ID `local.lovelife.manualtest`、显示名 `LL23手测副本`），连接完全隔离的临时数据目录（预置 222 条收集箱 `测试-`/`保留-` 对照任务及清单、日周月、关联、逾期、归档样例），全程未触碰默认日常库与 `/Applications` 正式 App。
- **主公人工手测覆盖明细**：Shift/⌘ 物理修饰键组合与时机（含冷启动 Shift、范围连选、跳选剔除、多选保护）、标题单击与首屏详情删除入口、右键取消与单条确认删除（含关窗不闪 0 文案检查）、右键批量删除与计数一致、删除前自动备份生成与「从备份恢复」整库回滚（备份后新增项被回滚）、详情关联跳转后刷新不误清与 `List` 内 Toggle/Picker/DatePicker/弹窗可点、输入框 `⌘A` 不抢焦点、删除目标/父任务只解除归属而不连带删日行动与子任务、已归档只读禁用提示、最小窗口布局与大清理体验。
- **`⌘R` 外部删除刷新口径说明**：主公在测试过程中通过终端 `lovelife delete` 外部删除后观察到界面行仍在，经核实为「CLI 外部写入后桌面按设计需刷新（`⌘R`）重读」的预期缓存刷新口径；主公按下 `⌘R` 后该行立即消失，确认非缺陷。主公最终明确确认「手测全部通过」（原话确认刷新后消失、手动删除无误、手测全部通过）。
- **脚本 D/G 全量未执行边界（诚实区分）**：脚本 D1–D15 与剩余 G 合成事件矩阵（及 R5–R6 脚本项）因窗口跨桌面 Space 激活受限、测试驱动器占用鼠标影响负责人使用电脑而未全量执行，中止时产品代码零改动。**脚本 D/G 全量合成事件矩阵未完整执行，改由主公人工真实鼠标手测替代并通过**，不写为「G01–G39 脚本全部通过」，也不把任何未以脚本执行的矩阵项勾选为脚本 `- [x]`。
- **计划勾选与视觉参数最终口径**：计划中 D/G 合成事件相关 Step（Step 8.1、8.2、9.2、11.1、11.2、11.3）及未单独全量脚本化勾选的 Step 6.4、11.4 均保持 `- [ ]` 不勾选，并已在旁边注明「已由主公人工真实鼠标验收通过替代，脚本未全量执行」（Step 6.4/11.4 另注明自动门禁或提交/PR 实际状态）；唯一补勾 `- [x]` 的是已机器实测通过的静态/白名单检查步骤 Step 10.3。`listRowInsets` 最终保持 `EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16)` 未微调，主公人工手测已核对首屏入口与最小窗口布局通过。上方阶段 A 锁屏期的「GUI 未验证边界/待解锁/顺延」注记均为当时历史记录，最终验收状态以本小节为准。Draft PR #25 保持 Draft，本轮回填不 push，转 Ready、合并与 Issue #23 关闭均留待主公决定。
