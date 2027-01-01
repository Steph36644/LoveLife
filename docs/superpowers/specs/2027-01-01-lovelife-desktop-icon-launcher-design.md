# LoveLife 应用图标与桌面一键启动设计文档（LL #18）

> 2027-01-01 起草 · 同日并入主人补充视觉准则（积极向上、绝对禁用爱心/心形、teal 青绿主色贴合界面、参考滴答清单式现代极简几何审美但绝不抄蓝色对勾）并按两轮独立只读审阅结论修订（C 配色/浅底表现如实化、去掉源码字面量与压缩文件哈希断言改为解码位图断言、人工验收隔离启动补 `-n` 防写默认库、C 资源叉类型与错误检查、回滚与 trap、碰撞区分替身与目标可解析性、运行期 stderr 前缀、日常库核对口径与验收第 3 条待主人拍板）。路径 B（工单 #18 先行补齐设计与实施计划）。安装、替身、回滚与测试安全契约经审阅定稿继续执行；2027-01-01 按主人在事项 #34 的最新决定调整图标美术来源：主人自行在 Figma 绘制最终图标，本实现只做非美术的图标打包管线与桌面安装，主源图现已接入主人在 Figma 绘制的正式图标（960×960 原稿重采样至 1024×1024，详见 §10 调整与替换记录）。
>
> 关联工单：Issue #18（`LL #18｜桌面一键启动图标与应用图标设计`）。
>
> 配套实施计划：`docs/superpowers/plans/2027-01-01-lovelife-desktop-icon-launcher-plan.md`（下称「计划」，其中的测试函数名、参数名、退出码、子命令与负责文件白名单与本文完全一致）。

## 1. 目标、边界与需求编号

### 1.1 背景与目标

LoveLife 0.1.0 已有 SwiftUI 桌面 App 与 `lovelife` CLI，两者共用 `LoveLifeCore.PlannerService`。现状有两个痛点：

1. `Scripts/build-app.sh` 生成的 `.build/LoveLife.app` 没有设置 `CFBundleIconFile`，也没有 `.icns` 资源，在桌面、访达和 Dock 显示系统默认空白图标。
2. 使用者每次启动桌面都要在终端输入路径或命令（如 `.build/LoveLife.app/Contents/MacOS/LoveLifeDesktop`），缺少在桌面直接双击、读取默认日常库的正式入口。

本工单交付两个核心目标：**定制原创品牌应用图标并打包进 `.app` / Dock / 访达正常显示**；**提供可重复执行的安装脚本，在桌面生成指向正式安装 App 的入口，使使用者能在桌面直接启动读取默认日常库的正式桌面 App，不弹终端窗口、不依赖 `LOVELIFE_DATA_DIR`**。已完成的启动验证为 `open` 实测拉起 App（LaunchServices 启动）与 `NSWorkspace` 调用实测；**Finder 中的物理鼠标双击属于实现阶段解锁后的人工验收项**，不提前宣称已实测物理双击。

### 1.2 非目标与不变约束

- 不做 App Store 上架、不购买或要求 Apple Developer 分发签名与公证（保持 ad-hoc 本机签名 `codesign --sign -`）、不做自动更新服务、不引入任何第三方依赖或第三方图标素材。
- **图标最终美术设计与绘制不在本次实现范围**：主人在事项 #34 明确「我在 figma 画完发给你吧，你先别动了，设计就别管了，你把其他部分做完先」。因此本实现取消程序内概念绘制脚本，只消费 `Assets/Icon/AppIcon-1024.png` 单一资产输入槽；**当前该文件已是主人在 Figma 绘制的正式图标**（960×960 原稿重采样至 1024×1024 的 RGBA PNG），早期管线调试用的单色圆角测试图已被替换、不再保留在交付中。
- **默认 `Package.swift` 零改动**，不增 target、不增资源声明、不引第三方 Swift 包；图标源文件放在根目录 `Assets/` 下而非 `Sources/` 内，避免 SwiftPM 对未声明资源产生告警。
- **Swift 源码零改动**（`Sources/` 下所有 `.swift` 不修改）：图标经 `Info.plist` + `Resources` 生效，默认数据库路径逻辑已有且已有测试保障；不新增业务规则或 CLI 命令。
- **`Scripts/check.sh` 本体零改动**：自动测试通过新增 `Scripts/check.d/80-desktop-icon-launcher.sh` 由现有 `for script in Scripts/check.d/*.sh` 循环自动执行。
- 不新增 Core/CLI 业务接口，不新增 Swift 测试 target；`Tests/` 不由本工单改动（本工单合并含 #20 的主线后 `swift test` 为 62 项全绿）。
- 本工单**不强行修改** `docs/roadmap.md` 与 `README.md` 中 v0.1 尚未关闭的 2 个 GUI 补验勾选/条目状态；只补充与本工单直接相关的安装、图标、启动说明与状态，保持聚焦。
- 自动测试与 PR 阶段未经主人单独确认，不执行真实 `/Applications` 安装、不写真实 `~/Desktop`；未经主人授权不 push、不合并主线、不关单。本工单一个 Issue、一个独立 Worktree、一名执行 Worker、最终一个 Draft PR。

### 1.3 需求编号与验收映射

| 需求编号 | 需求内容 | 对应 Issue #18 验收清单 | 验收编号 |
| --- | --- | --- | --- |
| **R18-01** | 提供原创 macOS 应用图标，产出含 16/32/64/128/256/512/1024 px 表示的标准 `.icns`，源文件入库可复现 | 验收第 1 项 | **AC18-01** |
| **R18-02** | `build-app.sh` 写入 `CFBundleIconFile` 并将 `AppIcon.icns` 放入 `Contents/Resources/`，图标先于签名落盘，`codesign --verify --strict` 通过，桌面/访达/Dock 正常显示 | 验收第 1 项、第 4 项 | **AC18-02** |
| **R18-03** | 提供 `Scripts/install-app.sh` 安装 `.app` 到固定位置（默认 `/Applications`，支持 `--dest-dir` 覆盖，无 `sudo`） | 验收第 2 项、范围第 2 条 | **AC18-03** |
| **R18-04** | 桌面生成启动入口（默认 `~/Desktop/爱生活` 经典 Finder 替身），启动不弹终端窗口、无「控制访达」自动化权限弹窗、不注入 `LOVELIFE_DATA_DIR`，双击入口使用默认日常库 | 验收第 2、3 项（第 3 条默认库写入方式待主人拍板，见 §6.3） | **AC18-04** |
| **R18-05** | 脚本幂等可重复执行，严格校验目标路径（绝对、非空、无控制字符），冲突时不误删桌面其他文件，失败退出码与 stderr 前缀符合约定 | 范围第 3 条 | **AC18-05** |
| **R18-06** | 自动测试全程使用 `mktemp` 临时目录与覆盖参数，绝不读写真实默认日常库、真实 `~/Desktop`、真实 `/Applications`；README 更新日常使用说明并保留 `LOVELIFE_DATA_DIR` 隔离调试说明；PR 附脱敏实测截图 | 验收第 4、5 项 | **AC18-06** |

### 1.4 保持不变的产品与包契约（9 个既有 `Info.plist` 键）

`build-app.sh` 现有 9 个键全部保留原值，测试 2 与测试 4 逐键精确断言：

| 键 | 固定值 |
| --- | --- |
| `CFBundleIdentifier` | `local.lovelife.desktop` |
| `CFBundleName` | `LoveLife` |
| `CFBundleDisplayName` | `爱生活` |
| `CFBundleExecutable` | `LoveLifeDesktop` |
| `CFBundlePackageType` | `APPL` |
| `CFBundleShortVersionString` | `0.1.0` |
| `CFBundleVersion` | `1` |
| `CFBundleDevelopmentRegion` | `zh_CN` |
| `LSMinimumSystemVersion` | `14.0` |

另新增第 10 个键 `CFBundleIconFile` = `AppIcon`，且**禁止**出现 `LSEnvironment` 键（防止通过 `Info.plist` 向进程注入 `LOVELIFE_DATA_DIR`）。其余不变项：无网络权限与请求、纯本机应用，CLI 与桌面默认共用 `~/Library/Application Support/LoveLife/LoveLife.sqlite`；隔离调试仍可用 `LOVELIFE_DATA_DIR`。

## 2. 现状核对与启动方案实测依据

### 2.1 代码与脚本现状（基线 `3c7444d`）

- `Sources/LoveLifeCore/PlannerService.swift` 中内部枚举 `StoreLocation.databaseURL(environment:)`：
  - 若 `environment["LOVELIFE_DATA_DIR"]` 存在，要求非空且以 `/` 开头、不含 `\0`，否则抛 `PlannerError.invalidDirectory`（映射 CLI exit 2 `invalid_directory`）；通过校验后以该目录作为数据目录。
  - 未设置 `LOVELIFE_DATA_DIR` 时，取 `FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first`，拼接 `LoveLife` 子目录，最终文件名为 `LoveLife.sqlite`（即默认日常库 `~/Library/Application Support/LoveLife/LoveLife.sqlite`）。
  - `PlannerService.init(environment:)` 默认参数为 `ProcessInfo.processInfo.environment`。因此**只要启动时不向进程环境注入 `LOVELIFE_DATA_DIR`，App 就会自动使用默认日常库**，无需改任何 Swift 代码。
  - 注意 `PlannerService` 每次操作打开**短生命周期连接**、用完即关闭，空闲时 App 并不一直持有 SQLite 文件句柄（因此不能用 `lsof` 查库文件来寻找常驻 App 进程）。
  - `lovelife status` 会走正常 `PlannerService` 初始化路径：可能创建目录/库文件、开启 WAL、设置权限（主库 `mtime`/`size` 可能不变但 `ctime`、目录权限或 `-wal` 文件会变化），**不是文件系统只读操作**；它只返回 `schemaVersion` 与全表 `taskCount`（不含任务标题/备注），不新增、修改或删除任务数据。
