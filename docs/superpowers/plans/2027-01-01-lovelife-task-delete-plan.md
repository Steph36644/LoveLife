# LoveLife 任务删除 TDD 实施计划（LL #20）

> 2027-01-01 起草 · 路径 B · 2027-01-01 经审阅由 Siri 定稿（`230b1fc`）并完成 TDD 实现与桌面实测 · 当前状态：**集中代码审阅已通过（建议合并，0 Blocker / 0 Important），Draft PR #21 待负责人决定合并（实现与偏差记录见文末）**。
>
> **For agentic workers:** 本计划供实现阶段（发回本对话同一 Worktree/分支后）由本任务执行者按 Task 顺序 TDD 执行。Steps 使用 `- [ ]` 勾选跟踪。每个 Task 必须严格红→绿，先写失败测试、运行记录失败证据、再写最小实现转绿，禁止先写实现再补测试。
>
> **Goal:** 在不改 Schema v2、不改 `Package.swift`、不新增 `PlannerError` case 的前提下，交付 Core `deleteTask` 物理删除、`lovelife delete <id>` CLI、桌面详情面板带确认弹窗的删除入口与测试数据清理闭环。
>
> **Architecture:** Core `PlannerService` actor 经 `withStoreTransaction`（单连接 `BEGIN IMMEDIATE`）在一个同步事务内先解除其他任务对目标的 `week_goal_id`/`parent_task_id` 引用（`revision` +1 并写事件），再删目标自身 `task_events`，最后删 `tasks` 行，提交后返回删除前 `TaskRecord` 快照。SQL 集中在 `Store+Deletion.swift` 与复用 `Store+Tasks.swift` 既有 `internal` helper；CLI 只调公开服务，桌面只调公开服务与 `PlannerStore`。
>
> **Spec:** [2027-01-01-lovelife-task-delete-design.md](../specs/2027-01-01-lovelife-task-delete-design.md)（下称「设计」，§编号均指该文件）。公开接口、错误码、CLI JSON、文件白名单与测试名以两份文档完全一致为准，禁止擅自改名。

## 执行上下文与前置门禁

- 工单：GitHub Issue **#20**（`https://github.com/Steph36644/LoveLife/issues/20`），标题 `LL #20｜任务删除功能与测试数据清理`。
- Worktree 与分支：沿用当前独立 Worktree（`ll-20-task-delete`）与分支 `Steph36644/ll-20-task-delete`（基线 `3c7444d`）。一任务 = 一 Issue = 一 Worktree = 一执行 Worker = 一个最终 Draft PR，不另建分支或 Worktree。
- 阶段一（本计划当前已完成的部分）只新建并本地提交两份 Markdown 文档，不 push、不建 PR、不改代码。后续实现阶段由主人/Siri 决定开工、文档审阅定稿后派回本对话执行。

### 审阅门禁（实现开工前必过）

- [x] 确认设计文档与本计划的独立审阅已完成，且 Siri 已核对本轮审阅修订 diff 定稿（当前修订已落实全部协调者裁决与 Important/Minor 项）；若定稿核对再改签名/测试名/白名单，先同步修订两份文档并本地提交修订，再开始 Task 1。
- [x] 确认根 `AGENTS.md` 流程：实现中只改白名单内文件；TDD 完成后先本地自测并提交 Draft PR，随后由 Siri 组织集中代码审阅，合并必须等负责人明确同意（Worker 永不合并）。

## Global Constraints（全局硬约束）

以下约束隐式包含在每个 Task 中：

- `Package.swift` **零改动**；只用 Foundation、系统 `SQLite3`、SwiftUI/Observation、Swift Testing 与 POSIX shell；`version` 保持 `0.1.0`。
- Schema 不变：`schemaVersion` 与 `PRAGMA user_version` 保持 **2**，仍为 5 张表；不改 `Migrations.swift`。
- `PlannerError.swift` **零改动**（保持 18 个 case）：不存在/重复删除用 `.notFound`（`not_found` exit 2）；SQLite/触发器失败映射 `.storageUnavailable`（`storage_unavailable` exit 3）并整体回滚。
- 跨文件扩展成员显式 `internal`（`deleteTaskIn`、`deleteTaskEvents`、`deleteTaskRow`）或 `public`（`deleteTask`），禁止 `private`。`withStoreTransaction`/`withTransaction` 闭包同步执行，内部无 `await`、不调用公开 `service.xxx`、不再 `openStore()`。
- SQL 值一律 `sqlite3_bind_*` 参数绑定；SQL 只写在 `SQLiteStore` 扩展（`Store+Deletion.swift`）中。
- 测试只用 UUID 临时目录与虚构数据，传 `environment: ["LOVELIFE_DATA_DIR": dir]`，禁止 `setenv`、禁止读写默认日常库或真实桌面数据。测试目录 `defer` 清理。
- `Tests/` 只新建 `DeletionTests.swift`，不改任何既有测试文件；脚本编号用 **`85-task-delete.sh`**（`80` 预留给并行 #18），不改 `Scripts/check.sh` 与既有 `check.d/*.sh`。
- 文档与提交内容中不得出现本机用户目录绝对路径（形如 macOS 用户主目录开头的绝对路径）、真实库路径或凭据；截图只存仓库外临时目录、不进 Git。
- 每 Task 记录真实命令输出作为红/绿证据；若某保护性测试在新分支实现前即通过（仅允许计划中明确标注的回滚不变量保护测试 Test 9），如实记录首跑结果，不编造失败输出。

## Interfaces（契约基准，实现时逐字一致）

### Core 签名

文件 `Sources/LoveLifeCore/PlannerService+Deletion.swift`：

```swift
@discardableResult
public func deleteTask(id: Int64) throws -> TaskRecord

// 在 extension PlannerService 内：
    internal func deleteTaskIn(
        store: SQLiteStore,
        calendar: CivilCalendar,
        now: Int64,
        id: Int64
    ) throws -> TaskRecord
```

`deleteTask` 方法体：
```swift
try withStoreTransaction { store, calendar, now in
    try deleteTaskIn(store: store, calendar: calendar, now: now, id: id)
}
```

`deleteTaskIn` 内部步骤顺序（设计 §3.3）：
1. `let snapshot = try store.requireTask(id: id)`。
2. `try store.fetchLinkedActions(goalID: id).sorted { $0.id < $1.id }` 循环：对每个 `action` 先 `try store.updateWeekGoal(taskID: action.id, goalID: nil)`，再 `try store.insertEvent(taskID: action.id, occurredAt: now, kind: "goal_changed", oldValue: String(id), newValue: nil)`。（Cycle 2 加入）
3. `try store.fetchSubtasks(parentID: id).sorted { $0.id < $1.id }` 循环：对每个 `child` 先 `try store.updateParent(taskID: child.id, parentID: nil)`，再 `try store.insertEvent(taskID: child.id, occurredAt: now, kind: "parent_changed", oldValue: String(id), newValue: nil)`。（Cycle 3 加入）
4. `try store.deleteTaskEvents(taskID: id)`。
5. `try store.deleteTaskRow(id: id)`。
6. 返回 `snapshot`。

文件 `Sources/LoveLifeCore/Store+Deletion.swift`（`import Foundation`、`import SQLite3`，扩展 `SQLiteStore`）：

```swift
internal func deleteTaskEvents(taskID: Int64) throws
internal func deleteTaskRow(id: Int64) throws
```
- `deleteTaskEvents`：`DELETE FROM task_events WHERE task_id = ?`，绑定 1，检查 `sqlite3_step(statement) == SQLITE_DONE`，否则抛 `PlannerError.storageUnavailable`。
- `deleteTaskRow`：`DELETE FROM tasks WHERE id = ?`，绑定 1，检查 `sqlite3_step(statement) == SQLITE_DONE && sqlite3_changes(db) == 1`，否则抛 `PlannerError.storageUnavailable`。两者都用 `withStatement`（其内部已负责 `sqlite3_finalize`，闭包内不要再调用 `sqlite3_finalize`）。

### Desktop Store 签名

`Sources/LoveLifeDesktop/PlannerStore.swift` 内新增：
```swift
@discardableResult
func deleteTask(id: Int64) async -> Bool
```

方法约束：自行管理 `isBusy`（首行 `guard !isBusy else { return false }`、`isBusy = true`、`defer { isBusy = false }`），**不调用/不嵌套 `runMutation`**（避免 `isBusy` 已 true 后被 `runMutation` 的 `guard !isBusy` 静默跳过）。成功删除后若 `selectedTaskID == id` 则 `await selectTask(nil)`（复用其 nil 分支递增 `detailGeneration`、清空选中与详情、关闭 Inspector），随后 `await refresh()`；非当前选中则不动选中态只 `await refresh()`；失败只 `setError` 并返回 `false`。

### CLI 分支与帮助文本

`CLI+Tasks.swift`：在 `TaskCommands.commands`（`Set<String>`）集合中追加 `"delete"`，`switch` 分支：
```swift
case "delete":
    let id = singleID(options)
    let task = try await service.deleteTask(id: id)
    try options.write(task, text: "已删除 #\(task.id) \(task.title)")
```
- `--json` 成功输出：被删前 `TaskRecord` 完整 JSON（`sortedKeys`、ISO-8601 日期、非 `nil` 键，含 `id/title/notes/status/createdAt/position/revision` 等），末尾换行，exit 0。
- 非 JSON 成功输出：`已删除 #<id> <title>`（`#<id>` 后**一个单空格**），严格单行，末尾换行，exit 0。
- 失败：stdout 空；`--json` 时 stderr 单行 `{"error":...,"message":...}` + `\n`。

