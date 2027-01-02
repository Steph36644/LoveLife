# v0.1 规划与验收

**v0.1 清单内能力已实现。** T1–T6 已通过 PR #11–#16 合入主线；T7（工单 #10 / Draft PR #17）完成桌面保护入口、跨进程总验和文档回写。当前自动验收为 78 项 Swift 测试及 `Scripts/check.sh` 全部子脚本通过，桌面产品构建和 `.app` 打包通过。桌面真实点击、系统文件面板、二次确认弹窗与截图仍需在解锁且具备屏幕录制权限的 GUI 会话人工补验，不能据此记为人工实测通过。

## 业务约定

- 收集箱承接快速添加。需要时再建文件夹和子文件夹，名称和领域由用户决定。任务可有备注、单日或日期范围，可完成、取消或显式改期。
- 昨日未完成的单日任务保留原日并标为逾期，今日不混入该任务，不自动顺延。日期范围在起止日及其中各日可见。外部 Agent 可经 CLI 显式按日期查改，应用不内置晨间流程。
- 在日计划中可直接选取并关联周任务。同一任务在多个视图共享 ID、内容和状态。独立子任务有自己的 ID、状态和关联，避免把一次引用复制成两项工作。
- 日、周、月各有清单，复盘可留空。财务和可选数字字段仅按周、月记录，缺失与 0 独立表达。真实数据及备份只保存在本机。
- 多级任务树、习惯、重复任务、季度和年度规划、多端支持留待以后。

## 实施与验收状态

| 任务 | 实现落点 | 状态 | 核心验证依据 |
| --- | --- | --- | --- |
| A 模型与日期契约 | T1，Issue #4 / PR #11 | 已实现（v0.1） | `DatesTests`、`MigrationsV2Tests`、`PlannerServiceTests`；民用日、ISO 周一、DST、Schema v2、拒库字节保护。 |
| B 收集与组织 | T2，Issue #5 / PR #13 | 已实现（v0.1） | `OrganizationTests`、`check.d/20-organization.sh`；目录 CRUD、成环拒绝、归档、归类保持排期与关联。 |
| C 日周排期 | T3，Issue #6 / PR #14 | 已实现（v0.1） | `SchedulingTests`、`check.d/30-scheduling.sh`、T7 `sundayNightScenarioEndToEnd`；同一 ID、范围、逾期、改期痕迹、目标与一层子任务。 |
| D 清单与复盘 | T4，Issue #7 / PR #12 | 已实现（v0.1） | `PeriodTests`、`check.d/40-periods.sh`、T7 `rescheduleCompletionAndPeriodIsolationEndToEnd`；周期隔离、空复盘、0/小数/缺失、拒日数字。 |
| E 桌面操作 | T5，Issue #8 / PR #16；T7 补保护入口 | 已实现（v0.1），GUI 待补验¹ | `swift build --product LoveLifeDesktop`、`Scripts/build-app.sh` 通过；Store 状态规则经代码审查与临时库验证。真实窗口交互仍需人工复核。 |
| F 显式 Agent 操作 | T1–T4、T6（Issue #9 / PR #15）、T7 总验 | 已实现（v0.1） | `ProtectionTests`、`check.d/60-protection.sh`、`check.d/70-release-consistency.sh`；批量 dry-run/确认、版本冲突、六进程并发、精确 JSON 键集与失败退出码。 |
| G 本地保护与联调 | T1、T6、T7（Issue #10 / Draft PR #17） | 已实现（v0.1），GUI 待补验¹ | `MigrationsV2Tests`、`ProtectionTests`、`protectedStoreLifecycleEndToEnd`、`70-release-consistency.sh`；旧库升级、WAL 备份、恢复一致性、损坏/非空 WAL 伴随文件拒绝且原数据不变。 |

### 增量交付：桌面一键安装与应用图标（Issue #18）