- `Scripts/build-app.sh`（POSIX sh，`set -eu`）当前顺序：`swift build --product LoveLifeDesktop` → `mkdir -p "$app/Contents/MacOS"` → 拷二进制 → 写 `Info.plist`（无 `CFBundleIconFile`）→ `codesign --force --sign -` → `codesign --verify --strict` → 输出 `.build/LoveLife.app`。已有 `CFBundleDisplayName` 为 `爱生活`。目前未先删除旧的 `.build/LoveLife.app`，历史残留文件可能被卷入签名。
- 既有门禁 `Scripts/check.d/70-release-consistency.sh` 第 20 行执行 `grep -A1 CFBundleShortVersionString Scripts/build-app.sh | grep -q '0.1.0'`：修改 `Info.plist` 模板时 **`<key>CFBundleShortVersionString</key>` 与 `0.1.0` 必须保持在同一行或后 1 行内出现**（本设计保持现有同一行写法），否则既有门禁会红。
- `Scripts/check.sh` 顶部会 `export LOVELIFE_DATA_DIR="$scratch/test sandbox"` 并调用 `sh "$script" "$cli"` 执行各子脚本（传给子脚本的 `cli` 为已构建的绝对路径 `$(swift build --show-bin-path)/lovelife`）。子脚本约定为 `set -eu`、`cli="$1"`、`mktemp -d` + `trap` 清理：业务断言与正常执行步骤不使用 `|| true` 放水（捕获预期失败退出码用 `actual=0; cmd || actual=$?`）；**唯一例外**是 EXIT trap 内的清理信号发送（`kill`/`kill -0` 之间存在进程已退出的 ESRCH 竞态），trap 内不得调用 `fail` 或 `exit` 覆盖原始退出码。

### 2.2 安装位置实测对比

当前会话与系统实测：本机登录用户为管理员账号（`uid=501`），属于 `admin` 组；`/Applications` 属主与组为 `root:admin`、权限 `drwxrwxr-x`（`0775`），实测当前 admin 用户**无需 `sudo`** 即可在 `/Applications` 下创建项目。`~/Applications` 在本机已存在且属当前用户可写；非 `admin` 普通用户机器上 `/Applications` 可能不可写。

| 对比项 | `/Applications/LoveLife.app` | `~/Applications/LoveLife.app` |
| --- | --- | --- |
| 定位 | macOS 标准全局「应用程序」目录，最符合用户认知 | 当前用户级应用目录，仅本用户可见 |
| admin 用户权限（无需 `sudo`） | 本机 `admin` 组可写（已实测），无需提权 | 始终可写 |
| 非 admin / 受限账号 | 可能不可写 | 仍可写 |
| Spotlight / 访达「应用程序」/ Dock 持久化 | 原生标准位置，索引与固定最稳定 | 可被 Spotlight 索引，但访达侧栏默认不展示该目录 |
| 首次门控（ad-hoc 无隔离属性） | 本机构建 `ditto` 拷贝无 `com.apple.quarantine`，`open` 实测直接打开 | 同左 |

**决定**：默认安装父目录 `--dest-dir` 取 **`/Applications`**（完整目标 `/Applications/LoveLife.app`），支持显式参数 `--dest-dir` 覆盖为 `"$HOME/Applications"` 或测试临时目录。当 `/Applications` 不可写时，脚本**报错退出（exit 1）并在 stderr 首行以 `install-app: ` 提示改用 `--dest-dir "$HOME/Applications"`，绝不自动调用 `sudo` 或静默改换默认路径**（避免权限变化时同一机器出现两个安装副本导致 Dock 指向漂移）。

### 2.3 桌面启动方式候选实测（在系统临时目录用独立探针 App 实测）

为避免凭经验写出「启动没反应、弹出文本编辑器、卡住等授权弹窗」的方案，本阶段在系统临时目录编译了最小 Mach-O 探针 App（启动即记录自身 PID、`LOVELIFE_DATA_DIR` 与 `Bundle.main.bundlePath` 到临时日志后退出）。下表区分了已实测的 `open`/LaunchServices 拉起行为与待人工确认的物理双击：

| 方案 | 实测方法与结果 | 启动 / 权限 / 安全结论 | 是否选用 |
| --- | --- | --- | --- |
| **(a1) AppleScript/JXA 调访达「制作替身」** | `osascript -e 'tell application "Finder" to make new alias file ...'` 在本会话运行超过 30 秒未返回（挂起等待自动化权限授权/弹窗交互），只能强制终止；另一路 `tell application "Finder" to open POSIX file ...` 返回退出码 0 却未拉起探针进程 | 在非交互 shell/自动化上下文可能卡死在「允许控制访达」权限流程，或报 `errAEEventNotPermitted`（-1743）；`install-app.sh` 不能依赖它 | **否决（不作自动创建）**。人工备选：用户自己在访达右键 App →「制作替身」再拖到桌面 |
| **(a2) Foundation `bookmarkData(options: .suitableForBookmarkFile)` 直接写文件** | 生成约 928 字节普通数据文件；`URLResourceValues.isAliasFile` 为 `false`，`urlForApplication(toOpen:)` 返回 **`TextEdit.app`** | 不是经典 Finder 替身；`open` 该文件会被交给文本编辑器打开，完全不能启动 App。明确记录此坑防止误用 | **否决** |
| **(c) Unix 符号链接 `ln -s`** | `urlForApplication(toOpen:)` 对无 `.app` 后缀与带 `.app` 后缀链接均返回目标 `Probe.app`；`open` 与 `NSWorkspace.openApplication` 均实测拉起目标 App（解析后 `bundlePath` 为目标真实路径）；`NSWorkspace.icon(forFile:)` 显示目标品牌图标并叠加链接角标 | `open` 实测可拉起，**物理双击行为未确认**；纯 Unix 链接在 Finder 中的双击解释历史上存在「打开目标所在目录并选中 App」与「启动 App」的差异，且 Finder 标签完全等于链接文件名（不受 `CFBundleDisplayName` 控制） | **备选方案**（见 §5.6，不作为脚本默认） |
| **(b) 直接在桌面放一份已签名 `LoveLife.app` 拷贝** | `cp -R` 与 `ditto` 拷贝后 `codesign --verify --strict` 均通过；`open` 与 `NSWorkspace.openApplication` 均实测直接启动该 `.app`，不弹终端 | 原生 `.app` 入口，但会与固定安装位置形成两份同 `bundleIdentifier` 的 App 副本：Spotlight/启动台可能出现两个「爱生活」，升级需同步两处 | **不作为默认**（可作为「只把桌面当安装位置」的人工替代） |
| **(d) Carbon/CoreServices 生成经典 Finder 替身文件（纯本地文件 API，不经 AppleScript）** | 用 `FSNewAliasMinimal` + `FSCreateResourceFile` + `FSOpenResourceFile` + `AddResource('alis', 0)` 写入 `alis` 资源并设置 `FInfo`（`fdType='alis'`, `fdCreator='MACS'`, `fdFlags=0x8000`）。生成文件数据叉 0 字节、资源叉 644 字节；`mdls` 实测 `kMDItemContentType = "com.apple.alias-file"`、`kMDItemKind = "替身"`；`FSResolveAliasFile`（`bMount=false`）返回 `noErr`、`wasAliased=true` 且路径精确等于目标 `.app`；`isAliasFile=true`、`isSymbolicLink=false`；`urlForApplication(toOpen:)` 返回目标 App；`NSWorkspace.icon` 继承目标品牌图标；`open` 对中文名 `爱生活` 替身实测拉起目标二进制且无终端窗口 | **真正的 macOS 原生「替身」**：经典替身在 Finder 中用于打开/启动其指向的目标（`open` 经 LaunchServices 解析替身已实测拉起目标 App 且无终端窗口；Finder 物理鼠标双击待实现阶段解锁后人工验收）；不需要自动化权限、不调用 Finder 脚本；标签就是替身文件名（默认 `爱生活`）；只占几 KB；更新时指向同一安装目标 | **选用（默认推荐）** |

### 2.4 `open`、环境变量与截图环境的重要实测结论

1. **替身/链接不自带任何环境变量**：经典替身只记录目标文件引用，启动时由 LaunchServices 拉起目标 `.app` 的 `CFBundleExecutable`。Finder 环境不继承用户终端 shell 的 `export`，因此桌面入口不依赖 `LOVELIFE_DATA_DIR`，默认落入 `~/Library/Application Support/LoveLife/LoveLife.sqlite`。
2. **`open` CLI 会透传调用方 export 的环境变量，且不带 `-n` 时不会注入新环境（安全关键）**：
   - 实测在 shell 中 `export LOVELIFE_DATA_DIR=<外部目录A>` 再执行 `open <替身>`，探针进程收到的 `LOVELIFE_DATA_DIR` 是 `<外部目录A>`；改用 `open --env LOVELIFE_DATA_DIR=<目录B>` 时，即使外部 export 了 `<外部目录A>`，探针实际收到的仍是 `--env` 指定的 `<目录B>`。
   - 审查复核实测：**若同一 App 已有实例在运行，`open` 不带 `-n` 时即使加 `--env LOVELIFE_DATA_DIR=...` 也只会激活已有窗口**（返回 0，stderr 提示环境变量无法生效），新环境变量根本不会生效——如果已有实例连着默认日常库，后续测试输入的虚构任务就会写进真实日常库！
   - **强制规则**：任何用 `open --env` 隔离数据库启动 LoveLife 的地方（自动测试、人工隔离库验收、截图、README 示例），**一律同时带 `-n` 与 `--env`**，即 `open -n --env LOVELIFE_DATA_DIR=<隔离目录> <替身路径>`；并在写数据前确认隔离库文件已由新实例建立。反之，若要让 App 使用默认日常库，绝不能传 `--env LOVELIFE_DATA_DIR`。
3. **拷贝与签名**：`ditto` / `cp -R` 拷贝已签名 `.app` 后 `codesign --verify --strict` 实测通过；本地构建产物带 `com.apple.provenance` 但没有 `com.apple.quarantine`，ad-hoc 重签后 LaunchServices 直接打开，无「已损坏」或 Gatekeeper 阻断。
4. **图标打包工具链**：实测 `sips -s format png -z H W master.png --out icon_<spec>.png` + `iconutil -c icns` 可生成标准 `.icns`（`file` 输出 `Mac OS X icon`，前 4 字节为 ASCII `icns`，`sips -g format` 输出 `icns`）；反向执行 `iconutil -c iconset AppIcon.icns -o roundtrip.iconset` 可完整还原全部 10 个标准尺寸 PNG。在探针 `Info.plist` 写入 `CFBundleIconFile` = `AppIcon`（无扩展名）并放入 `Resources/AppIcon.icns`、重新 `codesign` 后，`NSWorkspace.icon` 确认显示自定义图标而非默认白图标。
5. **当前阶段截图环境边界**：本阶段会话中 `screencapture -x` 输出为全黑图片（屏幕锁定/当前终端未具备屏幕录制画面权限），因此本阶段概念图全部由 AppKit/CoreGraphics 直接绘制输出并经逐张目视检查确认非空白、居中美观；**真实 Dock 特写、访达/桌面图标特写与物理双击窗口截图列入实现阶段解锁且具屏幕录制权限会话的人工验收清单**。

