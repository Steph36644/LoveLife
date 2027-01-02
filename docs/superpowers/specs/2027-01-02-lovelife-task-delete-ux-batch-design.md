# LoveLife 任务删除修复、右键删除与多选批量删除设计（LL #23）

> - 日期：2027-01-02
> - 关联工单：GitHub Issue #23（`LL #23｜任务删除修复、右键删除与多选批量删除`）
> - 前置依赖：#20 任务删除（设计 `docs/superpowers/specs/2027-01-01-lovelife-task-delete-design.md`，已在基线实现并合并）
> - 实施计划：`docs/superpowers/plans/2027-01-02-lovelife-task-delete-ux-batch-plan.md`
> - 分支与工作区：分支 `Steph36644/ll-23-task-delete-batch`，基线提交 `fa1d66edbeec4505d4f04fad32c8744db234a92a`（第一阶段设计文档在本分支本地提交；第二阶段在同一 Worktree、同一分支继续）
> - 状态：**基线设计定稿候选，待协调者 Siri 独立审阅定稿**；审阅通过前禁止修改任何生产源码与测试断言
> - 基线来源说明：按主公启动指示，Issue #23 文末讨论题直接采用工单推荐默认方案作为设计基线写入本文（每个决策均写明选定方案、备选方案与取舍理由），经协调者审阅定稿后实施。
> - 本阶段 Worker 实际模型配置：`kimi-code/k3.2-flash`（Kimi K3.2 Flash；`~/.kimi-code/config.toml` 的 `default_model` 同为 `"kimi-code/k3.2-flash"`，Orca 派发配置亦为 `Configured model=kimi-code/k3.2-flash`）

## 1. 背景、目标与非目标

### 1.1 背景与问题

#20 交付了 Core 单条物理删除 `PlannerService.deleteTask(id:)` 与 `Store+Deletion` SQL helper、CLI `lovelife [--json] delete <id>`（返回删除前 `TaskRecord` 快照）、桌面详情底部「删除任务」区的单条删除入口与确认弹窗，并保证解除他人 `week_goal_id`/`parent_task_id` 时 `revision +1` 与事件写入、`schemaVersion`/`user_version` 保持 2、不动 `applyBatch`。

主公实际使用后反馈「删除任务… 点不动」，同时需要右键删除与多选批量删除。代码走查确认 #20 的结构性缺口：

1. `TaskDetailView.swift:36-53` 根容器是 `ScrollView + VStack(spacing: 18)`，`deleteSection` 放在 `historySection` 之后的最底部（`TaskDetailView.swift:300-311`）。
2. `TaskDetailView.swift:75-87` 在详情内部挂 `.confirmationDialog`，确认按钮闭包含 `guard !store.isBusy, !isReadOnly else { return }`（第 81 行）静默早退；基线 `PlannerStore` 删除包装方法（基线 `PlannerStore.swift:328-331`）失败路径只 `setError` 不 `refresh`（`PlannerStore.swift:328-331`）。
3. `TaskRowView.swift:140-161` 的 `.contextMenu` 无删除项；`PlannerStore` 只有 `selectedTaskID: Int64?` 单选；Core/CLI 均只支持单条删除。
4. `TaskRowView.swift:78-81` 标题 `Text` 带 `.textSelection(.enabled)`，行外层同时挂 `.focusable()` 与 `.onTapGesture`（123-126 行）；`PlannerStore.selectTask`（246-276 行）在 `makeDetail` 完成前不清 `selectedTaskDetail`、不改 `selectedTaskID`、不置加载态。

### 1.2 目标

- 用隔离临时库与虚构数据在 macOS 27.3 实机定位「删除任务… 点不动 / 点了删不掉」的确切原因，逐条给出成立/排除证据。
- 桌面在收集箱、清单、日计划、周计划、月计划的任务行提供清晰的右键「删除任务…」，支持 Shift 范围连选、⌘ 跳选、`⌘A` 当前列表全选与多选摘要面板，统一一次确认后批量删除。
- 修复详情删除入口的容器点击失效、深埋位置、静默吞点击、只读无就近原因、旧详情驻留删错任务与弹窗跨目标切换问题。
- 桌面所有永久删除在执行前自动做本机安全备份并限制保留份数，备份失败中止删除（fail closed），备份文件可直接被现有「从备份恢复…」读取。
- Core 提供单事务严格原子批量删除与乐观并发兼容的解除引用规则，CLI 提供向后兼容的多 ID `delete <id> [<id>...]`。

### 1.3 非目标与硬边界

- 不修改版本号：`LoveLifeCLI.swift` 的 `version = "0.1.0"`、`Scripts/build-app.sh` 的 `CFBundleShortVersionString = 0.1.0` 与 `CFBundleVersion = 1` 保持不变（版本命名属 #24）；`70-release-consistency.sh` 零改动通过。
- 不改 `Package.swift`、不加第三方依赖、不新建桌面测试 target、不改 `Migrations.swift`（`schemaVersion`/`user_version` 仍为 2、5 张表）、不新增 `PlannerError` case（保持 18 个）。
- 不扩展 `BatchOperation` 与 `applyBatch`；不实现多级任务树、重复任务等 roadmap 非本期范围。
- 本工单多选聚焦**删除**：多选（`selectedIDs.count > 1`）时不做批量勾选改状态、批量改期、批量移动、批量重排（对应控件禁用并写明原因），避免越界改乱顺序。
- Worker 代码与测试绝不包含按标题（如 `task N`）自动清理的逻辑，绝不打开、写入或删除日常库（`~/Library/Application Support/LoveLife/LoveLife.sqlite`）；存量测试残留清理只是合并安装后的运营收尾（见 §11）。
- 不合并 PR、不开启自动合并、不提前关 Issue、不删除分支或清理 Worktree/Stash。

## 2. 已知 #23 讨论题基线决策表

下表逐条回答 Issue #23 文末 8 个待讨论问题。答案均为按主公启动指示采用的推荐默认方案基线，待协调者审阅定稿后作为实施契约。

| # | 讨论题 | 选定基线答案 | 备选与取舍理由 |
| --- | --- | --- | --- |
| 1 | Q1 根因现场是否已复现清楚、主公「点不动」到底是什么原因 | 已用隔离临时库 + 虚构任务在 macOS 27.3（26C62）实机复现。主因是 Inspector 内 `ScrollView`（`HostingScrollView`）的 `PlatformGroupContainer` 重写了 `hitTest:`，真实鼠标点击落到容器自身而不分发给详情按钮（`AXPress` 绕过 `hitTest` 所以 #20 验收全绿但真人点不动）；叠加弹窗内 `guard !store.isBusy, !isReadOnly else { return }` 静默吞点击、删除入口在长滚动最底部（`y=1343`）、标题 `.textSelection` 吞行点击、详情异步切换驻留旧任务与弹窗跨目标切换删错 ID。 | 备选「只把按钮 `.disabled` 补全」被实机证据否定：按钮 `enabled=true` 时真实点击仍 0 响应，必须换详情根容器并修 `hitTest` 链路。 |
| 2 | Q2 多选支持哪些组合键 | 普通单击单选；`Shift + 点击` 按当前列表 `orderedIDs` 从锚点连续范围选择（正反向、跨滚动、锚点不动）；`⌘ + 点击` 切换单项选中/取消；`⌘A` 全选当前列表可见任务（仅当前列表 `orderedIDs`，绝不跨全库，输入框聚焦时不劫持文本全选）；`Shift + ⌘` 同按时 **Shift 优先**（按范围选择处理）。多选 >1 时按 `Esc` 清空多选。 | 备选 `⌘` 优先于 `Shift` 或支持「Shift 追加到现有选中集」（macOS 部分应用风格）：选定闭区间替换 + 锚点固定是 Finder/邮件标准直觉，规则最简单可单测。 |
| 3 | Q3 多选时详情面板显示什么 | 选中 >1 项时 Inspector 显示 `TaskSelectionSummaryView`（`已选中 N 项任务` 摘要，数量 N 取 `store.batchDeleteTargetIDs.count`、前 10 项标题预览与批量操作区 `删除 N 个任务…`/`取消多选`，不显示单任务可编辑表单）。`taskSelection` 只表示当前主列表行选中集合：普通单击任务行或右键「查看详情」令 `taskSelection = [该项 ID]` 并显示 `TaskDetailView`；从详情内关联行动/子任务按钮或周/月展开关联行动按钮跳转时调 `openRelatedTaskDetail(id:)`，`taskSelection.reset()`（允许 0 行高亮）并显示关联任务详情，后续 `⌘R`/激活刷新不清除该详情。 | 备选「多选时仍显示第一个选中任务详情并在顶部加批量按钮」：容易把「显示的是 A」误当「只删 A」或在多选下误改 A 的字段，故不采用。 |
| 4 | Q4 详情里删除按钮放在哪里 | 从长滚动最底部的独立 `deleteSection` 移入「状态与时间」（`statusSection`）区内的独立 `Divider()` 分隔行（「永久删除」小标题 + 红色 `删除任务…`），与上方 `完成`/`取消任务` 明确分组，保留一次二次确认；同时在所有任务行 `.contextMenu` 增加分组分隔的 `删除任务…`。 | 备选「固定在详情底部工具栏悬浮条」：需改动 `inspector` 外层布局且遮挡卡片内容；移入首屏「状态与时间」区在 `1120×700` 窗口实测首屏可达（原 `取消任务` 在 `y=467`，删除行位于其下约 60–100pt 内，远小于一屏）。 |
| 5 | Q5 删除前是否自动备份、保留多少份 | 桌面**所有永久删除（单条与批量统一）**在执行前自动做本地一致性备份，目录默认 `<数据目录>/Backups/AutoDelete/`（默认即 `~/Library/Application Support/LoveLife/Backups/AutoDelete/`），文件名前缀 `LoveLife-AutoDelete-`，目录 `0700`、文件 `0600`，保留最近 **20** 份（仅清理该完整前缀的普通文件，绝不清理 `LoveLife-` 手动备份或其他目录文件）；备份失败 fail closed 中止本次删除并显示明确错误，不提供默认开启的「仍要强行删除」。 | 备选「仅批量 >1 自动备份」：单条永久删除同样不可恢复且更易手滑，统一备份规则更少分叉；备份目录独立子目录避免与用户手动备份混放。 |
| 6 | Q6 已归档清单里的任务能否删除 | 延续 v0.1 / #20 的**视图级 `isReadOnly` 口径**：当前侧栏选中的是已归档清单（`.list(id)` 且 `collection.archived == true`）时，该视图内行右键与详情（含多选摘要）删除一律禁用并给出就近原因文案；若归档清单所属任务出现在非只读视图（如收集箱、日/周/月计划）中，则按该非只读视图规则允许删除。 | 备选「只要任务属于已归档清单，在任何视图都禁止删除」：与 #20 §6.4 已验收口径不一致，会增加跨视图不一致；故延续视图级口径。 |
| 7 | Q7 CLI 多 ID 怎么暴露，是否进 `applyBatch` | 支持 `lovelife [--json] delete <id> [<id>...]`：1 个位置参数保持原 `deleteTask(id:)` 与单对象 JSON/单行文本逐字兼容；≥2 个位置参数走 `deleteTasks(ids:)` 单事务严格原子删除，JSON 返回 `[TaskRecord]` 数组（按输入去重后首次出现顺序），文本逐行 `已删除 #<id> <标题>`。**不改** `applyBatch` 与 `BatchOperation`。 | 备选「把 `delete` 塞进 `BatchOperation`」：改变 `Models.swift` 解码白名单、dryRun/expectedRevision 语义与外部批量文件契约，风险大；独立子命令参数数组更安全直接。 |
| 8 | Q8 日常库里约 200 条测试残留（如 `task N`）谁清、怎么清 | Worker 代码与测试**绝不**写死清理 `task N` 或触碰日常库。合并并安装后由 Siri 走运营收尾流程：先手动备份日常库 → 查询并人工核对拟删 ID 白名单（保留所有非测试的真实任务，逐条展示标题/ID/创建时间供核对）→ 向主公展示拟删清单获得明确确认 → 用 `lovelife --json delete <显式ID...>` 严格原子删除（缺失即整批回滚）→ 核对 `status`/`list` 与备份可恢复。 | 备选「在代码里按标题 `task ` 前缀自动清理」：极易误删真实同名任务且违反数据安全边界，明确禁止。 |


## 3. 「删除任务… 点不动 / 点了删不掉」根因实机复现

### 3.1 复现环境、方法与证据位置

- 机器与系统：macOS **27.3**（Build **26C62**，arm64），逻辑屏幕 `1440×932`；当前会话具备辅助功能（`AXIsProcessTrusted = true`）与屏幕录制权限。
- 被测应用：本工作区基线源码执行 `Scripts/build-app.sh` 打包出的 `.build/LoveLife.app`（`CFBundleShortVersionString = 0.1.0`、`CFBundleVersion = 1`，ad-hoc 签名无 hardened runtime）。
- 数据隔离：每次测试传入独立临时 `LOVELIFE_DATA_DIR`（`/tmp/ll23-doc-repro/data…`）并用 CLI 写入虚构中文任务与关联；全程未写入默认日常库（实测日常库 mtime 保持 `Jan 1 23:49:22 2027` 不变），未 kill 或激活用户正在运行的正式 App（`/Applications/LoveLife.app`，PID `41005` 全程保持运行）。
- 输入与观测方法：
  - **真实鼠标/键盘事件**：`CGEvent` 投递到 `.cghidEventTap`（`leftMouseDown`/`leftMouseUp`/滚轮/`flagsChanged`），原生 `System Events` 发送 Esc、`⌘R` 与键盘输入；每次受保护点击前校验窗口在最前（顶层 PID 匹配）且不越出目标窗口。
  - **对照输入**：AX 接口 `AXPress`、设置滚动条 `AXValue`、读取 AX 树角色/`AXEnabled`/`AXPosition`/`AXSize`/`AXValue`；读取数据库与 `lovelife --json` 跨进程核对结果。
  - **只读探针**：运行时 `NSWindow.sendEvent` 观测（只记日志后调用原实现）、`hitTest:` 调用链追踪与 `PlatformGroupContainer` 方法重写检测（`class_getMethodImplementation` 对比 `NSView` 的 `hitTest:`）。
  - **因果 A/B 验证**：仅在内存中对**隔离测试实例**的方法实现做临时替换（不修改磁盘二进制与仓库任何文件），比较换入 `NSView` 默认 `hitTest:` 前后的真实鼠标点击结果，再恢复原始实现复测。
- 证据截图与日志：全部存于仓库外 **`/tmp/ll23-doc-repro/evidence/`**（不入 Git），小样源码与中间日志在 `/tmp/ll23-scratch/`。

### 3.2 假设逐条验证总表