`LoveLifeCLI.swift` `usage` 中在 `complete <id> / reopen <id> / cancel <id>` 行下插入：
```text
  delete <id>                         永久删除任务（不可恢复；返回删除前快照，Agent 删除前先 task 核对）
```

桌面仅详情面板一个入口，弹窗参数与按钮：
- 标题：`永久删除这个任务？`
- message：`永久删除后不可恢复（取消任务仍会保留记录）。关联的日行动与子任务不会被删除，只会解除归属。`
- 入口文案：`删除任务…`（按钮 `.disabled(store.isBusy || isReadOnly)`）。
- 确认按钮闭包（必须含 guard）：
  ```swift
  Button("永久删除", role: .destructive) {
      guard !store.isBusy, !isReadOnly else { return }
      Task { await store.deleteTask(id: task.id) }
  }
  ```
- 取消按钮：`Button("取消", role: .cancel) {}`。
- `isReadOnly` 口径：仅「当前处于已归档清单视图时」为 `true`（`TaskDetailView` 现有 `isReadOnly` 实现），与详情现有只读规则一致。

### 文件白名单（实现阶段只允许这些路径的改动）

新建（4）：
- `Sources/LoveLifeCore/PlannerService+Deletion.swift`
- `Sources/LoveLifeCore/Store+Deletion.swift`
- `Tests/LoveLifeCoreTests/DeletionTests.swift`
- `Scripts/check.d/85-task-delete.sh`

修改源码（4）：
- `Sources/LoveLifeCLI/CLI+Tasks.swift`
- `Sources/LoveLifeCLI/LoveLifeCLI.swift`（仅 `usage` 文本）
- `Sources/LoveLifeDesktop/PlannerStore.swift`
- `Sources/LoveLifeDesktop/TaskDetailView.swift`

修改既有文档（3）：
- `README.md`
- `docs/architecture.md`
- `docs/roadmap.md`

回写本任务文档（2）：
- `docs/superpowers/specs/2027-01-01-lovelife-task-delete-design.md`
- `docs/superpowers/plans/2027-01-01-lovelife-task-delete-plan.md`

禁止改动：`Package.swift`、`Migrations.swift`、`Models.swift`、`PlannerError.swift`、`BatchOperations.swift`、`Store+Tasks.swift`、`PlannerService+Scheduling.swift`、`SQLiteStore.swift`、`TaskRowView.swift`（`Sources/LoveLifeDesktop/TaskRowView.swift`，明确禁止改动，不加行菜单删除项）、`PlannerView.swift`、`PeriodPlanView.swift`、`ListTasksView.swift`、`DayPlanView.swift`、`InboxView.swift`、`Scripts/check.sh`、既有 `Scripts/check.d/*.sh`、既有 `Tests/` 文件、各级 `AGENTS.md`、`Scripts/build-app.sh`。

### 10 个 Core 测试函数名基准

1. `deleteRemovesTaskFromAllQueriesAndPersistsAcrossInstances`
2. `deleteRemovesHistoryAndEventsAndClearsMoveTraces`
3. `deleteGoalDetachesLinkedActionsWithRevisionAndEvent`
4. `deleteParentDetachesSubtasksWithoutDeletingThemAndDeletingChildKeepsParent`
5. `deleteTargetClearsBothGoalAndParentOnSameAction`
6. `deleteTaskKeepsCollectionAndOtherListTasks`
7. `deleteTaskDoesNotChangePeriodRecordsOrPeriodNumbers`
8. `deleteMissingOrRepeatedIDThrowsNotFoundWithoutSideEffects`
9. `deleteFailureRollsBackUnlinkAndKeepsTaskAndEvents`
10. `testCleanupScenarioRestoresInitialTaskCount`

---

## Task 1：Core 基础物理删除、跨实例持久与非干扰边界（Cycle 1，测试 1/2/6/7/8）

### - [x] Step 1.1（红：写测试文件骨架与 5 个测试）

新建 `Tests/LoveLifeCoreTests/DeletionTests.swift`，结构参照 `SchedulingTests.swift`：

```swift
import Foundation
import Testing
@testable import LoveLifeCore

private final class ClockBox: @unchecked Sendable {
    var value: Date
    init(_ value: Date) { self.value = value }
}

final class DeletionTests {
    // private helpers + 10 个 @Test func（本 Step 先写 1/2/6/7/8 五个）
}
```

私有 helper 要求（供全部 10 个测试共用）：
- `temporaryDirectory() -> URL`：`FileManager.default.temporaryDirectory.appendingPathComponent("LoveLife deletion \(UUID().uuidString)", isDirectory: true)`，每个测试 `let directory = temporaryDirectory()` + `defer { try? FileManager.default.removeItem(at: directory) }`。
- `makeService(directory: URL, clock: ClockBox) -> PlannerService` 与 `makeService(directory: URL, now: @escaping @Sendable () -> Date) -> PlannerService`：`timeZone` 固定 `TimeZone(identifier: "Asia/Shanghai")!`，`environment: ["LOVELIFE_DATA_DIR": directory.path]`。固定初始时刻 `Date(timeIntervalSince1970: 1_800_000_000)`，需要推进时钟时改 `clock.value`（按整秒加 60/120 秒）。
- `openRawStore(directory: URL) throws -> SQLiteStore`：`SQLiteStore(url: try StoreLocation.databaseURL(environment: ["LOVELIFE_DATA_DIR": directory.path]))`。用法放在局部 `do { let raw = try openRawStore(...); ... }` 作用域中，离开作用域释放连接后再让 `service` 执行下一次写操作。

本 Step 编写的 5 个测试精确断言：

1. `deleteRemovesTaskFromAllQueriesAndPersistsAcrossInstances`
   - 建任务 `t = try await service.add(title: "清理普通项", notes: "临时备注", start: "2027-01-15", end: "2027-01-15", weekKey: "2027-01-15", monthKey: "2027-01")`（1 月 15 日对 `asOf: "2027-02-01"` 已逾期）。
   - `let deleted = try await service.deleteTask(id: t.id)`；`#expect(deleted == t)`。
   - `await #expect(throws: PlannerError.notFound) { try await service.task(id: t.id) }`。
   - `#expect(try await service.list().isEmpty)`、`inboxTasks()` 不含、`dayPlan(date: "2027-01-15").items` 为空、`overdueTasks(asOf: "2027-02-01")` 不含、`queryRange(from: "2027-01-15", to: "2027-01-15")` 为空。
   - `status` 断言 `taskCount == 0`、`schemaVersion == 2`。
   - 同 env 新建 `PlannerService`（`reopened`）：`task(id:)` 仍抛 `.notFound`，`list()` 为空，`status().taskCount == 0`。
   - `let next = try await service.add(title: "新建替代任务")`：`#expect(next.id > t.id)`；`#expect(try await service.deleteTask(id: next.id) == next)`，最终 `taskCount == 0`。
   - 备份冒烟：`let backupDir = directory.appendingPathComponent("backup-smoke", isDirectory: true)`，先 `try FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)`，再调 `let backup = try await service.makeBackup(toDirectory: backupDir.path)`（`toDirectory` 参数类型为绝对路径 `String`），断言 `#expect(backup.schemaVersion == 2)` 且 `#expect(backup.taskCount == 0)`（验证物理删除后的库可正常被既有备份接口读取备份）。
2. `deleteRemovesHistoryAndEventsAndClearsMoveTraces`
   - 用 `clock` 每步推进 60 秒：建任务 `start: "2027-01-20"` → `reschedule` 到 `"2027-01-25"` → 再 `reschedule` 到 `"2027-01-28"` → `complete` → `reopen` → `cancel`。断言 `try await service.history(taskID: t.id).count >= 6`；`dayPlan(date: "2027-01-20").movedAway.contains { $0.taskID == t.id }` 为 `true`。
   - `deleteTask` 成功返回快照（证明 `task_events` 的 RESTRICT 未阻塞）。
   - `history(taskID:)` 抛 `.notFound`；`dayPlan(date: "2027-01-20").movedAway` 不含 `t.id`；`list()` 不含。
   - raw store：`integer("SELECT count(*) FROM task_events WHERE task_id = \(t.id)")` 为 0；`integer("SELECT count(*) FROM tasks WHERE id = \(t.id)")` 为 0；`integer("SELECT count(*) FROM pragma_foreign_key_check")` 为 0。
3. `deleteTaskKeepsCollectionAndOtherListTasks`（对应上表测试 6，函数名如下）
   - 注意函数名严格写为 `deleteTaskKeepsCollectionAndOtherListTasks`。
   - `folder = createCollection(kind: .folder, name: "测试夹")`、`l1 = createCollection(kind: .list, name: "清单一", parentID: folder.id)`、`l2 = createCollection(kind: .list, name: "清单二")`（以实际 `createCollection` 签名为准，先 grep `PlannerService+Organization.swift` 核对参数标签）。
   - T1/T2 入 `l1.id`，T3 入 `l2.id`；记录 `beforeCollections = try await service.listCollections(includeArchived: true)`。
   - 删 T1 后：`listCollections(includeArchived: true)` 仍 `== beforeCollections`；`listTasks(listID: l1.id).map(\.id)` 为 `[t2.id]`；`listTasks(listID: l2.id).map(\.id)` 为 `[t3.id]`；`task(id: t1.id)` 抛 `.notFound`。
