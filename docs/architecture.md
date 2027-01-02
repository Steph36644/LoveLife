# 架构和模块契约

```text
人工操作 → LoveLifeDesktop ─┐
                          ├→ LoveLifeCore.PlannerService（actor）→ SQLiteStore → 本机 SQLite
外部 Agent → lovelife ─────┘
```

桌面与 CLI 是两个独立进程，各自链接 `LoveLifeCore`，共用同一数据库文件；无需启动另一端，也没有常驻服务或 MCP。桌面只处理 SwiftUI 状态、导航、焦点和中文反馈。CLI 只解析参数、投影字段、序列化结果和映射退出码。外部 Agent 的唯一入口是 CLI。SQLite C API 与领域 SQL 集中在 `SQLiteStore` 及 `Store+*.swift` 存储层；只读快照事务边界与批量 savepoint SQL 由服务/批量层通过 `SQLiteStore.execute` 执行，用户值全部使用参数绑定。

## 共享服务

`PlannerService` 是 actor，同一实例串行执行；每次操作打开短生命周期连接，提交后另一进程重读即可见。公开方法由调用方以 `try await` 调用，失败按 `PlannerError` 区分。

连接初始化顺序如下：

1. 已存在的主库先复制到 `LL-preflight-<UUID>` 临时目录，连同已有 `-wal`、但不复制 `-shm`；在副本的 `BEGIN DEFERRED` 只读快照中核对 `user_version`、`application_id = 0x4C564C46` 和 `sqlite_schema` 数量。全新路径直接建库。不兼容或未来版本在修改主库前拒绝。
2. 打开正式连接，设置 `busy_timeout = 3000` 和 `PRAGMA foreign_keys = ON`。
3. 在事务外执行并读回 `PRAGMA journal_mode = WAL`；`BUSY`/`LOCKED` 时每 10ms 重试，总上限 3 秒。
4. 在 `BEGIN IMMEDIATE` 内重读版本并执行追加迁移。主库权限设为 `0600`，数据目录为 `0700`。

多步写入经 `withStoreTransaction` 在同一连接、同一 `BEGIN IMMEDIATE` 事务内完成；事务闭包同步执行，不嵌套公开服务方法或再次打开连接。`dayPlan` 使用单连接 `BEGIN DEFERRED` 只读事务，让任务、改期痕迹和关联读取共享快照且不获取写锁。SQL 分层为 `Store+Tasks.swift`、`Store+Collections.swift`、`Store+Periods.swift`、`Store+History.swift`、`Store+Deletion.swift` 和 `Store+Backup.swift`。

### 公开接口分组

以下方法均属于 `public actor PlannerService`；`add`、`reschedule`、`deleteTask`、`deleteTasks` 与 `makeDeleteSafetyBackup` 带 `@discardableResult`。