| 线索 / 假设 | 结论 | 关键实测证据（隔离库虚构数据） | 证据截图（均在 `/tmp/ll23-doc-repro/evidence/`） |
| --- | --- | --- | --- |
| **H0 核心新根因**：Inspector 内 `ScrollView` 的 `PlatformGroupContainer` 拦截真实鼠标 `hitTest`，详情按钮真实点击收不到事件 | **成立（决定性主因）** | 干净收集箱非只读态、按钮 AX `enabled=true` 且在视口内、窗口 `isKeyWindow=1`、`modalWindow=nil` 下，对「删除任务…」低速真实点击测 `x=907, y=556..748` 25 点（含 AX 中心 `(907,670)`）弹窗打开 **0 次**；更大范围受保护扫描 **4745 点**弹窗打开 **0 次**；「完成」周边 **493 点**点击状态变化 **0 次**；「关闭详情」AX 中心与下方位置均关不掉 Inspector；`任务标题` 输入框 AX 中心点击不聚焦。同实例同刻阳性对照全成功：主列表「标记为已完成」真实点击 `(355,311)` 使任务 #1 `open→completed`、`revision 1→2`；行 `#id` 文字点击 **6/6** 选中；侧栏、日期「今天/明天」、工具栏按钮点击均正常 | `00-inbox-initial.png`、`03-original-hitTest-button-visible-but-real-click-no-dialog.png` |
| H0-A/B 因果证明 | **成立（双向可逆）** | 仅在测试进程内存把 `PlatformGroupContainer` 的 `hitTest:` 换为 `NSView` 默认实现（坐标、按钮代码、窗口全部不变）：真实点击 `(907,723)` 与 `(907,717)` **立即弹出确认框**，点击 `(1020,268)` **立即聚焦** `任务标题` 输入框；恢复原始 `hitTest:` 后，同样 `(907,723)` 与 `(907,670)` 真实点击**再次全部不弹窗** | `01-A-B-swapped-hitTest-real-click-opens-dialog-y723.png`、`02-A-B-swapped-hitTest-real-click-opens-dialog-y717.png`、`03-original-hitTest-button-visible-but-real-click-no-dialog.png` |
| 线索 A1：弹窗内「永久删除」按钮本身鼠标点不动 | **排除**（非 busy/非只读时按钮可点） | `AXPress` 打开弹窗后，`永久删除` 按钮 `enabled=true`（实测 AX 矩形 `(643,442,112x30)`，`取消` `(525,442,112x30)`）：真实鼠标点击「取消」弹窗关闭且任务 #5 保留；再次打开弹窗真实点击「永久删除」任务 #5 被删，CLI `task 5` exit 2 `not_found` | `04-dialog-opened-via-AXPress-baseline.png`、`05-dialog-real-confirm-works-when-not-busy.png` |
| 线索 A2：确认闭包 `guard !store.isBusy` 静默吞点击、关窗无反馈 | **成立** | 弹窗开着时用外部 `sqlite3` 进程 `BEGIN IMMEDIATE` 持写锁 5s 触发一次写 `runMutation` 阻塞，`store.isBusy` 在 **90ms** 内变 true：`删除任务…` 入口 `AXEnabled` 变 false，而弹窗内 `永久删除` 仍 `enabled=true`。此时真实点击 `永久删除`：**弹窗立即关闭、任务 #6 未删（`status=open`）、当前无可见错误文本** | `06-A2-isBusy-guard-silent-swallow-no-error.png` |
| 线索 A3：`guard !isReadOnly` 在弹窗开着时 `isReadOnly` 翻转导致静默吞点击 | **成立**（纯真人键盘+鼠标闭环） | 在未归档清单 `L3` 选中任务 #37 打开删除弹窗 → 外部 CLI `collection-archive` 归档 `L3` → 弹窗开着时原生键盘按 **`⌘R`** 刷新仍生效 → 详情 `删除任务…` `AXEnabled` 变 false（`isReadOnly` 已翻为 true）而弹窗仍开 → 真实点击 `永久删除`：**弹窗关闭、任务 #37 仍在库（`open`）、无任何错误提示** | `07-A3-isReadOnly-flip-via-cmdR-guard-silent-swallow.png` |
| 线索 A4 补充：确认失败路径不刷新列表导致已删残留与误导 | **成立（代码审查 + 实机）** | 弹窗开着时用外部 CLI `delete 12` 先删掉目标任务 → 弹窗仍开且 `永久删除` `enabled=true` → 真实点击确认：`service.deleteTask` 抛 `notFound` → `PlannerStore` catch `setError` 返回 false，弹窗关闭，主区顶部出现红色横幅「找不到指定的任务、目录或关联对象。」，但**失败分支不调用 `refresh()`**，列表里 `虚构收集箱 12 #12` 仍高亮残留，侧栏/列表计数仍显示旧值 `32`（另核实 `refresh()` 成功末尾会置 `errorMessage = nil`，见 `PlannerStore.swift:226`，故失败恢复必须先 `refresh()` 再 `setError`） | `08-A4-notfound-error-banner-stale-row-not-removed.png` |
| 线索 B：入口埋长滚动最底、禁用无就近说明 | **成立** | `1120×700` 窗口下 Inspector 可见滚动区 AX `(840,112,360x648)`（底边 760）：`取消任务` AX `y=467` 首屏可见，`删除任务…` 初始 AX `y=1343`（在可视底边下方 583pt，滚入视口需约 683pt）。最小高度 `920×560` 下窗口底边屏幕 `y=620`，`删除任务…` 初始 `y=1343`（在窗口底边下方 723pt，超出一屏以上）。已归档只读视图中按钮 `enabled=false`，按钮附近只有「永久删除不可恢复；只想停止做这件事时请用上方「取消任务」。」，**没有「已归档只读不能删除」的就近原因说明**（归档只读横幅在远处主区顶部） | `13-B-minheight-560-delete-below-fold.png`、`14-B-archived-readonly-delete-disabled-no-nearby-reason.png` |
| 线索 C1：标题 `.textSelection(.enabled)` 抢占行点击导致选不中 | **成立，且不是「偶发」而是标题中心必现** | 主列表行标题 AX 位置与像素位置一致（例：`虚构收集箱 02` AX `y=341`、像素文字 `screenY 343.0..355.5`，差约 2pt 正常行内边距，排除坐标错位）。干净状态下点击标题文字中心：第一批 **6/6**、第二批 **6/6**、干净第三轮 **3/3**，合计 **15/15 次全部未触发选中**，Inspector 一直停留在先前旧任务；同批点击 `#id` 文字与行空白 **15/15 全部正确选中**。原因：`.textSelection(.enabled)` 在文本区域拦截了鼠标 down/drag 手势，外层 `onTapGesture` 收不到 | `09-C1-title-clicks-did-not-select-stayed-old-detail.png` |
| 线索 C2：详情异步切换期间旧任务驻留且删除可用，导致删错任务 | **成立（两种删错方向均实机复现）** | `selectTask`（`PlannerStore.swift:246-276`）先 `await saveDirtyReviewIfNeeded()`（第 258 行，在 `detailGeneration += 1` 之前），再 `await makeDetail(id:)`（4 次独立查询），期间不清旧详情、不设加载态；`writeReview` 只置 `isSavingReview` 不置 `isBusy`，所以「删除任务…」保持可点。见 §3.4 两个方向实测 | `10-C2-during-blocked-review-save-stale-detail-A-enabled.png` 至 `12-C2b-confirm-deleted-D-instead-of-C.png` |
| 线索 D：`.confirmationDialog` 挂在 Inspector `ScrollView` 根上导致弹窗本体不弹、或弹窗按钮鼠标点不动、或 Esc 连带关 Inspector | **弹窗不弹 / 弹窗按钮点不动 / Esc 关 Inspector 均排除；弹窗无目标标识且目标 ID 动态读取的缺陷成立（并入 C2）** | 只要 `showingDeleteConfirmation` 为 true（`AXPress` 下 100%），弹窗稳定呈现为居中 `AXSheet`（窗口约 `410x305`，内部 sheet 约 `260x155`），不在 Inspector 局部但稳定可见，两个按钮 `enabled=true`，真实鼠标点取消/确认均有效且模态正常（弹窗开着点主列表行不改变选中）。弹窗开着按原生 **Esc**：只关闭弹窗，Inspector 保持打开（`任务 #2` 仍在、工具栏仍显示「隐藏详情」）。弹窗看不到的根因是**入口按钮在 Inspector `ScrollView` 里真实点击根本没触发**（H0） | `04-dialog-opened-via-AXPress-baseline.png` |
| 右键现状与周/月 `DisclosureGroup` 行为 | 右键无删除项属实；「`DisclosureGroup` 吞行点击/右键」**排除** | 收集箱现有右键项实测：`查看详情`、`安排到日期…`、`移动到清单…`、`选择周目标…`、分隔线、`取消任务`、`上移`（首行禁用）、`下移`，**无删除项**。周计划 `DisclosureGroup` 行点击 `#id` 正常选中任务 #32 且不展开折叠（关联日行动保持隐藏），点击标题仍被 `.textSelection` 吞；行右键菜单正常弹出（含 `移出本周清单`，无删除项）。展开的关联日行动行是独立 `.plain` `Button`（`PeriodPlanView.swift:130-145`），不是 `TaskRowView` | `15-RC-inbox-context-menu-no-delete.png`、`16-RC-week-row-context-menu-no-delete.png`、`17-Week-row-hashid-click-selected-without-toggling-disclosure.png` |

### 3.3 核心新根因（H0）机制详解：为什么 `AXPress` 全绿而真人「点不动」

1. **事件分发断点**：合成与真实鼠标点击均正确进入了 `NSWindow.sendEvent`（只读 spy 日志确认 `locationInWindow` 换算正确，例如屏幕 `(907,723)` 对应窗口内 `(827,37)`，`key=1`、`modal=0`、`clickCount=1`，输出见 `ab-transcript.txt`）。随后 `hitTest:` 链进入 SwiftUI 的 `HostingScrollView.PlatformGroupContainer`：runtime 方法列表核实该类**重写了 `hitTest:`**（`hitTestOverridden=1`）；对窗口根视图直接发纯坐标 `hitTest` 消息（只传 `CGPoint`，不创建或投递任何 `CGEvent`）得到的返回对象是 `PlatformGroupContainer`，而不是按钮 `SwiftUIAppKitButton`。按钮的真实 `NSView` frame 换算屏幕位置在 `btngeom.txt` 中为 `baseHitScreenBBox=(861,707,90,30)`（中心约 `(906,722)`/`(907,723)`）。随后合成点击的 `mouseDown:` 从 `PlatformGroupContainer` 沿响应链一路 `super` 上传到 `AppKitWindow`，按钮 action 不触发（响应链调用见 `ab-transcript.txt` 的 `[RESPONDER-CHAIN-MOUSEDOWN]` 段）。
2. **AX 坐标与真实 NSView 命中位置偏离**：同一「删除任务…」按钮，AX 报告中心约 `y=670`（矩形 `(868,660,78x20)`），而替换 `hitTest` 后真实命中弹窗的 `NSView` 位置在 `y=717..723`（相差约 53pt）。这说明 `.inspector` 内 `ScrollView` 内容坐标到 AX 报告位置之间还存在一层偏移，进一步让按 AX 坐标点击无法落到按钮真实位置。
3. **`AXPress` 掩盖缺陷**：`AXPress` 直接调用控件的 accessibility press action 闭包，**完全绕过 `NSWindow` 鼠标分发、`hitTest` 与 `mouseDown` 响应链**。这也是 H0 改动测试的 PlatformGroupContainer 内存替换后，按 AX 中心 `(907,670)` 点击仍不弹、而按真实 `NSView` 位置 `(907,723)`/`(907,717)` 点击立即弹的原因。#20 设计文档「实现与偏差记录」自述桌面删除验收经 `AXPress` 驱动（坐标点击行文本未触发 `onTapGesture` 时改用工具栏 `显示详情` 的 `AXPress`），因此 #20 单元测试与脚本全绿、AX 验收也通过，但真人用鼠标点击详情按钮必然「点不动」。
4. **小样容器修复方案对比（macOS 27.3 实机，`.inspector` 内各模式逐一真实鼠标点击 AX 中心测试）**：

| 小样模式 | 根容器与样式 | 真实鼠标点击 AX 中心结果 |
| --- | --- | --- |
| 0（基线复刻） | `ScrollView` + `VStack` | 顶部/底部按钮计数均 **0**（复现 H0） |
| 1 | 原生 `List` | 按钮计数 **立即 +1** |
| 2 | `Form` `.formStyle(.grouped)` | 按钮计数 **立即 +1** |
| 3 | `ScrollView` + `.ignoresSafeArea` | 不理想（顶部按钮跑到工具栏区域 `y=56` 下），排除 |
| 4 / 5 | `ScrollView` + `.plain` 按钮 / 直接按钮或带弹窗 `ScrollView` | 按钮计数均 **0**（只改按钮样式无效，根因在容器） |
| **6（选定）** | **`List` `.listStyle(.plain)` + 隐藏分隔线/透明行背景承载圆角卡片 VStack（含 `TextField`、按钮）** | **全链路一次通过**：点输入框 AX 中心立即聚焦；点「删除任务…」按钮 AX 中心立即弹出确认框；点「取消」关闭且计数不变（0）；再点开弹窗点「永久删除」计数 `0→1` 且弹窗关闭 |
| 7（备选） | `Form` `.formStyle(.grouped)` 卡片 | 同样全链路通过；`List` 对卡片内边距/背景定制更直接，故首选 `List` |

- 模式 6 实测截图：`20-fix-scratch-list-plain-root-dialog-real-click.png`（小样视觉干净，卡片圆角与间距可保持）。
- 窗口根确认弹窗小样（`RootDlg`，弹窗挂 `NavigationSplitView` 根、目标快照存在 Store 状态数组里，Inspector 开关两种状态均测）：弹窗稳定弹出、message 正确显示数量与锁定 ID，真实点击「取消」与「永久删除」得到 `已删日志: 7,7,8,9`（精确对应单删取消 0 条 + 单删确认 `[7]` + 批删确认 `[7,8,9]`），见 `21-fix-scratch-window-root-dialog-snapshot-locked.png`。

### 3.4 线索 C2 两种删错方向实测记录与根因 → 修复映射

**C2 方向一（外部写锁阻塞复盘自动保存 → 点了 B 最终删掉旧详情 A）**：在日计划写复盘 `321` 制造未保存草稿，点行 B（id=39）；同时外部持写锁 6s（超过 SQLite `busy_timeout` 3s）。期间详情仍显示 A（header 任务 #38）且「删除任务…」`enabled=true`（截图 `10`）。在旧详情 A 上打开删除弹窗，锁 6s 后释放：复盘保存 3s 超时失败回滚，`selectTask` 在 `PlannerStore.swift:258` `guard await saveDirtyReviewIfNeeded() else { return }` 早退，详情**永久停在 A**。随后点击确认删除，删掉的是 **A（任务 38，CLI `task 38` exit 2 `not_found`）**，B（39）存活。

**C2 方向二（弹窗开着时详情切到另一任务 → 开在 C 的弹窗删掉 D）**：在任务 C（id=40）详情上打开删除弹窗（1.5s 短写锁 < 3s 超时，弹窗打开期间详情因阻塞暂留在 40）；释放锁后复盘 `456` 保存成功、`makeDetail(D)` 完成，**弹窗仍开着**时 Inspector 详情已切到 D（id=41，截图 `11` 可见弹窗开着且列表高亮切到 D）。弹窗标题/正文是固定文案，完全不显示任务 ID 或标题，确认闭包读取的是动态 `detail.task.id`：真实点击 `永久删除` 后**删掉的是后来切到的 D（41 `not_found`），最初打开弹窗的 C（40）仍存活**（截图 `12` 列表里只剩 C）。

| 已确认根因 | 本文设计修复机制（对应章节） |
| --- | --- |
| H0：Inspector `ScrollView` 内按钮对真实鼠标点击不响应 | `TaskDetailView` 与新建 `TaskSelectionSummaryView` 根均改为 `List` `.listStyle(.plain)` 承载卡片行（§5.1、§5.2），经模式 6 小样验证 AX 中心真实点击全链路通过；GUI 验收硬性要求被测入口用真实鼠标事件点击，禁用 `AXPress` 替代（§9.3） |
| 线索 A2/A3：确认闭包静默 `guard` 早退、无反馈关窗 | 按钮闭包同步捕获快照传给 `confirmPendingDelete(items:)`，点击后系统弹窗立即关闭，按钮 `.disabled(store.isBusy)`；函数内所有防御分支（忙碌/变只读/备份失败/删除失败/空目标）都有明确可见错误文案显示在主区常驻横幅（Inspector 详情/摘要删除区就近同步显示 `store.errorMessage`），绝不无反馈早退；删除失败按 `refresh()` 三态返回值（`true`/`false`/`nil`）区分是否提示列表刷新失败，真实刷新失败保留 `isShowingStaleData`（§5.4、§5.5） |
| 线索 A4：失败不刷新、残留已删行与旧计数；`refresh` 清错误顺序 | 删除失败分支先 `await refresh()` 尝试移除外部已删残留行与修剪选中集，再写 `errorMessage` 显示错误（真实刷新失败时直接写 `errorMessage` 保留 `isShowingStaleData`，被取代时不写失败横幅，§5.5）；Core 严格原子保证失败即 0 删除 |
| 线索 B：入口深埋 `y=1343`、只读无就近原因 | 删除入口移入首屏「状态与时间」区 `Divider` 独立行，就近显示三态原因文案（含只读原因与自动备份说明）（§5.1）；行右键同步提供就近入口（§4.5） |
| 线索 C1：标题 `.textSelection` 吞点击 | 移除标题 `.textSelection(.enabled)`，保留整行 `.contentShape(Rectangle())` 与 `onTapGesture`；高亮改读 `taskSelection.selectedIDs`（§4.4） |
| 线索 C2：加载期旧详情驻留、复盘保存阻塞下删错、弹窗跨目标改 ID | `selectTask` 在 `await` 之前立即置 `isLoadingDetail = true` 并清空 `selectedTaskDetail`、设定 `selectedTaskID`（§5.5）；Inspector 仅在详情 ID 与 `selectedTaskID` 匹配且非多选/非加载时渲染 `TaskDetailView`（§5.3）；弹窗改为请求时冻结 `pendingDeleteItems`（含 `id` 与 `title` 快照）并显示任务 ID/数量，确认只读该快照（§5.4、§5.5）；切侧栏取消未确认弹窗 |
| 弹窗挂载与右键/批量/备份需求 | 删除确认统一挂 `PlannerView` 的 `NavigationSplitView` 根（窗口级、非 `ScrollView`、不随 Inspector 开关卸载）；删除前统一自动备份并 fail closed（§6） |

### 3.5 补充核对：排除「合成投递参数假象 / 坐标偏移混淆 / 窗口遮挡与同名窗口干扰」

审阅协调者提醒需区分产品自身 bug 与合成 `CGEvent` 投递假象，并核对 AXPress、键盘、前置/非前置窗口、遮挡/同名窗口与剪贴板。本小节所有引用段落名均对应仓库外 `/tmp/ll23-doc-repro/evidence/ab-transcript.txt` 中的**非空原样摘录段**（该文件从会话 `wire.jsonl` 的真实 `tool.result.output` 原样提取，11 个标签段正文均非空，标签后括号注明对应会话记录行号但不作为定位依据）。

**核心 H0 主落盘证据（§3.5 因果论证只依赖这些非空落盘材料）**：`ab-transcript.txt` 的 `[TAP-SESSION-AND-AXFOCUSED]`、`[CLEAN-25-POINT-LINE-SCAN]`、`[AB-HITTEST-SWAP-AND-RESTORE]`、`[NSBUTTON-REAL-GEOM-CLICK]`，加上未改动的 `btngeom.txt`、`swapprobe.log` 与证据截图 01–03（截图在 `/tmp/ll23-doc-repro/evidence/`）。下文其他非空段只作参数对照补充。

#### A. 先区分两件独立事实：「AX 坐标偏移」与「真实几何位置上的 `hitTest` 拦截」

- **事实 1（AX 报告 frame 与真实 NSView 几何不一致）**：同一「删除任务…」按钮，AX 报告 `rect=(868,660,78x20)`（中心 `(907,670)`）；读取按钮底层 `NSView` 的 `frame` 并沿视图层级换算到屏幕（未改动的 `btngeom.txt`：`frameInPGC` 约 `{{21,1434},{92,32}}` 对应记录、`baseHitScreenBBox=(861,707,90,30)`、`baseHitCenter=(906.0,722.0)`、`directCenterScr=(907.0,723.0)`），尺寸约 `90×30`、中心在 `y≈722–723`，比 AX 中心低约 52–53pt。`[AB-HITTEST-SWAP-AND-RESTORE]` 段中 `SWAPPED AX_center click=(907,670)` 结果也是 `dialogOpen=False`：**即使临时换成 `NSView` 默认 `hitTest`，按 AX 中心 `(907,670)` 点击也不弹窗**，说明按 AX 中心点击不中包含 AX 几何偏移成分。
- **事实 2（在按钮真实几何位置上原实现 `hitTest` 仍不中）**：
  - 干净线扫 `[CLEAN-25-POINT-LINE-SCAN]`（`x=907`，`y` 从 556 到 740 每 8pt 一点，前置窗口且每次点击前 `topLayer0` 为测试 PID）记录 `y=716` 与 `y=724` 等 25 点全部 `dialogOpen=false`。
  - 直接点击真实 AppKit `NSButton` 几何中心：`[NSBUTTON-REAL-GEOM-CLICK]` 段记录递归视图层级找到的真实 `NSButton` 包围盒 `bbox=(864.0, 708.0, 88.0, 28.0)`、`center=(908.0, 722.0)`、`en=1`，随后 `SAFE_POST_OK` 真实鼠标点击该中心输出 `Clicked real NSButton center (908.0,722.0): SAFE_POST_OK (908,722) mods= -> dialog open? False`。这既非 AX 中心也非手算网格猜测点，而是真实按钮视图框中心。
  - 单变量可逆 A/B（`[AB-HITTEST-SWAP-AND-RESTORE]`）：原实现恢复后 ORIG_RESTORED 段中 y+53 (907,723) 点击行 为 `dialogOpen=False`；同实例内存临时把 `PlatformGroupContainer.hitTest:` 换成 `NSView` 默认实现后，同坐标 SWAPPED 段中 y+53 (907,723) 点击行 与 y+47 (907,717) 点击行 立即 `dialogOpen=True`、按钮真实几何位置 `(1020,268)` 点击后焦点变 `AXTextField`；日志记录恢复原始 `hitTest:` 后再点 `(907,723)` 又回到 `dialogOpen=False`。
  - **因果结论**：`PlatformGroupContainer` 重写的 `hitTest:` 独立解释「点中按钮真实几何位置原实现仍不弹、只换 `hitTest` 后同坐标同事件立即弹、恢复又失效」；AX 几何偏移额外解释「按 AX 中心点不中」。另外对根视图直接发纯坐标 `[cv hitTest:locWin]` 调用（`chain_del_AX_center.txt`/`chain_del_plus53.txt` 第 1–2 行直接返回记录，**这两份文件第 3 行起用错误坐标换算手算的 `child d=...` 行不作为命中因果证据**）完全不经过任何 `CGEvent` 投递，返回类型同样是 `PlatformGroupContainer`。

#### B. 合成 `CGEvent` 投递参数变体对照（排除事件源 / eventNumber / clickCount / tap 位置假象）