- **非美术部分已实现并自动验收**：`Scripts/build-app.sh` 集成 10 尺寸 `AppIcon.icns` 打包、`CFBundleIconFile` 与严格签名验证；新增 `Scripts/install-app.sh`（默认 `/Applications/LoveLife.app` + 桌面经典 Finder 替身 `~/Desktop/爱生活`，支持 `--dest-dir`/`--desktop-dir` 覆盖，无 `sudo`、含冲突保护与回滚）；新增 `Scripts/check.d/80-desktop-icon-launcher.sh` 由 `Scripts/check.sh` 自动执行（资产/iconset/icns 契约、参数与 CR/LF/TAB 负例、幂等与冲突保护、悬空替身替换、隔离库 `open -n --env` 启动与跨进程一致性）。
- **正式图标已接入**：`Assets/Icon/AppIcon-1024.png` 已替换为**主人在 Figma 绘制的正式图标**（960×960 原稿重采样至 1024×1024 的 RGBA PNG），并已验证打入 `.app` 的 `AppIcon.icns` 为正式图标。
- **实测结果**：换入正式图标并同步含 #20 删除功能的主线后，`swift test` 62 项全绿、`Scripts/check.sh`（`10`–`85` 全部子脚本含 `80` 与 `85`）与 `Scripts/build-app.sh` 全通过；沙箱安装替身为标准 `com.apple.alias-file`、`resolve` 与物理路径一致、隔离库 `open -n --env` 拉起 App 建库 `user_version=2` 并正常显示虚构任务窗口（访达正式图标与替身实拍已核对；`NSWorkspace` 应用图标展示图同步展示正式图标并注明非 Dock 实时截屏）。
- **未冒充完成项**：真实 `/Applications` 与真实 `~/Desktop` 默认路径安装、真实默认日常库写入测试与 Finder 物理鼠标双击验收，需主人确认或亲自执行后补验；不改动上方 v0.1 表格中已有的 `GUI 待补验¹` 状态。

¹ 待补验范围包括桌面真实点击、快捷键与文本焦点、保护目录/文件选择面板、恢复二次确认、坏文件不破坏当前界面、断网桌面第 1 节情境及截图。最短人工复核路径见 `README.md` 的“桌面人工复核入口”。

补充增量：#20（任务删除）新增物理删除能力（Core `deleteTask`、CLI `delete`、桌面详情确认删除），自动证据为 `DeletionTests`（10 项）与 `check.d/85-task-delete.sh`，桌面 GUI 确认弹窗取消/永久删除、收集箱计数与 CLI 同步、CLI 删除后桌面刷新同步及已归档清单只读禁用均已用隔离临时库实测，真实窗口截图记录于 Draft PR #21（截图不入库）。

### 增量交付：任务删除交互修复、右键删除与多选批量删除（Issue #23，分支 `Steph36644/ll-23-task-delete-batch`）