## 3. 图标资产输入槽规范（纯资产驱动，不做程序内美术绘制）

- **资产输入槽（唯一）**：`Assets/Icon/AppIcon-1024.png`，1024×1024 像素、带 alpha 通道（`sips -g hasAlpha` 为 `yes`）的 PNG 普通文件，放入 Git 跟踪。打包与安装脚本只读取该文件，不感知图标内容或美术概念。
- **当前正式图标**：`Assets/Icon/AppIcon-1024.png` 已为主人 Figma 正式图标（白底圆角方块 + 青绿几何造型，由主人 960×960 原稿高质量重采样至 1024×1024，四角透明、`hasAlpha=yes`），字节与重采样源文件完全一致（SHA-256 `a6f88cc9b3c216b95c4a98c8a86f4bf70f306bad7942b846d7b43b41ddbe52fd`）。早期打通管线用的单色圆角测试图已在交付前替换移除。
- **后续换图方式**：若主人日后更新图标，导出同名同规格（1024×1024、带 alpha PNG）覆盖 `Assets/Icon/AppIcon-1024.png`，重新运行 `Scripts/build-app.sh` 或 `Scripts/install-app.sh` 即可，**构建脚本、安装脚本与 `Package.swift` 零改动**。缓存刷新见 §7。
- **非美术边界**：实现阶段不创建 `Scripts/render-app-icon.swift`，不提供 `--concept` 参数，不再渲染或挑选概念方案；也不创建 `.iconset` 或 `.icns` 二进制入仓库（它们只在 `.build/` 临时生成）。

## 4. 图标生成与打包集成方案（零第三方依赖）

### 4.1 入库文件与构建期产物

| 路径 | 是否入库 | 职责与约束 |
| --- | --- | --- |
| `Assets/Icon/AppIcon-1024.png` | 入库 | 唯一图标资产输入槽：1024×1024 带 alpha 的普通 PNG。为主人 Figma 绘制的正式图标（960×960 原稿重采样至 1024×1024 的带 alpha PNG），后续更新直接覆盖同名文件。放在根目录 `Assets/` 而非 `Sources/` 下，避免 SwiftPM 未处理资源告警，`Package.swift` 零改动。 |
| `.build/icon-build/AppIcon.iconset/` | 否 | `build-app.sh` 每次构建用 `sips` 重新生成的 10 个标准 PNG。 |
| `.build/icon-build/AppIcon.icns` | 否 | `iconutil -c icns` 输出的标准多尺寸图标中间文件。 |
| `.build/LoveLife.app/Contents/Resources/AppIcon.icns` | 否（`.build/` 已忽略） | 最终进入 App bundle 的图标资源，**在 `codesign` 之前**拷入。 |

不提交 `.iconset` 目录或 `.icns` 二进制到 Git。图标美术后续替换只需替换 `Assets/Icon/AppIcon-1024.png` 这一个文件；若替换后希望自动测试仍能验证图标非空白，现有测试已保证尺寸、alpha、10 尺寸 iconset 与有效 `.icns` 格式，不要求特定概念色值或哈希。

### 4.2 `.iconset` 标准尺寸映射（`build-app.sh` 内执行）

从 `Assets/Icon/AppIcon-1024.png` 生成以下 10 个文件（命令均为 `sips -s format png -z <像素高> <像素宽> "$src_png" --out "$iconset/<文件名>" >/dev/null`）：

| 文件名 | `-z` 像素（高 宽） | 对应 macOS 点尺寸 × 缩放 |
| --- | --- | --- |
| `icon_16x16.png` | `16 16` | 16pt @1x |
| `icon_16x16@2x.png` | `32 32` | 16pt @2x（32px） |
| `icon_32x32.png` | `32 32` | 32pt @1x |
| `icon_32x32@2x.png` | `64 64` | 32pt @2x（64px） |
| `icon_128x128.png` | `128 128` | 128pt @1x |
| `icon_128x128@2x.png` | `256 256` | 128pt @2x（256px） |
| `icon_256x256.png` | `256 256` | 256pt @1x |
| `icon_256x256@2x.png` | `512 512` | 256pt @2x（512px） |
| `icon_512x512.png` | `512 512` | 512pt @1x |
| `icon_512x512@2x.png` | `1024 1024` | 512pt @2x（1024px） |

随后 `iconutil -c icns "$iconset" -o .build/icon-build/AppIcon.icns` 并 `cp` 到 `$app/Contents/Resources/AppIcon.icns`。每次构建前清理固定路径 `.build/icon-build/AppIcon.iconset` 再 `mkdir -p` 重建（该路径为仓库内 `.build` 下硬编码相对路径，清理前用 `[ "$iconset" = ".build/icon-build/AppIcon.iconset" ]` 自检）。

### 4.3 `Scripts/build-app.sh` 修改后的严格顺序

保持 `#!/bin/sh`、`set -eu`、`cd "$(dirname "$0")/.."` 风格：

1. **源图标早期校验（在 `swift build` 与删建 `.app` 之前）**：校验 `Assets/Icon/AppIcon-1024.png` 存在且为普通文件、非符号链接（`[ -f "$src_icon" ] && [ ! -L "$src_icon" ]`），并用 `sips -g pixelWidth -g pixelHeight -g hasAlpha`（`if !` 捕获输出）断言值精确为 `1024`、`1024`、`yes`；任一不满足统一 `echo "build-app: Assets/Icon/AppIcon-1024.png must be a regular non-symlink 1024x1024 PNG with alpha" >&2; exit 1`，此时 `.build/LoveLife.app` 与 `.build/` 均不会生成。
2. `swift build --product LoveLifeDesktop`
3. 定义 `app=.build/LoveLife.app`，先自检 `[ "$app" = ".build/LoveLife.app" ]` 后执行 `rm -rf "$app"` 清理旧包，再 `mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"` 全新组装（避免历史残留文件混进签名导致 `codesign --verify --strict` 失败）；拷入 `$(swift build --show-bin-path)/LoveLifeDesktop` 到 `$app/Contents/MacOS/`。
4. 用 heredoc 写入 `$app/Contents/Info.plist`：保留 §1.4 全部 9 个既有键值（`CFBundleShortVersionString` 与 `0.1.0` 同行），新增 `<key>CFBundleIconFile</key><string>AppIcon</string>`，不加 `LSEnvironment`。
5. 校验 `Assets/Icon/AppIcon-1024.png` 存在 → 生成 `.build/icon-build/AppIcon.iconset` 10 个 PNG → `iconutil -c icns` → `cp` 到 `$app/Contents/Resources/AppIcon.icns`。
6. **包内所有文件全部落盘之后，最后才执行签名与校验**：
   ```sh
   codesign --force --sign - "$app"
   codesign --verify --strict "$app"
   ```
7. `echo "$app"` 输出 `.build/LoveLife.app`（保持既有输出契约）。

严禁「先 `codesign` 再往 `Contents/Resources` 塞图标」（测试 `test_build_app_icon_bundle_and_signature` 与测试 4 对 `.build` 产物和安装后产物分别跑 `codesign --verify --strict`）。

## 5. 安装与桌面启动方案（启动无终端、无权限死路）

### 5.1 脚本入口与风格

- 新增 `Scripts/install-app.sh`：`#!/bin/sh`、首行后 `set -eu`、开头 `cd "$(dirname "$0")/.."` 回到仓库根目录。
- 权限：入库时 `chmod +x`（Git mode `100755`），文档与测试统一以 `sh Scripts/install-app.sh ...` 调用。

### 5.2 命令行参数、默认值与退出码契约（唯一标准）

| 参数 | 值 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `--dest-dir` | 绝对目录路径 | `/Applications` | App 安装**父目录**，安装结果为 `<dest-dir>/LoveLife.app`；不存在时脚本 `mkdir -p` 创建 |
| `--desktop-dir` | 绝对目录路径 | `$HOME/Desktop` | 桌面目录，生成经典替身 `<desktop-dir>/爱生活`；不存在时脚本 `mkdir -p` 自动创建（在 `mktemp` 桌面临时子目录前创建） |
| `--help` 或 `-h` | 无 | — | stdout 打印用法文本（含 `--dest-dir` 与 `--desktop-dir` 字样），exit `0`，**不编译、不构建、不写任何文件** |

不支持 `--option=value` 与未知 flag。

**路径校验规则**（参数解析时立即执行，**先于**任何编译、`swift build` 或目录创建）：

1. 非空字符串（`[ -n "$1" ]`），不等于 `/`。
2. 必须以 `/` 开头（绝对路径；拒绝相对路径与未展开的 `~`）。
3. 不以 `//` 开头、不含 `..` 路径段（中间或末尾 `/..` 均拒绝，防止等价路径绕过），不含换行 LF（`\n`）、回车 CR（`\r`）或制表符 TAB（`\t`）。用 **`LC_ALL=C` 下 `tr` 删除这三个字节前后比较字节长度**的 POSIX 方式判断（不内嵌字面换行/回车跨行引号；`LC_ALL=C` 保证按字节处理，UTF-8 中文路径字节不属于这三个 ASCII 控制字节，绝不误伤中文路径；NUL 在 POSIX `execve` 参数层已被内核禁止）。具体写法见计划 Step 3.3 `validate_dir_arg()`，可直接照写。

**退出码与输出契约（测试断言严格按此执行，两边统一）**：