| 投递变体 | 参数与 spy 观测 | 删除任务按钮结果（落盘段） | 对照结论 |
| --- | --- | --- | --- |
| HID event tap（`.cghidEventTap`） | `.hidSystemState` source 常规合成点击 | `Step1 HID tap click` 后 `永久删除 present=false`（`[TAP-SESSION-AND-AXFOCUSED]`） | 基线投递不弹 |
| Session event tap（`.cgSessionEventTap`） | 同一点位改投 session tap | `Step2 Session tap click` 后 `present=false`（`[TAP-SESSION-AND-AXFOCUSED]`） | 排除 event tap 投递层级差异假象 |
| 显式 `mouseEventClickState = 1` 与非零 `eventNumber` | 写入非零 `eventNumber` 98765 与不写对比 | `Dialog open? 0`（`[EVNUM-98765]`）；另一次 `evNum=12345` 且 DOWN/UP `click=1` 仍 `Dialog open? 0`（`[CLICKSTATE-12345]`） | 排除合成 `evNum=0` 导致过滤假象；早期不设 clickState 时 `mouseUp` 的 clickCount 为 0 会致 tap 手势不识别，故统一设 1 复测 |
| 主列表行 `#5` 的 `clickState=1` 正向对照 | 同坐标 `(471,468)` | `setCS=1` 后输出 `Task header 任务 # after #5 click:` 且含 `val=任务 #5`，UP 事件 `click=1`（`[CLICKSTATE0-VS-1-ON-ROW]`；`setCS=0` 未包含在该段原文内，不作本段断言） | 正面验证 `clickCount=1` 下真实合成点击能驱动行选中 |
| 响应链调用追踪 | 点击 `(907,670)` 后调用 `mouseDown` 方法链日志 | `PlatformGroupContainer` 沿 `DocumentView`/`HostingClipView`/`HostingScrollView` 等容器逐层上传（`[RESPONDER-CHAIN-MOUSEDOWN]`） | 点击进入窗口但沿容器响应链上传，未到删除按钮动作 |
| `AXPress` 同一按钮 | 调无障碍 press 动作 | `Step4 AXPress` 后 `永久删除 present=true`（`[TAP-SESSION-AND-AXFOCUSED]`） | 按钮 action 闭包与业务逻辑正常，断点在鼠标命中/手势分发 |
| 同窗口同时刻阳性对照：主列表圆钮「标记为已完成」 | `clickState=1` 真实点击 `(355,311)`，`topLayer0=75947` | 原文 `DB tasks changed by main circle click: [(1, 'open', 'completed', 1, 2)]`（`[POSITIVE-MAIN-CIRCLE-DB]`） | 同窗口、同事件源、同 `clickCount=1` 下真实合成鼠标点击能触发按钮写库 |

`NSWindow.sendEvent` 只读 spy 也证实鼠标 DOWN/UP 进入了目标窗口 `sendEvent`（`locInWin` 换算正确、`key=1`、`modal=0`、`click=1`）。说明：`EV` 行中的 `hitCV` 快照只是 spy 在 `sendEvent` 入口自算的 `hitTest` 返回值，主列表按钮成功点击时该快照也可能是外层 `PlatformGroupContainer`，因此本文不以 `hitCV` 类名单独当判据，只用按钮动作/DB 结果、单变量 `hitTest` A/B 和纯坐标 `hitTest` 调用作判据。

#### C. 窗口遮挡、同名窗口、窗口状态、剪贴板与 `scan_out.txt` 来源披露

- **存在同名窗口，但已被逐点 PID 守卫严格隔离**：`[COVERING-WINDOWS-STACK]` 段记录屏幕窗口栈中除测试窗口（如 `owner=62661` 的 `title="任务详情"`）外，下方还有用户正式 App PID `41005` 的同名窗口 `title="任务详情" rect=(0,29,1440x851)`（数组按从前到后排列，测试窗口在前），另有其他背景窗口。
- **被计入统计的点击 100% 落在测试窗口最上层**：所有点击工具在创建/投递鼠标前都先查 `CGWindowList` 并要求该点最上层 `layer == 0` 窗口 owner PID 严格等于测试 PID，否则 `exit(3)` 拒绝投递。`[GUARD-ABORT-OUTSIDE-WINDOW]` 段记录一次超出测试窗口底边的坐标 `(1126,877)` 触发 `ABORT_CLICK ... topLayer0=Optional((41005, "爱生活")) code= 3` 且未发出鼠标事件，实证守卫拦截有效；干净线扫 `[CLEAN-25-POINT-LINE-SCAN]` 每次点击前确认 `topLayer0` 为测试 PID，故统计为 0 弹窗的点击没有一次落到下方正式 App 同名窗口上。
- **AX 隔离与窗口状态**：AX 查找一律从 `AXUIElementCreateApplication(测试PID)` 按 PID 隔离；`winstate` 记录测试 App `AXWindows count=1`（单主窗口 `AXMain=1`，干净 A/B 轮 `AXFocused=1`、`Frontmost PID` 为测试 PID、非弹窗测试前 `modalWin=nil`），测试 App 自身无多同名窗口干扰。H0 鼠标对照均在测试 App 已前置下取得；非前置窗口点击留待解锁后 G34 补测。
- **剪贴板核对**：全部复现脚本源码经检索不含 `NSPasteboard`/`pbcopy`/`pbpaste` 或模拟粘贴调用，点击路径不经过剪贴板；只读 `changeCount` 前后不变核对列入解锁后 G34（只读计数不读内容）。
- **`scan_out.txt` 披露**：该文件早期网格扫描原始输出已被后续会话真实线扫输出摘录**替换覆盖**，现文件首行亦注明此来源变更；按钮真实 NSView 几何以未改动的 `btngeom.txt` 及上述非空摘录段佐证。

#### D. 键盘对照的已测事实与未测边界（诚实区分）

- 已证实真实键盘事件能送达本 App：弹窗开着时通过原生 `System Events` 发送 `⌘R` 成功触发刷新（A3 正是靠它翻转 `isReadOnly`，见 §3.2），排除「键盘事件整体进不来」。
- 已测但未形成干净键盘激活证据：`[TAP-SESSION-AND-AXFOCUSED]` 段也记录了尝试对按钮设置 `AXFocused` 后读回焦点状态非按钮的情形（按钮未拿到键盘焦点），随后 Space 不弹窗——焦点不在按钮上，因此该结果不构成按钮键盘不可激活的反证。
- 纯键盘 Tab/Shift-Tab 焦点遍历到「删除任务…」再按 Space/Return，以及非前置窗口点击与剪贴板 `changeCount` 核对，因当前屏幕锁屏未补测，已作为第二阶段解锁后必测项 G33、G34 写入计划（与 H0 结论独立，用于补齐键盘与非前置场景证据）。

## 4. 多选状态与交互设计

### 4.1 多选实现方案对比与选定（含纯状态机放置位置）

- **选定方案 1：保留各列表 `ScrollView + LazyVStack`（周/月保留 `DisclosureGroup` 包裹 `TaskRowView`）+ 在 `PlannerStore` 持有 `taskSelection: TaskSelectionState` 多选状态与锚点，行点击/右键/键盘统一调 `PlannerStore` 方法**。
- 备选方案 2：把所有任务列表改为原生 `List(selection: Set<Int64>)`。
- 取舍理由：方案 1 不需要重写五个列表的行布局、`Divider` 分隔、`TaskScope` 重排参数与 `PeriodPlanView` 的 `DisclosureGroup` 层级；原生 `List` 多选在 macOS 26/27 虽能自动处理部分修饰键，但行内嵌 `Button`（勾选/上移下移）、`DisclosureGroup` 点击和自绘背景与 `List(selection:)` 的焦点/选中色叠加规则差异大，且无法直接把多选状态机抽成不依赖 SwiftUI 的纯函数用 XCTest/Swift Testing 覆盖。方案 1 把范围选择、锚点、修剪等核心规则抽成纯值类型 `TaskSelectionState` 放进 `LoveLifeCore`（仅 `import Foundation`，`public` 供桌面 target `import LoveLifeCore` 使用）：
  - `Package.swift` 禁改且只有 `LoveLifeCoreTests` 测试 target；放进 Core 即可用现有测试 target 直接做 TDD 单元测试，而纯 UI 状态不因此引入任何 SwiftUI/SQLite 依赖，符合 Core `AGENTS.md`「独立于 SwiftUI、只依赖 Foundation 与系统 SQLite3」。SwiftPM 自动收纳 `Sources/LoveLifeCore/` 下新文件，无需改包清单。
  - 权衡代价（需协调者审阅知悉）：`LoveLifeCore` 公共 API 面新增一个桌面交互辅助值类型；它无 SQL/服务耦合，命名明确限定 `TaskSelectionState`。

### 4.2 `TaskSelectionState` 精确契约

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

精确状态转换规则（逐条对应单元测试，不得偏离）：

| 方法 | `selectedIDs` 变化 | `anchorID` 变化 | `id` 不在 `orderedIDs` / 边界规则 |
| --- | --- | --- | --- |
| `selectSingle` | 改为 `[id]` | 改为 `id` | `id ∉ orderedIDs` 时两者均不变 |
| `selectRange` | `anchorID` 有效时改为 `orderedIDs` 闭区间 `[min(i0, i1), max(i0, i1)]` 全部元素集合（替换原集合）；否则退化为 `[id]` | 有效原锚点时**保持不变**；退化单选时改为 `id` | `id ∉ orderedIDs` 时不生效；`anchorID == nil` 或 `anchorID ∉ orderedIDs` 时退化为 `selectSingle` |
| `toggle` | 已含 `id` 则移除，否则加入 | **始终设为 `id`**（即使刚取消选中该行） | `id ∉ orderedIDs` 时两者均不变 |
| `selectAll` | 改为 `Set(orderedIDs)`（仅传入的当前列表，绝不跨全库） | 原 `anchorID` 非 nil 且 `∈ orderedIDs` 则保留，否则改为 `orderedIDs.first`（空列表为 nil） | `orderedIDs` 为空时 `selectedIDs = []`、`anchorID = nil` |
| `prune(keeping:)` | `selectedIDs = selectedIDs.intersection(validIDs)` | 若 `anchorID == nil` 或 `anchorID ∉ validIDs` 改为 `nil`（不改指其他行） | 只移除不存在/失效 ID，绝不自动新增选中项 |
| `reset` | 改为 `[]` | 改为 `nil` | 无条件清空 |

**`selectAllVisibleTasks(orderedIDs:)` 的 `orderedIDs` 指当前列表已加载的全部任务 ID 数组（与行渲染传入 `TaskRowView` 的完整 `orderedIDs` 一致），不是仅屏幕内可见行；所有调用方一律传完整列表数组。**

补充口径：

- `orderedIDs` 始终是**当前列表已加载的完整有序任务 ID 数组**（不是屏幕可见的那几行），所以 `selectRange` 天然支持跨滚动位置的范围选择；周/月计划 `orderedIDs` 为 `periodPlan.items.map(\.id)`（不含展开的关联日行动子行，见 §4.5）。
完整参考实现（已通过 `/tmp` 临时 SwiftPM 包 6 项单元测试实测全绿）：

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

- 手势优先级：**`shift` 优先于 `command`**（`Shift+⌘+点击` 视为范围选择）。`handleRowClick` 严格按 `if shift { range } else if command { toggle } else { single }` 分支。
- `TaskSelectionState` 不读数据库、不持有 `TaskRecord`，只维护 ID 集合与锚点；业务侧的详情同步由 `PlannerStore` 负责。

### 4.3 修饰键获取：为什么以 `mouseDown` 时刻为准（实机实测）

小样 `ModApp` 同时读取 `onTapGesture` 闭包内 `NSApp.currentEvent?.modifierFlags`（记为 `tapShift`/`tapCmd`）与本地 `.leftMouseDown` 监听器记录的 `ev.modifierFlags`（记为 `monShift`/`monCmd`），在 macOS 27.3 解锁会话实测六种输入投递：

| 投递方式（`modtest`） | `tapShift / tapCmd`（`onTapGesture` 的 `currentEvent`） | `monShift / monCmd`（`leftMouseDown` 监听器） |
| --- | --- | --- |
| 普通点击 `plain` | `0 / 0` | `0 / 0` |
| 鼠标 down/up 均设 `CGEvent.flags = maskShift`（`flagsshift`） | `1 / 0` | `1 / 0` |
| 鼠标 down/up 均设 `CGEvent.flags = maskCommand`（`flagscmd`） | `0 / 1` | `0 / 1` |
| `flagsChanged` 按下左 Shift（keycode 56）→ 点击 → 松开 Shift（`keyshift`） | `1 / 0` | `1 / 0` |
| `flagsChanged` 按下左 Command（keycode 55）→ 点击 → 松开 Command（`keycmd`） | `0 / 1` | `0 / 1` |
| 按下 Shift → `mouseDown` → 提前松开 Shift → `mouseUp`（`keyshift_earlyrelease`） | `0 / 0`（修饰键在 `mouseUp` 时已松开） | `1 / 0`（保留按下鼠标时的 Shift） |

- 结论 1：真人做 Shift/⌘ 点击时可能在松开鼠标左键前提前松开修饰键，`onTapGesture` 在 `leftMouseUp` 阶段触发，`tapShift`/`tapCmd` 会变成 0，因此必须读取 `leftMouseDown` 时的修饰键 flags。
- 结论 2：`CGEvent.flags` 直设与 `flagsChanged` 按键投递两种方式下，`leftMouseDown` 监听器都能正确读到修饰键（`monShift=1`/`monCmd=1`），第二阶段 GUI 脚本可直接用带 flags 的 `CGEvent`（`gui_driver` 已统一设置 `.mouseEventClickState = 1`）测试 Shift/⌘ 多选。

修饰键取值时刻与凭据规则：**以 `leftMouseDown`（按下鼠标瞬间）的修饰键 flags 为准**——先按住 Shift 或 ⌘ 再点击、鼠标按下后提前松开修饰键仍按点击瞬间修饰键生效；鼠标已经按下后才临时按下 Shift 不算 Shift 点击（忽略点击后补按的修饰键）。`RowClickModifierTracker` 同时监听 `.leftMouseDown` 与 `.leftMouseUp`（本地 monitor，`addLocalMonitorForEvents` 不用全局 monitor，闭包末尾原样 `return event` 不吞事件）：`leftMouseDown` 时暂存 `pendingDownFlagsRaw` 与 `pendingDownTimestamp` 并使任何旧完成凭据失效；`leftMouseUp` 时（要求存在匹配的 down 暂存且 `up.timestamp >= pendingDownTimestamp`）生成完成凭据 `(completedTimestamp = up.timestamp, completedFlagsRaw = pendingDownFlagsRaw)` 并清空 down 暂存。`consumeClickModifiers()` 仅在 `NSApp.currentEvent?.type == .leftMouseUp` 且完成凭据存在、且 `abs(current.timestamp - completedTimestamp) <= 0.001` 时返回 flags，并在读取后立即清空凭据字段（一次物理点击最多消费一次）；此外完成凭据在生成时排入 `Task { @MainActor ... }` 同时间戳校验清理任务：若本轮 runloop 事件同步派发阶段结束时（例如点击落在未触发行 tap 的空白/滚动条处）凭据仍未被消费，该 `@MainActor` 任务执行时按时间戳匹配自动作废，因此后续对某行触发无障碍动作（其 `currentEvent` 非本次 `leftMouseUp`）只会得到 `[]` 走纯单选，绝不继承残留 Shift/⌘。`startMonitoringIfNeeded()` 内部 `guard monitor == nil` 幂等，由 `TaskRowView` 的 `.onAppear` 调用（列表首屏渲染行时即启动监听），保证 App 冷启动后用户**第一次点击就是 Shift/⌘ 点击**也能被监听到。该凭据状态机依赖 AppKit `NSEvent` 实例与主 runloop，保留在桌面 `TaskRowView.swift` 私有类中，不新增第 17 个 Swift 测试名，由计划 G38（冷启动首次 Shift 点击 + 未触发 tap 点击后无障碍动作路径）与 G21b（早松修饰键）用真实事件验收。风险注记：本凭据机制依赖 `onTapGesture` 在 mouseUp 同一 runloop 事件派发内同步消费；若第二阶段 G21/G38 实测发现 `onTapGesture` 异步到下一 runloop 导致真实 Shift 点击取空，Worker 须立即 `send` 报告 Siri 调整凭据生命周期，不得放宽断言硬凑通过。

修饰键凭据类与右键桥辅助类型完整代码（`TaskRowView.swift` 文件内 `private` 类型；其中 `RowContextBridge` 已在此前完整桌面 `swift build` 中编译通过，`RowClickModifierTracker` 改为下方凭据状态机版本）：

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

### 4.4 行命中、高亮与周/月行细节

- 删除 `TaskRowView.swift:81` 的 `.textSelection(.enabled)`：权衡是放弃在行标题上直接拖选复制一小段文字（任务标题可在详情 `TextField` 编辑复制），换取单击标题、Shift 点标题、⌘ 点标题稳定命中（§3.2 实测 15/15 被吞的根因消除）。
- 行背景高亮从 `store.selectedTaskID == task.id` 改为 `store.taskSelection.selectedIDs.contains(task.id)`，只高亮**当前主列表行选中集合**；`openRelatedTaskDetail(id:)` 打开的详情若不在列表选中集中则不强行点亮行（符合关联跳转语义）。
- `TaskRowView` 行修饰链与右键菜单完整代码（已含 `.onAppear` 启动幂等监听与 `consumeClickModifiers()`）：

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

- 行内其他小改动（不在上面修饰链代码块内的两处）：
  1. 左侧状态勾选按钮的 `.disabled` 改为 `.disabled(store.isBusy || !allowsEditing || store.taskSelection.selectedIDs.count > 1)`；行内「上移」「下移」按钮 `.disabled` 同样各加 `|| store.taskSelection.selectedIDs.count > 1`（分别放在 `index == 0` / `index == orderedIDs.count - 1` 判断之外并列）。
  2. `private func move(from index: Int, offset: Int)` 函数首行加 `guard store.taskSelection.selectedIDs.count <= 1 else { return }`。
- 周/月 `DisclosureGroup`（`PeriodPlanView.swift:122-151`）：实测 `TaskRowView` 区域（含 `#id`）点击与右键不被 `DisclosureGroup` 拦截，只有展开箭头区域负责展开/收起，无需改 label 包装；`TaskRowView` 内部修饰键点击与右键桥在 label 内同样生效（G19 实测确认）。

### 4.5 右键菜单与目标规则