4. `deleteTaskDoesNotChangePeriodRecordsOrPeriodNumbers`（测试 7）
   - 写复盘（三种周期键格式严格分开）：
     - 日：`setReview(type: .day, key: "2027-02-01", text: "日复盘虚构")`
     - 周：`setReview(type: .week, key: "2027-02-01", text: "周复盘虚构")`（周键为该周周一 `"2027-02-01"`）
     - 月：`setReview(type: .month, key: "2027-02", text: "月复盘虚构")`（月键为 `YYYY-MM` 格式 `"2027-02"`，**严禁**给 `.month` 传 `"2027-02-01"`，否则会抛 `PlannerError.invalidPeriod` 造成假红）
   - 写数字（同样严格区分周期键）：
     - 周：`setNumber(type: .week, key: "2027-02-01", field: "资金", value: -2.5)` 与 `setNumber(type: .week, key: "2027-02-01", field: "次数", value: 0)`
     - 月：`setNumber(type: .month, key: "2027-02", field: "收入", value: 1200)` 与 `setNumber(type: .month, key: "2027-02", field: "结余", value: 0)`
   - 删除前先读基线：`dayReviewBefore = try await service.periodRecord(type: .day, key: "2027-02-01")`、`weekReviewBefore = try await service.periodRecord(type: .week, key: "2027-02-01")`、`monthReviewBefore = try await service.periodRecord(type: .month, key: "2027-02")`，以及 `weekNumbersBefore = try await service.periodNumbers(type: .week, key: "2027-02-01")`、`monthNumbersBefore = try await service.periodNumbers(type: .month, key: "2027-02")`；并记录 raw store 中 `period_records` 与 `period_numbers` 的 `count(*)`。
   - 建并删除一条排期在 `"2027-02-01"` 的任务后：再次用上述精确键调用 `periodRecord(type: .day, key: "2027-02-01")`、`.week` 配 `"2027-02-01"`、`.month` 配 `"2027-02"` 断言与各自删前基线 `==`；`periodNumbers(type: .week, key: "2027-02-01")` 与 `periodNumbers(type: .month, key: "2027-02")` 与删前 `==`；raw store 两表 `count(*)` 不变。
5. `deleteMissingOrRepeatedIDThrowsNotFoundWithoutSideEffects`（测试 8）
   - `deleteTask(id: 999_999)` 与 `deleteTask(id: 0)` 均抛 `.notFound`；`status().taskCount == 0`。
   - 建一条任务 T 后第一次 `deleteTask` 成功，第二次对同一 `T.id` 调用抛 `.notFound`。
   - raw store 中 `task_events` 的 `count(*)` 等于剩余任务应有的事件数（失败删除未写入任何新事件）。

> 写这 5 个函数前先用 `Grep` 核对 `PlannerService+Organization.swift` / `PlannerService+Periods.swift` 中 `createCollection`、`listTasks`、`setReview`、`setNumber`、`listCollections` 的精确参数标签，避免标签笔误导致假红（假红必须是缺 `deleteTask` 而非测试本身语法/标签错误）。

### - [x] Step 1.2（运行确认红）

在仓库根目录执行：
```sh
swift test --filter DeletionTests
```
确认退出码非 0，失败原因为编译错误 `value of type 'PlannerService' has no member 'deleteTask'`（Swift 新方法未声明时的标准 Red 表现）。把命令与关键报错行记入本 Task 实测记录/后续 PR 描述。若报错是测试代码自身参数标签或语法错误，先修正测试再重跑直到失败原因仅为缺 `deleteTask`。

### - [x] Step 1.3（最小实现：基础删除事务）

1. 新建 `Sources/LoveLifeCore/Store+Deletion.swift`：`import Foundation`、`import SQLite3`，`extension SQLiteStore` 内实现 `deleteTaskEvents(taskID:)` 与 `deleteTaskRow(id:)`（签名见 Interfaces；参数绑定、检查 `SQLITE_DONE` 与 `sqlite3_changes(db) == 1`）。
2. 新建 `Sources/LoveLifeCore/PlannerService+Deletion.swift`：实现 `public func deleteTask(id:) -> TaskRecord` 与 `internal func deleteTaskIn(...)`，此时 `deleteTaskIn` 最小实现只做：
   `let snapshot = try store.requireTask(id: id)` → `try store.deleteTaskEvents(taskID: id)` → `try store.deleteTaskRow(id: id)` → `return snapshot`。
   （不要在本 Step 提前写 goal/parent 解除循环，留给 Cycle 2/3 的真实约束红来驱动。）

### - [x] Step 1.4（运行确认绿）

```sh
swift test --filter DeletionTests
```
确认 5 个测试全部通过、退出码 0；再跑 `swift build` 确认包构建通过。勾选本 Task 完成项。

---

## Task 2：Core 解除周目标引用与失败回滚原子性（Cycle 2，测试 3/9）

### - [x] Step 2.1（红：追加测试 3 与测试 9）

在 `DeletionTests` 中追加（不改既有 5 个测试）：

3. `deleteGoalDetachesLinkedActionsWithRevisionAndEvent`
   - 用 `ClockBox`；建周目标 `g`（`title: "周目标G"`）、两个关联行动 `a1`/`a2`（`add(..., start: ..., weekGoalID: g.id)`）、一个无目标对照行动 `b`。
   - 记录 `a1Before = try await service.task(id: a1.id)`、`a2Before`、`bBefore`（`revision` 均为 1）。将 `clock.value` 增加 120 秒（如 `clock.value = clock.value.addingTimeInterval(120)`）。
   - `let deleted = try await service.deleteTask(id: g.id)`；`#expect(deleted.id == g.id)`。
   - A1/A2：`let nowA1 = try await service.task(id: a1.id)`，断言 `weekGoalID == nil`、`status == a1Before.status`、`title/scheduledStart` 不变、`revision == a1Before.revision + 1`（A2 同理）。
   - 历史：`let h1 = try await service.history(taskID: a1.id)`，最后一条 `last` 满足 `kind == "goal_changed"`、`oldValue == String(g.id)`、`newValue == nil`、`occurredAt == clock.value`（A2 同理）。
   - 对照 B：`task(id: b.id)` 与 `bBefore` 完全相等。
   - 同 env 新建 `PlannerService` 读 A1：`weekGoalID == nil`。
   - `linkedActions(goalID: g.id)` 抛 `.notFound`。
9. `deleteFailureRollsBackUnlinkAndKeepsTaskAndEvents`
   - 建目标 `g`、关联行动 `a`（`weekGoalID: g.id`）；记录 `gBefore`、`aBefore`、`gEventsBefore = try await service.history(taskID: g.id).count`、`aEventsBefore = try await service.history(taskID: a.id).count`。
   - 注入失败触发器（放在局部 `do` 作用域里，离开作用域即关闭 raw store 连接）：
     ```swift
     do {
         let raw = try openRawStore(directory: directory)
         try raw.execute("CREATE TRIGGER fail_delete_g BEFORE DELETE ON tasks WHEN OLD.id = \(g.id) BEGIN SELECT RAISE(ABORT, 'injected delete failure'); END;")
     }
     ```
   - `await #expect(throws: PlannerError.storageUnavailable) { try await service.deleteTask(id: g.id) }`。
   - 回滚不变量断言：`task(id: g.id)` 等于 `gBefore`（`revision` 未变）；`task(id: a.id)` 等于 `aBefore`（`weekGoalID` 仍是 `g.id` 且 `revision` 未 +1）；`history(taskID: g.id).count == gEventsBefore`、`history(taskID: a.id).count == aEventsBefore`（没有残留新写的 `goal_changed` 事件）。
   - 再开 raw store 执行 `DROP TRIGGER fail_delete_g`，关闭后调用 `deleteTask(id: g.id)` 成功，确认 `task(id: g.id)` 抛 `.notFound` 且 `a` 的 `weekGoalID == nil`。

### - [x] Step 2.2（运行确认红）

```sh
swift test --filter DeletionTests
```
- 预期红证据：测试 3 `deleteGoalDetachesLinkedActionsWithRevisionAndEvent` **失败**，原因是 `DELETE FROM tasks` 撞上行关联行动 `tasks.week_goal_id` 的 `ON DELETE RESTRICT` 外键约束，`deleteTask` 抛出 `PlannerError.storageUnavailable` 而测试预期成功（Swift Testing 报错为未预期抛出 `storageUnavailable`）。
- 关于测试 9 的如实说明：它属于「整事务回滚不变量保护测试」。在当前实现尚未进入步骤 5 就因外键/trigger 失败回滚时，关联与事件本来就会恢复原状，因此 Test 9 首跑可能直接通过——这属于保护基线，如实记录其首跑通过即可，本 Cycle 的强制红测由 Test 3 承担；同时可在回滚测试中顺带核对 raw `task_events` 与 `tasks` 状态佐证无半删。

### - [x] Step 2.3（最小实现：goal 解除循环）

只在 `PlannerService+Deletion.swift` 的 `deleteTaskIn` 中，于 `requireTask` 之后、`deleteTaskEvents` 之前插入步骤 2（goal 解除循环，见 Interfaces 第 2 步），不写任何新 SQL、不动 `Store+Deletion.swift` 既有方法。

### - [x] Step 2.4（运行确认绿）

```sh
swift test --filter DeletionTests
swift test
```
确认 `DeletionTests` 7 项测试全绿，且既有全部测试（`swift test`）无回归。勾选本 Task 完成项。

---