| 场景 | 退出码 | stdout | stderr |
| --- | --- | --- | --- |
| `--help` / `-h` | `0` | 多行用法说明，含 `--dest-dir` 与 `--desktop-dir` | 空（测试不断言成功 stderr） |
| 参数/路径校验失败（非绝对、空串、`/`、含 LF/CR/TAB、未知参数、缺参数值、裸位置参数、`HOME` 为空且未给 `--desktop-dir`） | `2` | **空（0 字节）** | **恰 1 行**，以 `install-app: ` 开头（固定说明文本，不回显含换行/回车的原始参数） |
| 运行期失败（目录冲突、不可写、`mktemp` 失败、`xcrun clang` 编译失败、`clang` 编译失败、`build-app.sh` 失败、`ditto` 失败、`codesign` 重签/验证失败、`create` 或 `resolve` 自检失败） | **统一 `1`**（脚本把所有关键外部命令包在 `if ! ...` 分支中显式 `exit 1`，不让 `set -e` 裸退） | **空（0 字节）**（所有子命令 stdout 均重定向到临时文件/变量或 `/dev/null`，只在全部成功末尾 `printf` 两行路径） | **非空且首行以 `install-app: ` 开头**：把子命令 stderr 捕获到临时日志文件（`$work_tmp` 尚未创建时，用 `if ! out="$(cmd 2>&1)"` 把 stderr 合并进命令替换变量捕获，成功后再把 `out` 赋给目标变量），失败时先向 stderr 打印一行 `install-app: <步骤> failed`（固定文本），再追加底层 stderr/日志尾部，保证首行前缀契约成立；所有 `mktemp`、`mkdir`、`mv`、`rm` 与编译/打包/签名命令均无例外地包裹（禁止裸 `set -e` 退出） |

成功时 stdout 恰两行（均为 `(cd 目录 && pwd -P)` 规范化后的物理绝对路径）：第 1 行 `<dest_dir_phys>/LoveLife.app`，第 2 行 `<desktop_dir_phys>/爱生活`，各以换行结尾。

### 5.3 脚本内部执行顺序（安全保护一次写对）

1. **解析与校验参数**（§5.2）：`--help` 直接 exit 0；非法参数走统一 `arg_fail` 打印固定一行到 stderr 并 `exit 2`。
2. **初始化回滚/trap 与编译经典替身小工具**（在任何 `swift build` / App 安装写入前完成）：
   - 脚本顶部初始化回滚状态变量 `install_verified=0`、`tmp_stage=""`、`backup_dir=""`、`tmp_desk=""`、`work_tmp=""`，并注册 `trap`（见步骤 4 的回滚与清理规则；信号 `HUP INT TERM` 用 `trap 'exit 1' HUP INT TERM` 转成非零 exit 后进入 `EXIT` trap）。
   - 创建 `work_tmp` 用 `if ! mk_out="$(mktemp -d 2>&1)"; then` 包装：失败时先输出 `install-app: create work tmp directory failed` 再输出捕获内容并 exit 1（此时 `work_tmp` 尚未创建，**不往 `$work_tmp` 内重定向日志文件**）；成功后 `work_tmp="$mk_out"`。把内嵌 C 源码写入 `$work_tmp/make-finder-alias.c`。
   - 编译器路径：实现采用 `compile_alias_tool()` 助手包装——`xcrun` 存在时调用 `xcrun clang "$@"`，否则调用 `clang "$@"`，整体由 `run_or_fail "compile finder alias tool"` 包裹（实现实测：直接调用 `xcrun --find clang` 返回的工具链内部 clang 不带 SDK sysroot，会报 `CoreServices.h file not found`，而 `xcrun clang` 自动带正确 SDK sysroot；失败时 stderr 首行仍为 `install-app: ` 并 exit 1）。
   - `mkdir -p .build/tools`（经 `run_or_fail "mkdir tools dir" mkdir -p .build/tools` 完整带 label 形式）后把工具编译到 `.build/tools/.make-finder-alias.tmp.$$` 并 `mv` 到 `.build/tools/make-finder-alias`（分别用 label `"compile finder alias tool"` 与 `"install finder alias tool"` 的完整 `run_or_fail` 调用执行，完整命令见计划 Step 4.3）；失败捕获 stderr 后按 §5.2 运行期格式打印（首行 `install-app: ` 前缀）并 `exit 1`。
3. **预检目标目录与桌面冲突（安全分支一次写全，放在 `build-app.sh` 之前）**：
   - `dest_dir` 若已存在但不是目录（`[ -e "$dest_dir" ] && [ ! -d "$dest_dir" ]`）→ 报错 `exit 1`。
   - **安装目标 `$installed_app`（`$dest_dir/LoveLife.app`）身份预检（Blocker 修复，放在 `build-app.sh` 与任何移动/删除之前）**：
     - 若为符号链接（`[ -L "$installed_app" ]`）或已存在但不是目录（`[ -e "$installed_app" ] && [ ! -d "$installed_app" ]`）→ stderr 首行 `install-app: ` 并 `exit 1`，绝不移动或删除它。
     - 若为已存在目录：要求 `Contents/Info.plist` 可读（`[ -r ... ]`），且 `plutil -extract CFBundleIdentifier raw -o -`（包装在 `if !` 显式分支捕获 stderr，失败先打 `install-app: ` 行再附错误并 `exit 1`）精确等于 `local.lovelife.desktop`，同时核对 `CFBundleExecutable` = `LoveLifeDesktop`（同样 `if !` 包装）；任一不符（非 LoveLife 目录、异 bundle id 如 `com.example.other`、损坏/无 plist 目录）一律报错 `exit 1` 拒绝覆盖，原目录字节不动且不产生 `.lovelife-*` 目录。
     - 预检通过后备份恒为目录，备份/回滚路径与 `-d` 判断完备；信号 trap 统一走 `on_signal()`（先 `printf 'install-app: interrupted by signal\n' >&2` 再 `exit 1`），保证信号中断 stderr 首行也为 `install-app: `；`installed_app_phys`/`desktop_entry_phys` 的 `pwd -P` 赋值用显式 `if !` 包装。
   - `desktop_entry="$desktop_dir/爱生活"`：
     - 若为符号链接（`[ -L "$desktop_entry" ]`）或目录（`[ -d "$desktop_entry" ]`）→ `install-app: desktop entry conflict` 并 `exit 1`。
     - 若已存在普通文件（`[ -e "$desktop_entry" ]`）→ 调用 `.build/tools/make-finder-alias is-alias "$desktop_entry"`（输出重定向）：**exit 0 表示它是可识别的经典 `alis` 替身（即使目标已被手动删除而悬空，也允许重装替换）；exit 非 0 表示普通用户文件或非替身文件，拒绝覆盖并 `exit 1`**。注意这里**不能用 `resolve` 判断能否替换**，因为悬空替身 `resolve` 必然失败但仍是合法的替身文件。
   - 若 `desktop_dir` 已存在但不是目录（`[ -e "$desktop_dir" ] && [ ! -d "$desktop_dir" ]`）→ 报错 `exit 1`。
4. **构建并安装 `.app`（同卷 staging 后移动替换并带失败回滚，不称目录整体「原子替换」）**：
   - 所有 `mkdir`/`mv`/`rm`/`ditto`/`codesign` 调用一律使用带 label 的 `run_or_fail "<非空label>" <cmd...>`（定义 `rof_label="$1"; shift` 后执行 `"$@"`，用 `$work_tmp` 下临时文件捕获子命令 stdout/stderr；失败先打 `install-app: <label> failed` 到 stderr 再追加捕获日志并 `exit 1`）或等价显式 `if !` 包装，**每个 `run_or_fail` 调用点都完整给出 label，绝不写漏掉 label 的形式**。`mktemp` 因 stdout 路径需要接收，用独立输出变量写法：`if ! mk_out="$(mktemp -d "$dest_dir/.lovelife-stage.XXXXXX" 2>&1)"; then`（先打 `install-app:` 行再打印 `mk_out` 内容并 exit 1）`fi; tmp_stage="$mk_out"`，`backup_dir` 同理。
   - `run_or_fail "mkdir dest dir" mkdir -p "$dest_dir"`；`if ! sh Scripts/build-app.sh >"$work_tmp/build.log" 2>&1; then` 打 `install-app: build-app failed` 首行并 `tail` 日志到 stderr 后 `exit 1`；确认 `.build/LoveLife.app/Contents/MacOS/LoveLifeDesktop` 可执行。
   - `tmp_stage` 与 `backup_dir` 分开创建，**旧备份绝不放进随后会被清理的 `$tmp_stage` 内**：
     - `tmp_stage`：`mktemp -d "$dest_dir/.lovelife-stage.XXXXXX"`（同卷，存新 App 暂存）。
     - `backup_dir`：`mktemp -d "$dest_dir/.lovelife-backup.XXXXXX"`（同卷独立目录，存旧 App 备份 `$backup_dir/LoveLife.app`）。
   - `run_or_fail "ditto app bundle" ditto ".build/LoveLife.app" "$tmp_stage/LoveLife.app"` → `run_or_fail "sign staged app" codesign --force --sign - "$tmp_stage/LoveLife.app"` → `run_or_fail "verify staged app" codesign --verify --strict "$tmp_stage/LoveLife.app"`。
   - 若 `$installed_app` 已存在：`run_or_fail "move old app to backup" mv "$installed_app" "$backup_dir/LoveLife.app"`；随后 `run_or_fail "install new app" mv "$tmp_stage/LoveLife.app" "$installed_app"`（若 `mv` 失败，`run_or_fail` 会 exit 1 并交由下面 `trap` 在 `install_verified != 1` 时统一恢复备份，不在正常代码里重复写一套分散的恢复分支）。
   - 对**最终安装路径**执行 `run_or_fail "verify installed app signature" codesign --verify --strict "$installed_app"`；**只有这条最终验证成功后**才立即把全局完成标志 **`install_verified=1`**（初值为 `0`，在步骤 2 初始化），随后用 `run_or_fail "clean backup dir" rm -rf "$backup_dir"` 与 `run_or_fail "clean staging dir" rm -rf "$tmp_stage"` 清理并把变量置空（清理后 `trap` 看到变量为空不会二次处理；若清理 `rm` 本身失败，`install_verified` 已是 `1` 不回滚已验证安装，`trap` 再兜底清理）。
   - `trap`（脚本内 `EXIT` 触发 `cleanup_install()`；`HUP INT TERM` 由 `trap 'exit 1' HUP INT TERM` 转成 `exit 1`）执行顺序与纪律：
     1. `cleanup_install()` 开头 `trap - EXIT`，**内部绝不调用 `fail`、`arg_fail`、`run_or_fail` 或任何会 `exit` 的函数**，首行捕获 `ci_rc=$?`、末尾以 `return "$ci_rc"` 原样回传原退出码（用 `return` 不用 `exit`，保留进入 trap 时的原始退出码：成功 0、失败 1/2，绝不被 trap 覆盖成 0）；清理命令统一经 `try_quiet()`（`if "$@" >/dev/null 2>&1; then :; fi`）执行，不使用 `|| true`、不触发 `set -e` 中断，与 `Scripts/check.d` 零 `|| true` 门禁口径一致。
     2. **先回滚判断**：只要备份有效存在（`backup_dir` 非空且 `[ -d "$backup_dir/LoveLife.app" ]`）且 **`install_verified != 1`**（覆盖正常失败、最终签名失败与信号中断等所有未完成验证的情况）：若当前 `$installed_app` 存在，先把它 `mv` 到 `$tmp_stage/rollback-unverified.app` 移出安装位置（若 `$tmp_stage` 已不可用则安全 `rm -rf` 该未验证目标包，失败容忍不中断 trap）；随后把 `$backup_dir/LoveLife.app` `mv` 回 `$installed_app`（trap 内 `mv`/`rm` 容错不中断后续步骤，用 `ci_restored` 记录恢复是否成功）。
     3. **再清理临时目录**：用非空变量 + `[ -d "$p" ]` + 目录名模式双重校验（`case "$p" in */.lovelife-stage.*|*/.lovelife-install.*)` 匹配 `mktemp` 随机尾缀，不写「以 `.lovelife-stage.` 结尾」）清理 `tmp_stage` 与 `tmp_desk`；**`backup_dir`（`*/.lovelife-backup.*` 模式匹配）只在 `install_verified = 1` 或备份已被移出恢复（`$backup_dir/LoveLife.app` 不再存在）时才删除**——若极端情况下恢复 `mv` 也失败，保留 `$backup_dir` 不删主人的最后一份好备份并向 stderr 打印 `install-app: backup retained at <path>`。最后清理编译残留 `.build/tools/.make-finder-alias.tmp.$$` 与 `work_tmp`（非空、非 `/` 且为目录才 `rm -rf`）。完整可照抄的 `cleanup_install()` shell 代码见计划 Step 4.3。