- 所有主任务行（收集箱、清单、日、周、月）复用 `TaskRowView`，右键删除一次实现即覆盖全部五类列表。
- 右键行为（两步一致、无歧义）：
  1. `rightMouseDown` 到达时，`RowContextBridge` 本地监听器同步在主线程调用 `store.handleRowRightClick(id:orderedIDs:)`（原样 `return event` 不吞事件）。`handleRowRightClick` 若发现该行不在 `taskSelection.selectedIDs` 中，立即 `taskSelection.selectSingle`（改为只选中该行），同步置 `isLoadingDetail = true` 并清空 `selectedTaskDetail` 以准备加载该行详情，但不改变 `isInspectorPresented`（避免菜单弹出时 Inspector 开关挤动布局），异步跑 `performDetailLoad`；若该行已在选中集合中则完全不动多选与锚点。
  2. 菜单标题与点击动作**都调用同一个 `store.contextDeleteTargetIDs(clickedRowID:orderedIDs:)`**：点击行在选中集内时返回 `batchDeleteTargetIDs`（非空时），否则返回 `[clickedRowID]`；因此菜单文案的数量 N 与实际提交给 `requestDeleteConfirmation(ids:)` 的数组永远一致（多选摘要面板也复用同一个 `batchDeleteTargetIDs`）。
  3. 点击删除菜单项调用 `store.requestDeleteConfirmation(ids: targetIDs)` 冻结目标快照并弹一次窗口根确认框，不在菜单动作里直接写库。
- 菜单分组：保留原有非删除项、`Divider`、「取消任务/重新打开」与「上移/下移」；末尾再加独立 `Divider()` 与 `role: .destructive` 删除项，与「取消任务」清晰分组区分。
  - `allowsEditing == true`（非归档视图）：删除项标题按目标数 `n` 为 `删除 n 个任务…`（`n > 1`）或 `删除任务…`（`n == 1`）。
  - `allowsEditing == false`（已归档清单只读视图）：删除项禁用（`store.isBusy || !allowsEditing`），菜单项标题固定为可见文案 **`删除任务…（已归档只读）`**（不只依赖 tooltip），`.help` 辅助说明「已归档清单为只读视图，请取消归档后再删除」。G16 直接查找字符串 `删除任务…（已归档只读）` 并断言禁用。
  - 多选（`count > 1`）时原有「安排到日期…」「移动到清单…」「选择周目标…」「移出本周/月清单」「取消任务/重新打开」「上移/下移」全部禁用，仅「查看详情」（点击后 `handleRowClick(..., shift: false, command: false)` 收敛为只单选该行）与批量删除项可用。
- 周/月展开的「关联日行动」行（`PeriodPlanView` `PeriodTaskRow`）：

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

  规则：关联日行动展开行不参与外层多选锚点与 `orderedIDs`（避免跨层级混入 Shift 范围）。它的按钮正文点击与右键「查看详情」都调用 `store.openRelatedTaskDetail(id: action.id)`（0 行高亮展示该关联行动详情，后续 `⌘R` 不误清详情）；右键删除固定为单条文案 `删除任务…`、调用 `requestDeleteConfirmation(ids: [action.id])`、禁用条件 `store.isBusy`。周/月计划视图不是归档只读视图，故删除项无需只读禁用参数。

### 4.6 `⌘A` 与 `Esc` 键盘规则

键盘快捷键统一口径（避免文字框内 `⌘A`/`Esc` 被劫持，且让 `InboxView`/`ListTasksView`/`DayPlanView` 零改动）：

- **只在行级 `TaskRowView` 的 `.onKeyPress(phases: .down)` 处理 `⌘A` 与 `Esc`**（与既有 `⌘↑`/`⌘↓` 合并在同一个 handler 内，见行修饰链代码块）：handler 首行 `guard isFocused else { return .ignored }`，而 `.onTapGesture` 首先设置 `isFocused = true` 且行本身带 `.focusable().focused($isFocused)`，因此用户点击任一行后该行即持有键盘焦点，`⌘A` 全选该行所在列表的完整 `orderedIDs`。

- **文本输入框绝不触发**：顶部添加 `TextField`、复盘多行 `ReviewEditorView`、`TaskDetailView` 的标题/备注/子任务输入框聚焦时焦点都不在任务行上（行的 `isFocused == false`），行 `onKeyPress` 直接返回 `.ignored`，`⌘A` 全选文本完全归系统/文本控件处理。

- **Esc 子树机制精确口径**：行聚焦且 `selectedIDs.count <= 1` 时 `Esc` 返回 `.ignored` 不被行消费，也**不承诺跨子树触发 Inspector 详情面板的 `.onExitCommand`**（主区行列表与 `.inspector` 是兄弟子树，行上的键盘事件冒泡不会跨进 Inspector 子树）；只有键盘焦点位于详情内部控件时才走详情自身的 `.onExitCommand`（详情内未保存草稿还原或关闭详情）。多选 >1 时行聚焦按 `Esc` 清空多选（调 `clearTaskSelection`）并返回 `.handled`。删除确认弹窗打开时由弹窗自身消费 `Esc` 关闭弹窗（按 `.cancel` 按钮/系统 dismiss 语义执行 `cancelPendingDelete` 清理弹窗 UI 状态，不写库）。

### 4.7 多选与既有交互兼容矩阵

`isMultiSelecting` 为 `store.taskSelection.selectedIDs.count > 1`；视图只读在行上由 `allowsEditing`（`ListTasksView` 传 `!isArchived`）表达，在详情与多选摘要上由 `store.isCurrentSelectionReadOnly`（与详情 `isReadOnly` 同口径）表达。

| 交互 | 无多选或单选（`count <= 1`） | 多选（`count > 1`） | 归档只读视图（`allowsEditing == false` / `isReadOnly == true`） |
| --- | --- | --- | --- |
| 单击行 / 标题 | 单选该行并加载详情（`handleRowClick` 无修饰键） | 单击改为单选该行并加载详情 | 允许选中与查看只读详情（既有行为） |
| Shift + 点击 | `anchorID` 有效则范围选择并显示摘要；无锚点退化单选 | 围绕原锚点伸缩闭区间（锚点不变） | 允许范围选择查看摘要，摘要内删除禁用并显示只读原因 |
| ⌘ + 点击 | 切换该行选中（取消最后 1 项时清空详情并关闭 Inspector） | 切换单项；若剩 1 项加载该项详情、0 项清空详情并关闭 Inspector | 允许切换查看摘要，删除禁用 |
| `⌘A`（行聚焦） | 选中当前列表完整 `orderedIDs` | 重选当前列表完整 `orderedIDs`（幂等） | 允许全选查看摘要，删除禁用；绝不跨全库 |
| `Esc`（行聚焦） | `selectedIDs.count <= 1` 时行返回 `.ignored` 不消费（不跨子树触发详情 `.onExitCommand`） | 清多选并清详情选中态（`clearTaskSelection`），返回 `.handled` | 多选时同左（清空选择本身允许） |
| 行左侧状态勾选按钮 | 原有 `complete`/`reopen` 行为 | **禁用** | 禁用（原有规则） |
| 行内上移/下移与 `⌘↑`/`⌘↓` | 原有重排逻辑 | **按钮禁用、快捷键忽略、`move` guard 兜底** | 禁用/忽略（原有规则） |
| 右键「查看详情」 | 单选该行并加载详情（`handleRowClick(..., shift: false, command: false)`） | **可用**，执行后收敛为只单选该行 1 项 | 可用（查看只读详情） |
| 右键改期/移动/周目标/移出周月/取消重开/上下移 | 原有行为（只读时按 `allowsEditing` 禁用） | **全部禁用**（本工单聚焦删除，不批量改期/移动/重排/改状态） | 禁用 |
| 右键删除菜单项 | 目标 `[task.id]`，标题 `删除任务…`，点击调 `requestDeleteConfirmation` | 目标 `batchDeleteTargetIDs`，标题 `删除 N 个任务…`，弹一次确认 | **禁用**，标题固定 `删除任务…（已归档只读）` |
| 详情 / 多选摘要删除按钮 | 详情对当前 `task.id` 调 `requestDeleteConfirmation(ids: [task.id])`；摘要只在 `count > 1` 出现 | 摘要标题 `删除 \(store.batchDeleteTargetIDs.count) 个任务…`，点击传 `store.batchDeleteTargetIDs` | **禁用**并就近显示只读原因文案 |
| 详情内关联行动/子任务按钮、周/月关联行动按钮与右键「查看详情」 | 调 `openRelatedTaskDetail(id:)`：`taskSelection.reset()` 清空行选中并展示目标详情；后续 `⌘R`/激活刷新不清除详情（G36） | 从多选摘要切去关联详情前摘要先退出（因 `taskSelection.reset()`） | 只读详情内跳转查看关联详情允许（查看行为） |
| 侧栏 `select(_:)` 切视图 | 同左 | **在第一个 `await` 前先 `cancelPendingDelete()` 关闭并清理弹窗**；保留 `navigationGeneration` 代际守卫，`saveDirtyReviewIfNeeded()` 失败则停留原视图（弹窗已关闭）；保存成功后同步原子清空 `taskSelection`、`selectedTaskID`、`selectedTaskDetail`、`isLoadingDetail` 并关闭 Inspector，再切 `selection` 并 `refresh()` | 同左（G32/G28 核对） |
| `⌘R` / 自动刷新 `refresh()`（返回 `Bool?`：`true` 成功 / `false` 真实失败 / `nil` 被更新代际取代） | 刷新当前视图数据；`selectedTaskID` 对应详情任务若 `notFound` 才按 `wasNotFound` 分支清空详情并关闭 Inspector；其余详情（含关联跳转详情）保留 | 只修剪 `taskSelection`（移除当前列表不存在的 ID）；修剪前 `previousCount > 1` 且修剪后剩 1 项时显式加载该唯一剩余项详情（G37）；多选仍 >1 时显示摘要但**不强行改 `isInspectorPresented`** | 同左；弹窗开着按 `⌘R` 不清除弹窗或已捕获快照（G04） |
| 备份恢复（`ProtectionMenuView`） | 恢复确认弹窗展示期间删除入口亦受 `isBusy` 等约束 | 恢复成功后、刷新前调 `resetAfterBackupRestore()` 清空多选/弹窗/旧详情并关闭 Inspector（与 `⌘R` 语义完全不同，G39） | 菜单与确认按钮在 `isBusy` 或删除弹窗展示时禁用；守卫失败显示可见 `notice` |

### 4.8 归档只读统一规则（与 #20 §6.4 一致）

- `isReadOnly`（详情与 `PlannerStore.isCurrentSelectionReadOnly`）定义为：`if case .list(let id) = store.selection { return store.collection(id: id)?.archived ?? false }`，否则 `false`。
- 在已归档清单视图内：行右键删除菜单项禁用且标题直接显示 `删除任务…（已归档只读）`（菜单文案可见原因）、详情删除按钮禁用、多选摘要删除按钮禁用；详情与摘要的就近说明精确显示 `当前为已归档清单只读视图，不能永久删除；请先在上方取消归档。`。
- 归档清单所属任务若出现在其他非只读视图（如某天的日计划、周/月非归档清单视图），按该非只读视图规则允许删除（G17 实测），延续 #20 §6.4 的视图级口径。

## 5. 桌面详情容器、多选摘要与统一确认弹窗

### 5.1 `TaskDetailView` 根容器与删除入口（修复 H0、B、A2/A3）

- 选定方案：根容器由 `ScrollView` 改为 `List`（`.listStyle(.plain)` + `.scrollContentBackground(.hidden)`），保留圆角卡片 `section(...)` 视觉（`.padding(12)`、`.quaternary.opacity(0.22)` 圆角背景），行级隐藏分隔线、透明行背景与显式 `listRowInsets`。
- 备选方案：`Form` `.formStyle(.grouped)`（小样模式 7 也过，但卡片定制不如 `List` 直接）或保留 `ScrollView` 只改按钮样式（小样模式 4/5 实测真实点击仍为 0，排除）。
- 取舍与微调口径：`listRowInsets` 初值 `EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16)`（上下各 8 形成约 16pt 间距，接近原 `spacing: 18`）；实现后可在白名单内按隔离库截图微调这几个 insets 数值，并在实施计划/设计偏差记录中同步记录微调后的数值，不改视觉语义。`.scrollContentBackground(.hidden)` 在 `TaskDetailView` 与 `TaskSelectionSummaryView` 两处 `List` 上都加，避免列表自带底色盖住圆角卡片。
- 删除 `@State private var showingDeleteConfirmation`、底部 `deleteSection` 和详情内 `.confirmationDialog`；同时把详情内关联日行动与子任务跳转按钮改调 `openRelatedTaskDetail(id:)`（精确替换见本节第二个代码块）。

`TaskDetailView` 完整 `body`、`statusSection`/`deleteReasonText`（完整 `body` 中关联行按原文保留，另见紧随其后的两处关联跳转按钮精确替换行）：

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

```swift
// Sources/LoveLifeDesktop/TaskDetailView.swift 内两处关联任务跳转按钮的精确替换：
// 1) relationSection 中 Button(action.title) 那一行（原：Task { await store.selectTask(action.id) }）：
Button(action.title) { Task { await store.openRelatedTaskDetail(id: action.id) } }
    .buttonStyle(.link)

// 2) subtasksSection 中子任务标题 Button(subtask.title) 那一行：
Button(subtask.title) { Task { await store.openRelatedTaskDetail(id: subtask.id) } }.buttonStyle(.plain)
```

- `isReadOnly` 计算属性保持基线 `TaskDetailView.swift:320-323` 原样（视图级口径）。

### 5.2 新建 `TaskSelectionSummaryView`

- 文件 `Sources/LoveLifeDesktop/TaskSelectionSummaryView.swift`（internal `struct TaskSelectionSummaryView: View`），容器用 `List` `.listStyle(.plain)` + `.scrollContentBackground(.hidden)` 与卡片行修饰（与详情同一套已验证可点的容器参数）。
- 单一目标来源：定义 `private var targetIDs: [Int64] { store.batchDeleteTargetIDs }` 与 `count = targetIDs.count`。标题 `已选中 N 项任务`、前 10 项预览与 `… 以及另外 X 项`、批量按钮标题 `删除 N 个任务…` 中的 `N` 和按钮动作 `store.requestDeleteConfirmation(ids: targetIDs)` **全部来自同一个 `targetIDs`**（即 `store.batchDeleteTargetIDs`），杜绝按钮数量与提交数组瞬态不一致。
- 删除按钮 `.disabled(store.isBusy || isReadOnly || targetIDs.isEmpty)`，`isReadOnly` 取 `store.isCurrentSelectionReadOnly`；按钮下方就近说明复用与详情完全相同的 `deleteReasonText` 三条文案并就近显示 `store.errorMessage` 红字；次级按钮 `取消多选` 调 `clearTaskSelection()`。
- 本视图不显示单任务标题/备注可编辑表单，**不挂** `.confirmationDialog`（确认弹窗全局唯一挂在 `PlannerView` 窗口根）。

`TaskSelectionSummaryView.swift` 完整文件代码：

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

### 5.3 `PlannerView` Inspector 分支与工具栏适配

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

判断顺序保证：`taskSelection.selectedIDs.count > 1` 永远优先显示摘要；`isLoadingDetail` 时显示进度占位；只有 `selectedTaskDetail?.task.id == selectedTaskID`（且详情非 nil）时才显示 `TaskDetailView`；`selectedTaskID` 非空但详情未就绪/加载失败时显示带任务 ID 的「任务详情未加载」与「重新读取详情」按钮；其余显示「未选择任务」空态。普通 `refresh()` 因 `selectedTaskDetail` 更新会原位刷新当前详情，而 `openRelatedTaskDetail` 打开的详情 `selectedTaskID` 与 `detail.task.id` 相等，不会被 `taskSelection` 为空影响。

工具栏「显示详情/隐藏详情」按钮替换代码：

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

同时把 `PlannerView.swift` 中三处调用 `store.refresh()` 的刷新按钮文字改为「重新读取」，并把顶部 stale 横幅 `Label` 改为优先显示 `store.errorMessage`（动作按钮仍为「重新读取」），精确替换行如下（`text` 示意块）：

```text
PlannerView.swift 两处行替换（均为精确整行/子串替换，动作与修饰不变）：

1) 刷新按钮文字（PlannerView.swift 中共 3 处调 store.refresh() 的按钮）：
原：Button("重试") { Task { await store.refresh() } }
新：Button("重新读取") { Task { await store.refresh() } }

2) 顶部 stale 横幅 Label 优先显示具体 errorMessage（动作按钮仍为「重新读取」）：
原：Label("刷新失败，当前显示上次读取结果", systemImage: "exclamationmark.triangle.fill")
新：Label(store.errorMessage ?? "刷新失败，当前显示上次读取结果", systemImage: "exclamationmark.triangle.fill")
```

核查依据：`Scripts/` 与 `Tests/` 中检索 `重试` 匹配数为 **0**，没有任何脚本或测试断言依赖该按钮文字；`docs/` 白名单外仅 2026-12-27 历史计划/设计文档的散文提及早期「重试」按钮描述（非可执行断言，本次不改动历史文档）。

### 5.4 窗口根唯一 `.confirmationDialog`（快照参数传递、无静默早退）

确认弹窗的关闭与快照时序（消除「窗关了却什么都没删」竞态）：点击 `.confirmationDialog` 的「永久删除」按钮后，沿用 SwiftUI 系统行为**立即关闭弹窗**；按钮 action 闭包内第一行同步执行 `let snapshot = store.pendingDeleteItems` 捕获值类型数组副本，再排入 `Task { await store.confirmPendingDelete(items: snapshot) }`；随后系统关窗回调 `Binding.set(false)` → `cancelPendingDelete()` 把 Store 上的 `isDeleteConfirmationPresented` 置 false 并清空 `pendingDeleteItems`，这一 UI 状态清理**绝不影响**已经作为参数值传递出去的 `snapshot`（Swift 值语义数组拷贝）。`confirmPendingDelete(items:)` 全程只读参数 `items` 与函数开头计算出的局部常量 `ids`（在任何 `await` 之前生成），不回读 Store 的 `pendingDeleteItems`。`cancelPendingDelete()` 仅负责清理弹窗 UI 展示状态，由「取消」按钮与 `isPresented` 绑定 setter 调用，也可在恢复备份等清理流程中安全复用。点击确认后无论成功还是失败，结果都通过主区常驻错误/过期数据横幅反馈（Inspector 打开显示详情或摘要时，对应删除区下方也会同步显示 `store.errorMessage` 红字），失败可在重新选择目标后再次发起删除。弹窗 `title` 与 `message`（`deleteConfirmationTitle`/`deleteConfirmationMessage`）改用 `store.displayDeleteItems`（`pendingDeleteItems` 非空时取 `pendingDeleteItems`，为空时回退最近一次非空目标快照 `lastRenderedDeleteItems`）渲染，避免点击确认/取消后 `cancelPendingDelete()` 清空 `pendingDeleteItems` 时在系统关窗动画期间闪显「永久删除这 0 个任务？」或「0 个任务（ID：）」；「永久删除」按钮闭包仍原样为 `let snapshot = store.pendingDeleteItems` + `Task { await store.confirmPendingDelete(items: snapshot) }`，绝不回读 `displayDeleteItems`。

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


要点：弹窗挂在 `NavigationSplitView` 根（窗口级、不在 `ScrollView` 内、不随 Inspector 开关卸载）。「取消」按钮与 `isPresented` setter 的 false 分支调用 `cancelPendingDelete()` 清理弹窗展示状态；「永久删除」按钮在闭包内同步捕获 `snapshot` 后调用 `confirmPendingDelete(items:)`，闭包本身不含任何提前 `return` 的 `guard`；按钮保留 `.disabled(store.isBusy)` 使忙碌时呈禁用态，函数内防御性 `guard` 全部伴随 `setError` 可见错误文案。