## Task 3：Core 解除父子关系、双重关联与测试清理闭环（Cycle 3，测试 4/5/10）

### - [x] Step 3.1（红：追加测试 4、5、10）

在 `DeletionTests` 中追加最后 3 个测试：

4. `deleteParentDetachesSubtasksWithoutDeletingThemAndDeletingChildKeepsParent`
   - 建父 `p` 与子 `c1`、`c2`（`parentTaskID: p.id`）。记录 `c1Before`/`c2Before`。
   - 删 `p`：返回 `p` 快照；`task(id: p.id)` 抛 `.notFound`；`subtasks(parentID: p.id)` 抛 `.notFound`；`c1`/`c2` 仍存在、`parentTaskID == nil`、`status` 不变、`revision == before + 1`；各自 `history` 末条事件 `kind == "parent_changed"`、`oldValue == String(p.id)`、`newValue == nil`。
   - 另建 `p2` 与子 `c3`（`parentTaskID: p2.id`）：记录 `p2Before = try await service.task(id: p2.id)`；执行 `let deletedC3 = try await service.deleteTask(id: c3.id)` 接住返回值并断言 `#expect(deletedC3.parentTaskID == p2.id)`（钉住返回快照保留删除前关系字段的契约）；`task(id: c3.id)` 抛 `.notFound`；`task(id: p2.id)` 与 `p2Before` 完全相等（父任务 revision 不变）；`subtasks(parentID: p2.id)` 返回 `[]`。
5. `deleteTargetClearsBothGoalAndParentOnSameAction`
   - 建目标 `g`，再建 `x`（同时传 `weekGoalID: g.id` 与 `parentTaskID: g.id`——先确认 `g` 无父任务以满足一层约束）。确认 `add` 允许这种组合后记录 `xBefore`（若 `add` 拒绝需核对：当前 `addIn` 对 `weekGoalID` 只 `requireTask`，对 `parentTaskID` 只要求 `parent.parentTaskID == nil`，因此允许）。
   - 删 `g` 后：`x` 仍存在，`weekGoalID == nil` 且 `parentTaskID == nil`，`revision == xBefore.revision + 2`；`history(taskID: x.id)` 末尾两条（`Array(events.suffix(2))`）的 `kind` 依次为 `["goal_changed", "parent_changed"]`，二者 `oldValue` 均 `== String(g.id)`、`newValue` 均 `== nil`。
10. `testCleanupScenarioRestoresInitialTaskCount`
   - 先建 2 条基准任务（如 `"日常保留甲"`、`"日常保留乙"`），记录 `let initial = try await service.status()`（`taskCount == 2`）与 `baselineList = Set(try await service.list().map(\.id))`。
   - 创建临时周目标 `goal1`/`goal2`、挂在它们下面的关联行动若干、挂在 `goal1` 下的子任务若干，凑满 **N = 20 个**测试任务，标题统一以 `"LL验收测试-"` 为前缀（例如 `"LL验收测试-01"`…`"LL验收测试-20"`）；对其中的若干任务执行 `reschedule` 与 `complete` 产生事件与改期痕迹。把所有 20 个测试任务 ID 收进 `var createdIDs: [Int64]`（断言 `createdIDs.count == 20`）。此时 `status().taskCount == initial.taskCount + 20`。
   - 清理循环**故意先删目标**再删其余（直接 `for id in orderedIDs { _ = try await service.deleteTask(id: id) }`，不捕获吞掉错误——清理失败要让测试直接抛错失败）。`orderedIDs` 把 `goal1.id`、`goal2.id` 排在最前，其余 ID 随后。
   - 清理后断言：
     - `try await service.status().taskCount == initial.taskCount` 且 `schemaVersion == initial.schemaVersion == 2`；
     - `Set(try await service.list().map(\.id)) == baselineList`（只剩最初 2 条基准任务，ID 集合完全一致）；
     - `list()` 中没有任何 `title.hasPrefix("LL验收测试-")` 的任务；
     - raw store 中对每个已删 ID（用 `SELECT count(*) FROM task_events WHERE task_id IN (...)` 拼接 20 个数值 ID）`task_events` 行数为 0；`SELECT count(*) FROM pragma_foreign_key_check` 为 0。

### - [x] Step 3.2（运行确认红）

```sh
swift test --filter DeletionTests
```
预期红证据：测试 4、5、10 **全部失败**，失败原因均为被删父/目标任务仍有存活子任务引用，删除时撞 `tasks.parent_task_id` 的 `ON DELETE RESTRICT`，抛出未预期的 `PlannerError.storageUnavailable`。记录失败摘要（若个别子断言因执行顺序未走到，确认首要失败原因确为外键拒绝删除而非测试笔误）。

### - [x] Step 3.3（最小实现：parent 解除循环）

在 `deleteTaskIn` 中 goal 循环之后、`deleteTaskEvents` 之前插入步骤 3（parent 解除循环，见 Interfaces 第 3 步）：复用 `store.fetchSubtasks(parentID: id)`，按 `id` 升序排序后逐行 `updateParent(taskID:parentID:nil)` + `insertEvent(kind: "parent_changed", oldValue: String(id), newValue: nil, occurredAt: now)`。不新增 SQL 文件/方法。

### - [x] Step 3.4（运行确认绿）

```sh
swift test --filter DeletionTests
swift test
```
确认 `DeletionTests` 10 个测试全部通过，且 `swift test` 全套测试全绿。同时运行 `swift test list | grep -c DeletionTests` 或参考 `swift test` 汇总输出的测试总数，记下当前 Swift 测试总数供 Task 6 回写 `roadmap.md` 使用（例如基线 52 + 新增 10 = 62，但以实测输出为准，不写死猜测值）。

---

## Task 4：CLI `delete` 命令与跨进程脚本（Cycle 4）

### - [x] Step 4.1（红：先写完整脚本 `Scripts/check.d/85-task-delete.sh`）

新建 `Scripts/check.d/85-task-delete.sh`，写入以下完整内容，并执行 `chmod +x Scripts/check.d/85-task-delete.sh`（`check.sh` 以 `sh "$script" "$cli"` 调用，脚本本身无需改 `check.sh`）。注意其中 `"已删除 #$plain_id 临时文本任务"` 的 `#<id>` 与标题之间含**一个单空格**。