5. **创建桌面目录并生成经典 Finder 替身**（安装签名已通过 `install_verified=1`，桌面步骤失败时只清理临时目录、保留已验证安装的新 App，不回滚 App 安装——桌面入口未替换前旧替身也保持不变）：
   - 在 `mktemp` 桌面临时目录之前显式执行 `run_or_fail "mkdir desktop dir" mkdir -p "$desktop_dir"` 自动建目录（支持测试传入尚不存在的嵌套 `--desktop-dir`）。
   - `tmp_desk` 用上述独立输出变量的 `mktemp -d "$desktop_dir/.lovelife-install.XXXXXX"` 包装创建。
   - `run_or_fail "create finder alias" .build/tools/make-finder-alias create "$installed_app_phys" "$tmp_desk/爱生活"`（`run_or_fail` 重定向子命令 stdout，`create` 本身成功 stdout 也必须为空）。
   - **自检**：`if ! resolved_path="$(.build/tools/make-finder-alias resolve "$tmp_desk/爱生活" 2>"$work_tmp/resolve.err")"; then` 打 `install-app: ` 首行并附日志后 `exit 1`（`resolve` 的 stdout 只被脚本捕获进变量，**绝不直接漏进安装脚本 stdout**）；比较 `(cd "$resolved_path" && pwd -P)` 与 `installed_app_phys="$(cd "$installed_app" && pwd -P)"` **完全一致**才允许替换；不一致报 `install-app: ` 并 `exit 1`。
   - `run_or_fail "install desktop alias" mv -f "$tmp_desk/爱生活" "$desktop_entry"`（同目录普通文件单文件改名替换；只覆盖已预检确认可替换的目标）→ `run_or_fail "clean desktop temp" rm -rf "$tmp_desk"` 并置空 `tmp_desk=""`。
   - 脚本**不**在替身或环境里写入任何 `LOVELIFE_DATA_DIR`、不自动 `open` App（安装只放置入口）。

### 5.4 内嵌 C 经典替身工具规格（`create` / `resolve` / `is-alias`）

内嵌于 `Scripts/install-app.sh` 的 heredoc C 源码，用 `clang -O2 -Wno-deprecated-declarations -framework CoreServices -framework Foundation` 编译（`-Wno-deprecated-declarations` 必须有，避免 deprecated 警告混入 stderr）。只用 `CoreServices` 与 `Foundation` 框架、C 标准库。所有 Carbon `OSStatus` 调用检查 `== noErr`；所有内存/句柄在失败路径经统一清理标签释放。

- **资源句柄与错误检查硬规则（审查员实测踩坑）**：
  - 声明写 **`ResFileRefNum refNum = 0;`**——现代 SDK 中 `ResFileRefNum` 是 `FSIORefNum`（32 位 `int`），**严禁用 `SInt16` 类型**（`FSOpenResourceFile` 通过指针写 32 位值会踩坏栈内存；资源引用号**严禁使用 `SInt16`**，审查员实测用 16 位类型声明当场 `Bus error: 10`、exit 138）。
  - `UseResFile(refNum)` 与 `AddResource(...)` 返回类型是 **`void`**（没有返回值可赋给 `st`），调用后**立即检查 `ResError()`**：`if (ResError() != noErr)` 视为失败并走失败清理。
  - 用 `Boolean resFileOpen = false;` 跟踪打开状态：`FSOpenResourceFile` 成功后置 `true`。成功路径在 `AddResource` 的 `ResError()` 检查通过**之后**调用 `CloseResFile(refNum)` 并置 `resFileOpen = false`；`CloseResFile` 之后文件已关闭，不再对该文件句柄调用 `ResError()` 做失败判定。**失败清理路径若 `resFileOpen` 仍为真，先在 `CloseResFile` 前读取记录 `ResError()` 判断错误，再调用 `CloseResFile(refNum)` 并置 `resFileOpen = false`**，随后才执行 `DisposeHandle`/释放引用并清理残缺文件，保证资源叉已打开时不漏关、不重复关。
  - `aliasH` 所有权：`AddResource((Handle)aliasH, 'alis', 0, NULL)` 成功后资源句柄归资源文件管理，把本地 `aliasH = NULL`（或置标志）避免重复释放；若在 `AddResource` 之前或 `AddResource` 失败时退出，在统一失败清理处对仍非空的 `aliasH` 调 `DisposeHandle((Handle)aliasH)`，并 `CFRelease` 已创建的 `CFString`、释放已 `malloc` 的缓冲区，同时尽力清理未完整生成的目标新文件（仅限本次 `create` 刚新建的那个路径）。
- 子命令 `create <targetAppPath> <newAliasPath>`（`<newAliasPath>` 必须尚不存在）：
  1. **先用 `lstat(outPath, &lst)` 检查输出路径不存在**（若已存在则立即报错 exit 1，绝不覆盖已有文件或目录）；再拆出父目录与文件名，`FSPathMakeRef` 得 `targetRef` 与 `parentRef`；`FSNewAliasMinimal(&targetRef, &aliasH)`（`fileCreated` 仅在 `FSCreateResourceFile` 真正成功后置真）。
  2. `CFStringCreateWithCString` UTF-8 → `UniChar`；`FSGetResourceForkName(&rStr)` 得 `HFSUniStr255`；`FSCreateResourceFile(&parentRef, uCount, uBuf, 0, NULL, rStr.length, rStr.unicode, &newRef, NULL)` 创建带资源叉的新文件（`dupFNErr` 报错退出）。
  3. `FSGetCatalogInfo` 读 `FSCatalogInfo`，`FInfo fi; memset(&fi,0,sizeof(fi)); fi.fdType='alis'; fi.fdCreator='MACS'; fi.fdFlags=0x8000; memcpy(info.finderInfo,&fi,sizeof(FInfo));` 后 `FSSetCatalogInfo`（**必须用 `FInfo` 结构体内存布局写字段**，不能手按字节写 `finderInfo[8]`）。
  4. `FSOpenResourceFile(&newRef, rStr.length, rStr.unicode, fsRdWrPerm, &refNum)`（**必须传 `rStr` 资源叉名，传 NULL 会写进数据叉**；成功后置 `resFileOpen=true`）→ `UseResFile` + `ResError()` → `AddResource` + 先取 `ResError()` 检查 → 确认无错误后才置 `aliasH=NULL` 移交所有权（失败路径句柄仍由 cleanup 释放） → `CloseResFile` 并置 `resFileOpen=false` → 释放 `cfName`/`uBuf`；失败清理分支按上面 `resFileOpen` 规则先关资源叉再释放句柄/内存并删残缺文件。
  5. 全部成功 **`stdout` 为空、exit `0`**；任一步失败 stderr 输出 `make-finder-alias: ...` 并 **exit `1`**。
- 子命令 `resolve <aliasPath>`：
  1. `FSPathMakeRef` 成功后调 `FSResolveAliasFile(&ref, false, &isDir, &wasAliased)`——**第二个参数 `bMount` 必须为 `false`**（禁止触发挂载离线/网络卷或弹挂载窗口，保证纯本地解析），`isDir` 类型为 `Boolean`、`wasAliased` 为 `Boolean`。
  2. 要求 `st == noErr` 且 `wasAliased` 为真：满足则 `FSRefMakePath` 取目标绝对路径，`printf("%s\n", buf)` 输出一行、exit `0`；**失败一律 stderr 一行报错并固定 `exit 1`**（固定为 `1`，不使用其他退出码）。
  3. 用途限定：只用于**已确认目标存在**的场景（安装后新替身自检、测试 4 验证替身指向），不用来做碰撞预检（悬空替身解析必失败）。
- 子命令 `is-alias <path>`（供碰撞预检区分「旧 Finder 替身（含悬空）」与「普通用户文件」，纯本地元数据检查）：
  1. `FSPathMakeRef` → `FSGetCatalogInfo(&ref, kFSCatInfoFinderInfo, &info, NULL, NULL, NULL)`；把 `info.finderInfo` 用 `memcpy` 读入 `FInfo fi`。
  2. 判定条件：`fi.fdType == 'alis'` 且 `(fi.fdFlags & 0x8000) != 0`（即类型为 `alis` 且带经典 alias 标志位；不解析目标文件是否存在，因此悬空旧替身仍判定为真）。判定为真时 stdout 为空、exit `0`；不是替身或路径无效时 **stdout 为空、exit `1`**（stderr 可空或一行简短说明，脚本调用处重定向 stderr 不影响契约）。

### 5.5 安全性、幂等与桌面文件保护

