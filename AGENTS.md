# LoveLife 协作约定

根规范由负责人维护。按任务临时分工，不设固定岗位 Bot。先读 [模块契约](docs/architecture.md)、[规划与验收](docs/roadmap.md) 和目标子目录的 AGENTS.md。接受任务前明确范围、依赖、负责文件和验收标准。

## 开发路径与文档先行

正式功能开发必须走“文档 → 工单 → TDD 实现”的闭环，支持两条进入路径：

- **路径 A（文档先行）**：先在 `docs/` 写需求与设计方案，审阅通过并定稿后拆分实施计划与 GitHub 工单，再按 TDD 派工开发。
- **路径 B（工单先行）**：临时想到的需求或想法可以先建 GitHub Issue（`idea` 或 `feature`）记下来；开工前必须依据工单补齐对应的设计文档与实施计划，审阅定稿后再进入 TDD 开发，不允许只凭一句话工单直接写代码。

文档统一放在 `docs/` 并按类型归置：需求与详细设计放 `docs/superpowers/specs/`，实施计划放 `docs/superpowers/plans/`；实现完成后同步回写 `docs/architecture.md`、`docs/roadmap.md` 及相关设计文档，保持文档与代码结果一致（允许为实现目标做合理偏差，但须如实记录）。公开工单和公开文档只放可公开内容，使用虚构或脱敏数据。

### 审阅门禁

- **文档审阅**：需求/设计文档与实施计划写完后，必须先进行一次审阅（可调用只读审阅子代理独立审阅，协调者复核结论并修订），审阅通过后才可拆工单或调用子代理（Worker）进入实现。小型缺陷修复若不改变接口与架构，可在工单内写清根因、修复方案与验收标准代替独立设计文档，但仍须先审阅方案再派工。
- **代码审阅**：Worker 提交 Draft PR 后、合并前必须进行一次集中代码审阅。协调者可调用子代理（只读审查子代理）辅助审阅 diff、测试与验收证据，再由协调者汇总裁决；不能以 Worker 自审代替审阅。审阅通过后才向负责人展示结果，合并仍须负责人同意（负责人另有明确授权的批次除外）。

## 从工单到合并

一个开发任务只对应一张 Issue、一个独立 Worktree、一名执行者（Worker）和一个 PR。标题统一用 `LL #编号｜事项`，编号取自 Issue。

1. 协调者管理工单和里程碑。新工单从 `Backlog` 开始，按类型选用[功能 `feature`](.github/ISSUE_TEMPLATE/feature.md)、[缺陷 `bug`](.github/ISSUE_TEMPLATE/bug.md)、[想法 `idea`](.github/ISSUE_TEMPLATE/idea.md)、改进 `enhancement`、文档 `docs` 或杂务 `chore`。协调者确定优先级（`P0`、`P1`、`P2`），排期后转为 `Planned`。工单须写明目标、范围、依赖、负责文件和验收标准，并注明依据的设计文档与实施计划条目。
2. 负责人决定开工且对应设计/计划审阅通过后，协调者派工并将工单转为 `In Progress`。派工说明必须要求 TDD 开发。执行者只处理本任务，自测后按[模板](.github/pull_request_template.md)提交草稿 PR，单独一行写 `Closes #编号`，保留工作区。协调者将工单转为 `In Review`。
3. 协调者组织集中代码审阅（可调用只读审阅子代理辅助，协调者复核），对照差异、测试和验收场景审查一次，向负责人展示结果与证据，等待负责人决定合并、修改或暂缓。退回或暂缓时保留工单、草稿 PR 和工作区。返修沿用原 PR，协调者定向复验后再展示结果与证据。
4. 所有变更在审查后都须等待负责人明确同意合并。仅协调者或负责人可在确认 PR 最新提交与获准版本一致后，将草稿转为 Ready for review，再用 Squash and merge 合入 `main`。
5. 合并后，协调者核实工单已关闭（`Closed`），同步主线，确认没有未保存的工作且工作树干净后再清理。

## 每个任务一个独立 Worktree

已有独立工作树时直接核对分支和基线。新任务从仓库根目录执行以下示例，替换任务名。

```sh
git fetch origin main
git worktree add -b task/folder-model ../LoveLife-folder-model origin/main
cd ../LoveLife-folder-model
git status --short --branch
```

只提交本任务变更。不同工作树共享 stash，临时保存用自己分支的 WIP 提交。禁止覆盖他人改动或强推。主线变动时先协调，按授权集成。

清理上述示例工作树时，从主工作区执行 `git worktree remove ../LoveLife-folder-model`。

## 变更边界

- `Sources/LoveLifeDesktop` 和 `Sources/LoveLifeCLI` 只调用 `Sources/LoveLifeCore` 的共享服务，禁止直接访问数据库。外部 Agent 唯一入口为 CLI。接口变更需同时检查人工操作和 Agent 命令，更新测试、帮助与文档。
- `Tests` 放隔离测试，`Scripts` 放可重复的构建和检查命令，`docs` 区分已实现与规划。共享模型、迁移序号及包清单的并行改动先协调。
- 仅在仓库外用临时目录和虚构数据。禁止试验写日常库，禁止提交真实数据、备份、凭据、机器路径、个人信息、内部沟通或构建产物。引入外部代码前核实许可并保留必要声明。

## 验收与交接

实现默认采用 TDD（测试驱动开发）：Core 与 CLI 的业务规则、边界条件和缺陷修复必须先写会失败的测试（红），再写最小实现使其通过（绿），最后整理代码并保持测试全绿，禁止先写实现再补测试。桌面 UI 暂无独立测试 target 的部分，用编译门禁加隔离数据库的真实交互核对清单验证，不伪造单元测试证据。

从根目录执行 `swift build`、`swift test`、`Scripts/check.sh`。涉及交互时按 [README](README.md) 的隔离步骤启动桌面，核对空态、两端读写和重启。提交前检查 `git status --short`、`git diff --check`、`git diff --cached --check` 和完整的 `git diff --cached`。

交接注明分支、提交、变更范围、可复现命令和实测结果、未验证项、风险与下一步。未经授权不发布、不合并主线。
