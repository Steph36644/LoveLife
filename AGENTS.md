# LoveLife 协作约定

根规范由负责人维护。按任务临时分工，不设固定岗位 Bot。先读 [模块契约](docs/architecture.md)、[规划与验收](docs/roadmap.md) 和目标子目录的 AGENTS.md。接受任务前明确范围、依赖、负责文件和验收标准。

## 从工单到合并

一个任务只对应一张 Issue、一个独立 Worktree、一名执行者（Worker）和一个 PR。标题统一用 `LL #编号｜事项`，编号取自 Issue。

1. 协调者管理工单和里程碑。新工单从 `Backlog` 开始，按类型选用[功能 `feature`](.github/ISSUE_TEMPLATE/feature.md)、[缺陷 `bug`](.github/ISSUE_TEMPLATE/bug.md)、[想法 `idea`](.github/ISSUE_TEMPLATE/idea.md)、改进 `enhancement`、文档 `docs` 或杂务 `chore`。协调者确定优先级（`P0`、`P1`、`P2`），排期后转为 `Planned`。
2. 负责人决定开工后，协调者派工并将工单转为 `In Progress`。执行者只处理本任务，自测后按[模板](.github/pull_request_template.md)提交草稿 PR，单独一行写 `Closes #编号`，保留工作区。协调者将工单转为 `In Review`。
3. 协调者集中审查一次，向负责人展示结果与证据，等待负责人决定合并、修改或暂缓。退回或暂缓时保留工单、草稿 PR 和工作区。返修沿用原 PR，协调者定向复验后再展示结果与证据。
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

从根目录执行 `swift build`、`swift test`、`Scripts/check.sh`。涉及交互时按 [README](README.md) 的隔离步骤启动桌面，核对空态、两端读写和重启。提交前检查 `git status --short`、`git diff --check`、`git diff --cached --check` 和完整的 `git diff --cached`。

交接注明分支、提交、变更范围、可复现命令和实测结果、未验证项、风险与下一步。未经授权不发布、不合并主线。