| 分组 | 签名 | 返回与主要约束 |
| --- | --- | --- |
| 初始化 | `init(environment:timeZone:now:)` | 环境、时区和时钟均可注入，均有默认值。 |
| 状态 | `status()` / `todayString()` / `list()` | `StoreStatus` / 本地日键 / 按 ID 降序的完整 `[TaskRecord]`。 |
| 新增与详情 | `add(title:notes:listID:start:end:weekKey:monthKey:weekGoalID:parentTaskID:)`；`task(id:)`；`updateTask(id:title:notes:)` | 标题在打开库前校验；除 `title` 外参数均可省略。详情含备注，更新参数 `nil` 表示不修改。 |
| 状态与历史 | `complete(id:)` / `reopen(id:)` / `cancel(id:)` / `history(taskID:)` | 三状态互不连带子任务或目标；重复完成幂等。历史按事件 ID 升序，不含备注正文。 |
| 删除 | `deleteTask(id:)`；`deleteTasks(ids:)` | `deleteTask` 物理删除单条并返回删除前 `TaskRecord` 快照（不存在抛 `notFound`）。`deleteTasks(ids:)` 在单个 `BEGIN IMMEDIATE` 写事务内严格原子完成：按输入首次出现顺序去重并返回删除前快照数组；`deleteTasks(ids: [])` 返回 `[]`、零业务数据写入（不写任务与事件行）；任一 ID 不存在抛 `notFound` 且整批 `ROLLBACK`。解引用顺序：先对批外全部存活行解除 `week_goal_id`（置 NULL、写 `goal_changed` 事件，按存活 taskID 升序）后，再对批外全部存活行解除 `parent_task_id`（写 `parent_changed` 事件，按存活 taskID 升序），`revision` 各 +1（同一行双解除 +2）；随后删除被删行自身 `task_events` 并删除 `tasks` 行。不级联物理删除子任务/日行动，不动清单、复盘与数字，`schemaVersion`/`user_version` 保持 2。 |
| 排期与归属 | `reschedule(id:start:end:)`；`setWeekList(taskID:weekKey:)`；`setMonthList(taskID:monthKey:)` | 单日、闭区间或清除排期；改期保留 ID、目录、周月归属与关联。周键归一化为周一。 |
| 关联 | `setWeekGoal(taskID:goalID:)`；`setParent(taskID:parentID:)`；`linkedActions(goalID:)`；`subtasks(parentID:)` | 周目标为零或一个；子任务最多一层。反查返回含备注的完整 `[TaskRecord]`。 |
| 计划查询 | `dayPlan(date:asOf:)`；`weekPlan(containing:asOf:)`；`monthPlan(month:asOf:)`；`queryRange(from:to:asOf:)`；`overdueTasks(asOf:)` | 返回 `DayPlan`、`PeriodPlan` 或 `[PlannedTask]`；`asOf` 只影响逾期计算。 |
| 收集与目录 | `inboxTasks()`；`listTasks(listID:)`；`setTaskList(taskID:listID:)` | 收集箱包含所有未分类任务；移动不改变排期和关联。 |
| 目录维护 | `createCollection(kind:name:parentID:)`；`renameCollection(id:name:)`；`moveCollection(id:newParentID:)`；`setCollectionArchived(id:archived:)`；`listCollections(includeArchived:)` | 文件夹可嵌套，清单不可有子节点；自身移入优先报 `collectionCycle`，归档不删除任务。 |
| 重排 | `reorder(scope:orderedIDs:)` | 必须给出作用域完整 ID 集合并保持无重复；只改位置实际变化的行。空 ID 列表与空作用域相等时零写入成功。 |
| 复盘 | `periodRecord(type:key:)` / `setReview(type:key:text:)` | 日、周、月独立；空字符串表示空复盘。 |
| 数字 | `periodNumbers(type:key:)` / `setNumber(type:key:field:value:)` / `clearNumber(type:key:field:)` | 仅周、月；缺行是未填，`0` 是明确数值；拒绝非有限数和日周期。 |
| 批量 | `applyBatch(_:)` | 支持 `atomic`、`bestEffort` 与 `dryRun`，逐项核对可选 `expectedRevision`。 |
| 本地保护 | `makeBackup(toDirectory:)` / `restoreBackup(fromFile:)` / `makeDeleteSafetyBackup(toDirectory:keepLast:)` | `makeBackup` 返回 `BackupInfo`、`restoreBackup` 返回 `RestoreResult`；路径必须为绝对路径。`makeDeleteSafetyBackup` 供桌面永久删除前自动备份（默认目录 `<数据目录>/Backups/AutoDelete/`，`keepLast` 默认 20），失败抛错由桌面中止删除。 |

### 模型、日期与排序

- `TaskRecord` 含 `notes`、三状态、创建/完成/取消时间、排期、周月与目录归属、目标/父任务关联、`position` 和 `revision`。`PlannedTask` 用于日、周、月、范围与逾期计划查询，额外含 `isOverdue`，但不含 `notes`；`PeriodPlan` 不含复盘或数字。
- `TaskSelectionState` 是仅依赖 Foundation 的纯值选择模型（持有选中 ID 集合与范围选择锚点），不含 SwiftUI、SQLite 或 `PlannerService` 写规则。
- 日键为本地 `YYYY-MM-DD`，周键为 ISO 周一至周日中的周一日期，月键为 `YYYY-MM`。日期比较使用规范化字符串；加减天以当地正午为锚点。时间戳在库中为 UTC Unix 秒，JSON 为 ISO-8601。
- 新任务的 `position` 为全表 `MAX(position) + 1`。重排复用作用域原有槽位；旧库重复槽位使用高于全表最大值的新槽位。实际内容或位置变化才增加 `revision`。
- 逾期仅在任务仍为 `open` 且 `scheduledEnd < asOf/今天` 时成立；到期当天和跨昨天、今天但未结束的任务不算逾期。应用不自动顺延或复制任务。