- **无 `sudo`、无权限弹窗、不触发挂载**：脚本不含 `sudo`、`osascript` 或 Finder 脚本；`resolve` 显式 `bMount=false`；不主动 `open` App。
- **目录边界**：`install-app.sh` 的 `rm` 只作用于经 `case` 前缀模式 `*/.lovelife-stage.*`、`*/.lovelife-backup.*`、`*/.lovelife-install.*` 校验且非空的脚本 `mktemp` 目录变量、系统 `mktemp` 的 `$work_tmp`（非空且非 `/` 校验）与仓库 `.build` 内临时文件；绝不删除 `<dest-dir>` 或 `<desktop-dir>` 目录本身。
- **替换规则**：`<dest-dir>/LoveLife.app` 只通过「先移入独立 `backup_dir` 再移入新包」替换，最终签名校验通过前不删备份；桌面 `<desktop-dir>/爱生活` 只通过预检（非链接/目录、普通文件须 `is-alias` 为真）后用同目录 `mv -f` 替换，绝不先 `rm` 桌面目标。
- **幂等**：重复执行同一命令，结果始终只有一份 `<dest-dir>/LoveLife.app` 和一份 `<desktop-dir>/爱生活`，无 `.lovelife-*` 临时/备份目录残留；桌面其他文件与文件夹原样保留。若 App 正在运行，更新到新 inode 后移动替换目录项，不截断正在运行的二进制文件，旧实例退出后下次启动自动运行新版本。

### 5.6 备选方案说明（供主人日后需要时参考，不进默认脚本路径）

- **符号链接备选**：若主人偏好链接，可在已安装后执行 `ln -sfn /Applications/LoveLife.app "$HOME/Desktop/爱生活"`（操作前确认目标不存在重要文件）。`open` 实测可拉起目标 App、继承目标图标，但**物理双击行为未确认**（可能打开所在目录）、标签等于链接文件名，因此本工单默认采用经典 Finder 替身。
- **手动 Finder 替身**：主人在访达中对已安装 App 右键 →「制作替身」，把替身拖入桌面并命名「爱生活」。需要主人手动操作，作为安装脚本之外的补充说明（README 常见问题一句话带过）。

## 6. 日常库保护与验收口径

### 6.1 自动测试的硬边界

- `Scripts/check.d/80-desktop-icon-launcher.sh` 内所有安装目录与桌面目录都用 `mktemp -d` 下的沙箱路径并通过 `--dest-dir`、`--desktop-dir` **显式传给每一次 `install-app.sh` 调用**；测试 3 的畸形负例也把安全沙箱双参数写在前面、畸形 token 放在后面，并统一带 `HOME="$scratch/fake-home"` 环境前缀与 `$scratch` 工作目录执行；绝不省略这两个参数去实跑默认路径。测试**严禁**安装到真实 `/Applications` 或写真实 `~/Desktop`（也不写它们下面的测试文件），绝不触碰真实默认日常库 `~/Library/Application Support/LoveLife/`。可以执行 `Scripts/build-app.sh` 写仓库内 `.build/`。
- `open` 启动测试（`test_desktop_launcher_open_isolated_data_dir`）必须显式执行：
  `open -n --env LOVELIFE_DATA_DIR="$iso_data" <沙箱桌面替身路径>`
  依据 §2.4 实测：`--env` 强制覆盖外部 shell 的 `LOVELIFE_DATA_DIR`，`-n` 强制启动独立新实例（避免复用已在运行的默认库实例导致环境变量被忽略）；测试在隔离目录确认 `LoveLife.sqlite` 由新实例建立、`PRAGMA user_version` 为 `2`，并用 `$cli`（显式带该隔离 `LOVELIFE_DATA_DIR`）写入/读取一条虚构任务验证跨进程一致。
- 测试启动桌面 App 会在本机桌面**短暂激活窗口并可能抢占焦点**（预期行为，README 测试说明中也写明），测试结束由脚本自动关闭。
- **进程清理统一策略（精确路径匹配 + TERM 后 KILL 兜底，禁止 `lsof` 找进程）**：
  - 通过 `ps -axo pid=,comm=` 匹配 `comm`（可执行路径，不含参数）精确等于本测试沙箱内安装副本二进制路径（比较前统一规范化 `/private/var` 与 `/var` 前缀并取 `pwd -P` 物理路径）得到 PID 集合——因为目录在全新 `mktemp` 沙箱内，绝不可能是主人的正式 App 进程。严禁 `pkill` / `killall`（可能误杀主人正式实例），也不用 `lsof` 查 SQLite 文件（短连接空闲时查不到）。
  - 先对精确 PID 列表发 `TERM` → 有界轮询等待最多 **8 秒**（16 次 × 0.5 秒）→ 对仍存活的精确 PID 发 `kill -KILL`（实测部分 `LoveLifeDesktop` 实例 SIGTERM 8 秒仍不退出，需 SIGKILL 兜底）→ 再轮询最多 **5 秒**（20 次 × 0.25 秒）确认这些 PID 全部退出（`kill -0` 失败视为已退出）→ **只有确认进程全部退出后**才执行 `rm -rf "$scratch"`，避免留下持有已删库文件句柄的孤儿 GUI 进程。
  - 正常测试收尾调用带检查的终止函数（超时未退出则 `fail`）；`trap` EXIT 清理函数使用容错版终止函数（`|| true` 仅允许出现在 EXIT trap 的信号/清理调用容错，trap 内绝不调用 `fail` 或 `exit`）。

### 6.2 自动测试函数清单（与实施计划完全一致）

新增文件固定为 `Scripts/check.d/80-desktop-icon-launcher.sh`（入库 `chmod +x`、Git `100755`；`Scripts/check.sh` 与独立运行都统一用 `sh` 调用）。脚本内按下列顺序显式调用 7 个测试函数（全部使用沙箱参数，业务断言不用 `|| true`；不使用非 POSIX 的 `local` 关键字）：

| 顺序 | 测试函数精确名称 | 核心可证伪断言与覆盖需求 |
| --- | --- | --- |
| 1 | `test_master_icon_source` | 资产输入槽 `Assets/Icon/AppIcon-1024.png` 存在且为普通文件，`sips -g pixelWidth -g pixelHeight -g hasAlpha` 校验为 1024×1024 且 `hasAlpha=yes`；由它经 `sips` 生成的 iconset 恰好含标准 10 个非空尺寸文件、`iconutil -c icns` 产出非空 `.icns`（头 4 字节与 `sips` format 均为 `icns`），`iconutil -c iconset` 反解回 10 个非空文件（`AC18-01`） |
| 2 | `test_build_app_icon_bundle_and_signature` | `build-app.sh` 全新清理重建产物：`CFBundleIconFile` = `AppIcon`；§1.4 全部 **9 个既有键**精确等于表值；`LSEnvironment` 不存在；`Resources/AppIcon.icns` 非空、头 4 字节 `icns`、`sips` format 为 `icns`、`iconutil` 反解 10 个标准尺寸齐全且抽查 16 与 1024 像素；`codesign --verify --strict` 通过（`AC18-01`、`AC18-02`） |；另用沙箱复制脚本夹具验证源图为 512×512、无 alpha、缺失或符号链接时在 `swift build` 前以非零退出并输出 `build-app: ` 错误且不生成 `.build`（均在函数内）
| 3 | `test_install_help_and_invalid_args` | `--help`/`-h` exit 0 且 stdout 含 `--dest-dir`、`--desktop-dir`；相对路径、空串、`/`、含 LF/CR（`\r`）/TAB 沙箱内路径、尾部未知参数、尾部重复 flag 缺值、尾部裸位置参数、`..` 路径段与 `//` 开头均 exit `2`、stdout 0 字节、stderr 恰 1 行以 `install-app: ` 开头；每个调用先给安全沙箱双目录参数、畸形 token 放最后，并加 `HOME="$scratch/fake-home"` 环境前缀且在 `$scratch` 工作目录运行（解析器若有 bug 忽略畸形参数也只会落进沙箱），断言 fake HOME 默认目录与仓库相对测试路径未被创建；本函数只调用 `install-app.sh`（`AC18-05`） |
| 4 | `test_install_to_override_dirs_idempotent` | 用**尚不存在的嵌套** `dest` 与 `desk`（如 `$scratch` 下带空格的 `dest parent/apps` 与 `desktop parent/new desk`，测试脚本不预建它们）验证自动创建；第 1 次安装后 `$desk` 自动建好、stdout 恰 2 行物理路径；安装后 `.app` 9 键 + 图标 + 无 `LSEnvironment` + 严格签名；桌面 `爱生活` 非符号链接、`make-finder-alias resolve` 解析物理路径精确等于安装目标（工具由本测试函数第 1 次调用 `install-app.sh` 生成，自给自足）；随后往 `$desk` 放入 `keep.txt` 与 `keep folder/note.txt` 再跑第 2 次验证幂等、用户文件字节不变、两目录均无 `.lovelife-*` 临时/备份残留（`AC18-03`、`AC18-04`、`AC18-05`） |
| 5 | `test_install_collision_protection` | 桌面同名普通文件/目录/符号链接及安装目标 `$installed_app` 为非 LoveLife 目录（含 `precious.txt` 子文件）/普通文件/符号链接/异 bundle ID（如 `com.example.other`）时均 exit `1`、stdout 空、stderr 首行 `install-app: `，原文件与目录内容字节不动、无 `.lovelife-*` 残留；正常 `local.lovelife.desktop` 旧包重复升级仍成功；C `create` 拒绝已存在输出路径且不修改原文件；桌面悬空旧替身可重装替换；模拟最终安装路径 `codesign --verify` 失败时返回 exit `1`、旧版 App 目录原 inode 与二进制哈希恢复、`/usr/bin/codesign --verify --strict` 通过且无 staging/backup 残留（`AC18-03`–`AC18-05`） |
| 6 | `test_desktop_launcher_open_isolated_data_dir` | 函数内自行拼路径并自己调用一次 `install-app.sh` 装到本函数专属沙箱目录（不依赖测试 4 全局变量或安装状态），不假定执行顺序；以 `open -n --env LOVELIFE_DATA_DIR="$iso_data" <沙箱替身>` 启动独立实例，确认临时库从无到有、`user_version=2`、`tasks` 表存在（轮询结束后显式断言 `v1=2` 且 `v2=1`，不依赖后续步骤间接失败）、精确 `comm` 路径进程在运行；`$cli` 同隔离库新增并读回虚构任务；按「TERM 8s → KILL 5s → 确认退出」策略清理并确认无残留进程后检查库在 `$scratch` 内（`AC18-04`、`AC18-06`） |
| 7 | `test_readme_documents_install_and_isolation` | README 含 `Scripts/install-app.sh`、`--dest-dir`、`--desktop-dir`、`/Applications/LoveLife.app`、`LOVELIFE_DATA_DIR` 隔离说明、`AppIcon` 与 `Figma` 正式图标来源说明，且不把当前图标描述为「临时占位」；「桌面人工复核入口」原有小节保留（`AC18-06`） |