### 5.5 `PlannerStore` 精确签名与实现契约

列表行选中与详情展示的关系（唯一口径）：`taskSelection` 只表示**当前主列表行选中集合**（由 `refresh()` 的 `prune(keeping:)` 保证其 `selectedIDs` 始终为当前列表 `orderedIDs` 的子集），右侧详情展示由 `selectedTaskID`/`selectedTaskDetail`/`isLoadingDetail` 独立承载：（1）普通单击任务行、右键「查看详情」：设 `taskSelection = [id]` 并加载该 ID 详情（`isInspectorPresented = true`）；（2）从详情内部点关联日行动或子任务按钮（`TaskDetailView` 的关联行动/子任务标题按钮），或周/月展开区的关联行动按钮（`PeriodPlanView` 的关联行动按钮与右键「查看详情」）：统一调用 `openRelatedTaskDetail(id:)`，它先 `taskSelection.reset()`（允许此刻列表 0 行高亮而右侧显示关联任务详情）再加载该 ID 详情，后续按 `⌘R`、窗口重新激活触发的 `refresh()` 都**不会**因为 `taskSelection` 为空而清掉这个详情；（3）多选 >1 时 Inspector 优先显示 `TaskSelectionSummaryView` 多选摘要，详情字段清空；（4）单选 1 项时 Inspector 显示该 ID 的 `TaskDetailView`，但展示详情的依据是 `detail.task.id == selectedTaskID` 而非要求 `taskSelection` 非空。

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

成员方法完整实现（类内成员按 4 空格缩进；下面代码块含私有收敛枚举、全部计算属性完整函数体与全部方法体——本任务**彻底删除**桌面旧的单条删除包装方法，桌面所有删除入口只走 `requestDeleteConfirmation(ids:)` + `confirmPendingDelete(items:)`；Core `PlannerService.deleteTask(id:)` 保留给 CLI 单 ID 分支使用）：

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

`refresh()` 完整方法替换代码（改为返回 `Bool?` 三态（被取代 `nil` / 成功 `true` / 真实失败 `false`）并带 `@discardableResult`，`prune` 只修剪列表选中集合并调统一收敛）：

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

时序与不变量要点：

- `selectTask` 在第一次 `await`（`saveDirtyReviewIfNeeded`）之前就置 `isLoadingDetail = true` 并清空 `selectedTaskDetail`、设定 `selectedTaskID`：旧任务的删除/完成按钮立即从视图树消失，消除 C2 旧按钮窗口；`selectTask` 本身**不改 `taskSelection`**，因此 `openRelatedTaskDetail` 先 `taskSelection.reset()` 再调 `selectTask` 后仍保持 0 行选中状态。
- `reconcileListSelectionDetail` 是唯一的「列表选中 → 详情展示」收敛入口：用户手势 `.userGesture` 按 `count` 收敛（0 项清详情并关 Inspector，1 项 `selectTask(soleID)`，多选清详情并开摘要）；`.prunedByRefresh`（由 `refresh()` 末尾调用）只在 >1 时进入摘要数据态、在 `previousCount > 1` 且收缩到 1 时 `selectTask(soleID)`，在收缩到 0 时**不主动清详情**（详情任务若已被外部删除，由 `refresh` 的 `loadDetail` `wasNotFound` 分支清空并关闭 Inspector；若是 `openRelatedTaskDetail` 的关联详情则完整保留）；`.afterBatchDelete`（由删除成功分支在 `await refresh()` 之后调用）在剩余 >1 时显示摘要、恰 1 时加载唯一项详情、**恰 0 时清空详情并关闭 Inspector（本任务选定行为）**。
- 删除确认的成功与失败都不会回读 `store.pendingDeleteItems`（全程只用入参 `items` 和其派生的 `ids`）：
  - 空目标/忙碌/确认时只读：不触碰选中与详情，直接 `setError` 给明确文案返回 false。
  - 自动备份失败（fail closed，未执行删除、库内未变）：不调 `refresh()`，直接 `setError` 给出带磁盘/权限/`Backups/AutoDelete` 排障指引的固定提示加技术原因，返回 false；原选中与详情完整保留。
  - 删除抛错（含 `notFound`；`confirmPendingDelete` 统一调 `service.deleteTasks(ids:)` 单事务整体回滚零提交，`notFound` 在写前预检或事务内抛错均触发 `ROLLBACK`）：先 `let refreshed = await refresh()`，仅 `refreshed == false`（真实刷新失败）写「永久删除失败，本次未删除任何任务；且列表刷新失败，当前列表可能仍含旧数据，请按 ⌘R 重新读取。」+ `detailText`；`refreshed` 为 `true` 或 `nil`（被更新刷新取代）时写「永久删除失败，本次未删除任何任务：」+ `detailText`。两分支均**直接写 `errorMessage`**（不调 `setError`，避免把 `isShowingStaleData` 覆盖回 false）。
  - 删除提交成功：清 `goalTitleCache` 对应项，`await refresh()` 后再走 `.afterBatchDelete` 收敛（绝不在 `refresh` 前手动改 `taskSelection` 以免丢失 `previousCount` 收缩信号）；仅当 `refresh()` 返回 `false`（真实刷新失败）时剪掉 `deletedIDs` 并直接写 `errorMessage` 提示「删除已完成，但列表即时刷新未完成…」、设 `isShowingStaleData = hasVisibleCache`，返回 true；返回 `nil`（被更新刷新取代）时不写该横幅，交由更新的刷新管理状态。
- 点击「永久删除」后弹窗已由系统关闭，任何成功/失败结果都通过 `PlannerView` 顶部常驻横幅（`errorMessage`/`isShowingStaleData` 分支，按钮为「重新读取」）和详情/摘要删除区下方的 `store.errorMessage` 红字反馈。

### 5.6 桌面文案与模板汇总表（逐字一致基准）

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

### 5.7 备份恢复入口与多选/弹窗状态协同

普通 `⌘R` 刷新与「从备份恢复…」的状态语义严格区分、互不混用：普通 `⌘R` 或 `scenePhase` 激活触发的 `refresh()` 保留待确认删除弹窗的展示状态与已捕获快照（G04 验证弹窗开着按 `⌘R` 后确认仍删锁定 ID），只修剪列表行选中集合中已不存在的 ID，且绝不清除 `openRelatedTaskDetail(id:)` 打开的关联任务详情；而备份恢复是整库回滚，成功后（`restoreBackup` 返回后、`refresh()` 前）必须调用 `store.resetAfterBackupRestore()`：递增 `detailGeneration` 使任何在途 `performDetailLoad` 代际失效、调 `cancelPendingDelete()` 关闭并清理删除确认弹窗（`pendingDeleteItems` 清空）并清空 `lastRenderedDeleteItems`（恢复场景弹窗已明确关闭，`displayDeleteItems` 同步为空）、重置 `taskSelection` 清空列表行高亮、清空详情字段并关闭 Inspector；同时 `resetAfterBackupRestore()` 递增 `reviewSaveGeneration` 作废任何在途复盘保存代际（旧回调命中 `guard generation == reviewSaveGeneration` 直接返回、不再回写草稿或 `isSavingReview`）、置 `isSavingReview = false`，并重置复盘草稿与基线（`reviewDraft = ""`、`reviewDraftPeriod = nil`、`reviewDraftPeriodKey = nil`、`reviewBaselineText = ""`），使 `hasDirtyReview` 立即为假。`ProtectionMenuView.restore` 在 `store.resetAfterBackupRestore()` 后再次把 `reviewDraft`/`reviewDraftPeriod`/`reviewDraftPeriodKey` 清空（幂等），随后 `await store.refresh()` 由 `updateReview(record:)` 从恢复后的库载入最新复盘文本写入 `reviewDraft` 与 `reviewBaselineText`（`preserveDraft` 因 `reviewDraftPeriod == nil` 必为假），保证恢复后的复盘内容与恢复库一致，且恢复前旧草稿绝不会在恢复后被当成脏草稿重新写回库（G39 验证）。同时备份/恢复菜单按钮与恢复确认按钮三处 `.disabled` 均为 `isOperating || store.isBusy || store.isDeleteConfirmationPresented || store.isSavingReview`（与恢复相关按钮禁用含 `isBusy`/`isSavingReview`/弹窗状态），`restore(from:)` 入口 Store 守卫为 `guard !isOperating, !store.isBusy, !store.isSavingReview, !store.isDeleteConfirmationPresented else`，命中时不静默返回，而是设置可见 `notice` 与 `noticeIsError = true` 后返回；`restore` 内刷新判断改为 `if refreshed != false, store.errorMessage == nil` 适配 `refresh() -> Bool?`：`refreshed` 为 `true`（刷新成功）或 `nil`（已被更新的刷新取代）时，只要 `store.errorMessage == nil` 就正常报「已恢复」成功提示，只有 `refreshed == false`（真实刷新失败）或 `store.errorMessage != nil`（存在真实错误）才进入 `else` 的刷新失败/异常提示。

`ProtectionMenuView.swift` 允许修改成员的精确替换代码（已列入允许修改源码白名单）：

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

## 6. 删除前自动本地安全备份（防误删兜底）

### 6.1 方案对比与选定

- **选定基线**：桌面发起的**所有永久删除（单条与批量统一）**在写库删除前，先由 `PlannerService` 在本地生成一份 Online Backup 一致性快照；备份失败**直接中止本次删除（fail closed）**并显示明确错误，**0 删除**，不提供默认开启的「仍要强行删除」按钮。CLI 本身保持可脚本化的非交互行为，不强制每次 CLI `delete` 都自动备份（否则 `85`/`90` 与 Agent 高频调用会留下大量不可控文件，且 Agent 路径由调用方自行决定；文档在 CLI 章节明确提示重要清理前先 `lovelife backup`）。桌面所有删除路径（`requestDeleteConfirmation` → `confirmPendingDelete(items:)`）统一覆盖。

桌面与 CLI 边界原句（同步写入 README）：「桌面所有永久删除均有确认弹窗并在删除前自动备份（恢复为整库回滚）。」「CLI `delete` 为供脚本/Agent 使用的非交互命令，不弹确认也不自动写备份，重要批量清理前请先执行 `lovelife backup`。」同时明确：自动备份恢复是**整库回滚到备份时点**，会把备份之后的其他新增和修改一并回退，不是单独找回某一条被删任务。
- 备选 1：只对批量 `>1` 自动备份，单条不备份。
- 备选 2：备份失败时弹「备份失败，是否仍要继续删除？」默认按钮继续。
- 取舍理由：单条永久删除同样不可恢复，统一所有桌面永久删除前备份使规则一致、用户预期简单；备份只是本地增量磁盘开销极小（本地 SQLite 文件通常数百 KB 至数 MB，保留 20 份有上限），而「fail closed 直接中止」比「失败后给一个容易误点的继续按钮」更安全，符合主公防误删底线。

### 6.2 位置、命名、权限、保留策略与恢复兼容

| 项目 | 精确规则 |
| --- | --- |
| 默认目录 | `databaseURL.get().deletingLastPathComponent()` 下依次 `appendingPathComponent("Backups", isDirectory: true).appendingPathComponent("AutoDelete", isDirectory: true)`，即默认日常库对应 `~/Library/Application Support/LoveLife/Backups/AutoDelete/`，隔离库对应 `<LOVELIFE_DATA_DIR>/Backups/AutoDelete/`。不自行拼写 `~/Library/...` 字面路径（遵守桌面/核心通过 `databaseURL` 定位） |
| 显式目录参数 | `makeDeleteSafetyBackup(toDirectory:keepLast:)` 的 `directory != nil` 时，校验 `hasPrefix("/")` 且不含 `"\0"`，否则抛 `PlannerError.invalidDirectory`（CLI 错误码 `invalid_directory` exit 2；Core 测试传临时目录用） |
| 目录权限 | 不存在时 `createDirectory(..., withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])`；已存在时校验确为目录，并强制 `setAttributes([.posixPermissions: 0o700], ...)`；失败抛 `storageUnavailable` |
| 文件命名 | 固定前缀 `LoveLife-AutoDelete-`，经 `writeBackup(toDirectory:fileNamePrefix:)` 生成 `LoveLife-AutoDelete-yyyyMMdd-HHmmss[-N].sqlite`（同秒排他创建递增 `-1`、`-2`），文件名只含固定前缀与时间戳，**不含任务标题、用户名或个人路径** |
| 文件权限 | `O_CREAT \| O_EXCL` 以 `0o600` 排他创建，并在校验通过后再次 `setAttributes([.posixPermissions: 0o600])` |
| 一致性单文件 | 复用 `SQLiteStore.writeNewBackupFile`（内部为 SQLite Online Backup API `sqlite3_backup_step(..., -1)`，读取包括未 checkpoint WAL 页在内的完整库镜像）+ `validateBackupFile(expectedSchemaRange: 1...SQLiteStore.migrations.count)` 预检。`writeNewBackupFile` 内目标连接已由 `defer` 关闭后，`removeEmptySidecars` 保证不残留非空 `-wal`（若有非空 `-wal` 视为失败清理半成品），并清理 0 字节 `-wal`/`-shm` 临时伴随文件，最终目录内只留下自洽单 `.sqlite` 文件 |
| 保留份数与排序 | `keepCount = max(1, keepLast)`（默认 20，即使误传 `0` 或负数也至少保留刚生成的这 1 份）。枚举目录（`contentsOfDirectory` 仅列目录顶层、不递归子目录，`options: []`）中同时满足：文件名 `hasPrefix("LoveLife-AutoDelete-")` 且 `hasSuffix(".sqlite")`、`resourceValues` 的 `isRegularFile == true`、`isSymbolicLink != true` 的项；按 `(contentModificationDate, fileName)` **降序**（最新在前，同刻按文件名降序保证确定性）排序，仅删除 `dropFirst(keepCount)` 之后的旧文件 |
| 清理边界与容错 | 旧备份清理用 `try?` 尽力而为（含对应的 `-wal`/`-shm` 残留清理），删旧文件失败**不否定**已经生成并通过校验的新备份；**绝不删除**其他前缀文件（例如手动备份 `LoveLife-2027....sqlite` 不匹配 `LoveLife-AutoDelete-` 完整前缀）、其他扩展名文件、符号链接、子目录或目录外的任何用户文件 |
| 与「从备份恢复…」兼容 | 自动备份是标准完整 SQLite 备份文件，`schemaVersion` 为当前版本（2），满足 `restoreBackup` 与 `validateBackupFile`（`immutable=1` 预检、`application_id`/`user_version`/`integrity_check`/`foreign_key_check`/核心表结构检查）全部规则；不存在非空 `-wal` 伴随文件，因此不会触发 `70-release-consistency.sh` 与 `architecture.md` 中的 `invalid_backup` 拒绝条件。恢复时桌面「本机保护 → 从备份恢复…」或 CLI `lovelife restore --from <path>` 均可直接选它恢复 |
| 数据范围说明 | 与所有整库备份一样，自动备份包含备份时点库内全部表（任务、备注、事件、目录、复盘、数字），不是只备份待删行。弹窗文案告知「自动在本机备份」，恢复走既有二次确认整库恢复流程 |

### 6.3 Core 签名与实现代码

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

`PlannerService+Backup.swift` 完整重构代码（`makeBackup` 公开签名与默认文件名前缀 `LoveLife-` 完全不变）：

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

`makeDeleteSafetyBackup` 放在 `Sources/LoveLifeCore/PlannerService+Deletion.swift`（与删除业务同文件内聚），完整实现如下（注意清理循环内用 `fileManager.removeItem` 的 `try?` 而不调用 `PlannerService+Backup.swift` 的 `private removeBackupArtifacts`，避免跨文件 `private` 访问编译错误）：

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

## 7. Core 批量原子删除设计

### 7.1 统一语义（Core / CLI / 桌面三处一致）

| 输入情况 | `deleteTasks(ids:)` 行为 | 事务与副作用 | CLI 表现（`delete` 命令） |
| --- | --- | --- | --- |
| `ids == []`（空数组） | 立即返回 `[]` | **零业务数据写入**（不增删改任何 `tasks` 行、`task_events` 事件；`deleteTasksIn` 内 `guard !uniqueIDs.isEmpty else { return [] }` 短路） | CLI 层 `positionalArgs.isEmpty` 已先判 `usage` exit 2，不会以空参数调到 Core；Core 空数组契约保证零业务数据写入 |
| 输入含重复 ID（如 `[5, 5, 3]`） | 按**首次出现顺序去重**为 `[5, 3]` 执行，返回长度为 2 的快照数组 | 每个 ID 只删一次、只校验一次存在性；不重复计数 | CLI ≥2 token 分支输出长度为去重后数量的 JSON 数组（如 `delete 5 5` 传 2 个 token 走数组分支，输出 1 个元素数组） |
| 全部 ID 都存在（含 `weekGoalID`/`parentTaskID` 互相关联或批次内互指） | 返回按 `uniqueIDs` 首次出现顺序排列的**删除前完整 `TaskRecord` 快照数组**（保留删除前 `revision` 与各字段值） | 单事务原子提交：存活关联行解引用、被删任务事件删除、被删任务行删除全部成功才 `COMMIT` | exit 0，stdout 为结果 JSON/文本，stderr 空 |
| 任一 ID 不存在（含混入 `0`、负数、从未存在或已被删除的 ID） | 抛 `PlannerError.notFound`，不返回部分结果 | **严格原子（全删或全不删）**：校验在第一步完成，缺失即 `throw`，整批 `ROLLBACK`；零解引用、零 `revision` 变化、零新事件、零行删除（实现中第 1 步在写任何数据前完成全量存在性校验，双保险） | `.notFound` → `not_found` exit 2，stdout 为空，stderr 单行（`--json` 为 `{"error":"not_found","message":"..."}`） |
| 事务中途 SQL/触发器/约束失败（如外部 `RAISE(ABORT)` 触发器、`ON DELETE RESTRICT` 未预期引用） | 抛 `PlannerError.storageUnavailable`（或 SQLite 层映射后的该错误） | `withTransaction` catch 执行 `ROLLBACK`，整批 0 删除、0 解引用残留、0 事件残留 | `storage_unavailable` exit 3，stdout 为空，stderr 单行错误 |

**缺失 ID 契约选定：严格模式抛 `.notFound`（不提供 skip 参数）。**

- 备选 A：跳过缺失 ID、删除存在的 ID，并返回缺失列表；备选 B：加 `strict: Bool = true` 参数。
- 取舍理由：与 #20 单条 `deleteTask` 对不存在/重复删除抛 `notFound` 的契约完全一致；批量清理最怕「混入一个错 ID 后静默少删了别的、却以为整批清干净了」；严格原子让 Core、CLI、桌面三处共用同一契约而无需模式分支，也让确认弹窗「取消/确认」的语义精确可预期——失败就是 0 删除，界面文案可以直接写「本次未删除任何任务」。桌面与 CLI 调用方先读后删（Agent 先 `list`/`task` 核对）即可稳定一次成功。