## 持久化

默认位置为 `~/Library/Application Support/LoveLife/LoveLife.sqlite`。`LOVELIFE_DATA_DIR` 必须是非空、无 NUL 的绝对目录。帮助与版本命令不打开库。

桌面打包与安装（LL #18 非美术部分）：`Scripts/build-app.sh` 从单一图标资产槽 `Assets/Icon/AppIcon-1024.png`（1024×1024 带 alpha PNG；为主人 Figma 绘制的正式图标 960×960 原稿重采样版，后续更新直接覆盖同名文件）用 `sips`/`iconutil` 生成 `AppIcon.icns` 拷入 `Contents/Resources/`、写入 `CFBundleIconFile=AppIcon`（其余 bundle 键不变、不含 `LSEnvironment`），全部资源落盘后才执行 `codesign --force --sign -` 与 `codesign --verify --strict`。`Scripts/install-app.sh` 将构建产物安装到 `<dest-dir>/LoveLife.app`（默认 `/Applications`，带同卷 staging 与失败回滚）并在 `<desktop-dir>/爱生活`（默认 `$HOME/Desktop`）生成经典 Finder 替身；替身只引用 App 路径，不注入 `LOVELIFE_DATA_DIR`，因此桌面启动默认读写上述默认日常库。

`schemaVersion` 与 `PRAGMA user_version` 当前均为 **2**，`application_id` 为 `0x4C564C46`（`LVLF`）。Schema 含 5 张表：

| 表 | v0.1 内容 |
| --- | --- |
| `tasks` | v1 的 `id/title/created_at`，加备注、状态、完成/取消时间、排期、周月键、目录/目标/父任务外键、`position`、`revision`。 |
| `collections` | 文件夹与清单节点、父节点、名称、归档、位置和创建时间。 |
| `period_records` | 日、周、月复盘，主键为周期类型与周期键。 |
| `period_numbers` | 周、月任意字段名的有限 `REAL` 数值。 |
| `task_events` | 创建、改期、状态、详情、目录、目标、父子关联历史。 |

排期成对与起止顺序由两个 `tasks_schedule_insert/update` 触发器兜底，另有计划、周月、目录、关联和事件索引。v1→v2 在单个写事务内追加列与表；旧任务保留 ID、标题和创建时间，新排期字段为 `NULL`，不从创建时间推断计划日。迁移只允许末尾追加，拒绝降级。任务删除为行级物理删除，在同一写事务内清理 `task_events` 与外键引用后删除 `tasks` 行，不新增迁移，`schemaVersion`/`user_version` 仍为 2，仍为 5 张表。

### 备份与恢复