- **代码与自动验收已落地并实测**：Core 新增单事务严格原子批量删除 `deleteTasks(ids:)`（解引用顺序与 revision/事件规则同 #20，缺失 ID 整批回滚）与删除前自动安全备份 `makeDeleteSafetyBackup(toDirectory:keepLast:)`（`<数据目录>/Backups/AutoDelete/`、`LoveLife-AutoDelete-` 前缀、`0700`/`0600`、保留最近 20 份、fail closed）；新增纯值多选状态机 `TaskSelectionState`；CLI `delete` 扩展为 `delete <id> [<id>...]`（单 token 对象/多 token 数组、严格缺失回滚，不改 `applyBatch`/`BatchOperation`，不改 `schemaVersion=2` 与 18 个 `PlannerError`，版本保持 `0.1.0`）。
- **桌面改造已编译落地**：任务行右键「删除任务…」（与「取消任务」分隔分组、归档只读禁用并显示 `删除任务…（已归档只读）`）、普通单击/`Shift`/`⌘`/当前列表 `⌘A` 多选与 `TaskSelectionSummaryView`、详情「状态与时间」区首屏「删除任务…」入口、窗口根统一确认弹窗（含整库备份与整库回滚提示）、加载期立即禁用写操作防删错任务、非静默 guard 守卫；详情与多选摘要根容器改用 `List` `.listStyle(.plain)` 卡片行（任务行列表保持 `ScrollView + LazyVStack`）以消除基线详情滚动容器 `PlatformGroupContainer` 吞点击根因。
- **自动实测结果**：`swift test` 实测 **78 项全绿**（基线 62 项未删减未改断言 + 新增 16 项），300 条批量删除实测毫秒级（断言阈值 `< 3` 秒，历次实测约 11–48 ms）；`swift build`、`swift build --product LoveLifeDesktop` 均 exit 0；当前 `Scripts/check.d` 为 `10`–`85` 加新增 `90-task-delete-batch.sh`，`Scripts/check.sh`（含 `80`/`85`/`90` 全部子脚本）已在解锁会话完整一次运行 exit 0，纯 CLI 子脚本 `10`/`20`/`30`/`40`/`60`/`70`/`85`/`90` 亦逐个单独实测 exit 0（`85` 相对基线仅 1 行 diff，`70`/`80` 未改）；Step 7.2/9.2 静态检查与 23 文件白名单核对通过。集中代码审阅收尾返修（`refresh()` 改 `Bool?` 区分被取代/成功/真实失败、弹窗关闭动画标题与正文渲染保护、恢复禁用与 Store 守卫加 `isSavingReview` 并作废旧复盘保存代际、`makeDeleteSafetyBackup` 绝不删本次刚生成备份）后，已在隔离临时 `LOVELIFE_DATA_DIR` 下复跑 `swift build`、`swift test`（78 项全绿）及纯 CLI `60`/`70`/`85`/`90` 全部 exit 0（返修提交当时未重跑含 GUI `80` 的 `check.sh`，最终文档回填提交已完整复跑 exit 0，见下条）。桌面真实交互 R1–R4（标题单击、右键菜单、单条确认删除+自动备份、五类视图右键）已在解锁会话用真实 `CGEvent` 鼠标事件实测通过。
- **根因与最终验收边界（如实口径）**：基线「删除任务… 点不动」的决定性主因（H0）为 Inspector `ScrollView` 的 `HostingScrollView.PlatformGroupContainer` 重写了 `hitTest:`，真实鼠标点击落到容器自身而不分发给详情按钮（`AXPress` 绕过 `hitTest` 故 #20 验收全绿但真人点不动），并叠加 AX 报告坐标相对按钮真实 `NSView` 几何位置偏移约 53pt（AX 中心约 `y=670`、真实命中约 `y=722–723`），以及静默 `guard` 吞点击、详情异步切换驻留旧任务等问题（详见设计 §3.3）；代码修复已落地且上述 R1–R4 经真实 `CGEvent` 实测通过。集中代码审阅与定点返修已完成（返修 commit `b333a6d`、`e9859f6`）。**D1–D15 与 R5–R6、其余 G 场景（G01–G34/G36–G39 中未实测条目）脚本合成事件矩阵，因窗口跨 Space 激活受限与测试驱动器占用鼠标键盘影响负责人使用电脑而未全量跑完（中止时产品代码零改动）；脚本 D/G 全量合成事件矩阵未完整执行，改由主公人工真实鼠标手测替代并已通过（主公人工手测全部通过），未将未执行脚本项冒充脚本通过**。代码集中审阅、返修与主公人工手测验收均已完成；Draft PR #25 仍保持 Draft，合并与关单待主公决定。#18 历史记录行（`62` 项测试与当时 `10`–`85` 子脚本范围，如第 29 行及文末返修收口行）原样保留不改写。
- **主公人工手测与最终门禁收口（2027-01-02）**：2027-01-02 上午约 09:16–09:40，主公在协调者按 `e9859f6` 构建并独立签名的隔离测试副本（独立 Bundle ID `local.lovelife.manualtest`、显示名 `LL23手测副本`）上完成真实鼠标人工手测；副本连接完全隔离的临时数据目录（预置 222 条收集箱 `测试-`/`保留-` 对照任务及清单、日周月、关联、逾期、归档样例），全程未触碰默认日常库与 `/Applications` 正式 App。主公人工手测全部通过（覆盖清单中的 Shift/⌘ 组合、右键/批量删除、自动备份恢复、关联保护、归档只读、最小窗口等核心项：含 Shift/⌘ 物理修饰键组合与时机（冷启动 Shift、范围连选、跳选剔除、多选保护）、标题单击与首屏详情删除入口、右键取消与单条确认删除（含关窗不闪 0 文案检查）、右键批量删除与计数一致、删除前自动备份生成与「从备份恢复」整库回滚（备份后新增项被回滚）、详情关联跳转后刷新不误清与 `List` 内 Toggle/Picker/DatePicker/弹窗可点、输入框 `⌘A` 不抢焦点、删除目标/父任务只解除归属而不连带删日行动与子任务、已归档只读禁用提示、最小窗口布局与大清理体验）；外部删除后按 `⌘R` 刷新属既定设计口径并已实测确认（主公通过终端 `lovelife delete` 外部删除后观察到界面行仍在，经核实为 CLI 外部写入后桌面按设计需刷新（`⌘R`）重读的预期缓存刷新口径，主公按下 `⌘R` 后该行立即消失、确认非缺陷；主公最终明确确认手测全部通过，原话确认刷新后消失、手动删除无误）。脚本 D/G 合成事件全量矩阵未完整执行、由主公人工手测替代（不写成 G01–G39 脚本全部通过）。最终文档回填提交上完整实跑 `Scripts/check.sh` exit 0（含 `Test run with 78 tests passed` 与总结行 `CLI JSON, persistence, integrity and exit codes passed.`），`swift build`、Step 7.2/9.2/10.3 静态与白名单 Python 检查均 exit 0，`git diff --check fa1d66e HEAD` exit 0、23 路径白名单核对通过、`! grep -R -F '|| true' Scripts/check.d` 通过，版本保持 `0.1.0`。

