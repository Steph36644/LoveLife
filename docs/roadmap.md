# v0.1 规划与验收

**v0.1 清单内能力已实现。** T1–T6 已通过 PR #11–#16 合入主线；T7（工单 #10 / Draft PR #17）完成桌面保护入口、跨进程总验和文档回写。当前自动验收为 62 项 Swift 测试及 `Scripts/check.sh` 全部子脚本通过，桌面产品构建和 `.app` 打包通过。桌面真实点击、系统文件面板、二次确认弹窗与截图仍需在解锁且具备屏幕录制权限的 GUI 会话人工补验，不能据此记为人工实测通过。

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