### 6.3 「双击用默认日常库」的安全验证方式（含待主人拍板项）

三层证据闭环，不拿主人日常库冒险，并严格避免「无 `-n` 复用默认库窗口导致虚构数据写进真实日常库」：

1. **代码与静态契约层**：`StoreLocation` 未设 `LOVELIFE_DATA_DIR` 时固定解析到 `~/Library/Application Support/LoveLife/LoveLife.sqlite`（已有 Core 测试保障）；自动测试断言 `.build` 与安装后 `.app` 内都没有 `LSEnvironment` 键，替身只是文件引用、不含 shell 包装或启动脚本。
2. **隔离启动层（自动 + 截图）**：用 `open -n --env LOVELIFE_DATA_DIR=<隔离目录> <沙箱替身>` 打开替身，证明「替身 → LaunchServices → 目标二进制 → 打开指定隔离库并读写」链路真实可用（措辞为 `open` 实测拉起 App / LaunchServices 启动）。GUI 截图用这个隔离库 + 虚构任务数据拍，保证 PR 截图脱敏。
3. **人工验收步骤（解锁会话执行；真实桌面入口仅在主人单独确认授权安装后使用）**：
   - **A. 默认库计数前后核对（不新增/修改/删除任务数据，非文件系统只读）**：
     1. 终端记录默认库 `status` 基线：`env -u LOVELIFE_DATA_DIR .build/debug/lovelife --json status`，记下返回的 `taskCount`（`status` 会正常维护 WAL 与权限，不保证文件系统元数据不变，但不增改删任务数据）。`status` 的 `taskCount` 是**全表任务总数**，UI 显示的是收集箱未分类数或当日计划数，**两者口径不同，不做「与界面数字相等」断言**，只确认窗口正常打开并显示默认库已有内容。
     2. 在桌面双击 `爱生活` 替身（物理鼠标双击，主人授权的 Finder 入口）→ 确认不弹终端窗口、Dock 出现品牌图标与「爱生活」、主窗口正常显示默认库内容。再用 `status` 复核 `taskCount` 前后未因打开而改变（若外部 Agent/CLI 并发在写入则按实际记录说明）。
     3. **进入 B 之前必须退出桌面**：按 `⌘Q` 退出桌面 App，并确认**没有任何残留连接默认库的本安装路径桌面实例**（用 `ps -axo pid=,comm=` 核对路径为本次安装 `.app` 的 `LoveLifeDesktop` 已无进程；如窗口只是关闭而未退出，确认 `applicationShouldTerminateAfterLastWindowClosed` 生效或再次 `⌘Q`），直到确认进程退出后再执行 B。
   - **B. 隔离库全链路写入 + 退出重开保留（强制 `-n --env`，全部在临时库）**：
     1. 准备隔离目录与替身路径：`SHOT_DATA_DIR="$(mktemp -d)"`（隔离数据目录）；`ENTRY_ALIAS` 设为已安装的 `<桌面目录>/爱生活`（或沙箱 `--desktop-dir` 下的 `爱生活` 替身，不打开真实默认库窗口）。
     2. 启动隔离实例（**必须带 `-n` 和 `--env`**）：
        `open -n --env LOVELIFE_DATA_DIR="$SHOT_DATA_DIR" "$ENTRY_ALIAS"`
     3. **输入任何虚构任务之前**，先在终端确认新隔离库已由本次新实例建立：轮询直到 `[ -f "$SHOT_DATA_DIR/LoveLife.sqlite" ]` 且 `sqlite3 "$SHOT_DATA_DIR/LoveLife.sqlite" 'PRAGMA user_version;'` 输出 `2`；并用 `ps -axo pid=,comm=` 确认有本次安装路径的桌面进程在运行（若 `$SHOT_DATA_DIR` 长时间未建库，**立即停止**，绝不切换到已打开的默认库窗口输入测试数据）。确认无误后，在刚由该隔离实例打开的窗口里输入一条虚构任务（如「纸船验收样例」）按回车保存。
     4. 用同一隔离库的 CLI 查回核对（显式传目录）：`LOVELIFE_DATA_DIR="$SHOT_DATA_DIR" .build/debug/lovelife --json list` 确认读到刚输入任务的 ID 与标题一致。
     5. `⌘Q` 退出该隔离实例，并用 `ps` 确认对应进程已退出；随后**完整写出重开命令**重新启动隔离实例验证保留：
        `open -n --env LOVELIFE_DATA_DIR="$SHOT_DATA_DIR" "$ENTRY_ALIAS"`
        确认窗口重新显示该虚构任务；核对完毕后 `⌘Q` 关闭 App。截图只用这个隔离库窗口。

### 6.4 验收第 3 条口径（待主人拍板，不在文档中擅自替换验收标准）

Issue #18 验收清单第 3 条原文要求「双击启动后使用默认日常库……桌面新增/修改一条测试任务后，同默认库的 `lovelife` 能读到一致结果；退出重开桌面仍保留」。而 Core 与 CLI 当前**没有删除任务的接口**（只有完成、取消、归档目录），任何写进默认日常库的虚构测试任务**都无法删除**，会永久留在主人的正式清单里。

因此把以下两个选项**明确标为待主人定夺（协调者 Siri 会连同图标选择一起向主人确认）**，主人拍板前 Worker 不在 PR 中声称验收第 3 条已按原字面口径完成：

- **选项 1（替代验证方案，需主人认可替代原字面写入要求）**：默认日常库只做 §6.3-A 的 `taskCount` 前后不变核对与窗口正常显示确认（不在默认库写入测试任务），「桌面新增 → 同库 CLI 查到 → 退出重开保留」全链路在 §6.3-B 的**隔离临时库**中用 `open -n --env` 完成。优点是对主人日常数据零残留、零污染；代价是字面验收路径从默认库改为隔离库，因此必须主人点头认可。
- **选项 2（保留默认库写入，由主人亲手执行真实任务）**：严格保留「默认库写入并重启保留」，但不写虚构假数据——由主人本人在桌面窗口亲手新增一条**自己真实需要保留的日常任务**（例如「今晚散步二十分钟」），用 `lovelife --json list` 按该任务标题/ID 查到一致，退出桌面重开确认仍在。满足工单第 3 条原意且库里留下的是主人本来要用的任务，不是删不掉的测试垃圾。Worker 未经主人明确同意绝不代写默认库。

无论选哪项，PR 验收栏都如实写明主人选了哪项及对应实测证据；未拍板前如实标注「验收第 3 条默认库写入方式待主人确认」。

## 7. 图标在桌面、访达与 Dock 的缓存说明

- `build-app.sh` 每次先清理 `.build/LoveLife.app` 再全新写入二进制、`Info.plist` 与 `AppIcon.icns`；`install-app.sh` 使用全新 inode 的 `.app` 目录移动替换安装，LaunchServices 一般会重新读取图标。
- 若个别机器 Dock 或访达因系统图标缓存暂时仍显示旧图标，人工步骤中包含：执行 `lsregister -f /Applications/LoveLife.app` 并 `touch /Applications/LoveLife.app`（完整路径 `/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister`；`killall Dock` 或重启只在主人同意后由人工执行，脚本默认**不**杀 `Dock` 进程）。

## 8. 风险与缓解

| 风险 | 影响 | 缓解与验收兜底 |
| --- | --- | --- |
| `Carbon` 替身 API 已标记 deprecated（自 macOS 10.8 标记） | 编译警告或未来 macOS 移除导出 | 实测当前 macOS `.tbd` 仍导出全部符号且功能完整；编译加 `-Wno-deprecated-declarations`；`check.d` 每次实测 `create`、`is-alias`、`resolve` 与 `open` 替身，若未来系统移除会立即红而非静默坏 |
| 内嵌 C 类型/资源叉错误（`SInt16` 栈溢出、写进数据叉、`FInfo` 字节序错、`ResError` 漏查） | 崩溃（Bus error）或替身不被识别 | §5.4 固定 `ResFileRefNum refNum = 0;`、`rStr` 资源叉名、`FInfo` 字段赋值与 `ResError()` 检查、失败 `DisposeHandle`；测试断言 `resolve` 指向目标且 `open` 拉起目标进程 |
| `sips` / `iconutil` 生成失败或尺寸不全 | `.icns` 无效或图标缺失 | `build-app.sh` 先清理旧包再组装，`set -eu` 遇错即停；测试用 `iconutil -c iconset` 反解 10 个标准文件 + `icns` 文件头校验 |
| 先签名后拷图标或旧包残留 | `codesign --verify --strict` 失败 | `build-app.sh` 先 `rm -rf` 固定 `.build/LoveLife.app` 再「全部资源落盘 → codesign → verify」；测试对 `.build` 产物与安装后产物各跑一次严格验证 |
| 非 admin 用户 `/Applications` 不可写 | 默认安装失败 | exit 1，stderr 首行 `install-app: ` 提示 `--dest-dir "$HOME/Applications"`，不自动 `sudo`，README 给出该命令 |
| 自动或人工 `open` 未带 `-n` 复用默认库实例导致隔离环境失效 | 虚构任务写入真实默认日常库且无法删除 | 所有隔离启动强制 `open -n --env LOVELIFE_DATA_DIR=...`；人工 A 核对完默认库先 `⌘Q` 并确认进程退出再做 B；B 输入前先确认隔离库已创建；测试清理用精确 `comm` 路径 PID「TERM 8s → KILL → 确认退出后再删目录」 |
| 悬空旧替身无法 `resolve` 被误判为普通文件拒绝覆盖，或普通文件被误覆盖 | 重装卡壳或误删用户文件 | 碰撞判断用 `is-alias`（只看 `alis` 类型与标志位，含悬空替身放行），安装后自检才用 `resolve`；测试 5 同时覆盖普通文件拒绝与悬空替身成功替换 |
| 当前会话屏幕锁定导致截图全黑或物理双击未实测 | PR 缺实拍证据 | 实现阶段在解锁且具屏幕录制权限会话按截图清单重拍；明确区分 `open` 启动证据与物理双击人工验收 |

## 9. 文档一致性回写计划与负责文件白名单

