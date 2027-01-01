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
- 取消（`cancel`）保留任务记录；永久删除在 Core/CLI 支持 `lovelife [--json] delete <id> [<id>...]`（单 ID 返回删除前快照对象，多 ID 按首次出现顺序去重后返回删除前快照数组；参数或 flag 错误报 `usage` exit 2，任一 ID 不存在报 `not_found` exit 2 且整批回滚零删除；关联行动与子任务不会被删除，仅解除归属）。桌面端可在任务行右键菜单点「删除任务…」，或在详情「状态与时间」区点「删除任务…」，与「取消任务」分组区分；列表支持普通单击单选、`Shift + 点击` 从锚点连续范围选择、`⌘ + 点击` 切换单项选中、当前列表 `⌘A` 全选（`⌘A` 仅作用当前列表完整 `orderedIDs` 数组，输入框聚焦时不抢文本全选，多选时行勾选/上下移/重排与改期等编辑项禁用）。桌面每次永久删除均弹一次确认弹窗，显示目标数量、不可恢复警示、「解除归属」说明，并明确提示「本机保护 → 从备份恢复…」会把整个数据库回滚到备份时点（不是只找回被删任务，备份之后的其他新增和修改也会一并回退，恢复前会再次确认）。桌面所有永久删除均有确认弹窗并在删除前自动备份（恢复为整库回滚）。CLI `delete` 为供脚本/Agent 使用的非交互命令，不弹确认也不自动写备份，重要批量清理前请先执行 `lovelife backup`。
- `swift build --product lovelife` 单独构建 CLI。自动化调用构建出的可执行文件，完整命令、JSON 与退出码见 [CLI 契约](docs/architecture.md#cli)。
- `Scripts/build-app.sh` 生成本机临时签名的 `.build/LoveLife.app`，没有分发签名或公证；打包时会从 `Assets/Icon/AppIcon-1024.png` 生成多尺寸 `AppIcon.icns` 并写入 `CFBundleIconFile`（该 PNG 为主人 Figma 正式图标的 1024×1024 资产）。设置上述环境变量后运行 `.build/LoveLife.app/Contents/MacOS/LoveLifeDesktop`，仍使用隔离库。

## 日常安装与桌面一键启动（含图标说明）

需要在本机免终端启动并使用默认日常库时，在仓库根目录执行：

```sh
Scripts/install-app.sh
```

- **做了什么**：脚本构建 `LoveLife.app`、用 `sips` 与 `iconutil` 从 `Assets/Icon/AppIcon-1024.png` 生成 `AppIcon.icns` 放进 `Contents/Resources/`、在 `Info.plist` 写入 `CFBundleIconFile=AppIcon`、完成本机 ad-hoc 签名并通过 `codesign --verify --strict` 严格验证，然后把 App 安装到固定位置 `/Applications/LoveLife.app`，并在桌面 `~/Desktop/爱生活` 生成指向它的经典 Finder 替身（原生替身，不是终端脚本）。
- **双击行为与数据库**：双击桌面 `爱生活` 替身由系统 LaunchServices 直接打开应用，不弹出终端窗口，不经过 AppleScript 控制访达，也不会注入 `LOVELIFE_DATA_DIR`。因此桌面启动后使用默认日常库 `~/Library/Application Support/LoveLife/LoveLife.sqlite`，与未设置 `LOVELIFE_DATA_DIR` 时的 `lovelife` CLI 共用同一数据库。开发和试用请继续用上面「在临时目录试用」的 `LOVELIFE_DATA_DIR` 隔离步骤。
- **可重复行为与参数**：重复执行幂等，会更新已安装的 `/Applications/LoveLife.app` 与桌面替身，不会删除桌面其他文件。若桌面已有同名普通文件、目录或符号链接，脚本拒绝覆盖并退出非零（报错首行以 `install-app: ` 开头）；同名悬空旧替身可被重新安装替换。非 admin 用户若对 `/Applications` 无写权限，**不要用 `sudo`**，改用用户级目录：
  ```sh
  Scripts/install-app.sh --dest-dir "$HOME/Applications" --desktop-dir "$HOME/Desktop"
  ```
  `--dest-dir` 与 `--desktop-dir` 必须是绝对路径（不能为 `/`、不能为空、不能含换行/回车/制表符）；不传时分别默认 `/Applications` 与 `$HOME/Desktop`。不传参数直接运行 `Scripts/install-app.sh` 会真实写入上述默认安装目录与真实桌面替身。安装脚本只放置入口，不会自动打开 App；如需把「爱生活」固定在 Dock，可在打开后右键 Dock 图标选择「在程序坞中保留」。
- **应用图标**：当前入库的 `Assets/Icon/AppIcon-1024.png` 是**主人在 Figma 绘制的正式图标**资产（由主人 960×960 原稿重采样为 1024×1024、带 alpha 的 PNG）。若主人后续在 Figma 更新图标，只需把新版导出为 1024×1024 带 alpha PNG 覆盖同名文件 `Assets/Icon/AppIcon-1024.png`，再重新运行 `Scripts/install-app.sh`（或 `Scripts/build-app.sh`）即可更新图标，构建和安装脚本无需修改。若 Finder 或 Dock 未及时刷新图标缓存，可对已安装的 App 执行 `touch` 刷新修改时间（如 `touch /Applications/LoveLife.app`），必要时在主人同意后手动刷新 LaunchServices 注册。

### 桌面图标与安装的自动测试

- `Scripts/check.sh` 会构建并测试后自动运行全部 `Scripts/check.d/*.sh` 子脚本（含 `80-desktop-icon-launcher.sh`、删除功能的 `85-task-delete.sh` 与多 ID 批量删除契约的 `90-task-delete-batch.sh`）。合入本工单后 `swift test` 当前为 78 项测试。
- 若要单独运行该子脚本，先执行 `swift build`（确保 `lovelife` 已构建），再执行：
  ```sh
  sh Scripts/check.d/80-desktop-icon-launcher.sh "$(swift build --show-bin-path)/lovelife"
  ```
- 该测试只在系统临时沙箱目录下调用 `install-app.sh`（显式传 `--dest-dir`、`--desktop-dir` 并加 `HOME` 沙箱兜底），隔离启动一律用 `open -n --env LOVELIFE_DATA_DIR=<临时目录>`，**不会**安装到真实 `/Applications`、**不会**写真实桌面或默认日常库。运行期间会短暂激活测试桌面窗口并可能短暂抢占焦点，测试结束会自动退出测试进程并清理沙箱。安装脚本只覆盖确认属于 `local.lovelife.desktop` 的既有 `LoveLife.app`，对同名普通目录、文件、链接或非 LoveLife 应用拒绝覆盖；`build-app.sh` 会先校验源图标为 1024×1024 带 alpha 的普通 PNG 再开始编译打包。

## 桌面人工复核入口

当前 Core 跨实例测试、CLI 跨进程验收、桌面编译和 `.app` 打包均已自动化执行；T7 运行会话处于锁屏且没有屏幕录制权限，真实窗口点击、系统文件面板、二次确认弹窗和截图仍待在解锁 GUI 会话人工补验。解锁后可按以下最短路径复核，继续使用上面的全新临时库与虚构数据：

1. 启动 `.build/LoveLife.app/Contents/MacOS/LoveLifeDesktop`，确认空态、收集箱录入和侧栏底部“本机保护”；快速添加按回车保存后，焦点仍在输入框。
2. 选中任务行按 `⌘↑`/`⌘↓` 改序，切走再回来确认顺序保持；焦点进入备注或复盘编辑器后再按这两个快捷键，确认只移动光标、不重排。
3. 用菜单“计划”里的 ⌘R 刷新；让详情标题和复盘同时有未保存修改，按 ⌘S 确认两者都保存；再改详情标题/备注并按 Esc，确认草稿取消。
4. 在“本机保护 → 备份到本机目录…”中选择一个新建临时目录，确认只显示备份文件名。
5. 修改任务和复盘，保留一段未保存复盘草稿及打开的详情面板；选择“从备份恢复…”，先取消一次并确认数据不变，再次选择备份并点“确认恢复”。
6. 确认任务、复盘和数字回到备份时点，详情关闭，旧脏草稿没有写回；再选损坏 `.sqlite` 文件恢复，确认出现错误且当前数据不变。
7. 桌面新增/改期并写复盘和数字后退出，用同一 `LOVELIFE_DATA_DIR` 的 CLI 以 `--json` 读取核对，再用 CLI 改期、改复盘和数字；重启桌面核对一致，随后桌面再退出重开、CLI 用新进程重读仍一致。
8. 断网完成需求文档第 1 节的周日情境，并用 `range --fields` 核对拟外发内容不含备注、复盘或数字。
9. 在正常解锁且已授予屏幕录制权限的会话中执行 `SHOT_DIR="$(mktemp -d)"`，分别显示侧栏保护菜单、日计划/详情、周与月复盘数字窗口，用 `screencapture -W "$SHOT_DIR/sidebar-protection.png"`、`screencapture -W "$SHOT_DIR/day-detail.png"`、`screencapture -W "$SHOT_DIR/week-review-numbers.png"`、`screencapture -W "$SHOT_DIR/month-review-numbers.png"` 逐张截窗。
10. 检查截图只含虚构数据，保留在该临时目录供人工查看或后续附到验收记录，不提交进 Git；结束后关闭本次测试 App。

## 存储和范围

未设置 `LOVELIFE_DATA_DIR` 时，两端共用 `~/Library/Application Support/LoveLife/LoveLife.sqlite`。从 Finder 启动通常使用默认目录。开发与试验只用仓库外的新临时目录和虚构数据。SQLite 文件与备份当前未加密，请勿提交真实数据、备份、凭据或个人路径，也不要把唯一副本当作试验库。

多级任务树、习惯、重复任务、季度和年度规划、多端支持不在 0.1.0 范围内。

[选型记录](docs/decision.md) · [架构和模块契约](docs/architecture.md) · [协作流程](AGENTS.md) · [v0.1 规划与验收](docs/roadmap.md)