- 备份使用 SQLite Online Backup API，从已打开的源连接读取，包括尚未 checkpoint 的 WAL 页面。目标文件名带本地时间戳，使用排他创建避免同秒覆盖，文件权限 `0600`、目录 `0700`。完成后核对完整性、外键、应用标识、版本和核心表列结构；失败删除半成品。
- 恢复输入必须是非空普通 SQLite 文件，版本为 1 或 2；只接受自洽单文件。旁边存在非空 `-wal` 时以 `invalid_backup` 拒绝，避免只读预检忽略 WAL 中的新数据。
- 预检以 `immutable=1` 只读打开，核对 `application_id`、`user_version`、`integrity_check`、`foreign_key_check` 和 v1/v2 核心表列结构。随后在正式库同目录的临时副本上迁移并复核结构，全部通过后才以 Backup API 覆盖正式库。输入问题统一为 `invalid_backup`（exit 4）；覆盖阶段的真实 I/O 失败为 `storage_unavailable`（exit 3）。临时文件无论成功失败都会清理。
- 桌面“本机保护”位于侧栏底部，恢复前显示破坏性二次确认。成功后先清除选中详情、Inspector 与复盘草稿周期，再刷新，防止旧脏草稿写回恢复后的库。
- 桌面所有永久删除（单条与批量）在确认后、执行删除前自动在 `<数据目录>/Backups/AutoDelete/` 生成 Online Backup 一致性整库备份：文件名前缀 `LoveLife-AutoDelete-`、目录权限 `0700`、文件权限 `0600`，产出为自洽单文件且无残留非空 `-wal` 伴随文件，与 `validateBackupFile` 和 `restore` 预检完全兼容。自动清理只针对该 `AutoDelete` 目录内以完整前缀 `LoveLife-AutoDelete-` 开头的普通非符号链接 `.sqlite` 文件，按时间保留最近 20 份（且绝不删除本次刚生成的当前备份文件），绝不清用户手动备份或其他目录文件。自动备份失败时桌面中止本次删除（fail closed）并显示明确错误，未备份绝不强删。
- **恢复语义是整库回滚到备份时点**，不是单任务撤销：恢复后整个数据库回到备份生成时刻，备份之后的新增和修改也会一并回退，恢复前仍有破坏性二次确认。CLI `delete` 本身不自动写备份（与 README 边界一致），CLI/Agent 重要批量清理前应先显式执行 `lovelife backup --to <目录>`。

数据库和备份当前均**未加密**。真实数据库、备份、导出与截图不得进入 Git。

## CLI

语法为 `lovelife [--json] <命令> [参数]`，当前 `version` 为 **0.1.0**。`--json` 可在首个 `--` 前的任意位置重复出现且幂等；`--` 后所有 token 都是字面位置参数。未知 flag、重复 flag、位置参数数量或互斥组合错误均为 `usage` exit 2。

成功时 exit 0，stdout 为一份 JSON（`--json`）或文本，末尾换行；失败时 stdout 为空，stderr 为一行错误 JSON 或文本。普通模型的 `nil` 可选键省略。`--fields` 投影例外：请求的键始终保留，值为 `nil` 时输出 `null`。

### 命令表

