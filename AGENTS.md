# LoveLife 协作约定

根规范由项目主管维护。按任务临时分工，不设固定岗位 Bot。先读 [模块契约](docs/architecture.md)、[规划与验收](docs/roadmap.md) 和目标子目录的 AGENTS.md。接受任务前明确范围、依赖、负责文件和验收标准。

## 每个任务一个独立 Worktree

已有独立工作树时直接核对分支和基线。新任务从仓库根目录执行以下示例，替换任务名。

```sh
git fetch origin main
git worktree add -b task/folder-model ../LoveLife-folder-model origin/main
cd ../LoveLife-folder-model
git status --short --branch
```

只提交本任务变更。不同工作树共享 stash，临时保存用自己分支的 WIP 提交。禁止覆盖他人改动或强推。主线变动时先协调，按授权集成。验收合入后核对工作树干净，再从主工作区用 `git worktree remove ../LoveLife-folder-model` 清理。

## 变更边界

- `Sources/LoveLifeDesktop` 和 `Sources/LoveLifeCLI` 只调用 `Sources/LoveLifeCore` 的共享服务，禁止直接访问数据库。外部 Agent 唯一入口为 CLI。接口变更需同时检查人工操作和 Agent 命令，更新测试、帮助与文档。
- `Tests` 放隔离测试，`Scripts` 放可重复的构建和检查命令，`docs` 区分已实现与规划。共享模型、迁移序号及包清单的并行改动先协调。
- 仅在仓库外用临时目录和虚构数据。禁止试验写日常库，禁止提交真实数据、备份、凭据、机器路径、个人信息、内部沟通或构建产物。引入外部代码前核实许可并保留必要声明。

## 验收与交接

从根目录执行 `swift build`、`swift test`、`Scripts/check.sh`。涉及交互时按 [README](README.md) 的隔离步骤启动桌面，核对空态、两端读写和重启。提交前检查 `git status --short`、`git diff --check`、`git diff --cached --check` 和完整的 `git diff --cached`。

交接注明分支、提交、变更范围、可复现命令和实测结果、未验证项、风险与下一步。未经授权不发布、不合并主线。