### 7.2 单 `BEGIN IMMEDIATE` 事务步骤与并发语义

`deleteTasks(ids:)` 通过 `PlannerService.withStoreTransaction` 在**单个连接、单个 `BEGIN IMMEDIATE` 写事务**（内部 `store.withTransaction`）内调用 `deleteTasksIn`。`deleteTasksIn` 遵循既有 `deleteTaskIn` 约定：在调用方事务上下文中执行、自身不嵌套 `BEGIN`（避免 `SQLiteStore.withTransaction` 的 `precondition(!inTransaction)` 触发）。

执行顺序严格固定为：

1. **去重与全量存在性快照读取**：`seen` 去重保序得 `uniqueIDs`；空则返回 `[]`；`store.fetchTaskRows(ids: uniqueIDs)` 取出所有存在行；按 `uniqueIDs` 顺序用字典映射逐 ID `guard let row`（缺任一立即 `throw PlannerError.notFound`）组成 `snapshots`（此时**尚无任何写操作**）。
2. **解除存活行的 `week_goal_id` 引用**：
   - `store.fetchTasksWithWeekGoalIDs(uniqueIDs)` 查出所有 `week_goal_id ∈ uniqueIDs` 的行，Swift 侧 `.filter { !deletingSet.contains($0.id) }` **排除自身也在本次删除集合中的行**（这些行马上整体删除，无需对它们做无意义的 `revision` 自增与事件写入）并按 `id` 升序排序得 `goalActions`。
   - 非空时先 `store.clearWeekGoalLinks(taskIDs: goalActions.map(\.id))` 批量置 NULL 并 `revision = revision + 1`，再按同一 `goalActions` 顺序逐行 `store.insertEvent(taskID: ..., occurredAt: now, kind: "goal_changed", oldValue: action.weekGoalID.map(String.init), newValue: nil)`。
3. **解除存活行的 `parent_task_id` 引用**：同步骤 2，调 `fetchTasksWithParentIDs`、过滤 `deletingSet`、`sorted { $0.id < $1.id }`、`clearParentLinks` 后按升序逐行 `insertEvent(... kind: "parent_changed", oldValue: subtask.parentTaskID.map(String.init), newValue: nil)`。
4. **删除被删任务自身事件**：`store.deleteTaskEvents(taskIDs: uniqueIDs)`（`WHERE task_id IN (...)` 只删被删任务的 `task_events`；步骤 2/3 新写的事件 `task_id` 属于**存活**任务，绝不受影响）。注意先删解引用事件写在存活行上，与步骤 4 顺序即使互换也不冲突，但固定顺序便于审计。
5. **删除被删任务行**：`store.deleteTaskRows(ids: uniqueIDs)` 执行 `DELETE FROM tasks WHERE id IN (...)` 并核对累计 `sqlite3_changes(db) == uniqueIDs.count`。此时所有指向被删 ID 的存活 `week_goal_id`/`parent_task_id` 引用已解除、`tasks` 上相关 `ON DELETE RESTRICT` 外键均已满足（`parent_task_id` 自引用 RESTRICT 也已解除），可以安全通过外键约束删除。

完整实现代码（逐字基准）：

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

与 #20 R-D5 及 `revision`/`expectedRevision` 对照：

- 同一存活任务 X 若同时指向被删目标 G（作为 `week_goal_id`）且 G（或另一被删任务 P）也是其 `parent_task_id`：X 先执行 goal 解引用（`week_goal_id` 置 NULL，`revision` `+1`）再执行 parent 解引用（`parent_task_id` 置 NULL，`revision` 再 `+1`），故 X 的 `revision` 净增恰为 **+2**；`task_events` 末尾两条新事件依次为 **`goal_changed` 然后 `parent_changed`**（`fetchEvents` 按 `ORDER BY id ASC` 读取即此顺序），`oldValue` 分别为被删目标 ID 字符串和被删父任务 ID 字符串、`newValue` 均为 NULL、`occurredAt` 全事务统一为同一个 `now`（秒级时间戳来自 `withStoreTransaction` 的 `Int64(now().timeIntervalSince1970)`）。单元素 `ids: [id]` 时与既有 `deleteTaskIn` 结果完全等价（测试 1/2 会与 `deleteTask` 对照验证）。
- 事件全局 ID 顺序：本批所有 `goal_changed` 事件（按存活 taskID 升序）的 `task_events.id` 全部在前，所有 `parent_changed` 事件（按存活 taskID 升序）在后；每个存活行自身 `history(taskID:)` 的尾部顺序仍严格是 `goal_changed` → `parent_changed`。
- 乐观并发（`applyBatch` 的 `expectedRevision`）：解引用使存活行 `revision` 递增并落库 `COMMIT` 后，另一个进程若持有旧 `revision` 通过 `applyBatch` 提交 `expectedRevision` 写操作，会因 `revision` 不匹配收到 `conflict` 而非把已解除的关联静默覆盖回去。批内 `now` 与 `calendar` 来自同一 `withStoreTransaction` 时钟快照，不受事务中途真实时间流逝影响。
- 关联与归属非干扰：不级联物理删除关联日行动或子任务（它们保留原行、原 ID、原状态、原排期，仅关联字段置 NULL）；不动 `collections`、不动 `period_records`（复盘）与 `period_numbers`（数字）、不动未删且未被解除关联任务的其他字段（未被解引用任务的 `revision` 与 `position` 完全不变；被解除引用任务的 `position`、`status`、排期、清单归属均不变，仅目标/父关联、`revision` 和新增事件变化）；不修改 `tasks` 表结构，`AUTOINCREMENT` 主键不会因删除而复用旧 ID，`schemaVersion`/`user_version` 保持 `2`，仍为 5 张表。

### 7.3 存储层 SQL 与性能（防 N+1）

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

性能设计：对 N 个删除目标（典型 200–500）：

- 存在性快照读取 `O(⌈N/500⌉)` 次 `SELECT`（走主键索引）；
- 反查引用行仅 2 次 `SELECT`（按 500 分块即 `2 × ⌈N/500⌉` 次），分别走 `idx_tasks_goal`、`idx_tasks_parent` 索引，不是按每个被删 ID 各查一次（避免 N 次查询的 N+1）；
- 解除引用 UPDATE 为 `⌈K/500⌉` 条批量 `UPDATE ... WHERE id IN (...)`（K 为存活关联行数），而非逐行 N 条 UPDATE；
- `task_events` 需要逐行精确 `oldValue` 的事件插入仍逐条 `insertEvent`，但全部位于**单个 `BEGIN IMMEDIATE` 事务内**、参数全部绑定，无逐条事务提交/fsync 开销，本地 SSD 数百条插入在毫秒级完成。测试 8 对 300 个目标 + 200 个存活关联行动实测耗时并断言 `< 3.0` 秒（宽松上限防 CI 瞬时抖动，同时把实测 ms 打印/记录到测试日志与文档回填）。

## 8. CLI 设计

### 8.1 语法与参数校验顺序

命令语法：`lovelife [--json] delete <id> [<id>...]`。

参数处理顺序（严格遵守「先语法后业务、参数非法零调用 Core」）：

1. `CLIOptions.parse` 先行处理通用规则：`--json` 在首个 `--` 之前可重复且幂等；`--` 之后所有 token 都是字面位置参数（`CLIOptions` 配置 `allowNegativeNumberPositionals: false`，故 `--` 之前的 `-1` 被视为非法 flag 报 `usage`，而 `delete -- -1` 的 `-1` 是合法整数字面位置参数，进入 Core 后按不存在 ID 报 `not_found`）。
2. `TaskCommands` 的 `valueFlags` 与 `booleanFlags` 集合**不新增任何 flag**：`delete` 不支持任何命令专属 flag，任何 `values`/`bools`（如 `--title`、`--notes`、`--date`、`--clear` 或未知 flag）均报 `usage` exit 2。
3. `guard !options.positionalArgs.isEmpty else { options.usageError() }`：0 个位置参数（含 `delete --`）报 `usage` exit 2。
4. `allow(options, values: [])` 校验无 flag 后，用 `let ids = options.positionalArgs.map { parseID($0, options) }` **一次性解析全部 ID 字符串**：`Int64(raw)` 失败（如 `abc`、`1.5`、空串 `""`、超出 `Int64` 范围的大数）立即 `usage` exit 2。即使第一个 ID 不存在、最后一个 ID 拼错（如 `delete 999999 abc`），也在调用 Core 前报 `usage`，**绝不执行部分删除**。注意 `parseID` 本身非 throws（内部调 `options.usageError() -> Never`），`map` 结果类型直接是 `[Int64]`。
5. 按 `ids.count`（位置参数 token 个数，**不是**去重后的个数）分支：
   - `ids.count == 1`：调用既有 `service.deleteTask(id: ids[0])`，输出完全沿用 #20 原格式（保证单 ID 100% 向后兼容）。
   - `ids.count >= 2`：调用 `service.deleteTasks(ids: ids)`（Core 内部去重保序并严格原子校验），输出 `tasks: [TaskRecord]`。

### 8.2 `case "delete"` 与 `--help` 文本精确替换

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

`Sources/LoveLifeCLI/LoveLifeCLI.swift` 中**只替换 `usage` 多行字符串里的第 20 行 `delete` 帮助行**，替换后的整行精确文本（含前导两空格）为：

`  delete <id> [<id>...]               永久删除一个或多个任务（不可恢复；单 ID 返回删除前快照对象，多 ID 返回快照数组；Agent 删除前先 list/task 核对并确认）`

严禁改动第 4 行 `private let version = "0.1.0"`、`main` 调度或其他帮助行。

### 8.3 成功输出与错误/退出码契约

JSON 编码统一走 `CLIOptions.write` → `writeStatic`：`JSONEncoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]`、`dateEncodingStrategy = .iso8601`，末尾单个换行；非 JSON 走 `print(text)`。

| 场景 | `--json` stdout | 非 `--json` stdout | exit | stderr |
| --- | --- | --- | --- | --- |
| 单 ID 成功（1 个位置 token，如 `delete 5`、`delete 5 5` 除外见下） | **单个 `TaskRecord` JSON 对象**（删除前快照，`id`/`title`/`status` 等同 #20），**不是**长度 1 数组 | `已删除 #<id> <title>` 单行（`#` 后无空格，`#<id>` 后单空格），末尾一个 `\n` | `0` | 空 |
| 多 ID 成功（≥2 个位置 token，含重复 token 如 `delete 5 5`） | **`[TaskRecord]` JSON 数组**，元素顺序 = 输入 ID 去重后首次出现顺序，元素个数 = 去重后实际删除个数（`delete 5 5` 返回长度 1 的数组 `[{...}]`） | 每个被删任务一行 `已删除 #<id> <title>`，按去重后首次出现顺序以 `\n` 连接，末尾一个 `\n`（`delete 5 5` 只输出一行） | `0` | 空 |
| 参数/flag/空位置参数/非整数 ID 错误 | 空（0 字节） | 空（0 字节） | `2` | 非 `--json` 单行中文提示；`--json` 为 `{"error":"usage","message":"..."}` 单行换行 |
| 任一 ID 不存在/已删/`0`/`-- -1`（含多 ID 混入缺失） | 空（0 字节） | 空（0 字节） | `2` | `--json` 为 `error` = `not_found` 单行；**整批 ROLLBACK 零删除** |
| 存储/锁超时/触发器失败等 | 空（0 字节） | 空（0 字节） | `3`（`incompatible_database`/`invalid_backup` 等其他既有保护场景按既有 4 不变） | `error` = `storage_unavailable` 等对应码单行；整批 ROLLBACK |
| 输出编码失败 | 空 | 空 | `1` | `output_error`（沿用全局 `writeError`） |

标题清洗保证文本单行成立：`add` 与 `update` 已有 `invalid_title` 规则拒绝标题含换行，因此 `已删除 #\(task.id) \(task.title)` 每行严格对应一个任务，不会出现换行注入（`title` 内普通空格原样保留，格式仍为 `#<id>` 后一个固定单空格再拼原始标题）。

### 8.4 为什么 CLI 不强制自动备份，以及 Agent 安全批量删除规程

- CLI 不自动备份的原因：CLI 面向 Agent 与脚本，若每次 `delete` 都在库旁写文件，会破坏脚本对目录内容、`status.taskCount` 之外可预期文件集合的预期，并绕过桌面统一的「确认弹窗 + 自动备份保留 20 份」交互语义。`makeDeleteSafetyBackup` 虽设计为 `public`（便于测试与将来可选开放），但本任务只由桌面删除流程自动调用；CLI 用户/Agent 可在重大清理前显式执行 `lovelife backup --to <目录>`（既有命令）获得同样一致性的手动备份。
- **不扩展 `applyBatch` / `BatchOperation` 的理由**：`Models.swift` 禁改，且 `BatchRequest` 现有 6 种操作有明确的 `dryRun` 计划模式、`bestEffort` 部分提交与逐项 `expectedRevision` 冲突矩阵；把不可恢复的物理删除塞进去会让 `dryRun` 与 `atomic/bestEffort` 语义复杂化，也扩大 `invalid_batch` 面。独立 `delete <id> [<id>...]` 只有「单事务全成或全败」一种模式，配合缺失 `not_found` 整批回滚，语义最适合人工确认后的精确清理。
- **Agent 安全清理步骤（写入 `docs/architecture.md` 与 `README.md`）**：
  1. 先用只读命令核对范围：`lovelife --json list` 或 `list-tasks <listID>` / `day` / `week` 等获取候选 ID，必要时对每个关键 ID 用 `lovelife --json task <id>` 核对标题与归属。注意 **`task`、`list`、`list-tasks` 不支持 `--fields`**（传了报 `usage` exit 2）；只有 `day`/`week`/`month`/`range`/`overdue` 支持 `--fields`（最小投影示例 `--fields id,title`），需要投影减少外发字段时改用这些计划查询命令。
  2. 向主公/用户展示拟删的显式 ID 与标题清单并取得明确确认，由调用方（Agent 或脚本）自行收集这些**已确认的显式 ID**。
  3. 用参数数组方式调用（不拼接未转义 shell 字符串）：`["--json", "delete", id1, id2, ...]`（`--json` 放命令名前或后均可；ID 全为纯数字正整数时无需 `--`，若担心歧义统一写 `["--json", "delete", "--", id1, ...]` 亦可，多位置参数在 `--` 后同样支持）。
  4. 检查进程退出码必须为 `0` 且解析 stdout 数组核对返回的 ID 集合与预期完全一致；若 exit 为 `2` 且 stderr `error` 为 `not_found`，说明**整批一个都没删**，不要循环逐个盲目重试——先用 `list`/`task` 重新读取哪些 ID 已不存在（可能已被外部并发删除），向用户更新说明后，用更新后的显式 ID 清单重新发起一次删除；exit `3`（`storage_unavailable`）同样整批未删，先排查锁/权限再重读重试。

### 8.5 与既有脚本和 `--help` 断言兼容性核实

- `Scripts/check.sh`：`--help` 只 `grep -q 'lovelife'`，新 `usage` 首行不变，通过；`check.d` 循环 `for script in Scripts/check.d/*.sh; do ... sh "$script" "$cli"` 自动执行新建 `90` 脚本，主脚本零改动。`check.sh` 末尾运行 `git diff --check` 与 `git diff --cached --check`，故所有改动文件不得引入行尾空格或空白错误。
- `Scripts/check.d/85-task-delete.sh`：
  - 第 21 行 `"$cli" --help | grep -q 'delete <id>'`：新帮助行包含连续子串 `delete <id> [<id>...]`，其中 `delete <id>` 子串原样存在，**继续通过**。
  - 第 78 行原为 `expect_err 2 usage delete 1 2`：在新契约下 `delete 1 2` 是**合法多 ID 语法**，若库中不存在 ID 1 或 2 会走 Core 抛 `not_found`（exit 2 `not_found`）而非 `usage`。因此允许且仅允许改这一行为 `expect_err 2 not_found delete 999991 999992`：用两个确定不存在的大正数 ID 验证多 ID 请求进入 Core 后的 `not_found` 分支（`exit=2`、`stdout` 空、`stderr` 为 `not_found` 单行 JSON），既保留了原行「`delete` 对无效 ID 组合返回 exit 2 结构化错误」的覆盖意图，又不与多 ID 语法冲突。`85` 其余所有行（单 ID 快照、`--` 字面 `--` 前缀 ID、`usage` 的 0 参数/`abc`/`1.5`/溢出/`-1`/非法 flag 共 10 个负例、`not_found` 单 ID 与 `0`、解除关联、清理恢复初始 `taskCount`、`integrity_check`/`foreign_key_check`）经逐行核对全部在新实现下零改动通过。
- `Scripts/check.d/70-release-consistency.sh`：只断言 `version == 0.1.0` 与 `CFBundleShortVersionString = 0.1.0`，不使用 `delete`，测试全程在 `mktemp` 隔离库，**零改动通过**。
- `Scripts/check.d/60-protection.sh` 与 `ProtectionTests`：`makeBackup(toDirectory:)` 委托 `writeBackup(..., fileNamePrefix: "LoveLife")` 后文件名仍是 `LoveLife-yyyyMMdd-HHmmss[-N].sqlite`、目录权限与校验逻辑逐行一致，且 `90` 额外断言手动 `backup` 文件名匹配 `LoveLife-*` 且不匹配 `LoveLife-AutoDelete-*` 并 `restore` 成功，双保险守护重构无回归。

## 9. 测试与验收设计摘要

### 9.1 Core 单元测试（Swift Testing，共新增 16 项）

测试文件与函数名基准（两份文档逐字一致；使用 `import Foundation`、`import Testing`、`@testable import LoveLifeCore`，临时目录 UUID + `environment: ["LOVELIFE_DATA_DIR": directory.path]`、`timeZone` Asia/Shanghai，**禁用 `setenv` 改进程全局环境**，raw `SQLiteStore` 在 `do { ... }` 局部作用域内用完释放后再调 service，避免连接与写锁相互干扰）：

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

各测试核心断言摘要（完整可编译测试源码在 TDD 实施计划对应 Cycle 中给出）：

