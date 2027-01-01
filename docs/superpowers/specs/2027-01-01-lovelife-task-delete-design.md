# LoveLife 任务删除功能设计（LL #20）

> 2027-01-01 起草 · 路径 B（先建工单 #20 后补设计）· 2027-01-01 经审阅由 Siri 定稿（`230b1fc`）并完成 TDD 实现 · 当前状态：**集中代码审阅已通过（建议合并，0 Blocker / 0 Important），[Draft PR #21](https://github.com/Steph36644/LoveLife/pull/21) 待负责人决定合并（实现与偏差记录见文末）**。
>
> 工单：[Steph36644/LoveLife#20](https://github.com/Steph36644/LoveLife/issues/20)（`LL #20｜任务删除功能与测试数据清理`）
>
> 配套实施计划：[2027-01-01-lovelife-task-delete-plan.md](../plans/2027-01-01-lovelife-task-delete-plan.md)（两份文档中的公开/内部签名、错误码、CLI JSON、文件白名单与测试函数名必须逐字一致）。
> - 扩展说明（2027-01-02，LL #23）：本文桌面详情删除入口位置、详情滚动容器、确认弹窗挂载方式及右键菜单/多选范围口径均由该设计（[LL #23 设计文档](2027-01-02-lovelife-task-delete-ux-batch-design.md)，文件名 `2027-01-02-lovelife-task-delete-ux-batch-design.md`）扩展取代；历史验收记录正文保持不变。

## 1. 背景、目标与非目标

### 1.1 用户场景与核心诉求

主人于 2027-01-01 明确要求新增「任务删除」，核心动机有两条（对应工单 #20）：

1. 录错、废弃或测试写入的任务目前只能「取消」（`cancel`）。取消后任务仍出现在 `list`、清单、日/周/月视图与历史中，没有任何办法彻底清理一条任务。
2. 写入类验收测试（尤其是可能碰默认日常库的桌面/CLI 人工或 Agent 验收）测完后，需要能把测试任务直接删掉，核对 `status.taskCount` 回到写入前的数值，不在库里留下永久删不掉的测试残留。

### 1.2 取消与删除的职责区分

| 维度 | 取消（`cancel` / `complete` / `reopen` 体系，R08） | 删除（本设计新增） |
| --- | --- | --- |
| 语义 | 停止做这项工作，但保留这条记录与事实轨迹 | 彻底清理一条任务本身，不留下行或历史残留 |
| `tasks` 行 | 保留，`status = 'cancelled'`，写 `cancelled_at` | 物理删除该行 |
| `task_events`（该任务自身事件） | 保留并追加一条 `status_changed` | 同事务全部删除 |
| 列表 / 日周月 / 逾期 / 收集箱可见性 | 仍可见（带「已取消」样式，不计逾期） | 所有视图与查询均查不到 |
| 对外可逆性 | 可用 `reopen` 重新打开 | 不可撤销（除非恢复删除前生成的本地备份） |
| 典型用途 | 正常放弃某项工作、保留复盘与历史上下文 | 录错/废弃条目、测试数据清理 |

### 1.3 目标

- Core 提供公开删除方法与遵循 `...In` 约定的内部实现，在单个写事务内处理全部外键 `ON DELETE RESTRICT` 约束。
- CLI 提供 `lovelife [--json] delete <id>`，遵循既有 `--json`、stdout/stderr 与退出码契约。
- 桌面详情面板提供带防误删确认弹窗的「删除任务…」入口（本任务范围收敛到详情面板，不新增任务行右键菜单的删除项）；删除后列表、收集箱、详情选中态、Inspector 与 CLI 重读一致。
- 归档清单只读规则在桌面端对删除同样生效（与详情现有 `isReadOnly` 口径一致）；自动化测试与隔离 CLI 脚本覆盖全部验收底线。

### 1.4 非目标（明确不做）

- 不升级 schema（保持 `PRAGMA user_version = 2`、`schemaVersion = 2`，不新增 v3 迁移，不新增表/列）。
- 不改 `Package.swift`，不引入第三方包，不改 `version = "0.1.0"`。
- 不新增 `PlannerError` case（保持现有 18 个错误码不变）。
- 不修改 `Models.swift` 的 `BatchOperation` 解码契约，不向 `applyBatch` 增加 `delete` 操作。
- 不做级联物理删除子任务，不提供 `--cascade` 等递归删除开关；不新增 `expectedRevision` 参数（理由见 §4.4、§9）。
- 不做软删除、回收站、撤销栈；CLI 不做 stdin 交互确认，不引入 `--yes`/`--force`。

## 2. 物理删除 vs 软删除对比与选定

### 2.1 方案对比

| 对比项 | 方案 A：物理删除（hard delete，选定） | 方案 B：软删除（`deleted_at` 标记） |
| --- | --- | --- |
| Schema 迁移 | **不需要**。表结构、`user_version = 2`、`schemaVersion = 2` 完全不变。 | 需要 v3 `ALTER TABLE tasks ADD COLUMN deleted_at ...` 及索引，触碰 `Migrations.swift` 与迁移测试。 |
| `status.taskCount`（主公核心诉求） | `SQLiteStore.status()` 执行 `SELECT count(*) FROM tasks`，物理删行后计数**真实减少**，测试清理后精确回到初始值。 | 行仍在 `tasks` 表中，`taskCount` 不减少，除非连 `status()` 也改口径——那又会改变全局语义且留物理残留。 |
| 既有查询 SQL 改动 | **零改动**。任务行不存在，`task`/`list`/`inbox`/`list-tasks`/`day`/`week`/`month`/`range`/`overdue` 天然查不到。 | 必须给 T2/T3 全部查询加 `deleted_at IS NULL` 过滤：`Store+Tasks.swift` 的 `fetchTasksOverlappingDay`、`fetchTasksInRange`、`fetchOverdueTasks`、`fetchTasksByWeekKey`、`fetchTasksByMonthKey`、`fetchTasksByScope`、`fetchLinkedActions`、`fetchSubtasks`，`Store+Collections.swift` 的 `fetchTasksWhereListID`、`fetchInboxTasks`，以及 `list()`。漏改一处即泄漏。 |
| 自引用与历史外键 | 同事务先删自身 `task_events` 并解除他人 `week_goal_id`/`parent_task_id`，再删行即可通过 `ON DELETE RESTRICT`。 | 不触发 `DELETE` 外键检查，但所有 `requireTask(id:)` 都要改成排除软删行，否则已软删任务仍能被设为父任务/周目标、出现在 `actions`/`subtasks` 反查里；`requireTask` 改动波及所有现有方法。 |
| `movedAway`（改期痕迹） | `fetchMoveTraces` 内连接 `tasks t ON t.id = e.task_id` 且自身 `task_events` 已删，删除后旧日 `movedAway` 自然不再出现该任务。 | 若只过滤 `tasks` 不加 `t.deleted_at IS NULL`，`movedAway` 会继续显示已删任务的改期痕迹与标题。 |
| `task_events` 历史可追溯性 | 被删任务自身事件随之清除（彻底清理的本意）；**其他任务**被解除归属的 `goal_changed`/`parent_changed` 事件保留在其他任务各自历史中，可追溯归属曾指向哪个 `#ID`。 | 保留全部历史，但事件仍挂在一条「幽灵行」上；需额外定义软删任务的事件查询与 `history` 语义。 |
| 外键自引用残留 | 同一事务清理，提交后 `PRAGMA foreign_key_check` 为 0 违规、无孤儿 `task_events`。 | 关联行继续指向软删目标，除非逐个解除；查询层又到处要带过滤条件。 |
| 备份与恢复兼容 | 备份仍含 v2 5 张表原结构，`makeBackup`/`restoreBackup` 的版本、列结构、`integrity_check`、`foreign_key_check` 预检**完全兼容、零改动**。 | 备份 v3 库会提高 `schemaVersion`，旧版 0.1.0 二进制预检会拒绝恢复（`user_version` 超过支持上限），跨版本备份兼容成本陡增。 |

### 2.2 选定结论

选定 **方案 A：物理删除（hard delete）**，在单个 `BEGIN IMMEDIATE` 事务（`withStoreTransaction`）内完成。

理由归纳：主公诉求是「测试完直接删掉、不留残留」并让 `status.taskCount` 复原，只有物理删除能同时满足；物理删除不碰 schema v3、不改 T2/T3 冻结模块的任何查询 WHERE 条件，也不触碰 `requireTask` 语义，改动面最小且回归风险最低。代价是被删任务不可通过应用内操作找回——这正是「删除」与「取消」的本质差异，通过桌面强制确认弹窗文案明示「永久删除后不可恢复（取消任务仍会保留记录）」来告知用户。

关于 `task_events` 历史可追溯性的取舍：删除的目标是彻底清理该条记录（含它的测试历史），因此删除被删任务自身的全部 `task_events` 是预期行为而非缺陷；而对其他存活任务的关联影响会留下 `goal_changed`/`parent_changed` 事件（`task_id` 是存活任务的 ID），保证其他任务自身历史连续可追溯。

备份恢复补充说明：物理删除不修改备份格式。若用户在删除后主动执行「从备份恢复」且所选备份文件早于本次删除，被删任务会随该备份恢复到删除前状态——这是既有恢复功能覆盖正式库的固有语义，不属于删除功能的残留（`movedAway`、外键等在恢复库里同样自洽）。

## 3. 关联与引用完整性规则

### 3.1 相关 Schema 约束盘点（v2，`Migrations.swift`）

| 引用来源 | 引用目标 | 删除行为 | 对删任务的影响 |
| --- | --- | --- | --- |
| `tasks.list_id` | `collections(id)` | `ON DELETE RESTRICT` | 只约束「不能删仍被任务引用的清单」，不约束删任务。删任务**绝不触碰 `collections`**。 |
| `tasks.week_goal_id` | `tasks(id)`（自引用） | `ON DELETE RESTRICT` | 若其他行动 `week_goal_id = 被删ID`，直接 `DELETE FROM tasks` 会被 SQLite 拒绝。必须在删行前解除。 |
| `tasks.parent_task_id` | `tasks(id)`（自引用） | `ON DELETE RESTRICT` | 若其他子任务 `parent_task_id = 被删ID`，直接删行会被拒绝。必须在删行前解除。 |
| `task_events.task_id` | `tasks(id)` | `ON DELETE RESTRICT` | **每条任务至少有 `created` 事件**（`addIn` 必写 `insertEvent(kind: "created")`），即使从未改期/改状态也有历史行。必须先删该任务 `task_events` 再删 `tasks` 行。 |
| `period_records`、`period_numbers` | 无外键（按 `period_type, period_key` 为主键） | 与 `tasks` 无关联 | 完全不受任务删除影响，不读写这两张表。 |
| `tasks_schedule_insert/update` 触发器 | 仅 `BEFORE INSERT/UPDATE` | 不作用于 `DELETE` | 不影响删除。 |

连接层已保证 `PRAGMA foreign_keys = ON`（`SQLiteStore.init`），因此任何漏处理的引用都会在 `DELETE` 时真实报错并触发事务回滚，不会静默留下半删状态。

### 3.2 选定规则明细（R-D1 至 R-D7）

- **R-D1（清单与目录保留）**：`tasks.list_id` 指向 `collections`。删除任务只删除该 `tasks` 行，**绝不删除、归档或修改 `collections` 行**；同清单其他任务完全不变。
- **R-D2（被关联为周目标时的处理：自动置 NULL + revision +1 + 写事件）**：
  - 对被删任务 G 的所有关联行动 A（`tasks.week_goal_id = G.id`）：在同一事务内将 A 的 `week_goal_id` 置 `NULL`，**保留行动 A 本身及其 `status`、排期、清单、标题备注等所有其他字段不变**。
  - 同步递增 A 的 `revision`（`revision = revision + 1`），并写入一条事件：`kind = "goal_changed"`、`task_id = A.id`、`occurred_at = now`、`oldValue = String(G.id)`、`newValue = nil`。
  - 规则与现有 `setGoalIn(taskID:goalID:nil)` 完全等价（`updateWeekGoal` 本就 `revision + 1`，`setGoalIn` 本就写 `goal_changed` 且 `oldValue` 为原目标 ID 字符串、`newValue` 为 `nil`）。
  - **`oldValue` 存已删 ID 是否合法**：`task_events.old_value`/`new_value` 在 DDL 中仅为可空 `TEXT`，不是外键，因此存被删目标 ID 字符串不触发任何外键约束。桌面 `TaskDetailView.historyText` 对 `goal_changed`/`parent_changed` 已有通用格式化 `oldValue.map { "#\($0)" } ?? "无"`，会显示为「关联周目标：#12 → 无」，无需改 UI 代码、不会崩溃或误查目标。
- **R-D3（子任务处理：默认保留子任务、仅解除父子关系，不级联删除）**：
  - 被删任务若有父任务 `P`：被删任务行删除即可，`P` 不受影响——`P` 的 `revision` 不变、不为 `P` 写 `parent_changed` 事件，`P` 的其他子任务不变。
  - 被删任务若有子任务 C（`tasks.parent_task_id = G.id`）：同事务将 C 的 `parent_task_id` 置 `NULL`，**保留子任务 C 本身及其状态不变**；同时 `revision` +1 并为 C 写一条 `parent_changed` 事件（`oldValue = String(G.id)`、`newValue = nil`、`occurredAt = now`），与 `setParent(taskID:parentID:nil)` 行为一致。
  - 删除子任务（被删的是子任务）：只删子任务行及其事件，父任务本身与 revision 均不变，`subtasks(parentID:)` 自然少一项。
- **R-D4（对比「拒绝删除需显式参数」方案并给出选定理由）**：
  - 备选方案是：若被删目标有关联行动或子任务，默认抛 `invalidRelation`/`conflict` 拒绝删除，要求传 `force`/`cascade` 显式参数。
  - 否决理由：① 主公的核心场景是「测试清理能快速删干净」，一旦测试任务顺手建了目标关联或子任务就被拒绝，测试清理代码必须先查 `linkedActions`/`subtasks` 再逐个清关联，极易漏清留下残留；② 周目标归属与父子归属在现有模型中本就是可随时解除的可空字段（`clear-goal`/`clear-parent` 是日常正常操作），解除归属不删除任何其他任务，也不改变任何行动/子任务的状态，符合 R06/R07 的独立精神；③ 相比「拒绝删除」，「保留关联任务实体 + 仅置 NULL」是最直觉且零额外破坏的选择；而「级联物理删除子任务」会让一次误删带走一片独立工作，风险最高，明确不做（也不提供级联参数）。
- **R-D5（同一任务同时是两个维度引用者的确定顺序）**：
  - 若某存活任务 X 同时满足 `week_goal_id == G.id` 且 `parent_task_id == G.id`（API 允许一个子任务同时关联同一周目标，只禁止 `id == goalID`/`id == parentID` 自指）：
  - 固定顺序为**先处理 `week_goal_id`、后处理 `parent_task_id`**：X 先被解除目标（`revision` +1、写 `goal_changed`），再被解除父子（`revision` 再 +1、写 `parent_changed`）。因此 X 的 `revision` 相对删除前 **+2**，历史末尾两条事件（按 `event.id ASC`）依次为 `goal_changed`、`parent_changed`，二者 `oldValue` 均为 `String(G.id)`、`newValue` 均为 `nil`。
  - 各维度内部遍历顺序：对查出的行动/子任务数组在内存中按 `id` 升序排序后依次处理，保证多进程/多次重放时事件 ID 顺序完全确定。
- **R-D6（被删任务自身历史与反查接口行为）**：
  - 删除被删任务 G 自身的全部 `task_events`（`DELETE FROM task_events WHERE task_id = ?`）。
  - 删除提交后，`history(taskID: G.id)` 抛 `.notFound`：现有 `history` 实现第一行就是 `store.requireTask(id: taskID)`（`PlannerService+Scheduling.swift:231-235`），**无需改 `history`** 即可满足。
  - 同理，`linkedActions(goalID: G.id)` 与 `subtasks(parentID: G.id)` 现有实现也先 `requireTask`（`PlannerService+Scheduling.swift:469-479`），对已删 G 均自然抛 `.notFound`，无需改动。
  - 所有存活任务的事件中没有任何一行的 `task_id` 指向 G（SQLite 外键保证）；存活行动历史中引用 G 的 `old_value` 文本只是字符串快照，符合 R-D2 约定。
- **R-D7（复盘、数字、排序槽位与 ID 不复用）**：
  - `period_records`（复盘）与 `period_numbers`（周月数字）按周期键存取，与具体任务无外键关系；删除任务前后 `periodRecord`/`periodNumbers` 逐字段完全不变。
  - 其他任务的 `position` 不重排、不改写（`position` 本允许有空隙，各查询 `ORDER BY position, id` 依然稳定），避免无关任务 `revision` 被无谓推高。
  - `tasks.id` 为 `INTEGER PRIMARY KEY AUTOINCREMENT`：硬删除不回退 `sqlite_sequence`，后续新建任务 `id` 严格大于且不等于任何已删 ID，绝不会发生「外部旧引用 ID 被新任务占用」的隐患。

### 3.3 单事务执行顺序（删除事务伪代码）

以下步骤全部在 `withStoreTransaction`（`BEGIN IMMEDIATE`）的同一个同步闭包、同一个 `SQLiteStore` 连接内执行；闭包内不调用任何公开 `service.xxx`、不再次 `openStore()`、所有值均参数绑定：

1. `snapshot = try store.requireTask(id: id)`：读出删除前完整 `TaskRecord`（含 `notes`、状态、排期、revision 等）。若不存在立即抛 `.notFound`，事务回滚，库内零写入。
2. 解除周目标引用：`store.fetchLinkedActions(goalID: id)`（复用既有 `internal` 查询）按 `id` 升序排序后，逐个执行 `store.updateWeekGoal(taskID:goalID:nil)` 与 `store.insertEvent(... kind: "goal_changed", oldValue: String(id), newValue: nil)`（`occurredAt: now`）。
3. 解除父子引用：`store.fetchSubtasks(parentID: id)`（复用既有 `internal` 查询）按 `id` 升序排序后，逐个执行 `store.updateParent(taskID:parentID:nil)` 与 `store.insertEvent(... kind: "parent_changed", oldValue: String(id), newValue: nil)`（`occurredAt: now`）。
4. 删除被删任务自身事件：`store.deleteTaskEvents(taskID: id)`（`DELETE FROM task_events WHERE task_id = ?`）。步骤 2/3 写入的事件 `task_id` 属于其他存活任务，不受影响。
5. 删除被删任务行：`store.deleteTaskRow(id: id)`（`DELETE FROM tasks WHERE id = ?` 并核对 `sqlite3_changes(db) == 1`）。此时 `tasks.week_goal_id`、`tasks.parent_task_id`、`task_events.task_id` 均已无指向 `id` 的引用，`ON DELETE RESTRICT` 全部通过。
6. 闭包返回 `snapshot`；`withTransaction` 执行 `COMMIT` 后对外可见并返回该快照。任一步骤抛错，`withTransaction` 执行 `ROLLBACK`：已解除的 `week_goal_id`/`parent_task_id` 恢复原值、递增的 `revision` 回退、新写的关联事件回滚、被删任务行与事件原样保留。

为什么步骤 2/3 不用一条批量 `UPDATE tasks SET week_goal_id = NULL ...` 了事：复用既有单行更新 helper 能与 `setGoalIn`/`setParent` 保持逐行 `revision` 与事件写入规则严格一致，保证 `applyBatch` 的 `expectedRevision` 乐观并发契约有效（若另一进程正持有某行动旧 `expectedRevision` 准备批量更新，删除导致解除关联后该批会因 revision 已变而报 `conflict`，不会误把刚解除的目标又写回去覆盖）。同时若后续批量路径复用，也只需调同一个事务内 helper。

## 4. Core API 设计

### 4.1 公开与内部方法签名（契约基准）

新建文件 `Sources/LoveLifeCore/PlannerService+Deletion.swift`：

```swift
import Foundation

extension PlannerService {
    @discardableResult
    public func deleteTask(id: Int64) throws -> TaskRecord {
        try withStoreTransaction { store, calendar, now in
            try deleteTaskIn(store: store, calendar: calendar, now: now, id: id)
        }
    }

    internal func deleteTaskIn(
        store: SQLiteStore,
        calendar: CivilCalendar,
        now: Int64,
        id: Int64
    ) throws -> TaskRecord {
        // 同步事务内步骤，见 §3.3；calendar 本规则无需计算日期，保留以遵循 ...In 家族签名
        ...
    }
}
```

签名约定说明：

- `deleteTask` 是 `public actor PlannerService` 上的同步 `throws` 方法（与 `complete(id:)`、`setParent` 等完全一致），跨 actor 调用方以 `try await service.deleteTask(id: id)` 调用；标 `@discardableResult` 方便清理测试循环中不写 `_ =`（也允许写 `_ =`）。
- 返回值为**删除提交前、解除关联前**读出的完整 `TaskRecord` 快照（`requireTask` 在步骤 1 读出，此后不再重读被删行）。快照的 `revision` 保持被删任务删除前的 `revision`（被删任务自身不执行 `revision + 1`）。
- `deleteTaskIn` 标 `internal`（不用 `private`，符合跨文件 `...In` 调用约定），参数顺序 `(store:calendar:now:id:)` 与任务书给定一致。其中 `now` 用于写入其他存活任务的 `goal_changed`/`parent_changed` 事件 `occurredAt`；`calendar` 在当前规则下无需计算日期，Swift 对未使用的函数参数不产生编译警告，签名保留与 `rescheduleIn`/`completeIn` 家族一致。
- 不为 `deleteTask` 增加 `expectedRevision` 或 `cascade` 参数：单任务删除以显式 ID 定向，返回快照供调用方核对被删对象；桌面删除成功后关闭详情（若删的是当前选中项）并刷新列表。桌面确认弹窗打开期间若另一进程改了同一任务标题属于单人桌面极低概率场景，列入 §9 已知限制。

### 4.2 存储层 SQL 组织（`Store+Deletion.swift`）

新建 `Sources/LoveLifeCore/Store+Deletion.swift`，只新增两条 SQL helper（`import Foundation`、`import SQLite3`，显式 `internal`）：

```swift
internal func deleteTaskEvents(taskID: Int64) throws
internal func deleteTaskRow(id: Int64) throws
```

- `deleteTaskEvents`：`DELETE FROM task_events WHERE task_id = ?`，`sqlite3_bind_int64` 绑定，`sqlite3_step == SQLITE_DONE` 否则抛 `PlannerError.storageUnavailable`。
- `deleteTaskRow`：`DELETE FROM tasks WHERE id = ?`，`sqlite3_bind_int64` 绑定，`sqlite3_step == SQLITE_DONE` 且 `sqlite3_changes(db) == 1` 否则抛 `PlannerError.storageUnavailable`（步骤 1 已在同一写事务内确认行存在，`!= 1` 代表存储层异常）。`db` 在 `SQLiteStore` 中为 `internal let`，同模块扩展可直接使用。
- 两条 SQL 均通过 `withStatement` 执行：其内部已负责 `sqlite3_finalize`，闭包内不要再调用 `sqlite3_finalize`。

不修改 `Store+Tasks.swift`：直接复用其中已有的 5 个 `internal` 方法：

| 复用方法（已在 `Store+Tasks.swift`） | 用途 |
| --- | --- |
| `requireTask(id:)` | 步骤 1 读快照并校验存在（抛 `.notFound`） |
| `fetchLinkedActions(goalID:)` | 步骤 2 查出 `week_goal_id == id` 的行动（Swift 侧再按 `id` 升序排序） |
| `fetchSubtasks(parentID:)` | 步骤 3 查出 `parent_task_id == id` 的子任务（Swift 侧再按 `id` 升序排序） |
| `updateWeekGoal(taskID:goalID:)` | 置 NULL 且 `revision + 1` |
| `updateParent(taskID:parentID:)` / `insertEvent(...)` | 置 NULL 且 `revision + 1` / 写事件 |

SQL 只出现在 `SQLiteStore` 扩展文件内，符合 `architecture.md`「SQLite C API 与领域 SQL 集中在 `SQLiteStore` 及 `Store+*.swift` 存储层」契约；`PlannerService+Deletion.swift` 不含 SQL 字符串。

### 4.3 错误码与幂等语义（不新增 `PlannerError` case）

现有 18 个 `PlannerError` case 完全够用，`PlannerError.swift` 零改动：

| 场景 | Core 抛出 | `cliCode` | CLI 退出码 | 事务/数据结果 |
| --- | --- | --- | --- | --- |
| 删除成功 | 无（返回被删快照） | 无 | 0 | 目标行与其事件删除、引用解除已提交 |
| ID 不存在（含第二次重复删除同一 ID） | `.notFound` | `not_found` | 2 | 零写入、整体回滚；不静默成功 |
| 参数/用法错误（CLI 层非整数、溢出、多参数、未知 flag） | CLI `options.usageError()` | `usage` | 2 | 不调用 Core、零写入 |
| 删除或解除关联时 SQLite/触发器/约束异常 | `.storageUnavailable` | `storage_unavailable` | 3 | 整事务 `ROLLBACK`，关联、revision、事件、任务全部保持原样 |

**幂等语义明确为：重复删同一 ID 第二次抛 `.notFound`（CLI `not_found` exit 2），不做静默成功。** 原因：静默成功会把「Agent 传错/记错 ID」伪装成删除成功，掩盖清理遗漏；返回 `.notFound` 让测试清理脚本可通过 `expect_err 2 not_found` 明确断言，而批量清理时「先读 `list` 收集实际存在的 ID 再逐个删」即可安全避免误报。第二次删除失败时也不产生任何额外 `task_events` 行。

复用现有 `.notFound`（其 `errorDescription` 为「找不到指定的任务、目录或关联对象。」）与 `.storageUnavailable` 描述，不为删除单改 `errorDescription` 文案（避免触碰既有断言）。`architecture.md` 的错误码表只在 `not_found` 含义中补充「含删除目标不存在或重复删除」，属于文档说明同步而非新增错误码。

### 4.4 为什么不扩展 `applyBatch` / `BatchOperation`

- `BatchOperation`（`Models.swift`）有自定义 `init(from:)` 解码白名单（`reschedule`/`setGoal`/`setList`/`complete`/`reopen`/`cancel`），新增 `delete` 会改动公开批量解码契约、`BatchOperations.swift` 的 `supported` 集合、`runOne` 与 `70`/批量相关既有测试口径，扩大范围。
- 单任务 `deleteTask(id:)` 已满足所有需求；测试清理场景在 Swift 中 `for id in ids { try await service.deleteTask(id: id) }`、在 CLI 中用循环逐个 `lovelife --json delete <id>` 即可（每次单条独立短事务，跨进程即时可见，且正好能验证跨进程持久性）。批量清理非同一原子事务不是缺陷：清理循环中某项失败会显式报错并保留剩余未删项供重试核对，不会出现「回滚了已删测试项导致残留」的反向问题。

## 5. CLI 命令设计

### 5.1 命令语法与参数校验

语法：`lovelife [--json] delete <id>`。

- 在 `Sources/LoveLifeCLI/CLI+Tasks.swift` 的 `TaskCommands.commands`（`Set<String>`）集合中追加 `"delete"`，在 `switch command` 中新增分支并完整复用既有 `singleID(options)`（`CLI+Tasks.swift:239-243`）。`singleID` 依次完成三件事：
  1. `guard options.positionalArgs.count == 1 else { options.usageError() }`：缺参数或传多个位置参数均报 `usage` exit 2。
  2. `allow(options, values: [])`（默认 `bools` 为空）：任何 value flag（如 `--title`、`--date`）或 bool flag（如 `--clear`）都报 `usage` exit 2；未知 flag（如 `--force`、`--bogus`）在 `CLIOptions.parse` 阶段已置 `options.invalid = true`，在 `TaskCommands.run` 第 27 行直接报 `usage` exit 2。
  3. `parseID` 用 `Int64(raw)`：非整数（`abc`、`1.5`）或超出 `Int64` 范围溢出（`99999999999999999999999999`）返回 `nil` → `usage` exit 2。

参数边界精确表（与现有 `task`/`complete` 完全一致）：

| 调用形式 | 结果 | 退出码 / `error` |
| --- | --- | --- |
| `lovelife --json delete <存在的整数ID>` | 删除成功 | 0，输出快照 JSON |
| `lovelife delete <存在的整数ID>`（非 JSON） | 删除成功 | 0，一行中文文本 |
| `lovelife --json delete <不存在ID>`、`delete 0`、重复删已删 ID | Core `.notFound` | 2 / `not_found`（stdout 空，stderr 一行 JSON） |
| `lovelife --json delete`（漏 `<id>`）或 `delete 1 2` | `singleID` 拦截 | 2 / `usage` |
| `lovelife --json delete abc` / `delete 1.5` / 超 `Int64` 溢出数字 | `Int64` 解析失败 | 2 / `usage` |
| `lovelife --json delete <id> --title x` / `--notes x` / `--clear` / `--clear-notes` / `--unknown-flag` | flag 白名单拦截 | 2 / `usage` |
| `lovelife --json delete -1` | `CLIOptions.parse` 默认 `allowNegativeNumberPositionals: false`，`-1` 以 `-` 开头被判非法 flag（与既有 `task -1` 一致） | 2 / `usage` |
| `lovelife --json delete -- <正整数ID>` | `--` 后字面位置参数，正常删除 | 0 |
| `--json` 位置 | 遵循全局规则：首个 `--` 前可重复幂等 | 同 `--json` 契约 |

### 5.2 成功输出契约（选定返回完整 `TaskRecord` 快照）

对比两种候选：精简对象 `{ "deleted": true, "id": ..., "title": ... }` 需要新建私有 `Encodable` 类型且丢失排期/清单/状态上下文；**直接返回被删前的 `TaskRecord` 快照**与 `complete`/`cancel`/`reopen`/`update` 在 `TaskCommands` 中的写法完全同构（都是 `options.write(task, text: ...)`），零新增类型，且调用方能拿到被删任务的完整快照用于日志与核对。选定后者。

实现代码（`CLI+Tasks.swift` 的 `switch` 分支）：

```swift
case "delete":
    let id = singleID(options)
    let task = try await service.deleteTask(id: id)
    try options.write(task, text: "已删除 #\(task.id) \(task.title)")
```

- `--json` 输出：被删前 `TaskRecord` 的 JSON，序列化设置沿用 `CLIOptions.writeStatic`（`sortedKeys` + `withoutEscapingSlashes`、`dateEncodingStrategy = .iso8601`）。键规则与 `add`/`task` 一致：必有键为 `id`、`title`、`notes`、`status`、`createdAt`、`position`、`revision`；可选键 `completedAt`、`cancelledAt`、`scheduledStart`、`scheduledEnd`、`weekKey`、`monthKey`、`listID`、`weekGoalID`、`parentTaskID` 仅在非 `nil` 时出现。末尾单个换行 `\n`。exit 0 即代表物理删除事务已提交。
  - 示意（仅示意键形态，实际键序按 sortedKeys，且此例省略了所有为 nil 的可选键）：
    `{"createdAt":"2027-01-01T00:00:00Z","id":3,"notes":"虚构备注","position":3,"revision":1,"status":"open","title":"临时任务"}`
  - 注意：快照反映**删除前**的值（例如删除前刚被解除过什么是不存在的——被删任务自身的 `weekGoalID`/`parentTaskID` 保持其被删前值，不因为解除别人对它的引用而改动快照）。其他任务对本次删除的感知通过 `task`/`list`/`history` 重读获得。
- 非 JSON 文本输出一行：`已删除 #<id> <title>`（`#<id>` 与 `<title>` 之间是**一个单空格**，如 `已删除 #3 临时任务`，按审阅定稿统一为单空格格式）。因为 Core 标题校验禁止换行/换行符，文本输出严格为单行、末尾一个 `\n`，且不含任何机器绝对路径。
- 失败输出：沿用 `LoveLifeCLI.main` 的 `catch let e as PlannerError`，stdout 为空、stderr 单行 `{"error":...,"message":...}`（`--json` 时）。

### 5.3 是否需要 `--yes`/`--force` 交互确认

**不加 `--yes`/`--force`，不加 stdin 交互提示，也不加 `--dry-run`。**

- CLI 是外部 Agent 与脚本的唯一入口，stdin 交互提示在管道/子进程调用中会直接阻塞卡死脚本。`delete <id>` 必须显式给出单个整数任务 ID，本身就是定向的显式操作（类似 `task <id>` 的精确寻址，但带破坏性语义）。
- 防误删的职责分两层落实：
  - 桌面（人类操作）：强制 `.confirmationDialog` 二次确认（见 §6）。
  - 外部 Agent（CLI）：参照 R14『提议→确认』精神与删除不可恢复的边界，Agent 删除前应先用 `lovelife --json task <id>` 读取目标任务、向用户说明拟删范围与「永久删除不可恢复」并取得确认后再调用 `delete`（具体交互说明遵循 `architecture.md` 的协作约定）；测试清理脚本删除的是刚由脚本自己记录下来的 ID 集合，无需再交互。此纪律写进 `architecture.md` CLI 命令表与 `--help` 行说明（`--help` 保持简短提示，详细规则放契约文档）。

### 5.4 `LoveLifeCLI.swift` 帮助文本与既有脚本兼容性核实

在 `LoveLifeCLI.swift` 的 `usage` 中，紧跟 `complete <id> / reopen <id> / cancel <id>` 行后新增一行（`version = "0.1.0"` 与 `main` 分发逻辑不动）：

```text
  delete <id>                         永久删除任务（不可恢复；返回删除前快照，Agent 删除前先 task 核对）
```

已核实既有脚本的 `--help` 与版本断言：

- `Scripts/check.sh:23` 仅执行 `"$cli" --help | grep -q 'lovelife'`（包含性检查）。
- `Scripts/check.d/10-cli-foundation.sh:16` 仅执行 `"$cli" --help | grep -q 'lovelife range 2027-02-01 2027-02-07 --fields id,title,scheduledStart'`（包含性检查）。
- **全仓库没有任何对 `--help` 全文精确相等的断言**（已对 `Scripts/check.d/` 与 `Scripts/check.sh` 检索 `--help` 确认）。新增 `delete` 行不影响上述断言，同时我们在 `85-task-delete.sh` 中增加一条自己的包含性检查 `grep -q 'delete <id>'`。
- `Scripts/check.d/70-release-consistency.sh` 核实结论：
  - 版本断言为 `version == "0.1.0"` 与 `build-app.sh` 的 `0.1.0`：本设计保持 `0.1.0` 不变，`70` 通过。
  - `70` 自建的 `t1/t2/tr/protected_id` 等任务在本脚本内从不调用 `delete`，既有任务数量、外发键集、批量、备份恢复断言均不受新命令影响；`expect_err 2 not_found task 999999` 也不变。因此 **`70-release-consistency.sh` 零修改且行为兼容**，编号 `70` 亦未被改动。

## 6. 桌面端交互设计

### 6.1 入口位置与文件边界

本设计只做**一个入口：任务详情面板 `TaskDetailView.swift`**（满足 Issue #20「桌面提供删除入口与确认提示」的验收底线）。为降低列表行内 `DisclosureGroup` label 复用、行卸载时弹窗状态变量失效等风险并缩小改动面，本任务**不在任务行 `.contextMenu` 增加删除项**；`Sources/LoveLifeDesktop/TaskRowView.swift` 明确**不改动**（列入禁止改动清单）。同时 `PlannerView.swift`、`PeriodPlanView.swift`、`ListTasksView.swift`、`DayPlanView.swift`、`InboxView.swift` 等所有其他桌面视图文件也**零改动**。

详情面板入口规格：

- **位置**：在 `TaskDetailView.body` 的 `VStack` 中放在 `historySection` **之后**的独立平级 `deleteSection`。`TaskDetailView` 的实际 `VStack` 顺序是 `header` → `detailsSection`（标题与备注）→ `statusSection`（状态与时间，含「完成/取消任务」）→ `scheduleSection`（排期）→ `listSection`（归属清单）→ `relationSection`（周目标与周期归属）→ `subtasksSection`（子任务）→ `historySection`（历史记录）→ 末尾条件提示。`deleteSection` 作为 `VStack` 的平级末尾子项插在 `historySection` 之后，不塞进 `statusSection` 的「完成/取消任务」`HStack`，避免与状态按钮混淆、也与「取消」明确区分。
- **SwiftUI 门控关键细节**：`detailsSection`～`subtasksSection` 外层各自挂了 `.disabled(isReadOnly)`。SwiftUI 中子视图调用 `.disabled(false)` **不能**覆盖祖先 `.disabled(true)`。因此 `deleteSection` 必须作为这些 section 的平级兄弟节点放在 `VStack` 中（不放进任何已挂 `.disabled(isReadOnly)` 的 section 内），并在按钮自身显式写 `.disabled(store.isBusy || isReadOnly)`。
- **按钮**：`Button("删除任务…", role: .destructive) { showingDeleteConfirmation = true }`，带 `.accessibilityLabel("删除任务…")`，下方配一行辅助说明「永久删除不可恢复；只想停止做这件事时请用上方「取消任务」。」。

### 6.2 防误删确认弹窗（详情面板唯一入口）

使用 `.confirmationDialog`（macOS 原生确认对话框样式），挂在 `TaskDetailView` 根 `ScrollView` 修饰链上，参数如下：

- `isPresented: $showingDeleteConfirmation`，`titleVisibility: .visible`
- 标题（精确字符串）：`永久删除这个任务？`
- message（精确字符串）：
  `永久删除后不可恢复（取消任务仍会保留记录）。关联的日行动与子任务不会被删除，只会解除归属。`
  （使用固定文案，不拼动态数量，避免弹窗展示期间关联数组刷新造成文案跳动。）
- 按钮 1（带防御性 guard 的精确闭包）：
  ```swift
  Button("永久删除", role: .destructive) {
      guard !store.isBusy, !isReadOnly else { return }
      Task { await store.deleteTask(id: task.id) }
  }
  ```
  为什么闭包内还要 `guard`：确认弹窗打开期间视图仍可能响应后台状态变化，若此时已有别的写操作在进行（`store.isBusy == true`）或用户已通过侧栏切换到已归档清单视图使 `isReadOnly` 变为 `true`，点「永久删除」也应直接早退、不发起删除；这与按钮自身的 `.disabled(store.isBusy || isReadOnly)` 构成双保险。注意此处的 `isReadOnly` 含义与 `TaskDetailView` 现有计算属性完全一致（见 §6.4）：它取决于 `store.selection` 当前是否停在某个已归档清单视图，**不是**「任务属于归档清单就在任何视图下都禁用」。
- 按钮 2：`Button("取消", role: .cancel) {}`，只关闭弹窗，不写任何数据。

交互保证：把 `showingDeleteConfirmation = true` 作为「删除任务…」按钮唯一动作；**打开弹窗前不调用 `service.deleteTask`、不调用 `runMutation`、不改任何库内数据**。点击「取消」、按 Esc 或点击弹窗外关闭后，`showingDeleteConfirmation` 复位为 `false`，目标任务、列表、选中态与详情原样不动。

布局示意（文字参考图，非实测截图；严格对应 `TaskDetailView` 的 `VStack` 顺序，status 在前、history 在后，`deleteSection` 在 `historySection` 之后）：

```text
Inspector 任务详情（TaskDetailView VStack 自上而下）
┌────────────────────────────────────────┐
│ header：任务 #N（右上关闭详情）          │
│ 标题与备注（detailsSection）            │
│ 状态与时间（statusSection：完成/取消任务）│
│ 排期 / 归属清单 / 周目标 / 子任务        │
│ 历史记录（historySection）              │
│ ────────────────────────────────────── │
│ 删除任务（deleteSection，平级新增）      │      ┌──────────────────────────────────┐
│ 永久删除不可恢复；只想停止…              │ 点击  │ 永久删除这个任务？                │
│ [ 删除任务… ]（红/破坏性，按 isBusy/      │ ───▶ │ 永久删除后不可恢复（取消任务仍会保留│
│   isReadOnly 禁用）                     │ 弹出  │ 记录）。关联的日行动与子任务不会被…│
└────────────────────────────────────────┘      │ [永久删除（红，带 guard）] [取消]  │
                                                └──────────────────────────────────┘
```

### 6.3 删除成功后 Store 状态清理（`PlannerStore.swift`）

在 `PlannerStore` 新增专用方法。该方法**自行管理 `isBusy`**（首行 `guard !isBusy` 防御早退 + 方法内 `isBusy = true` / `defer { isBusy = false }`），**不复用也不调用 `runMutation`**：避免先设 `isBusy = true` 再去 `await runMutation` 时撞上 `runMutation` 内部的 `guard !isBusy` 导致删除操作被静默跳过的「自锁早退」问题。同时删除成功后调用现有 `await selectTask(nil)` 做选中态与 Inspector 清理，不手写 `detailGeneration` 等字段：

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

为什么这样设计（执行顺序与并发核对）：

- **`isBusy` 生命周期自洽、无嵌套守卫**：首行 `guard !isBusy else { return false }` 与确认弹窗按钮的 `guard !store.isBusy` 配合（Store 方法返回 `Bool`，忙碌时早退值为 `false`）。进入后 `isBusy = true` 并由 `defer { isBusy = false }` 统一复位；方法体只直接 `try await service.deleteTask(id: id)`，不调用 `runMutation`（因此不会在 `isBusy == true` 时嵌套触发 `runMutation` 的早退），也不再调 `isBusy` 守卫类 mutation 方法。`defer` 在函数返回前执行，即 `await refresh()` 期间 `isBusy` 仍为 `true`——这与现有 `runMutation` 中 `await refresh()` 在 `defer` 复位前执行的行为完全一致，`refresh()` 本身不检查 `isBusy` 可正常工作。
- **统一走 `await selectTask(nil)` 清理选中态与 Inspector（I2）**：若 `selectedTaskID == id`（当前详情面板查看的正是被删任务），调用 `await selectTask(nil)`。现有 `selectTask(_ id: Int64?)` 的 `nil` 分支（`PlannerStore.swift:246-253`）会同步递增 `detailGeneration`、置 `selectedTaskID = nil` 与 `selectedTaskDetail = nil` 并设 `isInspectorPresented = false`：递增 `detailGeneration` 使任何在途 `makeDetail` 旧结果因 generation 不匹配而失效、不会回填已删详情；`nil` 分支直接 `return`，不调用 `saveDirtyReviewIfNeeded()`（不写复盘草稿）也没有内部挂起点。由于 `detailGeneration` 递增和字段清空都在 `await selectTask(nil)` 内先完成，随后 `await refresh()` 读到的 `selectedTaskID` 已是 `nil`（`loadDetail(id: nil)` 返回 `(nil, false)`），不会残留 `任务 #N` 旧详情，`PlannerView` 的 Inspector 立即关闭。
- **非当前选中任务被删时不动当前选中**：若 `selectedTaskID != id`（Store 层保留该通用安全行为），跳过 `selectTask(nil)`，保持当前 `selectedTaskID`、`selectedTaskDetail` 与 Inspector 不动，只执行 `await refresh()` 刷新 `inbox`（收集箱内容与计数来源）、`dayPlan`/`periodPlan`/`listItems` 与目录缓存。`refresh()` 成功后自动清空旧 `errorMessage`。本期桌面唯一入口在详情面板，因此 UI 触发时正常路径走的就是 `selectedTaskID == id` 分支。
- **失败时原任务与界面不丢**：`service.deleteTask` 抛错（如 `.storageUnavailable` 或已被外部进程删除的 `.notFound`）时进入 `catch`，调用现有 `setError(error.localizedDescription)` 设置 `errorMessage`（`isShowingStaleData = false`），**不清除** `selectedTaskID`/`selectedTaskDetail`、不关 Inspector，`inbox`/`dayPlan` 等缓存原样保留；返回 `false`。删除区直接展示 `store.errorMessage`（同时 `PlannerView` 顶部/详情子任务区也展示错误），用户可见原因。若 `isBusy` 时重复触发，弹窗闭包 `guard !store.isBusy` 与 Store 首行 `guard !isBusy` 双重拦截。
- 任务详情中若有未保存的标题/备注草稿：删除的是整行任务，成功后 `await selectTask(nil)` 清空 `selectedTaskDetail`，`TaskDetailView` 随之卸载，本地标题/备注草稿自然丢弃（`selectTask(nil)` 只处理周期复盘草稿的 nil 早退分支，不会把未保存任务标题写回已删任务）。周期复盘草稿不受删除任务影响（`reviewDraft` 不动，且 Core 删除不动 `period_records`）。

### 6.4 归档清单只读一致性

- Core/CLI 层：`deleteTask` 与现有 `complete`/`cancel`/`reschedule` 一致，不在 Core 额外拦截「属于已归档清单的任务」（现有 Core 状态变更同样不检查清单归档，归档只读是桌面展示层约束）。CLI 显式按 ID 删除归档清单内的任务也允许。
- 桌面层口径与 `TaskDetailView` 现有 `isReadOnly` 严格一致：`isReadOnly` 的代码实现为 `if case .list(let id) = store.selection { return store.collection(id: id)?.archived ?? false }`，即**当前处于已归档清单视图时禁用（与详情现有 `isReadOnly` 口径一致）**——只有当侧栏当前选中位置是某个已归档清单（`store.selection == .list(archivedListID)`）时 `isReadOnly` 才为 `true`。如果用户在日计划或收集箱视图中通过其他列表看到了一条原属归档清单、但因跨维度显示的任务，只要当前不在已归档清单视图，`isReadOnly` 为 `false`，与现有状态/编辑按钮口径保持一致，不做额外拦截。满足条件时按钮 `.disabled(store.isBusy || isReadOnly)` 禁用，且弹窗确认闭包 `guard !store.isBusy, !isReadOnly` 二次兜底。

## 7. 负责文件白名单（实现阶段）

以下为**实现阶段**允许新建/修改的全部文件，白名单之外一律不改（本阶段一也只提交本设计与计划两份文档，严禁提前动白名单内源码/既有文档）。

### 7.1 允许新建（4 个）

| 路径 | 内容 |
| --- | --- |
| `Sources/LoveLifeCore/PlannerService+Deletion.swift` | `PlannerService.deleteTask(id:)`（public）与 `deleteTaskIn(store:calendar:now:id:)`（internal），无 SQL |
| `Sources/LoveLifeCore/Store+Deletion.swift` | `SQLiteStore.deleteTaskEvents(taskID:)` 与 `deleteTaskRow(id:)`（均 internal）参数绑定 SQL |
| `Tests/LoveLifeCoreTests/DeletionTests.swift` | Swift Testing 测试，含 10 个精确命名的 `@Test` 函数，仅本文件内私有 helper |
| `Scripts/check.d/85-task-delete.sh` | CLI 跨进程隔离子进程测试（编号 **85**，避开并行工单 #18 预计占用的 **80**；`check.sh` 用 `for script in Scripts/check.d/*.sh` 自动拾取，无需改 `check.sh`） |

### 7.2 允许修改（4 个源码 + 3 个既有文档 + 本任务 2 份文档）

| 路径 | 允许的修改范围 |
| --- | --- |
| `Sources/LoveLifeCLI/CLI+Tasks.swift` | `commands`（`Set<String>`）集合中追加 `"delete"`；`switch` 加 `case "delete"`（复用 `singleID` 与 `options.write`） |
| `Sources/LoveLifeCLI/LoveLifeCLI.swift` | **仅** `usage` 字符串内新增 `delete <id>` 帮助行（及必要的极简提示）；不改 `version = "0.1.0"`、不改 `main` 路由/错误映射 |
| `Sources/LoveLifeDesktop/PlannerStore.swift` | 新增 `deleteTask(id: Int64) async -> Bool` 方法（自管 `isBusy` 不嵌套 `runMutation`，成功后按需 `await selectTask(nil)` 再 `await refresh()`）；不改既有方法签名 |
| `Sources/LoveLifeDesktop/TaskDetailView.swift` | 新增 `@State showingDeleteConfirmation`、平级 `deleteSection`（在 `historySection` 后）与带确认按钮 `guard` 的 `.confirmationDialog` |
| `README.md` | 补充 `delete` 命令示例与「删除 vs 取消」简短说明（见计划 Task 6 指定段落，保持最小 diff） |
| `docs/architecture.md` | 保持 `## CLI` 锚点不变；公开接口表加「删除」行、CLI 命令表加「删除」行、`not_found` 行补充触发说明、持久化段补物理删除不改 schema 说明 |
| `docs/roadmap.md` | 更新顶部 Swift 测试计数为实测值、补 #20 删除能力落点/验收行（保持最小 diff） |
| `docs/superpowers/specs/2027-01-01-lovelife-task-delete-design.md` | 审阅意见修订、定稿状态更新、实现完成后偏差如实回写 |
| `docs/superpowers/plans/2027-01-01-lovelife-task-delete-plan.md` | 审阅意见修订、勾选已完成步骤、实测结果与偏差如实回写 |

### 7.3 明确禁止改动（含不改原因）

- `Package.swift`：零改动，不增依赖/target。
- `Sources/LoveLifeCore/Migrations.swift`（无 schema v3）、`Models.swift`（不改 `TaskRecord`/`BatchOperation`）、`PlannerError.swift`（保持 18 个 case）、`BatchOperations.swift`、`Store+Tasks.swift`（只复用其 `internal` 方法，不改其 SQL）、`PlannerService+Scheduling.swift`（不改 `history`/`linkedActions`/`subtasks`/`setGoalIn`）、`SQLiteStore.swift`。
- 其他桌面视图（全部明确**禁止改动**）：`Sources/LoveLifeDesktop/TaskRowView.swift`（本设计不保留任务行菜单删除入口，`TaskRowView.swift` 明确列入禁止改动）、`PlannerView.swift`、`PeriodPlanView.swift`、`ListTasksView.swift`、`DayPlanView.swift`、`InboxView.swift`、`SidebarView.swift` 等。
- `Scripts/check.sh`、所有既有 `Scripts/check.d/*.sh`（含 `70-release-consistency.sh`）、所有既有 `Tests/` 文件与各级 `AGENTS.md`（已读三份子目录 AGENTS.md，内容均为职责原则、不含方法清单，本次无需改）。
- 任何 `build` 产物、`.sqlite`、备份文件、真实截图文件不入 Git（截图只存仓库外临时目录供附 PR）。

### 7.4 与并行工单 #18 的协调

- 已核实 #18 Worktree（`ll-18-icon-launcher`）处于独立分支。按协调者通报，#18 处于草图挑选阶段尚未写代码，预计只改 `Scripts/build-app.sh`、新增安装/图标脚本与文档，与本删除功能源码文件不重叠；本任务也**不改 `Scripts/build-app.sh`**。
- 两者可能同时触碰的**只有 3 个文档**：`README.md`、`docs/architecture.md`、`docs/roadmap.md`。
- 协调规则：合并先后由 Siri 协调，**本删除任务（#20）优先合并**；#18 后行时由 Siri 基于新 `main` 同步解决文档冲突。本任务 Worker 不自行 rebase/合并 main、不强推、不操作 #18 分支或 Worktree。实现本任务时这 3 个文档只做小段落增量编辑，不做大面积重排，降低冲突面。
- 给后续合并的协调提示：① #20 先合入主线后 Swift 测试总数约为 **62**（基线 52 + 新增 10，以实测输出为准）；后续 #18 后行合并前必须同步新主线（`main`）并**重跑全量 `Scripts/check.sh`**，同时检查 #18 自己的文档若写死了旧测试总数（如 `52 项 Swift 测试`）需一并更新，避免文档回退。② #20 新增的 `Scripts/check.d/85-task-delete.sh` 是纯 CLI 子进程脚本，**不启动 GUI、不抢窗口焦点**，与 #18 的安装/图标/打包脚本在运行期互不干扰。

## 8. 测试与验收设计摘要

详细红→绿步骤见配套计划。以下测试函数名与脚本名为两份文档共同契约基准。

### 8.1 Core 测试（新建 `Tests/LoveLifeCoreTests/DeletionTests.swift`）

约定：`import Testing` + `@testable import LoveLifeCore`；私有 `ClockBox: @unchecked Sendable` 固定/步进时钟；每个测试独立 `UUID().uuidString` 临时目录（放 `FileManager.default.temporaryDirectory`），`PlannerService(environment: ["LOVELIFE_DATA_DIR": directory.path], timeZone: TimeZone(identifier: "Asia/Shanghai")!, now: ...)`，`defer` 清理目录；绝不 `setenv`、绝不碰默认日常库。需要底层 SQL 断言时用 `StoreLocation.databaseURL(environment:)` 构造 `SQLiteStore(url:)` 并用局部 `do {}` 作用域确保语句 finalize、连接关闭后再让 `service` 写库；`integer(_:)` 拼接的仅为测试内数值型 `Int64` ID。

10 个精确测试函数：

| # | 测试函数名 | 核心断言要点 |
| --- | --- | --- |
| 1 | `deleteRemovesTaskFromAllQueriesAndPersistsAcrossInstances` | 删除普通任务返回相等快照；`task(id:)` 抛 `.notFound`；`list()`/`inboxTasks()`/`dayPlan`/`overdueTasks(asOf:)`/`queryRange` 均查不到；`status().taskCount` 归零且 `schemaVersion == 2`；同 env 新建 `PlannerService` 重读仍查不到；随后新建任务 ID 不复用（`> 已删ID`）且清理后计数再复原；末尾用绝对临时目录字符串调 `makeBackup(toDirectory:)` 冒烟验证删除后的库可正常备份且 `schemaVersion == 2` |
| 2 | `deleteRemovesHistoryAndEventsAndClearsMoveTraces` | 创建（带首日排期）→改期两次→完成/重开/取消产生多条历史；删前旧日 `dayPlan.movedAway` 含该 `taskID` 且 `history` 非空；删除成功（验证 `task_events` RESTRICT 已处理）；删后 `history` 抛 `.notFound`；raw `task_events` 该 `task_id` 计数 0、`foreign_key_check` 计数 0；旧日 `movedAway` 不再含该 `taskID` |
| 3 | `deleteGoalDetachesLinkedActionsWithRevisionAndEvent` | 周目标 G 关联行动 A1/A2（及未关联对照 B）；删 G 后 A1/A2 仍存在、`weekGoalID == nil`、`status` 不变、`revision` 各 +1、各自最后一条事件为 `goal_changed`（`oldValue == String(G.id)`、`newValue == nil`、`occurredAt` 等于推进后的 `now`）；B 完全不变；新建服务实例读 A1 仍 `weekGoalID == nil`；`linkedActions(goalID: G.id)` 抛 `.notFound` |
| 4 | `deleteParentDetachesSubtasksWithoutDeletingThemAndDeletingChildKeepsParent` | 删父 P：P 查不到，C1/C2 存活、`parentTaskID == nil`、状态不变、`revision` +1、末事件 `parent_changed`（`oldValue == String(P.id)`、`newValue == nil`），`subtasks(parentID: P.id)` 抛 `.notFound`；另建 P2/C3 删子 C3：`let deletedC3 = try await service.deleteTask(id: c3.id)` 并 `#expect(deletedC3.parentTaskID == p2.id)`（钉住返回快照保留删除前关系字段），C3 查不到、P2 的 `revision` 与字段完全不变、`subtasks(P2)` 为空 |
| 5 | `deleteTargetClearsBothGoalAndParentOnSameAction` | 同一子任务 X 同时 `parentTaskID == G.id` 且 `weekGoalID == G.id`：删 G 后 X 两字段均为 `nil`、`revision` 恰 +2、末尾两事件按序为 `goal_changed` 与 `parent_changed`（`oldValue` 均 `String(G.id)`、`newValue` 均 `nil`） |
| 6 | `deleteTaskKeepsCollectionAndOtherListTasks` | 文件夹 F 下建清单 L1/L2，L1 放 T1/T2、L2 放 T3；删 T1 后 `listCollections(includeArchived: true)` 与删前完全相等（F/L1/L2 均在），`listTasks(L1)` 恰为 `[T2]`、`listTasks(L2)` 为 `[T3]` |
| 7 | `deleteTaskDoesNotChangePeriodRecordsOrPeriodNumbers` | 预先写日/周/月复盘及周/月数字（含 `0`、负小数 `-2.5`；键严格区分：`.day` 用 `"2027-02-01"`、`.week` 用周一 `"2027-02-01"`、`.month` 用 `"2027-02"`，绝不拿日/周键调 `.month`）；删同周期排期任务后 `periodRecord` 与 `periodNumbers` 按上述各自正确键查询逐个等于删前，raw `period_records`/`period_numbers` 行数不变 |
| 8 | `deleteMissingOrRepeatedIDThrowsNotFoundWithoutSideEffects` | 删不存在大 ID 与 `id: 0` 抛 `.notFound`；正常删一次后再删同一 ID 第二次抛 `.notFound`；全程 `status.taskCount` 与 raw `task_events` 总行数不因失败调用改变 |
| 9 | `deleteFailureRollsBackUnlinkAndKeepsTaskAndEvents` | G 带关联行动与事件；raw store 建 `BEFORE DELETE ON tasks WHEN OLD.id = G` 触发器 `SELECT RAISE(ABORT, ...)` 后关闭连接；`deleteTask(G)` 抛 `.storageUnavailable`；断言 G、关联行动 `weekGoalID`、双方 `revision`、双方 `task_events` 计数与删前完全一致（解除关联未残留一半）；raw `DROP TRIGGER` 后重删成功 |
| 10 | `testCleanupScenarioRestoresInitialTaskCount` | 先建 2 条「基准日常任务」记录初始 `status.taskCount`；再建 N=20 个 `"LL验收测试-"` 前缀任务（含周目标、关联行动、子任务、改期、完成），先删目标再循环删其余全部测试 ID；断言 `status.taskCount` 恢复初始值、标题前缀零残留、raw `task_events` 无这些 ID 孤儿行、`foreign_key_check` 计数 0 |

### 8.2 CLI 子进程测试（`Scripts/check.d/85-task-delete.sh`）

遵循现有 `check.d` 脚本规范：`#!/bin/sh`、`set -eu`、接收 `$1` 为 CLI 路径并转绝对路径、`scratch="$(mktemp -d)"` + `trap 'rm -rf "$scratch"' EXIT`、独立 `export LOVELIFE_DATA_DIR="$scratch/data"`；`expect_err` 检查精确退出码、`[ ! -s "$scratch/out" ]`（stdout 为空）、`plutil -extract error raw` 匹配错误码且 stderr 恰一行；**不使用任何 `|| true` 放水**，POSIX 语法（`$((i + 1))`、无数组）。

覆盖点：`--help` 含 `delete <id>`；`--json delete` 成功 JSON 快照键值（`id/title/notes/status/scheduledStart` 等）；非 JSON 文本恰为 `已删除 #<id> <title>`（单空格）单行；`delete -- <id>` 的 `--` 字面分隔符正例；删后 `task`/`history`/`actions`（删目标后）均 `not_found` exit 2，`list`/`day`/`range`/`overdue`/`movedAway` 均不含已删 ID；删周目标后跨进程 `task` 查行动 `weekGoalID` 键省略且 `revision == 2`、子任务 `parentTaskID` 键省略且 `revision == 2`；`not_found`（999999、0、重复删）与 `usage`（漏参、`abc`、`1.5`、溢出、负数 `-1`、多位置参数、`--unknown-flag`、`--title`、`--notes`、`--date`、`--clear`、`--clear-notes`）负例；连续删两个指定 ID 不影响未删任务；`overdue` 任务删除前后对比；循环建 15 个测试任务再循环删除后 `status.taskCount` 回到初始值且标题零残留；SQLite `integrity_check == ok`、`pragma_foreign_key_check` 计数 0。

### 8.3 桌面人工验收与截图（解锁 GUI 会话）

桌面 UI 暂无独立测试 target，按根 `AGENTS.md` 用编译门禁（`swift build --product LoveLifeDesktop`、`Scripts/build-app.sh`）加隔离数据库真实交互核对清单验证，不伪造单元测试证据或假截图。步骤与截图命名在计划中精确列出（确认弹窗取消不删、确认永久删除后列表/详情/收集箱与 CLI 一致、已归档清单视图下详情删除按钮禁用、重启一致）。截图仅含虚构数据，保存在 `mktemp -d` 产生的仓库外 `$SHOT_DIR`，采用非交互截图方式 `screencapture -l <windowID>` 或 `screencapture -R<x,y,w,h>`（若用 `-W` 需人工点选窗口，避免自动化执行挂起），**不提交进 Git**，附到 Draft PR 的「界面实际效果」一节并写清临时保存路径与查看方式。

## 9. 风险与限制

- **不可撤销性**：物理删除无应用内 undo；如误删只能手工用删除前创建的本地备份执行既有「从备份恢复」（会覆盖回备份时点）。桌面弹窗首句即明示不可恢复并提示「取消任务」可替代。
- **无 `expectedRevision` 参数**：`deleteTask(id:)` 按调用时最新存在的行删除（与现有 `complete`/`cancel`/`setGoalIn` 等单条写方法一致不加乐观锁参数）。若桌面弹窗打开后另一进程修改了同一任务标题，确认后删的是同一 `id` 的最新行——弹窗正文为固定说明、不含动态标题，执行闭包始终针对当前详情展示的任务 ID。单人桌面场景概率极低，故不为本任务引入乐观锁参数；外部 Agent 参照 R14『提议→确认』精神先 `task` 再确认删可把窗口缩到最小。
- **历史 `oldValue` 中的已删 ID 文本**：存活任务的 `goal_changed`/`parent_changed` 历史里保留 `"12"` 这类纯文本 ID，后续若 `AUTOINCREMENT` 保证不复用 ID，该字符串不会指向新任务；UI 仅显示 `#12`，不触发按 ID 查询。
- **测试清理对并发写入的边界**：测试清理脚本只删除自己收集到的 ID 列表（先读后删或先记录 add 返回 ID），不要按标题模糊删全库，避免误删并发产生的真实同名任务。
- **GUI 截图环境依赖**：若实现交付时会话仍锁屏或无屏幕录制权限，须在 Draft PR「验收与测试」如实写明桌面人工点击与截图未执行，不得伪造，等待负责人/协调者在解锁会话补验（沿用现有 roadmap 中 T5/T7 GUI 待补验的如实口径）。

---

## 实现与偏差记录（2027-01-01 回填）

- **实现结果与定稿零实质偏差**：公开签名 `@discardableResult public func deleteTask(id: Int64) throws -> TaskRecord`、`internal func deleteTaskIn(store:calendar:now:id:)`、`Store+Deletion` 的 `deleteTaskEvents`/`deleteTaskRow` 签名与执行顺序、自动置 NULL + `revision +1` + `goal_changed`/`parent_changed` 事件规则（同一行双重关联 `revision +2` 两条事件按 goal→parent 顺序）、不扩展 `applyBatch`、不改 schema v2 与 18 个 `PlannerError`、CLI 快照 JSON 与单空格 `已删除 #<id> <title>`、桌面详情单入口与弹窗 guard、`PlannerStore.deleteTask` 的 `selectTask(nil)` 清理均按本设计实现并通过测试。
- **测试与门禁实测**：严格按计划红→绿推进。Cycle 1 编译红（缺 `deleteTask` 成员，exit 1）→ 5 测绿；Cycle 2 运行期红（测试 3 因 `week_goal_id` 外键抛 `storageUnavailable`；测试 9 前半段回滚断言全过、在 DROP TRIGGER 后重删时同样因未解除 goal 关联抛 `storageUnavailable` 而首跑红，比原预估「可能首跑即绿」更强）→ 7 测绿、全量 59 项绿；Cycle 3 测试 4/5/10 因 `parent_task_id` 外键抛 `storageUnavailable` 红 → 10 测全绿、全量 `swift test` **62 项全绿**。CLI 脚本 `85-task-delete.sh` 先红（`--help` grep 失败 exit 1，直接 `delete` 返回 exit 2 `usage`）后绿，`70` 与全部既有脚本零改动通过。最终 `swift build`、`swift test`、`Scripts/check.sh`、`swift build --product LoveLifeDesktop`、`Scripts/build-app.sh`、`git diff --check` 全部 exit 0。
- **桌面 GUI 实测**：在解锁且 AX/屏幕录制权限具备的会话中，用隔离 `mktemp` 临时库真实运行打包后的桌面 App，通过 AX API 驱动验证：确认弹窗标题/文案/双按钮符合设计；「取消」后任务与详情原样保留（CLI `task` 可读）；「永久删除」后列表行消失、Inspector 关闭不残留旧详情、收集箱计数与徽标 3→2、CLI 返回 `not_found` exit 2；CLI 另删一条后桌面刷新同步消失（计数 2→1）；已归档清单视图下「删除任务…」按钮 `AXEnabled=false`；退出测试 App 后独立 CLI 重读已删 ID 未复活。测试进程已全部退出，未触碰默认日常库或其他会话进程。截图不入 Git，最终干净真实桌面截图由协调者重截并附于跟踪事项（截图附件见跟踪事项）。协调者另独立复验了取消保留、确认删除、CLI 同步、退出重开 App 持久化与归档只读禁用，全部通过。
- **已知非代码差异**：最终截图采用协调者重截的无系统浮窗版本并附于跟踪事项（截图附件见跟踪事项，不在本文写本机绝对路径），未另存单独 before 图；GUI 选中首个任务与刷新分别通过工具栏「显示详情」「刷新」按钮的 AXPress 驱动（业务调用完全相同）；可选子项「带未保存标题草稿时取消删除」未单独自动化勾选（已在计划中保持未勾选）。详细命令输出与逐 Step 记录见配套计划「实现与偏差记录」。