```sh
#!/bin/sh
set -eu
cli="$1"
case "$cli" in /*) ;; *) cli="$(pwd)/$cli" ;; esac
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export LOVELIFE_DATA_DIR="$scratch/data"

jget() { /usr/bin/python3 -c "$1"; }

expect_err() {
  want_exit="$1"; want_code="$2"; shift 2
  actual=0
  "$cli" --json "$@" >"$scratch/out" 2>"$scratch/err" || actual=$?
  [ "$actual" -eq "$want_exit" ]
  [ ! -s "$scratch/out" ]
  [ "$(plutil -extract error raw -o - "$scratch/err")" = "$want_code" ]
  [ "$(wc -l < "$scratch/err" | tr -d ' ')" = "1" ]
}

"$cli" --help | grep -q 'delete <id>'

# Plain scheduled task with history: delete returns pre-delete TaskRecord snapshot.
t=$("$cli" --json add "待清理任务甲" --notes "虚构备注" --date 2027-02-01)
tid=$(printf '%s' "$t" | plutil -extract id raw -o - -)
"$cli" --json reschedule "$tid" --date 2027-02-02 >/dev/null
"$cli" --json complete "$tid" >/dev/null
"$cli" --json reopen "$tid" >/dev/null

"$cli" --json delete "$tid" >"$scratch/deleted.json"
test "$(plutil -extract id raw -o - "$scratch/deleted.json")" = "$tid"
test "$(plutil -extract title raw -o - "$scratch/deleted.json")" = "待清理任务甲"
test "$(plutil -extract status raw -o - "$scratch/deleted.json")" = "open"
test "$(plutil -extract notes raw -o - "$scratch/deleted.json")" = "虚构备注"
test "$(plutil -extract scheduledStart raw -o - "$scratch/deleted.json")" = "2027-02-02"
expect_err 2 not_found task "$tid"
expect_err 2 not_found history "$tid"
test "$("$cli" --json list | jget 'import sys,json; print(sum(1 for x in json.load(sys.stdin) if x["id"]=='"$tid"'))')" = "0"
test "$("$cli" --json day 2027-02-01 | jget 'import sys,json; d=json.load(sys.stdin); print(sum(1 for x in d["items"] if x["id"]=='"$tid"'), sum(1 for m in d["movedAway"] if m["taskID"]=='"$tid"'))')" = "0 0"
test "$("$cli" --json day 2027-02-02 | jget 'import sys,json; print(sum(1 for x in json.load(sys.stdin)["items"] if x["id"]=='"$tid"'))')" = "0"
test "$("$cli" --json range 2027-02-01 2027-02-03 | jget 'import sys,json; print(sum(1 for x in json.load(sys.stdin) if x["id"]=='"$tid"'))')" = "0"

# Non-JSON output is one exact concise Chinese line (single space after #id).
plain=$("$cli" --json add "临时文本任务")
plain_id=$(printf '%s' "$plain" | plutil -extract id raw -o - -)
text_out=$("$cli" delete "$plain_id")
test "$text_out" = "已删除 #$plain_id 临时文本任务"
expect_err 2 not_found delete "$plain_id"

# Double-dash literal separator positive case.
dash_t=$("$cli" --json add "分隔符删除任务")
dash_id=$(printf '%s' "$dash_t" | plutil -extract id raw -o - -)
"$cli" --json delete -- "$dash_id" | plutil -extract id raw -o - - | grep -qx "$dash_id"
expect_err 2 not_found task "$dash_id"

# Delete goal detaches action/subtask across processes with revision+1; entities survive.
wid=$("$cli" --json add "周目标草稿" --week 2027-02-01 | plutil -extract id raw -o - -)
aid=$("$cli" --json add "关联行动甲" --goal "$wid" --date 2027-02-03 | plutil -extract id raw -o - -)
sid=$("$cli" --json add "子任务甲" --parent "$wid" | plutil -extract id raw -o - -)
"$cli" --json delete "$wid" >"$scratch/delgoal.json"
test "$(plutil -extract id raw -o - "$scratch/delgoal.json")" = "$wid"
test "$("$cli" --json task "$aid" | jget 'import sys,json; d=json.load(sys.stdin); print("weekGoalID" not in d and d["status"]=="open" and d["revision"]==2)')" = "True"
test "$("$cli" --json task "$sid" | jget 'import sys,json; d=json.load(sys.stdin); print("parentTaskID" not in d and d["status"]=="open" and d["revision"]==2)')" = "True"
expect_err 2 not_found actions "$wid"
expect_err 2 not_found subtasks "$wid"
expect_err 2 not_found history "$wid"
"$cli" --json delete "$aid" >/dev/null
"$cli" --json delete "$sid" >/dev/null

# not_found and usage boundaries.
expect_err 2 not_found delete 999999
expect_err 2 not_found delete 0
expect_err 2 usage delete
expect_err 2 usage delete abc
expect_err 2 usage delete 1.5
expect_err 2 usage delete 99999999999999999999999999
expect_err 2 usage delete -1
expect_err 2 usage delete 1 2
expect_err 2 usage delete 1 --unknown-flag
expect_err 2 usage delete 1 --title 改名
expect_err 2 usage delete 1 --date 2027-02-01
expect_err 2 usage delete 1 --clear
expect_err 2 usage delete 1 --notes x
expect_err 2 usage delete 1 --clear-notes

# Delete two specific IDs consecutively, keep untouched task intact.
k1=$("$cli" --json add "连删一号" | plutil -extract id raw -o - -)
k2=$("$cli" --json add "连删二号" | plutil -extract id raw -o - -)
keep=$("$cli" --json add "保留任务" | plutil -extract id raw -o - -)
"$cli" --json delete "$k1" >/dev/null
"$cli" --json delete "$k2" >/dev/null
expect_err 2 not_found task "$k1"
expect_err 2 not_found task "$k2"
test "$("$cli" --json task "$keep" | plutil -extract title raw -o - -)" = "保留任务"
"$cli" --json delete "$keep" >/dev/null

# Overdue task disappears from overdue after delete.
ov=$("$cli" --json add "逾期清理样例" --date 2027-01-10)
ov_id=$(printf '%s' "$ov" | plutil -extract id raw -o - -)
test "$("$cli" --json overdue --as-of 2027-02-01 | jget 'import sys,json; print(sum(1 for x in json.load(sys.stdin) if x["id"]=='"$ov_id"'))')" = "1"
"$cli" --json delete "$ov_id" >/dev/null
test "$("$cli" --json overdue --as-of 2027-02-01 | jget 'import sys,json; print(sum(1 for x in json.load(sys.stdin) if x["id"]=='"$ov_id"'))')" = "0"

# Write-test cleanup scenario restores status.taskCount to its initial value.
base_count=$("$cli" --json status | plutil -extract taskCount raw -o - -)
cg=$("$cli" --json add "LL清理临时目标" | plutil -extract id raw -o - -)
ids="$cg"
i=1
while [ "$i" -le 15 ]; do
    if [ "$i" -le 5 ]; then
        new_id=$("$cli" --json add "LL验收测试-循环-$i" --date 2027-02-05 --goal "$cg" | plutil -extract id raw -o - -)
    elif [ "$i" -le 8 ]; then
        new_id=$("$cli" --json add "LL验收测试-循环-$i" --date 2027-02-05 --parent "$cg" | plutil -extract id raw -o - -)
    else
        new_id=$("$cli" --json add "LL验收测试-循环-$i" --date 2027-02-05 | plutil -extract id raw -o - -)
    fi
    ids="$ids $new_id"
    i=$((i + 1))
done
for id in $ids; do
    "$cli" --json delete "$id" >/dev/null
done
test "$("$cli" --json status | plutil -extract taskCount raw -o - -)" = "$base_count"
test "$("$cli" --json list | jget 'import sys,json; print(sum(1 for x in json.load(sys.stdin) if x["title"].startswith("LL验收测试-") or x["title"]=="LL清理临时目标"))')" = "0"
db="$LOVELIFE_DATA_DIR/LoveLife.sqlite"
test "$(sqlite3 "$db" 'PRAGMA integrity_check')" = "ok"
test "$(sqlite3 "$db" 'SELECT count(*) FROM pragma_foreign_key_check')" = "0"
```

脚本自检要点：无 `|| true`；`expect_err` 内只用 `|| actual=$?` 收集退出码（与 `30`/`70` 既有写法一致）；POSIX `sh` 语法（无数组、无 `[[ ]]`、无 `==`）；所有临时文件在 `$scratch` 内，`trap` 兜底清理；只操作独立 `LOVELIFE_DATA_DIR`。

### - [x] Step 4.2（运行确认红）

```sh
swift build
sh Scripts/check.d/85-task-delete.sh "$(swift build --show-bin-path)/lovelife"
```
预期非零退出：此时 `TaskCommands` 尚未认领 `delete`，脚本第一处 `"$cli" --json delete "$tid"`（或更早的 `--help | grep -q 'delete <id>'` 检查）即失败——`--help` 检查失败时 grep 退出 1 或 `delete` 返回 exit 2 `usage`，脚本因 `set -e` 直接退出非 0，不会继续产生任何成功假象。记录脚本非零退出码。

### - [x] Step 4.3（最小实现：CLI 分支与 help 文案）

1. `Sources/LoveLifeCLI/CLI+Tasks.swift`：
   - 在 `commands`（`Set<String>`）集合中追加 `"delete"`（加在其集合字面量内，例如 `"complete", "reopen", "cancel"` 后面）。
   - `switch command` 中在 `case "complete", "reopen", "cancel":` 分支后新增 `case "delete":`（代码见 Interfaces）。复用 `singleID(options)` 与 `options.write`，不新增私有 struct，不改 `valueFlags`/`booleanFlags`。
2. `Sources/LoveLifeCLI/LoveLifeCLI.swift`：仅把 Interfaces 中给定的 `delete <id>` 行插入 `usage` 的 `complete ...` 行下方。不改 `version = "0.1.0"`，不改 `main` 函数。

### - [x] Step 4.4（运行确认绿与 70/help 兼容）

```sh
swift build --product lovelife
sh Scripts/check.d/85-task-delete.sh "$(swift build --show-bin-path)/lovelife"
Scripts/check.sh
```
确认 `85-task-delete.sh` exit 0 全绿；`Scripts/check.sh` 整体 exit 0（含 `swift test` 全套、`10`–`70` 既有脚本、`70-release-consistency.sh` 的版本 `0.1.0` 与并发/备份/外发断言、`10-cli-foundation.sh` 的 `--help` grep、`git diff --check` 全部通过）。勾选本 Task 完成项。

---

## Task 5：桌面详情删除入口、确认弹窗与 Store 状态清理

说明：桌面 UI 暂无独立测试 target，按根 `AGENTS.md` 与 `Sources/LoveLifeDesktop/AGENTS.md` 用编译门禁加隔离数据库真实交互核对清单验证，**不伪造单元测试证据**。本 Task 只改 `PlannerStore.swift` 与 `TaskDetailView.swift` 两个桌面文件；`TaskRowView.swift` 及其余桌面视图文件均**禁止改动**（不加行 `.contextMenu` 删除项）。本 Task 每个 Step 完成后先跑编译门禁，再进 Task 7 做真实 GUI 交互核对。

### - [x] Step 5.1：实现 `PlannerStore.deleteTask(id:) async -> Bool`

在 `Sources/LoveLifeDesktop/PlannerStore.swift` 的 `runMutation` 附近加入以下方法（完整方法体与设计 §6.3 一致）：

```swift
@discardableResult
func deleteTask(id: Int64) async -> Bool {
    guard !isBusy else { return false }
    isBusy = true
    defer { isBusy = false }
    do {
        _ = try await service.deleteTask(id: id)
        goalTitleCache[id] = nil
        if selectedTaskID == id {
            await selectTask(nil)
        }
        await refresh()
        return true
    } catch {
        setError(error.localizedDescription)
        return false
    }
}
```

核对点：
- **不嵌套 `runMutation`**：本方法自行管理 `isBusy`（首行 `guard !isBusy else { return false }` 防御性早退，返回 `Bool` 故早退值为 `false`），直接 `try await service.deleteTask(id: id)`，不在 `isBusy = true` 期间调用 `runMutation`，避免被其 `guard !isBusy` 自锁跳过。
- **成功清理顺序固定**：先提交 Core 删除，再清 `goalTitleCache[id]`；若 `selectedTaskID == id` 调 `await selectTask(nil)`（复用现有 `nil` 分支同步递增 `detailGeneration`、清 `selectedTaskID`/`selectedTaskDetail`、设 `isInspectorPresented = false`，不触发复盘保存也不挂起），不手写那几行状态字段；最后 `await refresh()`。若 `selectedTaskID != id`（非当前选中任务被删），不动当前选中与详情，只执行 `await refresh()`。
- **失败处理**：失败分支只 `setError(error.localizedDescription)` 并返回 `false`，不动 `selectedTaskID`/`selectedTaskDetail`/`isInspectorPresented` 与列表缓存（原任务不丢）。
- 不改 `refresh()`/`selectTask(_:)`/`setInspectorPresented`/`runMutation` 既有签名。