| 测试函数名 | 核心断言要点 |
| --- | --- |
| `batchDeleteRemovesAllTargetsAtomicallyAndPersistsAcrossInstances` | 混合普通/排期/已完成任务批量删除；返回快照与删除前 `service.task` 逐个相等（含 `revision`）且顺序与输入 `uniqueIDs` 一致；所有 `list`/`inboxTasks`/`dayPlan`/`listTasks` 查不到被删项；`status().taskCount` 精确减少 N；新建另一个 `PlannerService` 实例读取结果一致；对照等价图单删 `deleteTask` 的快照与关联事件语义一致 |
| `batchDeleteDetachesSurvivingGoalAndParentLinksWithOrderedEventsAndRevision` | 两个目标 G1、G2 同时作为目标与父任务（让外部行动 X 同时 `weekGoalID = G1, parentTaskID = G2`，另建单关联行动 S_goal、S_sub、无关行动 U）；一次 `deleteTasks(ids: [G1, G2])` 后：X `weekGoalID == nil && parentTaskID == nil` 且 `revision == before + 2`、`history` 最后两条依次 `goal_changed`（`oldValue == "\(G1)"`）与 `parent_changed`（`oldValue == "\(G2)"`）且 `occurredAt` 相等、`newValue` 均 nil；单关联行 `revision +1` 且对应事件精确；U 的完整 `TaskRecord` 与 `history` 条数完全不变；删后所有行 `status`/`position` 不变 |
| `batchDeleteWithinBatchParentAndGoalLinksDoesNotLeaveDanglingOrTouchDeletedRows` | 构造批内父子与目标关联（根父任务 `P1`、目标 `G1` 及二者的批内子行 `pChild`（`parentTaskID = P1`、`weekGoalID = G1`）三者都在删除列表中；存活外部关联行 `extSub`（父=`P1`）、`extAct`（目标=`G1`）、`extBoth`（目标=`G1`、父=`P1`）与保留行 `keepGoal`/`keepSub`）：`deleteTasks` 成功不抛外键错（批内父子互指不因 `IN` 行序触发 RESTRICT 失败）；所有被删 ID 均 `notFound`；存活行 `revision` 与 `history` 条数增量精确为 `+1/+1/+2` 与 `keepSub` 的 `+0`（`extBoth` 末尾两条事件依次为 `goal_changed`、`parent_changed` 且 `oldValue` 分别为 `G1`、`P1` 两个不同 ID）；本事务 `occurred_at = nowSeconds` 的 `goal_changed` 与 `parent_changed` 事件各恰为 2 条；`keepSub` 完整 `TaskRecord` 不变；`foreign_key_check` 为 0 |
| `batchDeleteDuplicateIDsAreDeduplicatedPreservingFirstOrderAndEmptyReturnsEmpty` | `deleteTasks(ids: [])` 返回 `[]` 且 `status`/`taskCount`/`task_events` 计数完全不变；`deleteTasks(ids: [b, a, b, c, a])` 返回 3 个快照且顺序严格 `[b.id, a.id, c.id]`，`taskCount` 恰减 3；随后重复删除其中任一已删 ID 抛 `.notFound` |
| `batchDeleteMissingAnyIDThrowsNotFoundAndRollsBackEntireBatchWithoutSideEffects` | 对 `[a, 999999999]`、`[999999999, b]`、`[a, 0]`、`[b, alreadyDeletedID]` 四种混合：`await #expect(throws: PlannerError.notFound)`；每次调用前后所有现存任务完整 `TaskRecord`（含 `revision`）相等、`task_events` 总行数不变、`status.taskCount` 不变；`deleteTasks(ids: [-1])` 同样抛 `.notFound` |
| `batchDeleteFailureRollsBackUnlinkEventsRevisionsAndTasks` | 先构造目标 G、父 P、指向它们的存活关联行 X1/X2（含双关联行）；注入 `BEFORE DELETE ON tasks WHEN OLD.id = <某被删ID>` `RAISE(ABORT)` 触发器 → `deleteTasks` 抛 `.storageUnavailable`，所有目标/关联行完整 `TaskRecord`、`history` 条数、`task_events` 总数与删除前逐项相等，`foreign_key_check` 为 0；drop 触发器后改注入 `BEFORE UPDATE OF week_goal_id ON tasks` 失败触发器再删 → 同样抛错且完全回滚；drop 后正常删除成功作为正对照 |
| `batchDeleteKeepsCollectionsPeriodRecordsNumbersPositionsAndSchemaVersion` | 建清单 L 与目录 F、周/月复盘文本与多个数字字段（含显式 `0`）、未删任务及其 position 记录；批量删除部分清单内任务与关联目标后：`listCollections(includeArchived: true)` 完全相等、`listTasks(listID:)` 仅少被删项且顺序按原 `position`、`periodRecord`/`periodNumbers` 前后相等、`status.schemaVersion == 2`、raw `PRAGMA user_version == 2`、`SELECT count(*) FROM sqlite_master WHERE type='table'` 与核心表数量口径不变（5 张业务表：`tasks`/`task_events`/`collections`/`period_records`/`period_numbers`）、所有被删 ID 不复用（后续新 `add` 的 `id` 大于所有已删 ID） |
| `batchDeleteLargeBatchPerformanceAndSQLiteIntegrity` | 300 个待删任务 + 200 个存活关联行动（带 `weekGoalID`/`parentTaskID` 混合，跨超过 500 参数场景另构造 600 条验证 500 分块正确性）：`ContinuousClock` 计时 `deleteTasks`，断言 300 规模耗时 `< 3.0` 秒（并在测试输出记录实测 ms），600 规模同样全部原子删除成功；raw 库 `PRAGMA integrity_check` 为 `ok`、`PRAGMA foreign_key_check` 0 行、`task_events` 无悬空 `task_id` |
| `deleteSafetyBackupDefaultsAndRetentionKeepLatest20OnlyMatchingPrefix` | 默认 `toDirectory: nil` 生成到 `<LOVELIFE_DATA_DIR>/Backups/AutoDelete`，目录权限 `0o700`、文件 `0o600`，文件名前缀 `LoveLife-AutoDelete-`；显式 `directory: "relative/bad"` 与含 NUL 字符串抛 `.invalidDirectory`；在自定义临时目录连续生成 23 份自动备份（同秒由 `-N` 区分），并在该目录预放干扰项：`LoveLife-20200101-000000.sqlite`（手动前缀）、`notes.txt`、一个旧 mtime 的 `LoveLife-AutoDelete-19990101-000000.sqlite`、一个名为 `LoveLife-AutoDelete-symlink.sqlite` 指向外部哨兵文件的符号链接、一个子目录；调 `keepLast: 20` 后：目录中恰有 20 个普通非链接的 `LoveLife-AutoDelete-*.sqlite` 文件且都是最新 20 份（人为旧 mtime 干扰文件被清掉而最新 20 个时间戳文件保留），手动 `LoveLife-...`、`notes.txt`、符号链接本身与外部哨兵目标、子目录及其内容全部完好；`keepLast: 0` 时也至少保留最新 1 份（`max(1, keepLast)` 生效） |
| `deleteSafetyBackupIsValidForRestoreAndRecoversDeletedTasksAndHasNoNonEmptyWAL` | 准备含未 checkpoint WAL 数据（通过 service 写任务、复盘、数字不手动 checkpoint）、关联任务：生成自动备份后断言文件存在、权限 `0600`、`info.schemaVersion == 2`、info.taskCount 等于备份前任务数、旁边**不存在** `path + "-wal"` 与 `path + "-shm"` 文件（自洽单文件）；随后批量删除部分任务并 `setReview` 改动复盘 → 调 `service.restoreBackup(fromFile: info.path)` 成功（直接复用正式 `restore` 预检与恢复实现），恢复后被删任务 `service.task(id:)` 精确回到删除前快照、`status().taskCount == info.taskCount`、复盘文本回到备份时点、`PRAGMA foreign_key_check` 为 0 |

预期测试总数：基线实测 **62 项**（本阶段两次 `swift test` 均 `Test run with 62 tests passed`），新增 16 项后预期 **78 项**（以第二阶段 `swift test` 实际输出为准，`README.md`/`docs/roadmap.md` 按实测值回填，不预写未实测结果）。

#### 本设计代码与测试契约的仓库外预验证结果（第一阶段已完成，未改仓库代码）

为消除「计划里写了没跑过的测试/SQL/脚本」的风险，第一阶段在仓库外临时目录（`/tmp` 下临时 SwiftPM 包与临时可执行文件）复制 Core 源码并放入本文指定的实现与测试做了真实编译与运行验证；**仓库工作区未因此产生任何代码或测试改动**：

1. **Core 全部 16 个新测试实测全绿**：在 `/tmp` 临时 SwiftPM 包（`LoveLifeCore` 用本文最终完整实现、`TaskSelectionState` 用本文完整实现、`Store+Deletion.swift` 用本文 7 个批量 SQL helper 实现）放入计划中完整给出的 `BatchDeletionTests`（10 项）与 `TaskSelectionStateTests`（6 项）完整源码，运行 `swift test` 实测 exit 0，输出 `✔ Test run with 16 tests passed`。
2. **Cycle 2 → Cycle 3 的红绿切分实测精确吻合**：在 `/tmp` 另一临时包中使用 Cycle 2 最小实现（仅去重/空返回/存在性快照 + 删事件/删行，不解除 goal/parent），放入测试 1、4、5（Cycle 2 集合）与 2、3、7（Cycle 3 集合）加全部 6 个多选测试运行 `swift test`：测试 1、4、5 与全部 6 个多选测试全部通过；测试 **2、3、7** 恰好 **3 项失败**，失败信息均为 `Caught error: storageUnavailable`（底层 `ON DELETE RESTRICT` 触发），最终输出 `✘ Test run with 12 tests failed after 0.127 seconds with 3 issues.`——与本文/计划写的 Cycle 2 绿集合和 Cycle 3 红集合、失败错误码逐字一致。
3. **预验证抓到并已解决的真实边界（批内自引用 RESTRICT 行序陷阱）**：第一轮冒烟中，批内行 `PChild` 的 `parent_task_id` 指向同批被删的 `P1` 且未清 `PChild` 自身外键时，`PRAGMA foreign_key_check` 在 `DELETE` 前为空（终态无违规），但 `DELETE FROM tasks WHERE id IN (...)` 仍抛 `FOREIGN KEY constraint failed`（`storageUnavailable`）。原因：SQLite `ON DELETE RESTRICT` 在单条 `DELETE` 内按行扫描即时触发，删到 `P1` 时 `PChild` 可能尚未删到。已在 `Store+Deletion.deleteTaskRows` 中落地修复（删行前先把本批待删行自身的 `week_goal_id`/`parent_task_id` 置 NULL，不增 `revision`、不动存活行），重跑全部 16 测试与冒烟全绿。
4. **CLI `90` 与 `85` 脚本预验证**：`90` 脚本全文通过 `sh -n` 与内嵌 Python `compile()` 检查；在基线 `lovelife` 上运行 `90` 实测 **exit 1（红）**；用链接同一批真实 Core 实现但模拟新 CLI 参数/JSON/帮助行契约的临时 `/tmp` 包装器运行 `90`，实测 **exit 0** 并输出 `LL #23 batch delete CLI checks passed.`；将 `85` 仅第 78 行按本文规定改为 `expect_err 2 not_found delete 999991 999992` 后在同一模拟新契约 CLI 上运行，实测 **exit 0 全绿**。预验证日志保存在仓库外 `/tmp/ll23-doc-repro/precheck/`（`ll23-pkg-full-test.log`、`ll23-pkg-cycle2check-test.log`、`ll23-core-smoke-run.log`）。

5. **本轮审阅修订对预验证说明的补充（R12）**：按审阅裁决在 `90` 的 `usage` 负例矩阵中 `expect_err 2 usage delete 1 --clear-notes` 之后新增一行 `expect_err 2 usage delete 1 --fields id`（纯 CLI 参数负例：`--fields` 不在 `TaskCommands.valueFlags` 白名单内，`allow(options, values: [])` 直接报 `usage` exit 2、stdout 空、零写库）。该新增行属于纯参数校验、不改变 Core 签名与任何业务实现，因此不新增第 17 个 Swift 测试、`swift test` 预期总数仍为 62 + 16 = **78**；第一阶段预验证实测（全绿 `90` 与全绿 `85`）跑的是加该行之前的同版脚本其余断言，实现阶段 Task 6 会对包含这一行的完整新版 `90` 实跑红绿与 `Scripts/check.sh` 全量验证。

### 9.2 CLI 验收脚本 `Scripts/check.d/90-task-delete-batch.sh`

- 编号选择：现有 `Scripts/check.d/` 编号为 `10, 20, 30, 40, 60, 70, 80, 85`（无 `90`），`Scripts/check.sh` 通过 `Scripts/check.d/*.sh` 字典序 glob 自动执行，`90` 排在 `85` 之后、独立临时库互不干扰；`90` 设为可执行（`chmod +x`），POSIX `sh`、`set -eu`，不在脚本内使用 bash 数组，解析 JSON 数组统一用 `/usr/bin/python3`（`jget` 辅助）。
- 覆盖断言（完整脚本源码内嵌于实施计划 Task 6）：
  1. `--help` 精确包含 `delete <id> [<id>...]`（`grep -F`），`--json version` 仍为 `0.1.0`。
  2. 单 ID `--json` 返回对象（非数组）且字段等于删除前快照、文本模式输出精确单行 `已删除 #<id> <title>`、删后 `task` 报 `not_found`。
  3. 多 ID 非排序输入 `delete id3 id1 id2`：JSON 数组长度 3、顺序精确 `id3, id1, id2`、快照标题匹配、被删 ID `task` 全 `not_found`、未选任务保留；多 ID 非 JSON 文本逐行精确匹配。
  4. 重复 ID `delete x x x` 返回长度 1 数组、`taskCount` 只减 1；参数 `usage` 负例矩阵（0 参数、`abc`、`1.5`、溢出、`-1`、`-- ""`、混合 `999999 abc` 证明语法错误优先、`--unknown-flag`、`--title`、`--notes`、`--clear`、`--clear-notes`、`delete 1 --fields id`（`--fields` 不是 `delete` 的合法 flag））全部 exit 2 `usage`、stdout 0 字节、stderr 单行且执行前后任务数与内容完全不变。
  5. `not_found` 严格回滚矩阵：`delete 999999`、`delete 0`、`delete 999991 999992`、`delete -- -1`、存在 ID 与 `999999` 前后混排、`[a, 0]`、混入已删 ID——每次均 exit 2 `not_found`、stdout 空、目标行 JSON 与删除前逐字节相同、存活关联行 `weekGoalID` 与 `revision` 不变、`task_events` 总行数不变。
  6. 批量解除关联与非干扰：存活 `goal_changed`/`parent_changed` 事件 `oldValue` 与 `revision +1/+2` 正确、批次内互指行正常删除、存活关联任务不物理删除、清单/复盘/数字/`user_version` 不变、`integrity_check = ok`、`foreign_key_check` 为空。
  7. 手动 `backup --to` 文件名仍为 `LoveLife-*.sqlite` 而非 `LoveLife-AutoDelete-*`，`restore --from` 成功（守护 `writeBackup` 重构）。
  8. 120 条显式 ID 批量删除一次完成并精确恢复初始 `status.taskCount` 与基线 `list` ID 集合。

### 9.3 桌面 GUI 验收硬性规则（不用单元测试冒充 UI 证据）

- 遵守根 `AGENTS.md`：桌面无独立测试 target（不改 `Package.swift`），采用「`swift build --product LoveLifeDesktop` + `Scripts/build-app.sh` 编译门禁 + 隔离临时库真实桌面交互核对清单 + 截图证据」。

桌面与根因证据的三层边界（两份文档统一如实口径）：① **基线根因复现证据已齐**：在解锁会话中对未改动的基线 App 用隔离临时库完成了真实鼠标/键盘事件、AX 读取、`NSWindow.sendEvent` spy、纯坐标 `hitTest` 与 `hitTest` 单变量可逆替换实验及截图 00–21（详见 §3）；② **小样验证边界**：`List` `.listStyle(.plain)` 卡片小样（模式 6）已编译并验证卡片内输入框与单个按钮可真实点击，窗口根确认弹窗小样只验证了**同步提交与简化绑定 setter**，模式 6 只证明基础卡片容器可行、小样弹窗未验证生产的异步 `Task` 闭包、值类型快照传参与生产完整 `TaskDetailView` 多控件矩阵；③ **完整桌面补丁整窗 GUI 复核尚未完成**：因当时桌面锁屏，完整桌面补丁的整窗真实事件矩阵**尚未实测通过**，必须在第二阶段实现后、屏幕解锁且 `axq session` 输出 `locked=0 trusted=1` 时跑通 D 子清单、R 子清单与 G01–G34、G36–G39（含 G21b 与 G38 子项；G35 编号留空未使用，共 39 项场景条目） 全部真实事件核对，未跑通前不得写成已实测通过。

- **真实事件铁律（源于 §3.3 H0 教训）**：被测对象本身的触发——详情「删除任务…」按钮、多选摘要「删除 N 个任务…」按钮、右键菜单与菜单项点击、Shift/⌘ 点击行（含标题文字区域）、`⌘A`/`Esc`/`⌘R` 键盘、弹窗「取消」「永久删除」与 Esc——**必须使用 `CGEvent`（投递 `.cghidEventTap`，鼠标 `clickState` 显式为 1）或系统级真实键盘事件驱动**，并用数据库/CLI/AX 树变化核对结果。`AXPress` 只允许用于准备侧栏导航等非被测准备动作，或 G38-b 专门验证「`AXPress` 不继承鼠标残留修饰键」的负面对照（不作为按钮鼠标可点证据），严禁用 `AXPress` 点击被测删除按钮/菜单项冒充鼠标可点。
- 启动与 PID 捕获统一规则（与实施计划 Step 11.2 逐字同一套代码块）：直接以子进程启动本工作区构建出的可执行文件并取 `$!` 作为精确 PID，不用 LaunchServices 复用实例或进程名模糊匹配，并立即断言 `ps` 输出命令路径精确等于 `$APP_EXEC` 且数据库落在临时 `LL_DATA_DIR`：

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

- 隔离红线：一律只用本工作区 `Scripts/build-app.sh` 构建的 `.build/LoveLife.app` 配合独立临时 `LOVELIFE_DATA_DIR` 与虚构数据。绝不启动、激活、`kill`、点击或操作 `/Applications/LoveLife.app` 及其进程（激活非测试 App 进行非前置对照时只允许激活系统 `Finder`），绝不读写默认日常库。
- 锁屏与点击保护：任何鼠标/键盘投递前都先检查屏幕未锁（`gui_driver` 内部每次投递前自检 `CGSSessionScreenIsLocked`，非未锁即退出码 4 且不投递）；点击点最上层 `layer == 0` 窗口 owner 必须等于测试 PID。
- `gui_driver` 关键投递与锁屏自检代码（与实施计划中的完整源码逐字对应）：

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


G38-b 非鼠标路径规则（与计划 G38 规则原文逐字一致）：