| 分类 | 命令与参数 | 成功 JSON / 规则 |
| --- | --- | --- |
| 基础 | `status`；`list`；`task <id>`；`inbox` | 分别为 `StoreStatus`、完整任务数组、完整任务、未分类完整任务数组。`list` 按 ID 降序，其余相关清单按 `position,id`。 |
| 新增 | `add <标题> [--notes N] [--date D \| --from F --to T] [--list ID] [--week D] [--month YYYY-MM] [--goal ID] [--parent ID]` | 返回 `TaskRecord`。`--date` 与 `--from/--to` 互斥，范围两个 flag 必须同时出现。 |
| 计划查询 | `day <D>`；`week <D>`；`month <YYYY-MM>`；`range <F> <T>`；`overdue` | 均可加 `--as-of D --fields f1,f2`。`day` 顶层保留 `date/items/movedAway`，`week/month` 保留 `periodType/periodKey/items`，投影只作用于 `items`。 |
| 状态 | `complete <id>`；`reopen <id>`；`cancel <id>` | 返回更新后的 `TaskRecord`。 |
| 删除 | `delete <id> [<id>...]` | 永久物理删除。按传入位置参数 token 数判定输出形态：恰 1 个 token 返回单对象 `TaskRecord` 快照与文本 `已删除 #<id> <标题>`（`delete 5 5` 传 2 个 token 走多 ID 分支，返回含 1 个去重快照的 JSON 数组）；多个 token 调 `deleteTasks(ids:)` 单事务原子删除，返回按首次出现顺序去重后的快照数组。ID 参数与退出码边界：`0`（如 `delete 0`）或经 `--` 传入的负数（如 `delete -- -1`）会传给 Core，因目标不存在报 `not_found` exit 2（与 #20 原行为一致）；未加 `--` 的负数形式（如 `delete -1`）因 `-` 前缀被 CLI 当非法 flag 报 `usage` exit 2；非整数/小数/Int64 溢出、0 个位置参数（`delete` 后无 ID）、未知 flag 或不支持的 `--fields`（`task`/`list`/`list-tasks` 及 `delete` 均不支持 `--fields`；`--fields` 只适用 `day`/`week`/`month`/`range`/`overdue`，示例 `--fields id,title`）等参数错误均报 `usage` exit 2；以上 `usage`/`not_found` 错误均 stdout 为空，任一目标 ID 不存在（含全部已删/不存在）报 `not_found` exit 2 且整批回滚零删除；存储/IO 故障报 `storage_unavailable` exit 3、stdout 为空。关联行动与子任务保留并仅解除归属。CLI 不弹确认也不自动备份；Agent 删除前必须先 `list` 或 `task <id>`（或先 `list` 拿 `id,title` 范围）核对目标清单并向用户说明确认后再执行 `lovelife --json delete <id...>`，不可把 `--fields` 拼到 `delete` 上。 |
| 详情 | `update <id> [--title T] [--notes N \| --clear-notes]` | 至少给一个编辑 flag；`--notes` 与 `--clear-notes` 互斥。 |
| 改期 | `reschedule <id> [--date D \| --from F --to T \| --clear]` | 三种模式必须且只能给一个。 |
| 关联 | `set-goal <taskID> <goalID>`；`clear-goal <taskID>`；`set-parent <taskID> <parentID>`；`clear-parent <taskID>` | 返回 `TaskRecord`；Core 拒绝自关联、任务循环和多层父子。 |
| 归属 | `set-list <taskID> <listID>`；`set-inbox <taskID>`；`set-week <taskID> <D>`；`clear-week <taskID>`；`set-month <taskID> <YYYY-MM>`；`clear-month <taskID>` | 返回 `TaskRecord`，只改指定归属维度。 |
| 反查与历史 | `list-tasks <listID>`；`subtasks <parentID>`；`actions <goalID>`；`history <taskID>` | 前三个返回含备注的 `[TaskRecord]`，不支持 `--fields`；历史返回 `[TaskEvent]`。 |
| 重排 | `reorder <scope> <orderedIDsCSV>` | `scope` 为 `inbox`、`day:D`、`week:D`、`month:YYYY-MM`、`list:<id>`；空列表传空字符串。输出 `{"count":N,"ok":true}`。 |
| 目录查询 | `collections [--all]` | 返回目录数组，`--all` 含归档。 |
| 目录写入 | `collection-add --kind <folder\|list> --name <名称> [--parent ID]`；`collection-rename <id> --name <名称>` | 返回 `CollectionRecord`。 |
| 目录移动 | `collection-move <id> [--parent ID \| --root]` | 两个 flag 二选一且必须给一个。 |
| 归档 | `collection-archive <id>`；`collection-unarchive <id>` | 返回 `CollectionRecord`。 |
| 复盘 | `review <day\|week\|month> <key>`；`review-set <type> <key> <文本>`；`review-clear <type> <key>` | 返回 `PeriodRecord`；周键自动归一到周一。 |
| 数字 | `numbers <week\|month> <key>`；`number-set <type> <key> <字段名> <数值>`；`number-clear <type> <key> <字段名>` | 返回 `PeriodNumbers`。非数值及 NaN/∞ 为 `invalid_number`；`day` 一律 `invalid_period`。 |
| 批量 | `batch (--file <路径> \| --stdin)` | 输入 `BatchRequest`，输出 `BatchResult`；两个输入 flag 必须二选一。 |
| 保护 | `backup --to <绝对目录>`；`restore --from <绝对文件>` | 分别返回 `BackupInfo`、`RestoreResult`。 |
| 帮助与版本 | 无参数、`help`、`--help`、`-h`；`version`、`--version` | 不打开数据库；版本为 `0.1.0`。 |

`--fields` 只支持 `day/week/month/range/overdue`，白名单恰为 16 个 token：

`id,title,status,isOverdue,scheduledStart,scheduledEnd,weekKey,monthKey,listID,weekGoalID,parentTaskID,createdAt,completedAt,cancelledAt,position,revision`

未知 token、`notes`、`reviewText`、空段和重复 token 都报 `usage`。`range/overdue` 的每个数组元素键集合与请求集合精确相等。最小外发优先使用这些投影；`list/inbox/task/list-tasks/subtasks/actions` 会返回备注，复盘和数字必须显式读取。