### - [x] Step 5.2：详情面板 `TaskDetailView.swift` 删除区与确认弹窗

1. 属性区加 `@State private var showingDeleteConfirmation = false`。
2. `body` 的 `VStack` 中，在 `historySection` 之后插入平级行 `deleteSection`（**不要**放进带 `.disabled(isReadOnly)` 的父 section 内；与 `TaskDetailView` 现有顺序一致：`statusSection` 在前、`historySection` 在后，`deleteSection` 作为平级末尾项接在 `historySection` 后）。
3. 新增计算属性：
   ```swift
   private var deleteSection: some View {
       section("删除任务") {
           Text("永久删除不可恢复；只想停止做这件事时请用上方「取消任务」。")
               .font(.caption).foregroundStyle(.secondary)
           Button("删除任务…", role: .destructive) { showingDeleteConfirmation = true }
               .disabled(store.isBusy || isReadOnly)
               .accessibilityLabel("删除任务…")
           if let error = store.errorMessage {
               Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)
           }
       }
   }
   ```
   （说明：详情面板其他 section 已复用 `store.errorMessage` 展示；这里在删除区直接显示一份可让确认删除失败时的错误紧贴入口可见。`store.errorMessage` 在成功后会被 `refresh()` 清空。）
4. 在根 `ScrollView` 修饰链（`.sheet(isPresented: $showingParentPicker)` 附近）挂：
   ```swift
   .confirmationDialog(
       "永久删除这个任务？",
       isPresented: $showingDeleteConfirmation,
       titleVisibility: .visible
   ) {
       Button("永久删除", role: .destructive) {
           guard !store.isBusy, !isReadOnly else { return }
           Task { await store.deleteTask(id: task.id) }
       }
       Button("取消", role: .cancel) {}
   } message: {
       Text("永久删除后不可恢复（取消任务仍会保留记录）。关联的日行动与子任务不会被删除，只会解除归属。")
   }
   ```

核对点：点「删除任务…」只改 `@State`，绝不先调删除接口；「永久删除」闭包必须含 `guard !store.isBusy, !isReadOnly else { return }`；取消按钮空实现；文案与 Interfaces 完全一致。`isReadOnly` 为 `TaskDetailView` 现有计算属性，含义是「当前处于已归档清单视图（`store.selection` 为已归档 `.list(id)`）」，不是「属于归档清单的任务在任何视图下都禁用」。

### - [x] Step 5.3：桌面编译与打包门禁

```sh
swift build --product LoveLifeDesktop
Scripts/build-app.sh
```
确认两条命令退出码 0。记录构建结果；真实窗口点击与截图在 Task 7 执行（若当前会话锁屏/无屏幕录制权限，如实记录待人工补验，不伪造）。

---

## Task 6：文档同步与全量自动门禁

### - [x] Step 6.1：同步 `docs/architecture.md`（保持 `## CLI` 锚点原样）

1. `## 共享服务` 下 SQL 分层句（原第 22 行附近）：把「SQL 分层为 `Store+Tasks.swift`、`Store+Collections.swift`、`Store+Periods.swift`、`Store+History.swift` 和 `Store+Backup.swift`。」末尾列表补充 `Store+Deletion.swift`（改为「…、`Store+History.swift`、`Store+Deletion.swift` 和 `Store+Backup.swift`。」）。
2. `### 公开接口分组` 引导句（原第 26 行）改为「以下方法均属于 `public actor PlannerService`；`add`、`reschedule` 与 `deleteTask` 带 `@discardableResult`。」
3. 公开接口表在「状态与历史」行下方新增一行（单元格内不含未转义竖线）：
   ```markdown
   | 删除 | `deleteTask(id:)` | 物理删除并返回删除前 `TaskRecord` 快照；单事务先解除他人 `week_goal_id`/`parent_task_id`（置 NULL、`revision` +1 并写 `goal_changed`/`parent_changed` 事件）并删自身 `task_events`，不删清单、不影响复盘与数字；不存在或重复删除抛 `notFound`。 |
   ```
4. `## 持久化` schema 版本段落后补一句：
   `任务删除为行级物理删除，在同一写事务内清理 task_events 与外键引用后删除 tasks 行，不新增迁移，schemaVersion/user_version 仍为 2，仍为 5 张表。`
5. `## CLI` 标题文字与锚点保持不变。`### 命令表` 在「状态」行后加一行：
   ```markdown
   | 删除 | `delete <id>` | 永久物理删除，返回被删前 `TaskRecord` 快照；关联行动与子任务保留并仅解除归属。不可恢复，Agent 删除前应先 `task` 读取并向用户说明确认；不存在或重复删除报 `not_found` exit 2。 |
   ```
6. `### 错误码与退出码` 中 `not_found` 行含义更新为：
   `指定任务、目录或关联对象不存在（含删除目标不存在、重复删除已删任务，或对已删 ID 查历史/关联）。`
   不改动表格行数与 18 个 `PlannerError` 映射总数说明。

### - [x] Step 6.2：同步 `README.md` 与 `docs/roadmap.md`

- `README.md`：在「在临时目录试用」代码块后的项目符号列表中（`swift test` / `check.sh` 条目附近）新增一条：
  ```markdown
  - 取消（`cancel`）保留任务记录；永久删除用 `.build/debug/lovelife --json delete <id>`（返回删除前快照，删除后 `task`/`list` 均查不到、`status.taskCount` 减少；关联行动与子任务保留并仅解除归属）。物理删除不可恢复，测试清理时可用循环逐个 `delete` 刚创建的测试任务 ID。
  ```
- `docs/roadmap.md`：
  - 第 3 行「当前自动验收为 52 项 Swift 测试」中的数字改为 Task 3 实测得到的 `swift test` 测试总数（预计 62，以实测为准），不要改错其他事实描述。
  - 在「实施与验收状态」表后（`¹` 注释附近）补一行简短增量说明：`#20（任务删除）补充物理删除能力：Core deleteTask、CLI delete、桌面详情确认删除；自动证据为 DeletionTests（10 项）与 check.d/85-task-delete.sh，桌面 GUI 确认与截图状态按实际人工补验结果如实标注。` 若 Task 7 尚未在解锁 GUI 完成实测，写「桌面 GUI 待解锁会话补验」，完成后再改为已实测。

### - [x] Step 6.3：跑全量自动验收门禁

在仓库根目录执行并记录真实输出：
```sh
swift build
swift test
Scripts/check.sh
swift build --product LoveLifeDesktop
Scripts/build-app.sh
```
要求全部 exit 0。若 `Scripts/check.sh` 因 `git diff --check` 报空白问题，修干净再重跑（不放宽检查）。确认 `Package.swift` 无 diff、`Migrations.swift` 无 diff、`PlannerError.swift` 无 diff。

---

## Task 7：桌面隔离库人工验收与截图（解锁 GUI 会话执行）

> 全程只使用 `mktemp -d` 创建的隔离临时库和虚构数据；禁止用默认 `~/Library/Application Support/LoveLife` 日常库做本验收。若当前会话锁屏或无屏幕录制权限，**不要跳过状态直接写「已实测」**：完成可做的编译与 CLI 交叉核对，将 GUI 项如实标为「待解锁 GUI 会话补验」，并在 Draft PR 中写明。下方步骤的截图文件名与路径规则已固定，补验后按此执行并把截图附入 Draft PR。

设变量（在终端执行，路径均在仓库外）：
```sh
export LOVELIFE_DATA_DIR="$(mktemp -d)"
SHOT_DIR="$(mktemp -d)"
printf 'LOVELIFE_DATA_DIR=%s\nSHOT_DIR=%s\n' "$LOVELIFE_DATA_DIR" "$SHOT_DIR"
```
用同一环境启动已打包 App：`( .build/LoveLife.app/Contents/MacOS/LoveLifeDesktop >/dev/null 2>&1 & )`（确保从带该 `LOVELIFE_DATA_DIR` 的 shell 启动子进程）。

**截图统一采用非交互方式（重要，避免自动化挂起）**：使用 `screencapture -l "$WIN_ID" "<目标文件>"`（`$WIN_ID` 为目标窗口的 `windowID`，Agent 代跑时通过系统窗口枚举手段获取并在弹窗出现时重新取弹窗的 windowID）或按屏幕坐标区域用 `screencapture -R<x,y,w,h> "<目标文件>"`。只有主人亲自在场手动截图时才可用 `screencapture -W`，因为 `-W` 会等待鼠标点选窗口、无人点选时直接挂起阻塞脚本；Agent 自动执行流程中禁用 `-W`。

### - [x] Step 7.1：准备虚构种子数据并确认初始状态