> G38-b（非鼠标路径不取残留修饰键）：先普通点击第 1 行建立单选与锚点；随后用 `gui_driver` 带 Shift 的真实点击（`click` 支持 flags 参数时）或脚本先按住 Shift 点击确认不触发行 tap 的非行空白区域再松开（确保这一步确实产生了 Shift 的 down/up 鼠标事件、且未改变当前选中行，仍停在第 1 行）；紧接着通过 `AXUIElementCopyActionNames` 只读检查第 5 行目标链（`AXStaticText` 文本元素及其祖先容器）上哪些元素实际声明支持 `AXPress`：
>
> - **若存在支持 `AXPress` 的元素**：只对声明支持的元素调用 `AXUIElementPerformAction(..., "AXPress")` 并断言返回 `kAXErrorSuccess`，再核对界面收敛为第 5 行单选（详情为第 5 行、无多选摘要）。
> - **若自绘行链没有任何元素支持 `AXPress`**：如实记录「自绘行 tap 未暴露 AXPress 动作」；调用 `AXUIElementPerformAction` 预期返回非 `kAXErrorSuccess`（如 `actionUnsupported`），并断言界面仍停留第 1 行、无多选摘要；同时以代码审查核对 `consumeClickModifiers()` 的 `currentEvent.type == .leftMouseUp` 守卫、读后即清与 runloop 过期清理逻辑，作为非鼠标路径不读取残留凭据的依据。
>
> 两种分支都不得把「AX 动作不支持」误判为修饰键凭据泄漏，也不得在未实际触发第 5 行选中时声称已触发。执行工具统一使用本计划在 Step 11.1 定义的 `axact` 小工具（源码与 `swiftc` 编译命令已在 Step 11.1 写明，不使用任何未定义子命令）：先运行 `"$AXACT_BIN" actions "$LL_PID" "<第5行标题>"` 输出目标链各元素的 `AXActionNames` 与 `HAS_AX_PRESS`/`FIRST_PRESS_IDX`，按对应分支只对声明支持的 `FIRST_PRESS_IDX` 层或链上索引 0 层调用 `"$AXACT_BIN" press "$LL_PID" "<第5行标题>" <索引>`，读取其打印的 `error_raw`/`is_kAXErrorSuccess` 判定结果，再按上面分支核对界面选中与详情。

- 截图：只用非交互 `screencapture -x -o -l <windowID>`（窗口号按测试 PID 精确取）或 `-R`，严禁 `-W`。截图只含虚构数据，存于仓库外 `$LL_SHOT_DIR`，不入 Git；Draft PR 按仓库先例在正文说明截图目录与协调者跟踪事项附件，不提交二进制截图文件。

## 10. 负责文件白名单（实现阶段硬边界）

白名单分「允许新建」「允许修改源码与脚本」「允许修改文档」「只读禁改」四类。未列入前三类的路径一律不得改动；验证白名单用 `git status --short` 与 `git diff --name-only`（加上未跟踪文件列表）逐条核对。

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

白名单计数核对式：23 = 5 新建 + 12 源码/脚本 + 6 文档（即新建 5 个、修改源码与脚本 12 个、修改文档 6 个，共 23 个允许路径）

白名单规模汇总：**允许新建 5 个、允许修改源码与脚本 12 个、允许修改文档 6 个**（合计 **23** 个允许路径，即 5 + 12 + 6 = 23）。经审阅定稿：`InboxView.swift`、`ListTasksView.swift`、`DayPlanView.swift` 已核实零改动足够而列入只读禁改；`Sources/LoveLifeDesktop/ProtectionMenuView.swift` 按审阅 B5 移入允许修改，并经代码审阅收尾扩展禁用/守卫含 `isSavingReview`（与恢复相关按钮禁用含 `isBusy`/`isSavingReview`/弹窗状态，非静默恢复守卫提示与恢复后复盘代际作废/基线重置配合）。

文档回写的公共精确口径（与实施计划 Step 10.1 逐字相同）：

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

## 11. 交付后运营收尾（由 Siri 执行，不属于 Worker 代码任务）

存量日常库中主公提到的约 200 条测试残留任务（如名为 `task N` 的项）**不在本任务代码与测试中清理**。Worker 代码里禁止出现按标题模式自动批量删除的逻辑，测试也只操作 `/tmp` 隔离库。PR 经负责人同意合并并重新安装后，由协调者 Siri 按以下运营步骤处理：

1. **先备份日常库**：确认正式桌面 App 已关闭或不处于写入冲突，执行 `lovelife backup --to <用户确认的备份目录>`（或桌面「本机保护 → 备份到本机目录…」）生成一份手动备份（文件名 `LoveLife-...`，不会被 `Backups/AutoDelete` 的保留策略清理），并记录备份路径与 `taskCount`。
2. **生成候选并人工核对白名单**：只读查询日常库（用 `LOVELIFE_DATA_DIR` 指向默认库读取前再次确认只读 `list`，不运行任何写 SQL），列出候选测试残留任务（ID、精确标题、创建时间、所属清单/日期/状态）；由 Siri 逐条与已知测试批次记录核对，形成**显式 ID 白名单**。所有非测试真实任务（包括但不限于名字里含数字但属真实工作的任务）一律保留，绝不凭 `title LIKE 'task %'` 在 SQL 里直接删。
3. **向主公展示拟删清单并取得明确确认**：向主公展示总数、分组抽样标题与完整 ID 清单摘要（必要时附完整清单），说明关联的日行动与子任务不会被物理删除只会解除归属、删除前备份位置；等主公明确回复确认后才继续。
4. **先再做一次删除前手动备份，再执行显式 ID 删除**：用参数数组调用 `lovelife --json delete -- <id1> <id2> ...`（按每批不超过 500 个显式 ID 分批，每批独立严格原子；若希望与桌面同级的自动备份，也可先在桌面保留 20 份机制下操作——运营上直接调手动 `backup` 更直观）。任一批返回非 0（特别是 `not_found`）立即停止后续批次：该批已整批 ROLLBACK 零删除，先重读库核对 ID 状态，报告主公后再决定是否重试，绝不循环逐个硬删跳过错误。
5. **核对结果**：比对 `lovelife --json status` 的 `taskCount` 减少量与确认删除数量一致、`lovelife --json list` 中拟删 ID 全部消失而保留白名单外真实任务一个不少、抽查保留任务的标题/备注/排期与复盘数字未变，并向主公汇报备份文件路径以便误删时恢复。

## 12. 风险与缓解

| 风险 | 影响 | 缓解措施 |
| --- | --- | --- |
| `TaskDetailView` 改 `List` 后默认行高/分隔/insets 与旧卡片视觉略有差异，或列表行内出现选中色 | 外观小偏差 | `.listStyle(.plain)` + `.listRowSeparator(.hidden)` + `.listRowBackground(Color.clear)` + 显式 `listRowInsets`；隔离库真实截图核对 `1120×700` 与 `920×560` 两种窗口尺寸；只微调 insets 数值并记录偏差 |
| macOS 27.3 特定 `PlatformGroupContainer` 行为在未来系统升级变化，或周/月 `DisclosureGroup` 内手势焦点边界 | 鼠标点击或右键选中偶发失效 | 已用 A/B 证明根因与容器替换有效；`TaskSelectionSummaryView` 同样用 `List`；GUI 验收硬性要求五类视图（含周/月 `DisclosureGroup` label 行与展开关联行动行）全部用真实鼠标点击逐项实测，不用 `AXPress` 替代 |
| 多选状态与侧栏切换、`refresh`、`selectTask` 交互复杂导致状态不一致 | 高亮与详情不一致或空转圈 | `taskSelection` 变化收敛集中在 `PlannerStore` 少数方法内，配套纯状态机 6 项单元测试；`PlannerView` Inspector 分支显式覆盖多选摘要/加载/匹配详情/重试/空态五种分支；GUI 清单含外部 CLI 删选中项 + `⌘R`、多选中途切侧栏、弹窗开着按 `⌘R`/外部归档等场景 |
| 自动备份目录被占为同名普通文件、权限不可写或磁盘满 | 无法生成安全备份 | fail closed 直接中止删除、0 写库，主区横幅红字显示带磁盘空间与 `Backups/AutoDelete` 权限/同名文件排障指引的固定提示加技术原因（原选中与详情保留）；GUI 清单 G06 用临时 `LOVELIFE_DATA_DIR` 下预先把 `Backups` 建成普通文件注入失败，实测确认目标任务与选中状态保留 |
| 备份清理误删用户手动备份或外部文件 | 数据保护文件丢失 | 只枚举专用 `Backups/AutoDelete` 目录（或显式传入的专用测试目录）顶层，限定完整前缀 `LoveLife-AutoDelete-` + `.sqlite` 后缀 + 普通文件非符号链接，保留前 20 份；测试 9 专门放手动前缀文件、符号链接、子目录与外部哨兵验证零误删 |
| 大 `IN` 列表触发 SQLite 变量上限或拼 SQL 注入 | 大批量失败或安全问题 | 固定每 500 个 ID 分块、全部 `?` 占位 + `sqlite3_bind_int64` 绑定、ID 类型本身为 `Int64`；测试 8 覆盖 600 条跨分块场景并做 `integrity_check`/`foreign_key_check` |
| 右键 `rightMouseDown` 监听与 `.contextMenu` 构建时序 | 菜单项标题 N 与实际删除目标不一致 | 菜单标题与动作共用 `contextDeleteTargetIDs` 纯计算函数，且 `handleRowRightClick` 同步在本地监听器内更新 `taskSelection`；GUI 清单专门测「先多选 3 项 → 右键其中 1 项 → 看菜单显示「删除 3 个任务…」→ 确认删 3 项」与「多选 3 项 → 右键第 4 行未选中项 → 菜单显示「删除任务…」且只删第 4 行」两组交叉场景 |
| 多选行按 `Esc` 与弹窗/详情 `onExitCommand` 冲突 | Esc 误关详情或误清选择 | 行 `Esc` 仅在 `isFocused && selectedIDs.count > 1` 时返回 `.handled`；`count <= 1` 行返回 `.ignored` 不跨子树触发详情 `.onExitCommand`（详情内 Esc 只由焦点在详情控件时触发）；弹窗打开时键盘焦点在模态弹窗上由弹窗消费 Esc（基线实测 Esc 只关弹窗，改窗口根后 G02 复验确认 Inspector 不被连带关闭） |

---

## 实现与偏差记录（实现阶段回填）

- **契约一致性声明**：契约无偏差，全部 Core/CLI 公开与内部签名、类型名（`TaskSelectionState`、`PendingDeleteItem`、`makeDeleteSafetyBackup`、`deleteTasks`/`deleteTasksIn`）、CLI 参数与 JSON 结构、错误码（`PlannerError` 保持 18 个 case、`schemaVersion`/`user_version` 保持 2、`version`/`CFBundleShortVersionString` 保持 `0.1.0`）、23 文件白名单与测试函数名均按定稿契约实现。设计与计划共享的 22 个 Swift 代码块保持逐字一致。
- **代码落位说明（非语义微调）**：
  1. `TaskRowView` 行内「上移」「下移」按钮 `.disabled` 在原有 `index == 0` / `index == orderedIDs.count - 1` 之后以 `|| store.taskSelection.selectedIDs.count > 1` 形式追加多选禁用条件（与左侧勾选按钮同口径，语义与 Step 9.1 完全一致）。
  2. 详情与多选摘要卡片 `listRowInsets` 当前保持定稿值 `EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16)`，尚未微调；待屏幕解锁后在真实窗口（`1120×700` 与最小 `920×560`）按 Step 8.1 核对卡片间距与首屏删除按钮 AX 坐标，若微调将同步改两份文档该数值并回填截图证据。
  3. `PlannerStore` 新 `select(_:)`、`selectTask(_:)`、`refresh()` 已整体替换基线同名旧实现，旧桌面包装方法 `deleteTask(id:)` 已删除；`setError`/`clearError`/`runMutation`/`saveReview`/`folderTree`/`writeReview`/`updateReview`/`makeDetail`/`loadDetail` 等基线方法均保留单份。`TaskRowView.swift` 未新增 `import AppKit`（现有 `import SwiftUI` 即可解析 `NSEvent`/`NSView`/`NSApp`，编译已验证）。
- **测试与自动门禁实测**：严格按计划 Task 1→6 顺序逐 Cycle 先红后绿（Cycle 4 保护性测试如实记录首跑即绿，无伪造红），累计测试数实测 `68 → 71 → 74 → 76 → 78`（基线 62 项测试与断言零改动），300 条批量删除实测毫秒级（断言阈值 `< 3` 秒，历次实测约 11–48 ms）。纯 CLI 子脚本 `10/20/30/40/60/70/85/90` 均 exit 0（`85` 仅第 78 行 1 行 diff，`70` 零改动），`STATIC_TASK7_CHECKS_OK` 与 `STATIC_TASK9_CHECKS_OK` 通过，`Scripts/build-app.sh` exit 0。
- **GUI 未验证边界（不冒充实测）**：截至本记录回填时，会话 `axq session` 输出 `locked=1 trusted=1`（`CGSSessionScreenIsLocked=1`，屏幕锁定）。按安全闸硬规则未投递任何鼠标键盘事件、未启动桌面 GUI 做点击验收；因此 D1–D15、R1–R6、G 矩阵全部 39 项场景条目（含 G21b 与 G38-a/b 分支）、含 `80` 的 `Scripts/check.sh` 一次完整全绿与 PR 8 张截图均**留待解锁会话（阶段 B）实测**，实测结果将在解锁执行后补记。

- **代码审阅收尾返修同步说明（2027-01-02，Siri 集中代码审阅后定点返修）**：上述 `PlannerStore` 签名/成员实现块、`refresh()` 块、`PlannerView` 弹窗块、`ProtectionMenuView` 块、`makeDeleteSafetyBackup` 块及文案表、G07 相关口径、白名单行均已按本次返修后的代码同步更新，仍保持 22 个共享 Swift 块在两份文档中逐字一致。修订点：① `refresh()` 改 `-> Bool?`（被更新 `refreshGeneration` 取代返回 `nil`、成功 `true`、真实失败 `false`）；② `confirmPendingDelete` 抛错统一为「永久删除失败，本次未删除任何任务…」两模板（代码已核实 `service.deleteTasks(ids:)` 经 `withTransaction` 单 `BEGIN IMMEDIATE` 事务执行，所有抛错含 `notFound` 均 `ROLLBACK` 零提交），仅在 `refreshed == false` 时提示刷新失败并保留 `isShowingStaleData`，`nil` 交更新刷新处理；③ 新增 `lastRenderedDeleteItems` 与 `displayDeleteItems` 供弹窗渲染防关窗动画闪 0，确认按钮闭包仍捕获 `store.pendingDeleteItems`；④ 恢复相关按钮与 `restore` 守卫加 `store.isSavingReview`，`resetAfterBackupRestore()` 递增 `reviewSaveGeneration`、复位 `isSavingReview = false` 并重置复盘草稿/基线字段；⑤ `makeDeleteSafetyBackup` 裁剪循环加 `guard old.url.path != info.path else { continue }`；⑥ 清理 `TaskSelectionStateTests.swift` 末尾空行使 `git diff --check` 通过，并修正 `architecture.md`/`roadmap.md` 口径。相对本次返修同步后的契约代码块无偏差。

### 主公人工桌面验收与代码审阅收尾结论（2027-01-02）

- **定稿版本与代码集中审阅返修**：代码集中审阅与定点返修已完成，主公手测定稿代码 commit 为 `e9859f6a2238dc5d3973a5dce4fe72ebeef2f1d3`（返修 commit `b333a6d`、`e9859f6` 已修完 `git diff --check` 空白门禁、`refresh() -> Bool?` 取代态误报、弹窗 `displayDeleteItems` 关窗渲染保护、恢复复盘竞态保护、备份裁剪跳过当前份与文档口径）。此后仅有文档验收结果回填提交，无产品代码改动；版本保持 `0.1.0`、`schemaVersion`/`user_version` 保持 2、`PlannerError` 保持 18 个 case。
- **自动门禁结果**：全量 `swift test` 78 项通过（原基线 62 项零改动 + 新增 16 项），纯 CLI 子脚本 `60`/`70`/`85`/`90` 通过，桌面真实鼠标脚本已测通过 R1–R4（标题连续点击、右键菜单、单条确认删除+自动备份、五类视图右键），`git diff --check fa1d66e HEAD` exit 0、23 路径白名单核对通过。最终文档回填提交上完整实跑 `Scripts/check.sh` exit 0（日志含 `Test run with 78 tests passed` 与末尾总结行 `CLI JSON, persistence, integrity and exit codes passed.`），`swift build` exit 0，Step 7.2/9.2/10.3 静态与白名单 Python 检查均 exit 0，`! grep -R -F '|| true' Scripts/check.d` 通过（Step 10.3 据此补勾 `- [x]`）。
- **主公人工桌面手测环境与结论**：主公人工手测全部通过（覆盖清单中的 Shift/⌘ 组合、右键/批量删除、自动备份恢复、关联保护、归档只读、最小窗口等核心项）；外部删除后按 `⌘R` 刷新属既定设计口径并已实测确认。实测时间为 2027-01-02 上午约 09:16–09:40；环境为主公使用协调者按 `e9859f6` 构建并独立签名的隔离测试副本（独立 Bundle ID `local.lovelife.manualtest`、显示名 `LL23手测副本`），连接完全隔离的临时数据目录（预置 222 条收集箱 `测试-`/`保留-` 对照任务及清单、日周月、关联、逾期、归档样例），全程未触碰默认日常库与 `/Applications` 正式 App。
- **主公人工手测覆盖明细**：Shift/⌘ 物理修饰键组合与时机（含冷启动 Shift、范围连选、跳选剔除、多选保护）、标题单击与首屏详情删除入口、右键取消与单条确认删除（含关窗不闪 0 文案检查）、右键批量删除与计数一致、删除前自动备份生成与「从备份恢复」整库回滚（备份后新增项被回滚）、详情关联跳转后刷新不误清与 `List` 内 Toggle/Picker/DatePicker/弹窗可点、输入框 `⌘A` 不抢焦点、删除目标/父任务只解除归属而不连带删日行动与子任务、已归档只读禁用提示、最小窗口布局与大清理体验。
- **`⌘R` 外部删除刷新口径说明**：主公在测试过程中通过终端 `lovelife delete` 外部删除后观察到界面行仍在，经核实为「CLI 外部写入后桌面按设计需刷新（`⌘R`）重读」的预期缓存刷新口径；主公按下 `⌘R` 后该行立即消失，确认非缺陷。主公最终明确确认「手测全部通过」（原话确认刷新后消失、手动删除无误、手测全部通过）。
- **脚本 D/G 全量未执行边界（诚实区分）**：脚本 D1–D15 与剩余 G 合成事件矩阵（及 R5–R6 脚本项）因窗口跨桌面 Space 激活受限、测试驱动器占用鼠标影响负责人使用电脑而未全量执行，中止时产品代码零改动。**脚本 D/G 全量合成事件矩阵未完整执行，改由主公人工真实鼠标手测替代并通过**，不写为「G01–G39 脚本全部通过」，也不把任何未以脚本执行的矩阵项勾选为脚本 `- [x]`。
- **计划勾选与视觉参数最终口径**：计划中 D/G 合成事件相关 Step（Step 8.1、8.2、9.2、11.1、11.2、11.3）及未单独全量脚本化勾选的 Step 6.4、11.4 均保持 `- [ ]` 不勾选，并已在旁边注明「已由主公人工真实鼠标验收通过替代，脚本未全量执行」（Step 6.4/11.4 另注明自动门禁或提交/PR 实际状态）；唯一补勾 `- [x]` 的是已机器实测通过的静态/白名单检查步骤 Step 10.3。`listRowInsets` 最终保持 `EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16)` 未微调，主公人工手测已核对首屏入口与最小窗口布局通过。上方阶段 A 锁屏期的「GUI 未验证边界/待解锁/顺延」注记均为当时历史记录，最终验收状态以本小节为准。Draft PR #25 保持 Draft，本轮回填不 push，转 Ready、合并与 Issue #23 关闭均留待主公决定。