### 9.1 实现阶段负责文件白名单（9 个文件，供协调者 Siri 核对）

实现阶段**只允许新增或修改以下 9 个文件**，白名单之外的源码、`Package.swift`、`Scripts/check.sh`、既有测试均不得改动：

1. `Scripts/build-app.sh`（修改：清理旧包、`CFBundleIconFile`、`Resources/AppIcon.icns`、`sips`/`iconutil` 管线、签名在最后）
2. `Scripts/install-app.sh`（新增：安装 + 内嵌 C 替身工具 + 参数/冲突/回滚契约，入库 `chmod +x`）
3. `Assets/Icon/AppIcon-1024.png`（主人 Figma 正式图标 PNG：960×960 原稿重采样至 1024×1024；后续更新覆盖同名文件）
4. `Scripts/check.d/80-desktop-icon-launcher.sh`（新增：自动验收子脚本，7 个精确测试函数；入库 `chmod +x`（`100755`），测试统一用 `sh` 调用，被 `Scripts/check.sh` 自动循环执行）
5. `README.md`（修改：新增桌面安装/图标说明（含 Figma 正式图标来源与同名覆盖换图说明）、沙箱测试运行方式与测试抢焦点说明；保留 `LOVELIFE_DATA_DIR` 隔离调试步骤）
6. `docs/architecture.md`（修改：补充图标资源/签名顺序与安装替身说明，保留 `## CLI` 二级标题，不改 Core/CLI 契约表）
7. `docs/roadmap.md`（修改：如实注明桌面一键安装与图标打包交付及正式 Figma 图标已接入状态；保持 v0.1 已有 GUI 待补验项原状）
8. `docs/superpowers/specs/2027-01-01-lovelife-desktop-icon-launcher-design.md`（修改：按本次纯资产输入调整与实现结果回写）
9. `docs/superpowers/plans/2027-01-01-lovelife-desktop-icon-launcher-plan.md`（修改：按本次调整回写并勾选已验证步骤 `- [x]`）

> 关于三份 v0.1 源文档：#18 是独立增量工单，不改 v0.1 需求编号 R01–R15/A01–A15、不改技术契约与数据模型，故**不修改这三份 v0.1 文档**，避免触碰历史已定稿范围与未补验 checkbox。Issue #18 工单描述由协调者 Siri 回填：设计文档与实施计划路径链接、负责文件白名单、主人选定的图标概念编号、主人拍板的验收第 3 条口径，以及标签状态流转（`Planned` → `In Progress` → `In Review`）。

### 9.2 后续门禁与合并节奏

- 非美术实现按 TDD 完成后提交本地普通 commit 并推送分支，创建 base `main` 的 Draft PR，标题为 `LL #18｜桌面一键启动图标与应用图标设计`，正文单独一行 `Closes #18`（并附 `## 文档偏差说明` 与正式图标来源说明）。
- Worker 不合并 PR、不开 auto-merge、不转 Ready、不关 Issue、不删分支、不清理 Worktree。合并时机由主人决定：主人可选择先合并打包与安装管线（后续 Figma 导出覆盖 PNG 即换图），或等 Figma 素材替换后一并合并。

## 10. 文档偏差与调整记录

- **2027-01-01 图标美术来源调整（依据主人在事项 #34 的决定）**：原计划由 `Scripts/render-app-icon.swift` 程序内绘制 A/B/C 概念并由主人挑选；现主人改为在 Figma 自行绘制最终图标并指示「你先别动了，设计就别管了，你把其他部分做完先」。因此：
  - **取消** `Scripts/render-app-icon.swift` 及其 `--concept`、`--verify`、`--stats` 接口，不创建该文件；白名单由 10 个文件调整为 **9 个文件**。
  - **测试 `test_master_icon_source` 改为纯资产与格式契约断言**：1024×1024、`hasAlpha=yes`、10 尺寸 iconset 与有效 `.icns` 往返；删除概念专属 `--concept` 与 teal/gold 像素比例断言（不再规定图标内部美术内容，给 Figma 最终素材留出自由创作空间）。
  - **当前入库主源图已换为主人正式图标**：早期打通管线时曾短暂使用单色圆角测试块，主人 Figma 图标到位后已逐字节覆盖替换（960×960 原稿重采样至 1024×1024）；README、PR 与路线图已同步改为正式图标表述，交付与截图均使用正式图标。
  - **保持不变的定稿契约**：`install-app.sh` 参数与路径校验（含 LF/CR/TAB）、C 替身工具 `create`/`resolve`/`is-alias` 与 `ResFileRefNum`/`ResError` 规则、staging + 独立备份回滚 trap（`install_verified` 标志）、`run_or_fail` 全 label 与 `mktemp` 全包装、stderr 首行 `install-app: ` 前缀、stdout 恰两行、测试全沙箱 + fake HOME 兜底、7 个测试函数名与顺序、`Package.swift`/`Sources`/`Tests`/`Scripts/check.sh` 零改动。
  - 此前草案中的「默认库验收第 3 条口径」若尚未经主人单独拍板，Draft PR 中如实标注默认库写入方式与隔离库验证边界，不代主人决定。

### 10.1 实现结果与实测验证记录（2027-01-01）

- **实现与文档状态**：非美术部分已按 TDD 完成实现并跑通全量门禁；初始 TDD 基线 `3c7444d` 时 `swift test` 为 52 项；普通 `git merge origin/main` 同步含 #20 删除功能的主线（`cafe32b`）后，`swift test` 实测 **62 项全部通过**，`Scripts/check.sh` 执行 `10`–`85` 全部子脚本（含 `80` 与 `85-task-delete.sh`）全部通过。`Scripts/check.sh`（自动包含新增 `80-desktop-icon-launcher.sh` 的 7 个测试函数）、`swift build`、`Scripts/build-app.sh`、`swift build --product LoveLifeDesktop` 均通过；`Scripts/check.d` 下保持 **0 处 `|| true`**（清理统一用 `try_quiet`）。
- **C 工具与编译细节回写**：编译由 `compile_alias_tool` 经 `xcrun clang` 执行（保证 SDK sysroot 正确），替代早期草案的 `xcrun --find clang` 直接取路径方式；其余 C 规则（`ResFileRefNum`、`resFileOpen` 失败先关叉、`ResError` 检查、`bMount=false`、`is-alias` 区分悬空替身）均按计划原样实现。
- **自动测试发现并修复的进程清理缺陷（已验证）**：首轮运行测试 6 后发现沙箱测试 App 残留孤儿进程——原因是 `mktemp` 返回的逻辑路径 `/var/...` 与二进制 `pwd -P` 物理路径 `/private/var/...` 前缀不一致，导致 `terminate_test_app` 的沙箱前缀守卫误判跳过清理并清空变量、后置断言又读了已清空的变量（假绿）。修复：脚本 `scratch` 统一规范化为 `pwd -P` 物理路径、守卫拒绝时 `fail` 而非静默放行、后置断言使用独立保存的 `t6_bin` 变量。修复后**连续运行 3 次 `80` 脚本全部通过且 0 沙箱孤儿进程残留**；此前残留的 4 个本次测试孤儿进程已按精确路径核对后清理，未触碰主人正在运行的桌面进程（PID 5471）及其他工作区进程。
- **沙箱 UAT 与截图实测**（仓库外沙箱，截图未入库）：`install-app.sh` 安装到沙箱目录后，`mdls` 实测替身 `kMDItemContentType = "com.apple.alias-file"`、`kMDItemKind = "替身"`，`resolve` 解析结果与安装 `.app` 物理路径完全一致，重复安装幂等通过；经沙箱替身执行 `open -n --env LOVELIFE_DATA_DIR=<沙箱隔离目录>` 拉起 App（父进程为 launchd、无终端窗口），隔离库被创建且 `user_version=2`，写入虚构任务后窗口正常展示（截图 `03-installed-window.png`）。`01` 计划在 Finder 图标视图重拍大图时系统已因空闲自动锁屏（`CGSSessionScreenIsLocked=1`），按协调者指令不绕过锁屏且已删除旧列表图，PR 不引用 `01`、只引用 `02` 与 `03`。正式图标换入后在全新沙箱路径重跑 UAT：替身 `mdls` 为 `com.apple.alias-file`，首次经替身 `open -n --env` 启动建隔离库 `user_version=2`，写入两条虚构任务退出后再次经替身启动重开窗口显示保留的两条虚构任务（`03-installed-window.png`）；`02-dock-or-app-icon.png` 采用明确标注来源的 **`NSWorkspace` 实测应用图标展示图**展示正式图标（非 Dock 实时截屏，因 Dock 在宿主会话自动隐藏且前台窗口遮挡，未强行改主人 Dock 偏好）。测试用沙箱 App 进程与 Finder 测试窗口均已关闭清理。
- **未做/待主人后续项（保持未勾选）**：未在真实 `/Applications` 或真实 `~/Desktop` 执行默认路径安装；未对真实默认日常库写入测试任务；未做 Finder 物理鼠标双击真实桌面的实拍验收；Finder 图标视图实时大图 `01` 因会话自动锁屏未拍（已列入未验证/待补项）；`Assets/Icon/AppIcon-1024.png` 已替换为主人 Figma 正式图标（960×960 原稿重采样至 1024×1024），并用新图标重新打包与重新拍摄沙箱截图。

### 10.2 正式 Figma 图标替换记录（2027-01-01）

- 主人在 Figma 完成正式图标后，由协调者从 960×960 原始导出稿重采样得到 1024×1024 RGBA PNG（四角 alpha=0、`hasAlpha=yes`）。Worker 以 `cp` 直接逐字节复制到 `Assets/Icon/AppIcon-1024.png`，未做任何重绘、改色或二次尺寸压缩；复制后 SHA-256 与源文件一致（`a6f88cc9b3c216b95c4a98c8a86f4bf70f306bad7942b846d7b43b41ddbe52fd`），`cmp` 字节完全相同。
- 测试 `80` 未写任何占位专属色值或哈希断言；仅同步更新测试 7 的 README 文案断言为包含 `Figma` 正式图标说明且不含「临时占位」字样。随后用全新沙箱路径重新执行安装、打包、自动门禁与截图，确认 `.app` 内 `AppIcon.icns` 解出的最大尺寸图为正式图标，访达中 App 与「爱生活」替身也显示正式图标。README、`docs/architecture.md`、`docs/roadmap.md` 与本设计/计划当前态描述已同步改为正式 Figma 图标；偏差记录仅保留演进过程说明。