用同一 `LOVELIFE_DATA_DIR` 通过 CLI 准备（虚构名称）：
- 收集箱任务「虚构-收集箱待删」（不排期、不归属清单 → 出现在收集箱）。
- 日计划任务「虚构-日计划待删」（`--date 2027-02-01`）及其周目标「虚构-周目标甲」与一条关联行动「虚构-关联行动甲」（`--goal` 指向该目标）以便验证解除归属提示。
- 归档清单只读场景：用 `collection-add --kind list --name "虚构归档清单"` 建清单，建一条任务 `set-list` 放入后用 `collection-archive <listID>` 归档（按「先建清单→放入任务→归档」顺序执行，避免已归档清单写入报 `invalid_list`）。
- 桌面按 ⌘R 刷新，确认任务与列表正常显示；用非交互命令 `screencapture -l "$WIN_ID" "$SHOT_DIR/task-delete-before.png"`（`$WIN_ID` 取主窗口 windowID）截一张删除前基线（虚构数据）。

### - [x] Step 7.2：详情面板确认弹窗与「取消」路径

- [x] 选中任务打开详情面板（Worker 实测用工具栏「显示详情」选中首项收集箱任务「虚构-收集箱待删」任务 #1，而非原示例文案中的「虚构-日计划待删」；协调者独立复验亦覆盖了详情选中项的删除与另一剩余项的取消保留），确认底部（`historySection`「历史记录」之后）出现独立「删除任务」区与红色「删除任务…」按钮，且上方「状态与时间」区有「取消任务」按钮可区分。
- [x] 点「删除任务…」，确认弹出标题为「永久删除这个任务？」的确认对话框，正文含「永久删除后不可恢复（取消任务仍会保留记录）」，按钮为「永久删除」（红）与「取消」。重新取确认弹窗窗口 ID 赋给 `$WIN_ID`，立即用非交互命令 `screencapture -l "$WIN_ID" "$SHOT_DIR/task-delete-confirm.png"`（或用弹窗屏幕区域 `screencapture -R<x,y,w,h> "$SHOT_DIR/task-delete-confirm.png"`）截取弹窗，避免点选式 `-W` 挂起。
- [x] 点「取消」（另一次也可按 Esc 核对）：弹窗关闭，详情仍显示原任务 `任务 #N`，列表项仍在；CLI `.build/debug/lovelife --json task <该ID>` 退出码 0 且标题不变。验证「打开弹窗与取消全程零删除」。
- [ ] 若标题/备注有未保存草稿测试（可选）：确认取消删除不影响草稿状态。（未单独自动化勾选：本次已实测无草稿时「取消」后任务与选中详情原样保留；带未保存标题草稿的取消分支留作人工补充项。）

### - [x] Step 7.3：确认「永久删除」后界面与 CLI 一致

- [x] 再点「删除任务…」→ 点「永久删除」：任务从当前列表消失，详情面板（Inspector）经 `selectTask(nil)` 关闭且不残留 `任务 #N` 旧详情，`selectedTaskID` 已清空（切走再切回也不自动弹出已删详情）。
- [x] 若删的是收集箱任务：回到收集箱确认该项消失、收集箱列表与 CLI `inbox` 一致（若删的是收集箱任务可与「虚构-收集箱待删」对照执行一次收集箱删除复核）。
- [x] 用 CLI 重读核对同一 `LOVELIFE_DATA_DIR`：`task <已删ID>` 返回 exit 2 `not_found`，`list`/`day` 不含该 ID；若删的是带关联行动的周目标，用 `task <关联行动ID>` 确认关联行动仍在且 `weekGoalID` 已解除。重取主窗口 `$WIN_ID` 后用 `screencapture -l "$WIN_ID" "$SHOT_DIR/task-delete-after.png"` 截删除后窗口。

### - [x] Step 7.4：已归档清单视图只读核对、重启一致与截图检查

- [x] 切到「虚构归档清单」（此时 `store.selection` 为该已归档清单的 `.list(id)`，`isReadOnly == true`，即当前处于已归档清单视图）：打开其中任务详情，确认详情面板「删除任务…」按钮呈禁用状态（与详情现有 `isReadOnly` 口径一致）。重取主窗口 `$WIN_ID` 用非交互 `screencapture -l "$WIN_ID"` 记录 `"$SHOT_DIR/task-delete-archived-disabled.png"`。
- [x] 退出桌面 App，用同一 `LOVELIFE_DATA_DIR` 重启 App 并刷新：已删任务未复活，保留任务与关联解除结果与 CLI `list` 完全一致。协调者已独立补测退出重开 App 刷新（真实退出测试 App 后用同一 `LOVELIFE_DATA_DIR` 重启并刷新，核对剩余项与已删 ID 仍为 `not_found`、桌面显示剩余项一致）。
- [x] 核对所有截图（`task-delete-before.png`、`task-delete-confirm.png`、`task-delete-after.png`、可选 `task-delete-archived-disabled.png`）只含虚构数据且无敏感信息，确认截图文件位于仓库外 `$SHOT_DIR`，**绝不 `git add` 截图或 `.sqlite`**。关闭本次测试 App。

---

## Task 8：偏差回写、提交、Draft PR 与 Worker 停止点

### - [x] Step 8.1：两份任务文档偏差回写

对照最终实现逐项核对并如实回写本计划与设计文档（偏差回写本身允许，但要在文档中明确记录）：
- 公开/内部方法签名、`Store` 方法签名、错误码、CLI `--json` 键规则与文本输出格式是否与设计完全一致；如有经审阅同意的调整，同步改两份文档并记录「实现偏差说明」。
- 10 个 Core 测试函数名与 `85-task-delete.sh` 文件名是否与本文档一致；勾掉已完成的 `- [ ]` 项（未实测项保持未勾选并注明原因）。
- 设计文档头部状态从「待审阅定稿」更新为「已实现并提交 Draft PR（附 PR 编号）」或当时的真实阶段；把各 Task 实测命令结果（含红/绿命令摘要、测试数、脚本结果）写入计划末尾新增的「## 实测记录」小节（不存在则新建该小节）。
- 检查两份文档与代码注释、`AGENTS.md` 描述无过时冲突（子目录 `AGENTS.md` 无需改则不改）。

### - [x] Step 8.2：提交前检查与本地 commit

在仓库根目录执行：
```sh
git status --short
git diff --check
git diff --cached --check
```
- 核对 `git status --short` 与 `git diff --name-only` 只出现白名单文件，没有 `Package.swift`、`Migrations.swift`、`PlannerError.swift`、既有测试或既有脚本改动，没有 `.build`、`.sqlite`、备份或截图文件。
- 核对 `git diff` 与两份任务文档无本机用户目录绝对路径（可用 `git diff | grep -E '/[U]sers/'` 确认无输出；注意 grep 无匹配 exit 1 属正常检查）。
- 只暂存白名单内文件（避免 `git add .` 带入意外产物），检查 `git diff --cached` 全文与 `git diff --cached --check`。
- 本地 commit，提交信息：`LL #20｜任务删除功能与测试数据清理`。

### - [x] Step 8.3：推送分支并创建指向 `main` 的 Draft PR（实现阶段授权范围内）

仅在 Siri/协调者派工进入 TDD 实现且已授权按流程提 Draft PR 时执行（阶段一禁止执行本步）：
1. 推送当前分支 `Steph36644/ll-20-task-delete` 到 `origin`（普通 push，**禁止 `--force` / 强推**）。
2. 用 `gh pr create --draft --repo Steph36644/LoveLife --base main --head Steph36644/ll-20-task-delete --title "LL #20｜任务删除功能与测试数据清理"` 创建 Draft PR。
3. PR 正文按 `.github/pull_request_template.md` 四节填写，并且**第一行单独一行写**：
   ```text
   Closes #20
   ```
   - `## 变更`：概述 Core/CLI/桌面实现与文档同步。
   - `## 验收与测试`：逐项对照 Issue #20 验收清单，列出可复现命令（`swift build`、`swift test`、`Scripts/check.sh`、`swift build --product LoveLifeDesktop`、`Scripts/build-app.sh`）与实测结果、未验证项（如 GUI 未补验须明确写）。
   - `## 界面实际效果`：附 Step 7 的确认弹窗截图与删除后效果截图（可用 `gh` 上传图片或在 PR 正文中插入 GitHub 图片链接；若因环境限制只能在本地查看，注明 `$SHOT_DIR` 下的精确文件名与人工复核步骤，但优先附真实截图供审阅）。**不提交图片到 Git 仓库本身。**
   - `## 风险`：物理删除不可恢复、无 `expectedRevision` 参数、旧备份恢复可带回已删任务等已知边界。

### - [x] Step 8.4：Worker 最终停止点（严格停止）

> 勾选说明（纯文档收尾补注）：本步属于 Worker 交接停止动作，不涉及合并后才做的步骤；已在完成最终 push 与 PR #21 正文更新后勾选，随即发送本 Dispatch 唯一一次 `worker_done` 并停止（全程保持 Draft、不合并、不关单）。

完成 Draft PR 后，Worker **立即停止**，遵守以下红线：
- **不合并** PR、**不开启 auto-merge**、**不把 Draft 转 Ready for review**（转 Ready 与 Squash and merge 只能由协调者或负责人按根 `AGENTS.md` 在负责人同意后执行）。
- **不手动关闭 Issue #20**、不删除远程分支、不清理 Worktree、不执行 `git worktree remove`、不动 `git stash`。
- 后续 Siri 组织的集中代码审阅若提出修改意见，在本对话同一 Worktree/分支返修，沿用原 Draft PR 推送更新，不新开 PR。
- 向协调者发送且只发送一次 `worker_done`（使用本任务最新的 `--task-id` 与 `--dispatch-id`），`--body` 三句话概括：① 完成了 Core `deleteTask` 物理删除、CLI `delete` 与桌面详情确认删除及文档同步，Draft PR 链接与标题；② 自动化测试（Core 10 项、`85-task-delete.sh`、`Scripts/check.sh`、桌面构建）与 GUI 截图实测结果/未验证项；③ 当前停在 Draft PR 待集中代码审阅与负责人合并决定，未合并、未关单、未清理工作区。发送后回到空闲提示，不轮询 `orca orchestration check`。