### 批量确认与结果

`BatchRequest` 含 `mode`、`dryRun` 和 1–500 个操作。`mode` 省略才默认 `atomic`，`dryRun` 省略才默认 `false`，显式 `null` 属于结构错误。操作支持 `reschedule/complete/reopen/cancel/setGoal/setList`。`applyBatch` / `BatchOperation` 刻意**不包含 `delete`**：永久删除不走批量提议确认结构，只通过单事务 Core `deleteTasks(ids:)` 或 CLI `lovelife [--json] delete <id> [<id>...]` 执行。`reschedule.start`、`setGoal.goalID`、`setList.listID` 的键必须出现，显式 `null` 分别表示清排期、解除目标、移回收集箱；漏键为 `invalid_batch`。

- 结构错误、未知操作、空数组或超过 500 项：exit 2 `invalid_batch`，stdout 为空，零写入。
- 请求被接受后，即使含 `failed` 或 `notExecuted` 项也 exit 0；调用方必须检查 `committed`、`dryRun` 和 `results[].status`，不能只看进程退出码。
- `atomic` 非 dry-run 全部成功才 `committed=true`；任一项失败则整批回滚。`bestEffort` 各项独立提交，成功项 `applied`，失败项 `failed`。dry-run 始终 `committed=false`，成功模拟项为 `planned`。
- 版本冲突项带 `code=conflict`、期望/当前版本说明及当前 `revision`。原子批回滚后应以重读结果为准。exit 3/4 的存储或保护故障不作为普通单项失败吞掉。

### 错误码与退出码

| 退出码 | `error` | 含义 |
| --- | --- | --- |
| 0 | 无 | 成功，或批量请求已被接受并处理；批量仍须看逐项结果。 |
| 1 | `output_error` | 输出编码失败。 |
| 2 | `usage` | 命令、flag、位置参数或字段投影用法错误。 |
| 2 | `invalid_title` | 标题为空、含换行/NUL 或超长。 |
| 2 | `invalid_directory` | 数据、备份或恢复路径不是合法绝对路径。 |
| 2 | `invalid_date` | 日期格式、真实公历日或范围顺序无效。 |
| 2 | `invalid_notes` | 备注或复盘含 NUL 或超长。 |
| 2 | `invalid_name` | 目录/清单名称无效。 |
| 2 | `invalid_field` | 数字字段名无效。 |
| 2 | `invalid_number` | 数字无法解析或不是有限值。 |
| 2 | `invalid_period` | 周期类型或键无效，包括对日记录读写数字。 |
| 2 | `not_found` | 指定任务、目录或关联对象不存在（含删除目标不存在、重复删除已删任务、批量删除中任一目标 ID 缺失导致整批回滚零删除，或对已删 ID 查历史/关联）。 |
| 2 | `task_cycle` | 父子任务自指、成环或超过一层。 |
| 2 | `collection_cycle` | 目录移入自身或后代。 |
| 2 | `invalid_relation` | 目录或任务关联组合无效。 |
| 2 | `invalid_list` | 目标不是允许写入的未归档清单。 |
| 2 | `conflict` | 单条重排集合不匹配等状态冲突。 |
| 2 | `invalid_batch` | 批量请求结构无效。 |
| 3 | `storage_unavailable` | 权限、空间、锁超时或备份/恢复 I/O 故障。 |
| 4 | `incompatible_database` | 正式库非 LVLF 或版本不受支持。 |
| 4 | `invalid_backup` | 备份为空、损坏、结构/版本不合法或带非空 WAL 伴随文件。 |

上表包含全部 18 个 `PlannerError` 映射，另列 CLI 自身的 `usage` 与 `output_error`。写入没有去重语义；遇到结果不明的故障先重读核对，不盲目重试。调用外部 Agent 时使用参数数组传标题等用户文本，例如 `["--json","add","--",title]`，避免拼接 shell。

设计与执行依据：`docs/superpowers/specs/2026-12-27-lovelife-requirements-design.md`、`docs/superpowers/specs/2026-12-27-lovelife-v0.1-technical-design.md`、`docs/superpowers/plans/2026-12-27-lovelife-v0.1-development-plan.md`。
