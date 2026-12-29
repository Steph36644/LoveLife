# LoveLife · 爱生活

LoveLife **0.1.0** 是本机优先的中文 macOS 计划工具：收集箱、日/周/月清单、单日与范围排期、同一 ID 多视图、周目标与一层子任务、目录归档、独立复盘和周/月数字字段均可在桌面与 CLI 使用。外部 Agent 可通过 `lovelife` 做批量提议、确认执行和精确字段投影；桌面侧栏“本机保护”提供本地备份与带二次确认的恢复。无需账号、网络服务或模型。

## 在临时目录试用

需要 macOS 14 或更高版本，以及带 Swift 6 和 Swift Testing 的 Xcode 或 Command Line Tools。使用系统 SQLite，无第三方包。以下命令在仓库根目录运行，数据与备份都写入新的系统临时目录。

```sh
swift build
export LOVELIFE_DATA_DIR="$(mktemp -d)"
.build/debug/lovelife --help
.build/debug/lovelife --json add "折一只纸船" --date 2027-02-01 --week 2027-02-01
.build/debug/lovelife --json day 2027-02-01
.build/debug/lovelife --json week 2027-02-01
.build/debug/lovelife --json range 2027-02-01 2027-02-01 --fields id,title,scheduledStart,scheduledEnd
.build/debug/lovelife --json backup --to "$(mktemp -d)"
.build/debug/LoveLifeDesktop
```

`day` 与 `week` 应读到同一任务 ID；`range` 的每个结果只含请求的四个键。备份命令返回备份文件名和路径。桌面启动后，在收集箱输入另一条虚构任务并按回车保存；退出窗口，在同一终端执行 `.build/debug/lovelife --json list` 可读到两条记录。再次启动桌面可核对重启结果，窗口已打开时按 ⌘R 刷新。

- `swift test` 运行核心与跨实例组合测试。
- `Scripts/check.sh` 一次完成构建、测试和全部 `Scripts/check.d/*.sh` 隔离 CLI 验收，包括六进程并发、批量确认、备份恢复和外发字段负例。
- `swift build --product lovelife` 单独构建 CLI。自动化调用构建出的可执行文件，完整命令、JSON 与退出码见 [CLI 契约](docs/architecture.md#cli)。
- `Scripts/build-app.sh` 生成本机临时签名的 `.build/LoveLife.app`，没有分发签名或公证。设置上述环境变量后运行 `.build/LoveLife.app/Contents/MacOS/LoveLifeDesktop`，仍使用隔离库。

## 桌面人工复核入口

当前 Core 跨实例测试、CLI 跨进程验收、桌面编译和 `.app` 打包均已自动化执行；T7 运行会话处于锁屏且没有屏幕录制权限，真实窗口点击、系统文件面板、二次确认弹窗和截图仍待在解锁 GUI 会话人工补验。解锁后可按以下最短路径复核，继续使用上面的全新临时库与虚构数据：

1. 启动 `.build/LoveLife.app/Contents/MacOS/LoveLifeDesktop`，确认空态、收集箱录入和侧栏底部“本机保护”。
2. 在“本机保护 → 备份到本机目录…”中选择一个新建临时目录，确认只显示备份文件名。
3. 修改任务和复盘，并保留一段未保存复盘草稿及打开的详情面板。
4. 选择“从备份恢复…”，先取消一次，确认数据不变；再次选择备份并点“确认恢复”。
5. 确认任务、复盘和数字回到备份时点，详情关闭，旧脏草稿没有写回。
6. 用 CLI 查询同一临时库，再按 ⌘R，核对两端 ID、排期、关联、复盘和数字一致。
7. 选择一个损坏的 `.sqlite` 文件尝试恢复，确认出现错误且当前数据不变。
8. 断网完成需求文档第 1 节的周日情境，并用 `range --fields` 核对拟外发内容不含备注、复盘或数字。

## 存储和范围

未设置 `LOVELIFE_DATA_DIR` 时，两端共用 `~/Library/Application Support/LoveLife/LoveLife.sqlite`。从 Finder 启动通常使用默认目录。开发与试验只用仓库外的新临时目录和虚构数据。SQLite 文件与备份当前未加密，请勿提交真实数据、备份、凭据或个人路径，也不要把唯一副本当作试验库。

多级任务树、习惯、重复任务、季度和年度规划、多端支持不在 0.1.0 范围内。

[选型记录](docs/decision.md) · [架构和模块契约](docs/architecture.md) · [协作流程](AGENTS.md) · [v0.1 规划与验收](docs/roadmap.md)