## 验收矩阵口径

A01–A15 的 Core/CLI 自动证据和桌面人工状态由 T7 Draft PR 汇总。自动证据包括：

- A01–A11：T1–T4 各测试文件与 `check.d/10-cli-foundation.sh` 至 `40-periods.sh`，加 T7 三个跨模块组合测试。
- A12：`70-release-consistency.sh` 六进程并发新增及唯一 ID 断言，Core 相同环境新建服务实例重读；桌面两端重启互读列人工补验。
- A13：`ProtectionTests`、`60-protection.sh`、`70-release-consistency.sh` 的提议→确认、只改选定子集、无效 ID 和跨天进行中任务断言。
- A14：迁移、备份恢复、非空 WAL/损坏文件拒绝与 `protectedStoreLifecycleEndToEnd`；桌面文件面板和弹窗列人工补验。
- A15：`range`/`overdue` 的 `--fields` 键集精确相等及非法字段负例；断网桌面情境列人工补验。

## 后续边界

多级任务树、习惯、重复任务、季度和年度规划、多端支持仍未实现。独立笔记系统、自动顺延、内置晨间向导、云同步、账号、多用户权限、内置 AI 和 MCP 也不属于 v0.1 交付范围。

补充（审阅返修收口）：`install-app.sh` 已增加安装目标身份预检（拒绝覆盖同名非 LoveLife 目录/普通文件/链接）及最终验签失败自动回滚测试；`build-app.sh` 在编译前校验源图标尺寸与 alpha。同步 `origin/main`（含 #20 删除功能，`cafe32b`）后 `swift test` 为 **62 项**，`Scripts/check.sh` 执行 `10`–`85` 全部子脚本（含 `80`、`85`）全部通过。