---

## 实现与偏差记录（2027-01-01 实现阶段回填）

### TDD 红→绿实测摘要（原始日志存于仓库外临时目录，关键报错如下）

- **Core Cycle 1**：先写 `DeletionTests.swift`（测试 1/2/6/7/8 共 5 项），`swift test --filter DeletionTests` → **红（编译失败，exit 1）**：`error: value of type 'PlannerService' has no member 'deleteTask'`（如 `DeletionTests.swift:31:41`）。随后最小实现 `Store+Deletion.swift` 与 `PlannerService+Deletion.swift`（基础 `requireTask`→`deleteTaskEvents`→`deleteTaskRow`），重跑同一命令 → **绿（exit 0）**：`Test run with 5 tests passed after 0.125 seconds`。
- **Core Cycle 2**：追加测试 3 与测试 9，`swift test --filter DeletionTests` → **红（运行期抛错，exit 1）**：`deleteGoalDetachesLinkedActionsWithRevisionAndEvent()`（192 行）与 `deleteFailureRollsBackUnlinkAndKeepsTaskAndEvents()`（237 行）均报 `Caught error: storageUnavailable`（7 测 2 issue）。Test 9 的真实首跑与计划预估略有出入：其前半段回滚不变量断言全部通过（解除关联未残留一半），失败发生在 DROP TRIGGER 后的最终重删步骤——因 goal 解除循环尚未实现，重删仍撞 `week_goal_id` 外键 `ON DELETE RESTRICT`，如实记为运行期红。插入 goal 解除循环后 → **绿**：`DeletionTests` 7 项通过，全量 `swift test` 59 项通过。
- **Core Cycle 3**：追加测试 4/5/10，`swift test --filter DeletionTests` → **红（运行期抛错，exit 1）**：测试 4（277 行）、测试 5（320 行）、测试 10（342 行）均报 `Caught error: storageUnavailable`（`parent_task_id` 外键 `ON DELETE RESTRICT`，10 测 3 issue）。插入 parent 解除循环后 → **绿**：`DeletionTests` 10/10 通过，全量 `swift test` **62 项全部通过**。
- **CLI Cycle 4**：先落地 `Scripts/check.d/85-task-delete.sh`（已 `chmod +x`），`swift build` 后运行 → **红（脚本 exit 1）**：首处 `--help | grep -q 'delete <id>'` 失败退出；另直接执行 `.build/debug/lovelife --json delete 1` 实测 exit 2，stdout 空，stderr `{"error":"usage","message":"命令或参数错误，请运行 lovelife --help。"}`。加入 `commands`（`Set<String>`）与 `case "delete"` 及 `usage` 行后 → **绿**：`85-task-delete.sh` exit 0，`Scripts/check.sh` exit 0。
- **最终全量门禁（Worktree 根目录实测）**：`swift build` exit 0、`swift test` exit 0（`Test run with 62 tests passed`）、`Scripts/check.sh` exit 0（自动跑通 `10/20/30/40/60/70/85` 全部子脚本）、`swift build --product LoveLifeDesktop` exit 0、`Scripts/build-app.sh` exit 0、`git diff --check` exit 0、`! grep -R -F "|| true" Scripts/check.d` 通过。

### 真实桌面 GUI 实测结果（隔离临时库 + AX 驱动 + 非交互截图）

- 环境确认：`AXIsProcessTrusted() == true`、`CGPreflightScreenCaptureAccess() == true`。全程使用 `mktemp -d`（仓库外隔离临时目录） 隔离 `LOVELIFE_DATA_DIR` 与虚构数据，未打开或写入默认日常库。运行的是本 Worktree `Scripts/build-app.sh` 产出的 `.build/LoveLife.app/Contents/MacOS/LoveLifeDesktop`。
- 用 Swift ApplicationServices 驱动（`AXPress`、`AXSelected`、`CGEvent` 滚轮与 `CGEventSource(stateID: .hidSystemState)`），单进程连续执行完整交互：
  1. 收集箱初始 3 项未分类任务（侧栏徽标 3），打开 `任务 #1`（`虚构-收集箱待删`）详情。点「删除任务…」弹出「永久删除这个任务？」对话框并截图 `01-delete-confirm-dialog.png`。
  2. 点「取消」：弹窗关闭，详情 `任务 #1` 与列表行仍在，CLI `task 1` exit 0。
  3. 再点「删除任务…」→「永久删除」：列表中 `虚构-收集箱待删` 消失、详情面板（Inspector）关闭不再残留 `任务 #1`、收集箱变为「2 项未分类任务」（侧栏徽标 3→2）；CLI `task 1` 返回 exit 2 `not_found` 且 stdout 0 字节。截图 `02-after-delete.png`。
  4. 用 CLI `delete 2` 删除 `虚构-收集箱保留` 后，桌面点工具栏「刷新」：UI 中 `虚构-收集箱保留` 消失，收集箱变为「1 项未分类任务」（仅剩 `id=3`），与 CLI 一致。截图 `03-cli-delete-sync.png`。
  5. 勾选「显示已归档」并进入已归档清单 `虚构归档清单（已归档）`：详情 `任务 #4` 中「删除任务…」按钮经 AX 读取 `AXEnabled=false`（禁用），再次复核确认 `enabled=false`。截图 `04-archived-readonly.png`。
  6. 完全退出本次测试桌面进程后，用独立 CLI 重读同一隔离库：`list` 仅剩 `id=[4,3]`、`inbox` 仅剩 `[3]`，`task 1`/`task 2` 均 exit 2 `not_found`（stdout 0 字节），已删任务未复活。测试桌面进程已终止，无本 Worktree 测试 App 后台残留；其他会话既有的 `LoveLifeDesktop` 进程未做任何触碰。
- 截图附件说明：Worker 初次实测截图保存在仓库外临时目录并已逐张读图确认非空、非全黑、只含虚构数据；最终干净真实桌面截图已由协调者以无系统写作工具浮窗版本重截并附于跟踪事项（截图附件见跟踪事项，截图不入 Git，本文不写本机绝对路径）。

### 与原计划的偏差及原因（无接口/代码语义实质偏差）

- **代码与接口零实质偏差**：Core `deleteTask`/`deleteTaskIn` 签名与事务步骤、`Store+Deletion` 两条 SQL 签名与参数绑定、18 个 `PlannerError` 不变、CLI `delete` 参数白名单/`TaskRecord` 快照 JSON/单空格文本、桌面 `PlannerStore.deleteTask`（自管 `isBusy` 不嵌套 `runMutation`、按需 `await selectTask(nil)` 后 `await refresh()`）与 `TaskDetailView` 弹窗 guard 均与定稿逐字一致。`Package.swift`、Schema、`TaskRowView.swift`、既有测试与脚本均零改动。
- **截图呈现与路径说明**：原计划 Task 7 中的 `$SHOT_DIR/task-delete-*.png` 为仓库外临时目录示例；最终交付采用协调者重截的干净真实桌面截图并附于跟踪事项（截图附件见跟踪事项），本 PR 与 Git 仓库均不存二进制截图文件。确认弹窗截图本身已包含删除前列表与计数上下文。
- **GUI 操作驱动方式差异（非产品行为差异）**：辅助坐标鼠标点击行文本未触发 `TaskRowView.onTapGesture`，因此选中首个任务改用原生工具栏「显示详情」按钮 `AXPress`（其业务动作即 `store.selectTask(firstVisibleTaskID)`，选中 `任务 #1`）、侧栏切换用 `AXRow` 的 `AXSelected` 原生选中，工具栏刷新用 `刷新` 按钮 `AXPress`（计划允许点刷新替代 ⌘R）；截图统一用非交互 `screencapture -x -R<主窗口区域>`（01–03）与 `screencapture -x -l <主窗口ID>`（04）。过程说明：首次 `nohup &` 启动的测试桌面进程在跨命令间隔被会话回收终止导致第一次弹窗会话中断，改用持久后台任务运行并在单个 Swift 驱动进程内连续跑完取消与删除全链路后全部一次通过；`04` 用 `-l` 重截以保证不含其他遮挡窗口。
- **唯一未勾选的可选子项**：`Task 7 Step 7.2` 的「带未保存标题/备注草稿时取消删除草稿保持」可选子项保持 `- [ ]`，其余所有必做验收项均已实测通过。
- Step 8.1–8.4 均已完成（Step 8.4 属交接停止项而非合并后步骤：在最终 push 与 PR #21 正文更新完成后发送本 Dispatch 唯一一次 `worker_done` 并停止）。
- **集中代码审阅与协调者独立复验补充**：集中代码审阅结论为建议合并（0 Blocker、0 Important）。Worker 阶段「勾选行」示例名写的是「虚构-日计划待删」，实际 Worker 实测通过工具栏「显示详情」选中的是收集箱首项任务 #1（`虚构-收集箱待删`）；协调者复验进一步覆盖了详情选中项的删除与另一剩余项的取消保留，并独立验证了退出重开 App 刷新持久化与归档只读禁用，全部通过。截图由协调者重截干净无系统浮窗版本附于跟踪事项（截图附件见跟踪事项）。
