# LoveLife · 爱生活

本机优先的 macOS 计划工具。当前为 **0.0.1 工程骨架**，可在桌面和独立命令行之间添加、列出任务，退出后数据仍在。桌面收集箱还可按**添加日期**查看。无需账号、网络服务或模型。

## 在临时目录试用

需要 macOS 14 或更高版本，以及带 Swift 6 和 Swift Testing 的 Xcode 或 Command Line Tools。使用系统 SQLite，无第三方包。以下命令在仓库根目录运行。

```sh
swift build
export LOVELIFE_DATA_DIR="$(mktemp -d)"
.build/debug/lovelife --help
.build/debug/lovelife --json add "折一只纸船"
.build/debug/lovelife --json status
.build/debug/LoveLifeDesktop
```

在收集箱输入另一条虚构任务，按回车保存。退出窗口后，在同一终端执行 `.build/debug/lovelife --json list`，应看到两条记录。再次运行 `.build/debug/LoveLifeDesktop` 可核对重启结果。窗口已打开时可按 ⌘R 刷新。

- `swift test` 运行核心测试。`Scripts/check.sh` 一次完成构建、测试、隔离 CLI 检查和 Git 差异检查。
- `swift build --product lovelife` 可单独构建 CLI。自动化请调用构建出的可执行文件，参见 [CLI 契约](docs/architecture.md#cli)。
- `Scripts/build-app.sh` 生成本机临时签名的 `.build/LoveLife.app`，没有分发签名或公证。试验时在已设置上述环境变量的终端运行 `.build/LoveLife.app/Contents/MacOS/LoveLifeDesktop`。

## 存储和范围

未设置 `LOVELIFE_DATA_DIR` 时，两端共用 `~/Library/Application Support/LoveLife/LoveLife.sqlite`。从 Finder 启动通常使用默认目录。开发与试验只用仓库外的新临时目录和虚构数据。当前 SQLite 文件未加密，尚无内置备份、任务编辑或删除功能，请勿存入敏感或不可替代的数据。

[选型记录](docs/decision.md) · [架构和模块契约](docs/architecture.md) · [协作流程](AGENTS.md) · [v0.1 规划与验收](docs/roadmap.md)
