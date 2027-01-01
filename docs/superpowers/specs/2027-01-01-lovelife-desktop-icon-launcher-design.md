# LoveLife 应用图标与桌面一键启动设计文档（LL #18）

> 2027-01-01 起草 · 路径 B（工单 #18 先行，按根 `AGENTS.md` 补齐设计与实施计划）。本文经审阅定稿且主人选定图标概念后方可进入 TDD 实现；本阶段只做设计与概念预览，不改代码。
>
> 关联工单：Issue #18（`LL #18｜桌面一键启动图标与应用图标设计`）。
>
> 配套实施计划：`docs/superpowers/plans/2027-01-01-lovelife-desktop-icon-launcher-plan.md`（下称「计划」，其中的测试函数名、参数名、退出码与负责文件白名单与本文完全一致）。

## 1. 目标、边界与需求编号

### 1.1 背景与目标

LoveLife 0.1.0 已有 SwiftUI 桌面 App 与 `lovelife` CLI，两者共用 `LoveLifeCore.PlannerService`。现状有两个痛点：

1. `Scripts/build-app.sh` 生成的 `.build/LoveLife.app` 没有设置 `CFBundleIconFile`，也没有 `.icns` 资源，在桌面、访达和 Dock 显示系统默认空白图标。
2. 使用者每次启动桌面都要在终端输入路径或命令（如 `.build/LoveLife.app/Contents/MacOS/LoveLifeDesktop`），缺少在桌面直接双击、读取默认日常库的正式入口。

本工单交付两个核心目标：**定制原创品牌应用图标并打包进 `.app` / Dock / 访达正常显示**；**提供可重复执行的安装脚本，在桌面生成双击即用的「爱生活」入口，双击后打开读取默认日常库的正式桌面 App，不弹终端窗口、不依赖 `LOVELIFE_DATA_DIR`**。

### 1.2 非目标与不变约束

- 不做 App Store 上架、不购买或要求 Apple Developer 分发签名与公证（保持 ad-hoc 本机签名 `codesign --sign -`）、不做自动更新服务、不引入任何第三方依赖或第三方图标素材。
- **默认 `Package.swift` 零改动**，不增 target、不增资源声明、不引第三方 Swift 包；图标源文件放在根目录 `Assets/` 下而非 `Sources/` 内，避免 SwiftPM 对未声明资源产生告警。
- **Swift 源码零改动**（`Sources/` 下所有 `.swift` 不修改）：图标经 `Info.plist` + `Resources` 生效，默认数据库路径逻辑已有且已有测试保障；不新增业务规则或 CLI 命令。
- **`Scripts/check.sh` 本体零改动**：自动测试通过新增 `Scripts/check.d/80-desktop-icon-launcher.sh` 由现有 `for script in Scripts/check.d/*.sh` 循环自动执行。
- 不新增 Core/CLI 业务接口，不新增 Swift 测试 target；`Tests/` 不改动（现有 52 项 Swift 测试保持全绿）。
- 本工单**不强行修改** `docs/roadmap.md` 与 `README.md` 中 v0.1 尚未关闭的 2 个 GUI 补验勾选/条目状态；只补充与本工单直接相关的安装、图标、启动说明与状态，保持聚焦。
- 未经主人授权不 push、不合并主线、不关单；本工单一个 Issue、一个独立 Worktree、一名执行 Worker、最终一个 Draft PR。

### 1.3 需求编号与验收映射

| 需求编号 | 需求内容 | 对应 Issue #18 验收清单 | 验收编号 |
| --- | --- | --- | --- |
| **R18-01** | 提供原创 macOS 应用图标，产出含 16/32/64/128/256/512/1024 px 表示的标准 `.icns`，源文件入库可复现 | 验收第 1 项 | **AC18-01** |
| **R18-02** | `build-app.sh` 写入 `CFBundleIconFile` 并将 `AppIcon.icns` 放入 `Contents/Resources/`，图标后于签名前落盘，`codesign --verify --strict` 通过，桌面/访达/Dock 正常显示 | 验收第 1 项、第 4 项 | **AC18-02** |
| **R18-03** | 提供 `Scripts/install-app.sh` 安装 `.app` 到固定位置（默认 `/Applications`，支持 `--dest-dir` 覆盖，无 `sudo`） | 验收第 2 项、范围第 2 条 | **AC18-03** |
| **R18-04** | 桌面生成双击启动项（默认 `~/Desktop/爱生活` 经典 Finder 替身），双击无终端窗口、无「控制访达」自动化权限弹窗、不注入 `LOVELIFE_DATA_DIR`，使用默认日常库 | 验收第 2、3 项 | **AC18-04** |
| **R18-05** | 脚本幂等可重复执行，严格校验目标路径（绝对、非空、无控制字符），冲突时不误删桌面其他文件，参数错误按约定非零退出并写 stderr | 范围第 3 条 | **AC18-05** |
| **R18-06** | 自动测试全程使用 `mktemp` 临时目录与覆盖参数，绝不读写真实默认日常库、真实 `~/Desktop`、真实 `/Applications`；README 更新日常使用说明并保留 `LOVELIFE_DATA_DIR` 隔离调试说明；PR 附脱敏实测截图 | 验收第 4、5 项 | **AC18-06** |

### 1.4 保持不变的产品与包契约

- `CFBundleIdentifier` = `local.lovelife.desktop`、`CFBundleName` = `LoveLife`、`CFBundleDisplayName` = `爱生活`、`CFBundleExecutable` = `LoveLifeDesktop`、`CFBundlePackageType` = `APPL`、`CFBundleShortVersionString` = `0.1.0`、`CFBundleVersion` = `1`、`CFBundleDevelopmentRegion` = `zh_CN`、`LSMinimumSystemVersion` = `14.0` 全部保持不变。
- 不新增网络权限、网络请求或服务器；仍为纯本机应用，CLI 与桌面默认共用 `~/Library/Application Support/LoveLife/LoveLife.sqlite`。
- 桌面启动隔离调试仍可用 `LOVELIFE_DATA_DIR`；默认安装与双击路径不设置该变量。

## 2. 现状核对与启动方案实测依据

### 2.1 代码与脚本现状（基线 `3c7444d`）

- `Sources/LoveLifeCore/PlannerService.swift` 中内部枚举 `StoreLocation.databaseURL(environment:)`：
  - 若 `environment["LOVELIFE_DATA_DIR"]` 存在，要求非空且以 `/` 开头、不含 `\0`，否则抛 `PlannerError.invalidDirectory`（映射 CLI exit 2 `invalid_directory`）；通过校验后以该目录作为数据目录。
  - 未设置 `LOVELIFE_DATA_DIR` 时，取 `FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first`，拼接 `LoveLife` 子目录，最终文件名为 `LoveLife.sqlite`（即默认日常库 `~/Library/Application Support/LoveLife/LoveLife.sqlite`）。
  - `PlannerService.init(environment:)` 默认参数为 `ProcessInfo.processInfo.environment`。因此**只要启动时不向进程环境注入 `LOVELIFE_DATA_DIR`，App 就会自动使用默认日常库**，无需改任何 Swift 代码。
- `Scripts/build-app.sh`（POSIX sh，`set -eu`）当前顺序：`swift build --product LoveLifeDesktop` → `mkdir -p "$app/Contents/MacOS"` → 拷二进制 → 写 `Info.plist`（无 `CFBundleIconFile`）→ `codesign --force --sign -` → `codesign --verify --strict` → 输出 `.build/LoveLife.app`。已有 `CFBundleDisplayName` 为 `爱生活`。
- 既有门禁 `Scripts/check.d/70-release-consistency.sh` 第 20 行执行 `grep -A1 CFBundleShortVersionString Scripts/build-app.sh | grep -q '0.1.0'`：修改 `Info.plist` 模板时 **`<key>CFBundleShortVersionString</key>` 与 `0.1.0` 必须保持在同一行或后 1 行内出现**（本设计保持现有同一行写法），否则既有门禁会红。
- `Scripts/check.sh` 顶部会 `export LOVELIFE_DATA_DIR="$scratch/test sandbox"` 并调用 `sh "$script" "$cli"` 执行各子脚本；子脚本约定为 `set -eu`、`cli="$1"`、`scratch="$(mktemp -d)"`、`trap 'rm -rf "$scratch"' EXIT`，断言失败立即非零退出，不使用 `|| true` 放水（捕获预期失败退出码用 `actual=0; cmd || actual=$?`）。

### 2.2 安装位置实测对比

当前会话与系统实测：

- 本机登录用户为普通 `uid=501` 管理员账号，属于 `admin` 组；`/Applications` 属主与组为 `root:admin`、权限 `drwxrwxr-x`（`0775`），实测当前 admin 用户**无需 `sudo`** 即可在 `/Applications` 下创建项目。
- `~/Applications` 在本机已存在且属当前用户私有可写；在只有标准（非 `admin`）用户的机器上，`/Applications` 可能不可写，而 `~/Applications`（不存在时可由脚本 `mkdir -p` 创建）一定可写。

| 对比项 | `/Applications/LoveLife.app` | `~/Applications/LoveLife.app` |
| --- | --- | --- |
| 定位 | macOS 标准全局「应用程序」目录，最符合用户认知 | 当前用户级应用目录，仅本用户可见 |
| admin 用户权限（无需 `sudo`） | 本机 `admin` 组可写（已实测），无需提权 | 始终可写 |
| 非 admin / 受限账号 | 可能不可写 | 仍可写 |
| Spotlight / 访达「应用程序」/ Dock 持久化 | 原生标准位置，索引与固定最稳定 | 可被 Spotlight 索引，但访达侧栏默认不展示该目录 |
| 首次门控（ad-hoc 无隔离属性） | 本机构建 `ditto` 拷贝无 `com.apple.quarantine`，实测双击/`open` 直接打开 | 同左 |

**决定**：默认安装父目录 `--dest-dir` 取 **`/Applications`**（完整目标 `/Applications/LoveLife.app`），支持显式参数 `--dest-dir` 覆盖为 `"$HOME/Applications"` 或测试临时目录。当默认 `/Applications` 不可写时，脚本**报错退出并在 stderr 提示改用 `--dest-dir "$HOME/Applications"`，绝不自动调用 `sudo` 或静默改换默认路径**（避免权限变化时同一机器出现两个安装副本导致 Dock 指向漂移）。

### 2.3 桌面启动方式候选实测（在系统临时目录用独立探针 App 实测）

为避免凭经验写出「双击没反应、弹出文本编辑器、卡住等授权弹窗」的方案，本阶段在临时目录编译了一个最小 Mach-O 探针 App（`Probe.app`，启动即记录自身 PID、`LOVELIFE_DATA_DIR` 与 `Bundle.main.bundlePath` 到临时日志后退出），实测结果如下：

| 方案 | 实测方法与结果 | 双击 / 权限 / 安全结论 | 是否选用 |
| --- | --- | --- | --- |
| **(a1) AppleScript/JXA 调访达「制作替身」** | `osascript -e 'tell application "Finder" to make new alias file ...'` 在本会话运行超过 30 秒未返回（挂起等待自动化权限授权/弹窗交互），只能强制终止；另一路 `tell application "Finder" to open POSIX file ...` 返回退出码 0 却未拉起探针进程 | 在非交互 shell/自动化上下文可能卡死在「允许控制访达」权限流程，或报 `errAEEventNotPermitted`（-1743）；`install-app.sh` 不能依赖它 | **否决（不作自动创建）**。人工备选：用户自己在访达右键 App →「制作替身」再拖到桌面 |
| **(a2) Foundation `bookmarkData(options: .suitableForBookmarkFile)` 直接写文件** | 生成约 928 字节普通数据文件；`file` 显示 `data`，`URLResourceValues.isAliasFile` 为 `false`，`urlForApplication(toOpen:)` 返回 **`TextEdit.app`** | 不是经典 Finder 替身；双击会被当成普通文档用**文本编辑器**打开，完全不能启动 App。明确记录此坑防止误用 | **否决** |
| **(c) Unix 符号链接 `ln -s`** | `urlForApplication(toOpen:)` 对无 `.app` 后缀与带 `.app` 后缀链接均返回目标 `Probe.app`；`open` 与 `NSWorkspace.openApplication` 均拉起目标 App（解析后 `bundlePath` 为目标真实路径，调用方未 export 时 `LOVELIFE_DATA_DIR` 为 `<unset>`）；`NSWorkspace.icon(forFile:)` 显示目标品牌图标并叠加链接/替身角标 | 无 TCC 弹窗、体积小、只维护一份 App；但纯 Unix 链接在 Finder 中的双击解释历史上存在「打开目标所在目录并选中 App」与「启动 App」的差异，Finder 标签完全等于链接文件名（不受 `CFBundleDisplayName` 控制） | **备选方案**（本文 §5.6 给出具体命令，不作为脚本默认） |
| **(b) 直接在桌面放一份已签名 `LoveLife.app` 拷贝** | `cp -R` 与 `ditto` 拷贝后 `codesign --verify --strict` 均通过；`open` / `NSWorkspace.openApplication` 均直接启动该 `.app`，不弹终端 | 双击语义最原生，但会与固定安装位置形成两份同 `bundleIdentifier` 的 App 副本：Spotlight/启动台可能出现两个「爱生活」，分别双击可能各自启动独立路径实例同时写同一库，且升级需同步两处 | **不作为默认**（可作为「只把桌面当安装位置」的人工替代） |
| **(d) Carbon/CoreServices 生成经典 Finder 替身文件（纯本地文件 API，不经 AppleScript）** | 用 `FSNewAliasMinimal` + `FSCreateResourceFile` + `FSOpenResourceFile` + `AddResource('alis', 0)` 写入 `alis` 资源并设置 `FInfo`（`fdType='alis'`, `fdCreator='MACS'`, `fdFlags=0x8000`）。生成文件数据叉 0 字节、资源叉 644 字节；`mdls` 实测 `kMDItemContentType = "com.apple.alias-file"`、`kMDItemKind = "替身"`；`FSResolveAliasFile` 返回 `noErr`、`wasAliased=true` 且路径精确等于目标 `.app`；`isAliasFile=true`、`isSymbolicLink=false`；`urlForApplication(toOpen:)` 返回目标 App；`NSWorkspace.icon` 继承目标品牌图标；`open` 对中文名 `爱生活` 替身实测拉起目标二进制且无终端窗口 | **真正的 macOS 原生「替身」**：双击走系统原生替身解析 + LaunchServices 启动，不弹终端、不需要自动化权限、不调用 Finder 脚本；标签就是替身文件名（默认 `爱生活`）；只占几 KB；更新时指向同一安装目标 | **选用（默认推荐）** |

### 2.4 `open`、环境变量与截图环境的重要实测结论

1. **替身/链接不自带任何环境变量**：经典替身只记录目标文件引用，启动时由 LaunchServices 拉起目标 `.app` 的 `CFBundleExecutable`。双击启动后 App 进程环境不依赖 `LOVELIFE_DATA_DIR`，因此 `StoreLocation` 落入默认分支 `~/Library/Application Support/LoveLife/LoveLife.sqlite`。
2. **`open` CLI 会透传调用方 export 的环境变量（测试安全关键）**：实测在 shell 中先 `export LOVELIFE_DATA_DIR=<外部目录A>` 再执行 `open <替身>`，探针进程收到的 `LOVELIFE_DATA_DIR` 竟是 `<外部目录A>`！但改用 `open --env LOVELIFE_DATA_DIR=<目录B>` 时，即使外部 export 了 `<外部目录A>`，探针实际收到的仍是 `--env` 指定的 `<目录B>`（优先级实测确认：`--env` 覆盖外部 export）。
   - 结论 A：Finder 双击（不经终端 `open`）由 launchd/Finder 环境启动，用户在终端 `export LOVELIFE_DATA_DIR` 不会污染 Finder 双击环境，双击确实用默认日常库。
   - 结论 B：**自动化测试中若用 `open` 启动 App，必须显式加 `--env LOVELIFE_DATA_DIR=<mktemp 临时目录>`**，绝不允许裸 `open`（否则若外部环境有该变量或将来改动会冒触碰真实库风险）。
3. **拷贝与签名**：`ditto` / `cp -R` 拷贝已签名 `.app` 后 `codesign --verify --strict` 实测通过；本地构建产物带 `com.apple.provenance` 但没有 `com.apple.quarantine`，ad-hoc 重签后 LaunchServices 直接打开，无「已损坏」或 Gatekeeper 阻断。
4. **图标打包工具链**：实测 `sips -s format png -z H W master.png --out icon_<spec>.png` + `iconutil -c icns` 可生成标准 `.icns`（`file` 输出 `Mac OS X icon`，前 4 字节为 ASCII `icns`，`sips -g format` 输出 `icns`）；反向执行 `iconutil -c iconset AppIcon.icns -o roundtrip.iconset` 可完整还原全部 10 个标准尺寸 PNG，适合做自动化格式与多尺寸断言。在探针 `Info.plist` 写入 `CFBundleIconFile` = `AppIcon`（无扩展名）并放入 `Resources/AppIcon.icns`、重新 `codesign` 后，`NSWorkspace.icon` 确认显示自定义图标而非默认白图标。
5. **当前阶段截图环境边界**：本阶段会话中 `screencapture -x` 输出为全黑图片（屏幕锁定/当前终端未具备屏幕录制画面权限），因此本阶段概念图全部由 AppKit/CoreGraphics 直接绘制输出并经逐张目视检查确认非空白、居中美观；**真实 Dock 特写、访达/桌面图标特写与双击窗口截图列入实现阶段解锁且具屏幕录制权限会话的人工/半自动实测清单**（见计划「真实桌面人工验收与截图清单」）。

## 3. 原创应用图标设计（3 个概念方向）

### 3.1 统一画布与平台规范

- **主源画布**：1024×1024 px、sRGB、RGBA PNG（带透明外缘），文件 `Assets/Icon/AppIcon-1024.png`。
- **外轮廓（macOS squircle）**：圆角连续曲率用超椭圆 `|x/a|^n + |y/a|^n = 1`（`n = 5`，360 段采样闭合路径）逼近；inset = 100 px，主体边长 **824×824 px**（居中，占画布 80.47%，四周留 100 px 透明呼吸边，符合 macOS Big Sur 及以后应用图标栅格）。
- **可读性总则**：元素大轮廓、少层级、笔画粗壮（最小装饰线宽不低于 16 px / 1024 画布），16 px 时靠「底色 + 主体剪影 + 一个强调点」识别，不依赖文字。
- **概念预览附件**：3 张 512×512 概念预览图与一张含三概念大图、浅/深色 Dock 条带及 88/56/32/16 px 实渲对比的总览图（`concepts-overview.png`）随本次审阅记录由协调者附于 **Issue #18 跟踪评论/附件** 供主人挑选。按仓库规范不在提交文档正文写入本机临时绝对路径。
- 全部图形由纯代码几何路径、渐变与阴影绘制，**不引用第三方图标库、商标、字体图标或外部图片**，无版权风险。

### 3.2 方案 A：「心动日笺」（推荐候选之一）

- **设计意象**：直接呼应品牌「爱生活 / LoveLife」与核心功能「日常计划清单」。奶油色日程卡叠在暖珊瑚红卡上，卡面正中一颗渐变红心代表「爱」，下方两行清单的第一行已盖上红色对勾圆章——把「热爱生活」落到「完成今天的每一件小事」。温暖、亲切、最直白地表达产品是什么。
- **构图与几何参数**（1024 画布，左上角为 `(0,0)` 设计坐标，y 向下；绘制时转 y-up）：
  - 底板：inset 100 超椭圆，线性渐变方向角 -55°（左上偏暖橙 → 右下覆盆子红）。
  - 后叠卡片：`x=278, y=234, w=490, h=572`，圆角 `r=64`，绕中心旋转 `+8°`，浅桃色 `#FFCDB6`，柔和投影（黑 12%，blur 24，offset `(0, -10)` y-up），从主卡右上与下缘露出层叠边。
  - 主卡片：`x=252, y=214, w=520, h=612`，圆角 `r=70`，暖奶油色 `#FFF9F1`，投影（黑 20%，blur 36，offset `(0, -20)` y-up），内侧 3 px 白色细高光边（内缩 6 px）。
  - 心形：宽 `242`、高 `212`，中心设计坐标 `(512, 408)`，贝塞尔四段心形闭合曲线（顶部凹口、两侧圆拱、底部尖角），渐变 `#FF6F59` → `#EC3B63`，投影（`#E83E63` alpha 0.28，blur 18，offset `(0, -8)`）。
  - 清单第 1 行：勾选圆点外接框 `(332, 590, 56, 56)` 填 `#F2526A`，内部白色对勾线宽 `9`、圆头圆角连接；右侧圆角横条 `(408, 601, 284, 34)` `r=17` 填浓咖啡色 `#5A3E3B`。
  - 清单第 2 行：圆点外接框 `(332, 680, 56, 56)` 填 `#E8D6CA`；右侧圆角横条 `(408, 691, 214, 34)` `r=17` 填浅沙色 `#DECBC0`。
- **精确色值表**：

| 部位 | HEX | sRGB 近似值 |
| --- | --- | --- |
| 底板渐变起（左上暖橙珊瑚） | `#FF965E` | 255, 150, 94 |
| 底板渐变中（珊瑚红） | `#FA5B63` | 250, 91, 99 |
| 底板渐变止（覆盆子红） | `#E73866` | 231, 56, 102 |
| 底板内描边高光 | `#FFFFFF`（alpha 0.24） | 255, 255, 255 |
| 后叠卡 | `#FFCDB6` | 255, 205, 182 |
| 主卡奶油底 | `#FFF9F1` | 255, 249, 241 |
| 心形渐变起 / 止 | `#FF6F59` / `#EC3B63` | 255,111,89 / 236,59,99 |
| 第 1 行勾选圆 | `#F2526A` | 242, 82, 106 |
| 第 1 行主横条 | `#5A3E3B` | 90, 62, 59 |
| 第 2 行圆点 / 横条 | `#E8D6CA` / `#DECBC0` | 232,214,202 / 222,203,192 |

- **深浅色 Dock 可读性与小尺寸辨识度**：
  - 主体为 824×824 实心高饱和珊瑚红圆角方块，自身对比度高：在**深色 Dock**（`#232329`）上红底与白卡反差强烈；在**浅色 Dock**（`#F4F3F5`）上红底与白色桌面也分界清晰（白卡外有红底包围，白卡不会「融进」浅色背景，这是白底图标常踩的坑）。
  - 32 px：能清楚看到白卡与上方红心；16 px：辨识为「红底 + 白方块 + 红心点」，两行小横条合并为一条暖色细线仍可辨。三套里「爱心 + 计划」语义识别最直接。

### 3.3 方案 B：「心芽新生」

- **设计意象**：强调「生活、成长与日常滋养」——两片向上舒展的绿叶像从日子里长出的新芽（也像一颗展开的心形左右两半），顶端托起一朵珊瑚色小心形花苞（爱/心意），根部落在暖陶土花盆中（日常根基、稳定节奏）。风格清新自然、治愈，适合把计划工具当作生活花园的主人。
- **构图与几何参数**（设计坐标）：
  - 底板：暖奶油 `#FFFBF2` → 浅麦色 `#F3E5CB` 纵向渐变（angle -90°），四周内描边 `#DECBA8` 宽 `6` px（在浅色 Dock 上勾勒清晰轮廓）。
  - 地面软影：椭圆外接框 `(322, 808, 380, 38)` 填 `#BFA67C`（alpha 0.32）。
  - 中央花茎：线宽 `18` px、圆头，从 `(512, 586)` 垂直画到 `(512, 250)`，色 `#1B7A57`（置于叶片下层，向上托住心形花苞）。
  - 左右叶片：尖椭圆贝塞尔叶形（基点圆、尖端收拢），单片宽 `262`、高 `430`；左叶中心 `(408, 404)`、视觉顺时针倾角 `-32°`，渐变 `#2BB27E` → `#137051`；右叶中心 `(616, 404)`、倾角 `+32°`，渐变 `#58CE92` → `#1E8E64`；叶片带柔和投影。
  - 叶脉：两条奶油浅绿 `#EAF7EC`（alpha 0.9）曲线，线宽 `17`、圆头，分别从 `(492, 566)` 弯至左叶尖附近 `(344, 272)`、从 `(532, 566)` 弯至 `(680, 272)`。
  - 顶端心形花苞：宽 `124`、高 `110`，中心 `(512, 214)`，渐变 `#FF8360` → `#EE5742`，底部尖角与花茎顶端相接。
  - 陶盆盆沿：圆角矩形 `(282, 574, 460, 76)`，`r=38`，填 `#C45638`。
  - 陶盆盆身：上宽 `416`（`x=304..720` 于 `y=648`）向下收至底宽 `288`（`x=348..676` 于 `y=808`），底部两角圆弧过渡至底边 `y=838`，渐变 `#F28D60` → `#D46242`；左侧一道圆角高光条 `(348, 684, 40, 104)` `r=20` 填白色 alpha `0.22`。
- **精确色值表**：

| 部位 | HEX | sRGB 近似值 |
| --- | --- | --- |
| 底板渐变起 / 止 | `#FFFBF2` / `#F3E5CB` | 255,251,242 / 243,229,203 |
| 底板描边 | `#DECBA8` | 222, 203, 168 |
| 左叶渐变（亮→深） | `#2BB27E` / `#137051` | 43,176,126 / 19,112,81 |
| 右叶渐变（亮→深） | `#58CE92` / `#1E8E64` | 88,206,146 / 30,142,100 |
| 叶脉 | `#EAF7EC`（alpha 0.9） | 234, 247, 236 |
| 花茎 | `#1B7A57` | 27, 122, 87 |
| 心形花苞渐变起 / 止 | `#FF8360` / `#EE5742` | 255,131,96 / 238,87,66 |
| 盆沿 | `#C45638` | 196, 86, 56 |
| 盆身渐变起 / 止 | `#F28D60` / `#D46242` | 242,141,96 / 212,98,66 |

- **深浅色 Dock 可读性与小尺寸辨识度**：
  - 主体为深绿叶片与赤陶盆，在**浅色 Dock** 上色彩对比饱满；奶油底板在浅色 Dock 上亮度接近背景，已通过 `#DECBA8` 暖棕描边与盆/叶大面积深色保证图标外轮廓清晰。
  - 在**深色 Dock** 上，奶油底方块本身成为高亮背景板，衬托绿芽与红心非常醒目。
  - 32 px：绿芽 + 橙盆 + 红心三点结构清楚；16 px：读作「奶油底上的绿芽小盆栽」，双叶合并为绿色团块但花盆色块与绿团分层仍清晰。计划隐喻比 A 含蓄、生活感最强。

### 3.4 方案 C：「星光节律」

- **设计意象**：面向「专注、方向与日复一日的节律」。金色四角北极星象征周目标与方向感（也代表完成计划时点亮的一颗星），奶油色开口星轨圆环象征日/周/月循环的轨迹，右上方一颗小伴星代表复盘与日常闪光点。气质现代、专注、有秩序感，与蓝紫系效率工具气质相近但采用原创「星 + 缺口圆环」几何构成。
- **构图与几何参数**（设计坐标）：
  - 底板：蓝靛紫渐变 `#4065DA` → `#4D46C0`（中停 0.55）→ `#703EB6`（angle -50°），内描边白色 alpha `0.20` 宽 `5` px。
  - 柔光：圆心 `(496, 540)` 的径向渐变圆（半径 10 → 300，`#A78BFA` alpha `0.28` → `0`），无硬边，衬托中心金星。
  - 星轨圆环：圆心设计坐标 `(496, 540)`（y-up 坐标中心 `(496, 484)`），半径 `258`、线宽 `60`、圆头线帽；y-up 角度从 `92°` 逆时针扫至 `386°`（即 `26°`），使缺口自然落在右上方（约 26°–92° 区间），开口两端圆润。
  - 主四角星：中心 `(496, 540)`，外接半径 `192`，凹曲线控制半径为外半径的 `0.26` 倍（四段二次曲线形成的饱满星芒），渐变 `#FFE27D` → `#FFAC2F`，带金色柔影（`#FF9D2E` alpha 0.35，blur 28，offset `(0,-10)`）。
  - 小伴星：中心 `(742, 286)`，外接半径 `82`、内比例 `0.28`，填 `#FFD66B`，落在圆环缺口上方外侧。
- **精确色值表**：

| 部位 | HEX | sRGB 近似值 |
| --- | --- | --- |
| 底板渐变起 / 中 / 止 | `#4065DA` / `#4D46C0` / `#703EB6` | 64,101,218 / 77,70,192 / 112,62,182 |
| 星轨圆环（暖奶白） | `#FFF6E5` | 255, 246, 229 |
| 主星渐变起 / 止 | `#FFE27D` / `#FFAC2F` | 255, 226, 125 / 255, 172, 47 |
| 小伴星 | `#FFD66B` | 255, 214, 107 |

- **深浅色 Dock 可读性与小尺寸辨识度**：
  - 深靛蓝紫底在**深色 Dock** 上与奶白圆环、亮金星对比极强（明度差大）；在**浅色 Dock** 上深紫方块边缘清晰醒目。三套中深色 Dock 夜景效果最佳。
  - 32 px：金圆环/星芒与紫色底清楚可分；16 px：读作「紫底 + 金色亮点 + 一圈浅环」，四角星左右尖角仍可见。星形本身是通用几何符号，但「爱生活」的暖感弱于 A 和 B，更偏专注效率。

### 3.5 三概念横向对比与选择建议

| 维度 | 方案 A · 心动日笺 | 方案 B · 心芽新生 | 方案 C · 星光节律 |
| --- | --- | --- | --- |
| 一句话气质 | 温暖直白：爱心 + 今日清单打勾 | 治愈生活：新芽 + 心花苞 + 陶盆 | 专注节律：北极星 + 星轨循环 |
| 主色 | 珊瑚红 `#FA5B63` / 奶油 `#FFF9F1` | 翠绿 `#2BB27E` / 陶橙 `#F28D60` / 奶油底 `#FFFBF2` | 靛紫 `#4D46C0` / 星金 `#FFAC2F` |
| 浅色 Dock 表现 | 优（红底托白卡，边界强） | 良（奶油底有暖棕描边，盆叶深色） | 优（深紫底强对比） |
| 深色 Dock 表现 | 优 | 优（奶油方块提亮） | 极优（夜光金星） |
| 16 px 识别特征 | 红底白块红心，极清晰 | 奶油底绿团橙底小盆 | 紫底金点浅环，清晰 |
| 品牌「爱」与「计划」双表达 | 两者最直接 | 「爱/生活」强、「计划」弱 | 「目标/计划」强、「爱」弱 |

**建议**：若主人希望一眼看出「这是爱生活、记录每日计划」，推荐 **方案 A**；偏爱自然陪伴感选 **B**；偏爱深色桌面/专注效率感选 **C**。三个概念预览图与小尺寸对比总览图附于 Issue #18 供主人直接看图拍板，**实现前以主人最终选定的方案编号（A / B / C）写入 `Scripts/render-app-icon.swift` 默认概念**。

## 4. 图标生成与打包集成方案（零第三方依赖）

### 4.1 入库文件与构建期产物

| 路径 | 是否入库 | 职责与约束 |
| --- | --- | --- |
| `Scripts/render-app-icon.swift` | 入库 | 原创参数化绘制脚本，仅用系统 `AppKit` / `Foundation`（CoreGraphics 几何与 `sips` 均可读取的标准 RGBA PNG 输出），不依赖网络或第三方包。由本阶段已验证的绘制代码整理而成。 |
| `Assets/Icon/AppIcon-1024.png` | 入库 | 主人选定概念生成的主源 1024×1024 PNG。放在根目录 `Assets/` 而非 `Sources/` 下，避免 SwiftPM 未处理资源告警，`Package.swift` 零改动。 |
| `.build/tools/render-app-icon` | 否（`.build/` 已忽略） | 用 `swiftc -O Scripts/render-app-icon.swift` 编译出的本机绘制工具，用于离线重生成主源 PNG。 |
| `.build/icon-build/AppIcon.iconset/` | 否 | `build-app.sh` 每次构建用 `sips` 重新生成的 10 个标准 PNG。 |
| `.build/icon-build/AppIcon.icns` | 否 | `iconutil -c icns` 输出的标准多尺寸图标中间文件。 |
| `.build/LoveLife.app/Contents/Resources/AppIcon.icns` | 否（`.build/` 已忽略） | 最终进入 App bundle 的图标资源，**在 `codesign` 之前**拷入。 |

不提交 `.iconset` 目录或 `.icns` 二进制到 Git，只提交可读可复现的绘制脚本 + 1024 主源 PNG，兼顾审阅直观与可复现性（PNG 与脚本不一致时以脚本重新生成为准，TDD 阶段保证二者同源）。

`Scripts/render-app-icon.swift` 命令行契约（POSIX 兼容、参数校验失败非零退出并写 stderr）：

- `render-app-icon <output.png>`：按内置 `defaultConcept`（主人选定后写死为 `"a"` / `"b"` / `"c"` 之一）生成 1024×1024 PNG。
- `render-app-icon --concept <a|b|c> <output.png>`：生成指定概念 1024×1024 PNG；`--concept` 值不在 `a/b/c` 内、缺输出路径或多余参数时向 stderr 输出一行错误并 exit 非零。
- 输出父目录不存在时由脚本 `FileManager.default.createDirectory` 自动创建；调用方通常传 `Assets/Icon/AppIcon-1024.png`。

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

随后 `iconutil -c icns "$iconset" -o .build/icon-build/AppIcon.icns`，并 `mkdir -p "$app/Contents/Resources"` 后 `cp .build/icon-build/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"`。每次构建前清理或覆盖 `.build/icon-build/AppIcon.iconset`（若清理用 `rm -rf` 仅针对硬编码的 `.build/icon-build/AppIcon.iconset` 路径）。

### 4.3 `Scripts/build-app.sh` 修改后的严格顺序

保持 `#!/bin/sh`、`set -eu`、`cd "$(dirname "$0")/.."` 风格：

1. `swift build --product LoveLifeDesktop`
2. 定义 `app=.build/LoveLife.app`，`mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"`；拷入 `$(swift build --show-bin-path)/LoveLifeDesktop` 到 `$app/Contents/MacOS/`。
3. 用 heredoc 写入 `$app/Contents/Info.plist`：保留 §1.4 全部既有键值（`CFBundleShortVersionString` 与 `0.1.0` 同行），新增：
   ```xml
       <key>CFBundleIconFile</key><string>AppIcon</string>
   ```
4. 校验 `Assets/Icon/AppIcon-1024.png` 存在（缺失时 `set -e` 下 `sips` 立即失败退出）→ 生成 `.build/icon-build/AppIcon.iconset` 10 个 PNG → `iconutil -c icns` 生成 `.build/icon-build/AppIcon.icns` → `cp` 到 `$app/Contents/Resources/AppIcon.icns`。
5. **包内所有文件（二进制、`Info.plist`、`Resources/AppIcon.icns`）全部落盘之后，最后才执行签名与校验**：
   ```sh
   codesign --force --sign - "$app"
   codesign --verify --strict "$app"
   ```
6. `echo "$app"` 输出 `.build/LoveLife.app`（保持既有输出契约）。

严禁「先 `codesign` 再往 `Contents/Resources` 塞图标」：ad-hoc 签名会把资源文件封装进 `_CodeSignature/CodeResources`，后加文件会导致 `codesign --verify --strict` 报资源修改或封装异常（测试 `test_build_app_icon_bundle_and_signature` 专门钉死）。

## 5. 安装与桌面启动方案（双击无终端、无权限死路）

### 5.1 脚本入口与风格

- 新增 `Scripts/install-app.sh`：`#!/bin/sh`、首行后 `set -eu`、开头 `cd "$(dirname "$0")/.."` 回到仓库根目录，风格对齐 `build-app.sh` 与 `check.d`。
- 权限：脚本文件入库时带可执行位（`chmod +x`，Git mode `100755`），同时文档统一写 `sh Scripts/install-app.sh ...`，确保没有执行位也能用 `sh` 运行。

### 5.2 命令行参数、默认值与退出码契约（唯一标准）

| 参数 | 值 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `--dest-dir` | 绝对目录路径 | `/Applications` | App 安装**父目录**，安装结果为 `<dest-dir>/LoveLife.app`；不存在时脚本 `mkdir -p` 创建 |
| `--desktop-dir` | 绝对目录路径 | `$HOME/Desktop` | 桌面目录，生成经典替身 `<desktop-dir>/爱生活`；不存在时 `mkdir -p` 创建 |
| `--help` 或 `-h` | 无 | — | stdout 打印用法文本（含 `--dest-dir` 与 `--desktop-dir` 字样），exit `0`，**不编译、不构建、不写任何文件** |

不支持 `--option=value` 与未知 flag：只接受上述 token 形式，其余一律视为用法错误。

**路径校验规则**（参数解析时立即执行，**先于**任何编译、`swift build` 或目录创建）：

1. 非空字符串，长度 ≥ 2（拒绝 `/` 根目录本身）。
2. 必须以 `/` 开头（绝对路径；拒绝 `~`、`./`、`../` 与相对路径；脚本不做 `~` 展开，调用方 shell 写 `"$HOME/..."`）。
3. 不含换行（`\n`）、回车（`\r`）或其他控制字符（如 TAB）。注：NUL 字节在 POSIX `execve` 参数层即被内核禁止，shell 参数不可能携带内嵌 NUL；脚本拒绝空值、换行及控制字符即覆盖任务要求的空值/NUL/相对路径防护。

**退出码与输出契约**：

| 场景 | 退出码 | stdout | stderr |
| --- | --- | --- | --- |
| `--help` / `-h` | `0` | 多行用法说明，含 `--dest-dir` 与 `--desktop-dir` | 空 |
| 路径非绝对、空值、为 `/`、含换行/控制字符、未知参数、缺参数值 | `2` | **空（0 字节）** | 恰一行，以 `install-app: ` 开头说明原因（打印固定说明文本，不回显含换行等控制字符的原始参数，确保 stderr 恰一行） |
| 参数合法但构建、`sips`/`iconutil`、签名、目录不可写、同名冲突或替身工具失败 | **非零退出**（脚本自身显式冲突退出用 `1`，底层命令失败由 `set -e` 传播非零码；测试断言退出码非零即可） | **空（0 字节）**（所有中间命令 stdout 均重定向掉，仅全部成功末尾才 `printf` 两行路径） | 非空（含以 `install-app: ` 开头的错误说明，随后可附底层工具 stderr 或日志尾部） |
| 成功 | `0` | 恰两行（均为 `(cd 目录 && pwd -P)` 规范化后的物理绝对路径）：第 1 行 `<dest_dir_phys>/LoveLife.app`，第 2 行 `<desktop_dir_phys>/爱生活` | 可含编译/签名提示，测试不对 stderr 做空断言 |

> 简化约定落地：为让测试断言「失败时 stdout 为空」稳定，`install-app.sh` 内调用 `Scripts/build-app.sh` 时把其 stdout/stderr 一并重定向到临时构建日志文件（失败时打印 `install-app: build failed` 并把日志尾部打到 stderr 后退出非零），`ditto`、`codesign`、`clang`、`iconutil`、`sips` 的常规 stdout 均 `>/dev/null` 或重定向（stderr 保留或并入日志）。成功末尾用 `printf '%s\n%s\n' "$installed_app" "$desktop_entry"` 输出两行规范化物理路径（先 `(cd <dir> && pwd -P)` 规范化）。

### 5.3 脚本内部执行顺序

1. **解析与校验参数**（§5.2）：`--help` 直接 exit 0；非法参数立即 stderr + exit 2。若 `HOME` 为空且未传 `--desktop-dir`，报错 exit 2。
2. **预检目标目录状态**（不碰桌面其他文件）：
   - 若 `<dest-dir>` 已存在但不是目录，报错 exit 1；若不存在先不急着创建（也可在参数校验通过后 `mkdir -p`，属合法目标内操作）。
   - 计算安装目标 `installed_app="$dest_dir/LoveLife.app"`、桌面目标 `desktop_entry="$desktop_dir/爱生活"`。
   - 桌面入口冲突**预检**（放在安装与替换之前，避免桌面冲突时白跑或留下用户困惑的半成品）：
     - 若 `desktop_entry` 是符号链接（`test -L`）或目录（`test -d`）：报错 exit 1，stderr `install-app: desktop entry already exists and is not a replaceable alias: <path>`。
     - 若 `desktop_entry` 已存在为普通文件：调用替身工具的 `resolve` 子命令检查；若可成功解析为替身则允许稍后替换；若不可解析（普通用户文件或损坏文件）→ **拒绝覆盖、不删除、不修改它**，报错 exit 1。
3. **构建与临时编译替身工具**（均在 `.build/` 或 `mktemp` 沙箱内）：
   - `sh Scripts/build-app.sh >"$build_log" 2>&1`（若失败：把日志写到 stderr 后 exit 1），随后确认 `.build/LoveLife.app/Contents/MacOS/LoveLifeDesktop` 可执行。
   - 把内嵌 C 源码写入临时文件，用编译器编译到 `.build/tools/.make-finder-alias.tmp.$$` 后 `mv` 到 `.build/tools/make-finder-alias`（已存在且比脚本内嵌源版本新时可直接复用；简单可靠做法为每次脚本运行都重编译到临时文件再 `mv`，本机实测编译耗时约 0.2–0.5 秒，幂等且永不执行残缺二进制）。编译器选择：`if command -v xcrun >/dev/null 2>&1; then cc_cmd="$(xcrun --find clang)"; else cc_cmd="clang"; fi`，参数 `-O2 -Wno-deprecated-declarations -framework CoreServices -framework Foundation`。若系统无 `clang`（未装 Command Line Tools 则 `swift build` 早已失败），报错退出。
4. **安装 `.app`（同卷临时 staging + 原子替换 + 失败回滚）**：
   - `mkdir -p "$dest_dir"`（失败 exit 1，stderr 含提示改用 `--dest-dir "$HOME/Applications"`）。
   - `tmp_stage="$(mktemp -d "$dest_dir/.lovelife-stage.XXXXXX")"`（与最终目标同一文件系统）。
   - `ditto ".build/LoveLife.app" "$tmp_stage/LoveLife.app"`。
   - 在临时副本上显式重签并严格验证：
     `codesign --force --sign - "$tmp_stage/LoveLife.app" >/dev/null`
     `codesign --verify --strict "$tmp_stage/LoveLife.app"`
   - 若 `$installed_app` 已存在，先 `mv "$installed_app" "$tmp_stage/old-LoveLife.app"`；随后 `mv "$tmp_stage/LoveLife.app" "$installed_app"`。若此步失败且旧目录存在，尝试 `mv` 回原位置再退出 1。
   - 对**最终安装路径**再执行一次 `codesign --verify --strict "$installed_app"`。
   - `rm -rf "$tmp_stage"` 清理临时 staging 目录（`trap` 兜底也只清理该脚本通过 `mktemp -d` 获得的精确 staging 目录路径，且清理前检查变量非空且目录存在）。
5. **生成桌面经典 Finder 替身**（同目录临时子目录内生成，`rename` 原子替换）：
   - `tmp_desk="$(mktemp -d "$desktop_dir/.lovelife-install.XXXXXX")"`。
   - 调用 `.build/tools/make-finder-alias create "$installed_app" "$tmp_desk/爱生活"`。
   - 自检：用 `.build/tools/make-finder-alias resolve "$tmp_desk/爱生活"` 确认可解析且输出目标路径指向 `$installed_app`（比较前用 `(cd <dir> && pwd -P)` 规范化物理路径，消除 `/var` 与 `/private/var` 前缀差异）。
   - `mv -f "$tmp_desk/爱生活" "$desktop_entry"`（同目录普通文件 `rename(2)` 原子替换；绝不先 `rm` 用户文件），随后 `rm -rf "$tmp_desk"`。
   - 脚本**不**在替身或环境里写入任何 `LOVELIFE_DATA_DIR`、不调用 `open` 自动弹窗（安装脚本只安装与放置入口，是否立即打开由使用者双击决定；不在安装时自动打开 App 可避免意外打扰与测试弹窗）。

### 5.4 内嵌 C 经典替身工具规格（`create` / `resolve`）

内嵌于 `Scripts/install-app.sh` 的 heredoc C 源码（用 `clang` 编译，不入库 `.o` 或二进制到 Git），只用系统 `CoreServices` 与 `Foundation` 框架、C 标准库：

- 子命令 `create <targetAppPath> <newAliasPath>`（`<newAliasPath>` 必须尚不存在，由 §5.3 的 `mktemp` 临时目录保证）：
  1. 拆出父目录路径与 UTF-8 文件名；`FSPathMakeRef` 得 `targetRef` 与 `parentRef`（任一步 `st != noErr` 即写 stderr 并 exit 非零）。
  2. `FSNewAliasMinimal(&targetRef, &aliasH)` 生成经典替身记录句柄（`AliasHandle`）。
  3. `CFStringCreateWithCString(NULL, fileName, kCFStringEncodingUTF8)` 转 `UniChar` 数组（支持中文名 `爱生活`）；`HFSUniStr255 rStr; FSGetResourceForkName(&rStr);` 获取系统资源叉名。
  4. `FSCreateResourceFile(&parentRef, uCount, uBuf, 0, NULL, rStr.length, rStr.unicode, &newRef, NULL)` 创建带空资源叉的新文件（返回 `dupFNErr` 即报错退出，绝不覆盖已有文件）。
  5. 设置 `FinderInfo`：先用 `FSGetCatalogInfo(&newRef, kFSCatInfoFinderInfo, &info, NULL, NULL, NULL)` 读入 `FSCatalogInfo`；声明 `FInfo fi; memset(&fi, 0, sizeof(fi)); fi.fdType = 'alis'; fi.fdCreator = 'MACS'; fi.fdFlags = 0x8000;`，再 `memcpy(info.finderInfo, &fi, sizeof(FInfo));` 后调 `FSSetCatalogInfo(&newRef, kFSCatInfoFinderInfo, &info)`。
     - **实测字节序陷阱（必须照此实现）**：不能手写 `info.finderInfo[8] = 0x80`——本机 `FSCatalogInfo.finderInfo` 是 `FInfo` 结构体内存布局，`fdFlags` 字节序反了会导致文件不被识别为替身（`mdls` 显示「文稿」、`open` 报 -10814）。按 `FInfo` 字段赋值后实测 `kMDItemContentType` 立即为 `com.apple.alias-file`。
  6. `FSOpenResourceFile(&newRef, rStr.length, rStr.unicode, fsRdWrPerm, &refNum)` 打开**资源叉**（必须传 `rStr` 叉名，传 `NULL` 会打开数据叉，导致 `alis` 写进数据叉而非资源叉——这也是本阶段实测踩过并修正的坑），`UseResFile(refNum)` 后 `AddResource((Handle)aliasH, 'alis', 0, NULL)`（`AddResource` 接管句柄所有权，此后不再 `DisposeHandle`），最后 `CloseResFile(refNum)`。
  7. `exit 0`。所有 Carbon 错误码非 `noErr` 立即输出 `make-finder-alias: ...` 到 stderr 并非零退出。
- 子命令 `resolve <aliasPath>`：
  1. `FSPathMakeRef` 成功后调用 `FSResolveAliasFile(&ref, true, &isDir, &wasAliased)`；要求 `st == noErr` 且 `wasAliased == true`。
  2. `FSRefMakePath(&ref, buf, sizeof(buf))` 取解析后的目标绝对路径，`printf("%s\n", buf)` 输出一行，exit 0；否则 stderr 报错并 exit 1（或约定非零值 `4`）。
  3. 该子命令只读文件元数据、不启动目标、不触发网络或弹窗，供脚本自检与自动测试无 Spotlight 延迟地验证替身指向。

### 5.5 安全性、幂等与桌面文件保护

- **无 `sudo`、无权限弹窗**：脚本不含 `sudo`，不执行 `osascript`、不调用 `Application("Finder")` JXA，绝不触发「允许控制访达」自动化权限弹窗或 root 密码框。
- **目录边界**：脚本对 `rm` 的使用仅限：
  1. 自己通过 `mktemp -d` 创建的 `$tmp_stage` / `$tmp_desk` 目录（清理前检查路径以 `/.lovelife-stage.` 或 `/.lovelife-install.` 结尾且非空）；
  2. `.build` 下构建临时文件。
  绝不删除 `<dest-dir>` 或 `<desktop-dir>` 目录本身，绝不删除目录内除 `$installed_app`（仅旧版替换时 `mv` 走）与目标替身 `爱生活`（仅 `mv -f` 覆盖已确认为替身的文件）之外的任何文件。
- **幂等**：重复执行同一命令，结果始终只有一份 `<dest-dir>/LoveLife.app` 和一份 `<desktop-dir>/爱生活`，不产生 `.bak` 残留或编号后缀副本；桌面其他文件与文件夹原样保留。若 App 正在运行，更新用 `ditto` 到新 inode 后 `mv` 替换目录项，不会截断正在运行二进制文件（避免 `ETXTBSY` / 代码签名页损坏），旧实例退出后下次双击自动运行新版本。

### 5.6 备选方案说明（供主人日后需要时参考，不进默认脚本路径）

- **符号链接备选**：若主人偏好终端可一眼看懂的链接，可在已安装后执行 `ln -sfn /Applications/LoveLife.app "$HOME/Desktop/爱生活"`（注意：若目标已有非链接文件 `ln -sfn` 行为依 BSD 语义替换链接，桌面操作须谨慎）。它双击无终端、继承 App 图标，但标签等于链接文件名、部分系统 Finder 双击行为偏向打开所在目录，因此本工单默认采用经典 Finder 替身。
- **手动 Finder 替身**：主人在访达中对 `/Applications/LoveLife.app` 按右键 →「制作替身」，把替身拖入桌面并命名「爱生活」。100% 原生，但需要主人手动操作，故作为安装脚本之外的补充说明（可写进 README 常见问题一句话）。

## 6. 日常库保护与验收口径

### 6.1 自动测试的硬边界

- `Scripts/check.d/80-desktop-icon-launcher.sh` 内所有安装目录与桌面目录都用 `mktemp -d` 建立并通过 `--dest-dir`、`--desktop-dir` 显式传给 `install-app.sh`；测试脚本**绝不**省略这两个参数去实跑默认安装路径。
- 测试**严禁**读写真实默认日常库 `~/Library/Application Support/LoveLife/`、真实 `~/Desktop`、真实 `/Applications`（可以执行 `Scripts/build-app.sh` 写仓库内 `.build/`，这是仓库自带构建产物目录）。
- `open` 启动测试（`test_desktop_launcher_open_isolated_data_dir`）必须显式执行：
  `open -n --env LOVELIFE_DATA_DIR="$scratch/open-launch-data" <临时桌面替身路径>`
  依据 §2.4 实测：`--env` 强制覆盖外部 shell 可能 export 的 `LOVELIFE_DATA_DIR`；`-n`（`--new`）实测可对经典替身启动独立新实例，避免若主人本机恰好已开着 `/Applications` 里的正式实例时被 LaunchServices 合并/激活到已运行实例。测试在隔离目录确认 `LoveLife.sqlite` 被创建、`PRAGMA user_version` 为 `2`，并用 `$cli`（同样显式带该隔离 `LOVELIFE_DATA_DIR`）写入/读取一条虚构任务验证跨进程一致。
- 关闭测试实例时，只杀「可执行路径精确等于本测试安装副本 `$dest/LoveLife.app/Contents/MacOS/LoveLifeDesktop`（经 `pwd -P` 规范化物理路径）」的进程 PID（通过 `ps -axo pid=,command=` 精确匹配 command 字段得出；因 `$dest` 在本次运行的全新 `mktemp -d` 目录内，绝无可能是主人的正式实例）。不能用 `lsof` 查 SQLite 文件来找常驻进程，因为 `PlannerService` 每次操作都是短连接、用完即关闭，空闲时 `lsof` 查不到句柄。严禁 `pkill -f LoveLifeDesktop` 或 `killall`（可能误杀主人正式实例）；测试断言不依赖窗口前台焦点，不需要屏幕录制权限。

### 6.2 自动测试函数清单（与实施计划完全一致）

新增文件固定为 `Scripts/check.d/80-desktop-icon-launcher.sh`（由 `Scripts/check.sh` 现有循环自动调用，参数为 `cli="$1"`，不修改 `Scripts/check.sh`）。脚本内按下列顺序显式调用 7 个测试函数（全部使用 `mktemp -d` 沙箱与 `--dest-dir`/`--desktop-dir` 覆盖参数，失败即 `fail()` 输出 stderr 并非零退出，不用 `|| true`）：

| 顺序 | 测试函数精确名称 | 核心可证伪断言与覆盖需求 |
| --- | --- | --- |
| 1 | `test_master_icon_source` | 主源图存在、1024×1024 PNG、体积 > 20000 B；用 `swiftc` 编译 `render-app-icon.swift` 到 `$scratch` 后默认输出与主源图 `shasum -a 256` 一致，`--concept d` 非零退出且不写文件（`AC18-01`） |
| 2 | `test_build_app_icon_bundle_and_signature` | `build-app.sh` 产物的 `CFBundleIconFile` = `AppIcon`；`Resources/AppIcon.icns` 非空、头 4 字节 `icns`、`sips` format 为 `icns`、`iconutil` 反解 10 个标准尺寸齐全；`LSEnvironment` 不存在；既有 Bundle ID/版本/显示名不变；`codesign --verify --strict` 通过（`AC18-01`、`AC18-02`） |
| 3 | `test_install_help_and_invalid_args` | `--help`/`-h` exit 0 且 stdout 含 `--dest-dir`、`--desktop-dir`；相对路径、空串、`/`、含换行路径、未知参数、缺值、裸位置参数均 exit 2、stdout 空、stderr 恰 1 行以 `install-app: ` 开头，且未创建任何目标目录（`AC18-05`） |
| 4 | `test_install_to_override_dirs_idempotent` | 含空格临时路径安装成功、stdout 恰 2 行规范化物理路径；安装后 `.app` 签名严格有效、图标与 `LSEnvironment` 断言同测试 2；桌面 `爱生活` 存在且非符号链接、`make-finder-alias resolve` 物理路径等于安装目标；第二次运行幂等、桌面其他文件与目录结构原样保留、无临时目录残留（`AC18-03`、`AC18-04`、`AC18-05`） |
| 5 | `test_install_collision_protection` | 桌面同名普通非替身文件、目录、符号链接及目标父目录为普通文件时均非零退出、stdout 空、stderr 以 `install-app: ` 开头；原对象内容与路径类型不变，冲突预检在 App 安装前完成故目标 `.app` 未生成（`AC18-05`） |
| 6 | `test_desktop_launcher_open_isolated_data_dir` | 以 `open -n --env LOVELIFE_DATA_DIR="$scratch/open-launch-data" <桌面替身>` 启动独立实例，临时库从无到有且 `user_version=2`、`tasks` 表存在；精确二进制路径进程存在；`$cli` 同隔离库新增并读回虚构任务；精确路径匹配 `kill` 清理全部测试进程（`AC18-04`、`AC18-06`） |
| 7 | `test_readme_documents_install_and_isolation` | README 含 `Scripts/install-app.sh`、`--dest-dir`、`--desktop-dir`、`/Applications/LoveLife.app`、`LOVELIFE_DATA_DIR` 隔离说明及图标说明；「桌面人工复核入口」原有小节保留（`AC18-06`） |

### 6.2 「双击用默认日常库」的安全验证方式

三层证据闭环，不拿主人日常库冒险：

1. **代码与静态契约层**：`StoreLocation` 未设 `LOVELIFE_DATA_DIR` 时固定解析到 `~/Library/Application Support/LoveLife/LoveLife.sqlite`（已有 Core 测试保障）；自动测试断言安装后的 `.app` bundle 内没有 `LSEnvironment` 键（`plutil -extract LSEnvironment raw` 应失败/不存在，防止打包时意外注入环境变量！把这条加进 `test_build_app_icon_bundle_and_signature` 与 `test_install_to_override_dirs_idempotent`），且替身只是文件引用、不含任何 shell 包装或启动脚本。
2. **隔离启动层（自动 + 半自动截图）**：用 `open --env LOVELIFE_DATA_DIR=<临时库>` 打开桌面替身，证明「替身 → LaunchServices → 目标二进制 → 打开指定 SQLite 库并读写」链路真实可用，且数据落在临时目录。GUI 截图也用这个隔离临时库 + 虚构任务数据拍，保证 PR 截图脱敏（不含主人真实任务标题）。
3. **真实双击与默认库人工核对（解锁会话由主人/协调者执行）**：
   - **A. 零写入只读核对（默认推荐）**：
     1. 终端只读记录默认库当前状态：`lovelife --json status`（仅输出 `{"schemaVersion":2,"taskCount":N}`，不泄露任务标题/备注）。若本机尚未构建 `lovelife`，用 `swift build` 后的 `.build/debug/lovelife --json status`（不带 `LOVELIFE_DATA_DIR` 即读默认库）。
     2. 确保当前 shell 未把测试变量带给 Finder（Finder 本身不读 shell 环境），在桌面双击 `爱生活` 替身。预期：不弹出终端窗口，Dock 出现「爱生活」与定制品牌图标，打开「爱生活」主窗口；若默认库已有任务，窗口显示已有任务，不再弹出「选择文件」或新建临时库提示。
     3. 用 `lovelife --json status` 再次只读核对可正常并发读取（WAL 支持桌面与 CLI 同时打开），核对任务数与界面计数一致。全程**不在默认库新增测试数据**。
   - **B. 隔离库全链路写入 + 重启保留（截图与交互复核）**：
     用 `open --env LOVELIFE_DATA_DIR="$SHOT_DATA_DIR" "$HOME/Desktop/爱生活"`（`$SHOT_DATA_DIR` 为 `mktemp -d` 生成的临时目录）启动一个指定隔离库的实例，或用全新临时 `--dest-dir` / `--desktop-dir` 安装一份隔离测试入口后双击（若不带 `--env` 且从 Finder 双击，可用 `open --env` 走同一替身目标做截图启动；如需纯双击入口且无 `--env` 污染，推荐「隔离 `LOVELIFE_DATA_DIR` 经 `open --env` 传入」路径）。在窗口收集箱输入一条**虚构任务**按回车保存，用同 `$SHOT_DATA_DIR` 的 CLI 执行 `LOVELIFE_DATA_DIR="$SHOT_DATA_DIR" .build/debug/lovelife --json list` 确认读到相同 ID 与标题；退出桌面（⌘Q）重新打开，确认虚构任务仍在。结束后关闭 App 并保留截图目录 `$SHOT_DIR` 供人工查看，临时库不删主人任何数据。
   - **C. 工单验收清单第 3 条「默认库新增/修改测试任务并重启保留」的可选执行方式**：
     - 实测确认 LoveLife Core 与 CLI **当前没有删除任务的接口**（只有完成、取消、归档目录，无 `deleteTask`），因此在默认库随手建一条虚构任务**无法删除**，会永久留在主人的正式清单里。
     - 因此给出两个明确选项由主人在人工验收时拍板：
       1. **零残留默认口径**：默认库只做 A 的只读核对（证明确实打开默认库），新增→CLI 读到→退出重开保留的全链路在 B 的隔离临时库完成，并在 PR 与验收记录中说明此替代理由（不伪造「在默认库写入后又删掉了」的证据）。
       2. **主人亲自建一条真实需要的日常任务**：若主人希望严格按工单原文在默认库验证写入，则由主人在桌面亲手添加一条**自己真实要做的任务**（例如「今晚散步二十分钟」），用 `lovelife --json list` 按标题查到同一 ID，退出桌面重开确认仍在。因为是主人真实想保留的任务，既 100% 满足验收第 3 条字面要求，又不留下删不掉的虚构垃圾数据。未经主人同意，Worker 绝不代替主人在默认库写入测试任务。

## 7. 图标在桌面、访达与 Dock 的缓存说明

- `build-app.sh` 每次更新二进制、`Info.plist` 与 `AppIcon.icns` 后 bundle 修改时间变化；`install-app.sh` 使用全新 inode 的 `.app` 目录替换安装，LaunchServices 一般会重新读取图标。
- 若个别机器 Dock 或访达因系统图标缓存暂时仍显示旧图标，人工验收步骤中包含：执行 `/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/LoveLife.app` 并 `touch /Applications/LoveLife.app`（或重新登录/重启 Dock `killall Dock`，仅在主人同意后手动执行，脚本默认**不**杀 `Dock` 进程）。

## 8. 风险与缓解

| 风险 | 影响 | 缓解与验收兜底 |
| --- | --- | --- |
| `Carbon` 替身 API 已标记 deprecated（自 macOS 10.8 标记） | 编译警告或未来 macOS 移除导出 | 实测 macOS 当前版本（`sw_vers` 27.3）`.tbd` 仍导出全部符号且功能完整；编译加 `-Wno-deprecated-declarations`；`check.d` 每次构建实测 `resolve` 与 `open` 替身，若未来系统移除会立即红而非静默坏 |
| 内嵌 C 代码误写资源叉/字节序 | 替身被当普通文件或文稿打开 | §5.4 固定 `FInfo` 字段赋值与 `rStr` 资源叉名写法（均为实测修正后的写法）；测试断言 `resolve` 解析到目标 `.app` 且 `open` 拉起目标进程 |
| `sips` / `iconutil` 生成失败或尺寸不全 | `.icns` 无效或图标缺失 | `set -eu` 遇错即停；测试用 `iconutil -c iconset` 反解 10 个标准文件 + `icns` 文件头校验 |
| 先签名后拷图标 | `codesign --verify --strict` 失败 | `build-app.sh` 与 `install-app.sh` 都明确「先全部落盘 → 后 codesign → 再 verify」；测试对 `.build` 产物与安装后产物各跑一次严格验证 |
| 非 admin 用户 `/Applications` 不可写 | 默认安装失败 | 报错非零并明确提示 `--dest-dir "$HOME/Applications"`，不自动 `sudo`，文档 README 给出该命令 |
| 自动 `open` 测试误触真实日常库 | 污染主人数据 | 强制 `open --env LOVELIFE_DATA_DIR="$scratch/..."` 覆盖，且只通过 `lsof` 清理持有临时库文件的 PID |
| 当前会话屏幕锁定导致截图全黑 | PR 缺实拍证据 | 实现阶段在解锁且具屏幕录制权限会话按截图清单重拍；`screencapture` 后人工查看 PNG 确认非黑图再附 PR |

## 9. 文档一致性回写计划与负责文件白名单

### 9.1 实现阶段负责文件白名单（供协调者 Siri 回填 Issue #18）

实现阶段（路径 B 文档审阅定稿、主人选定图标后）**只允许新增或修改以下文件**，白名单之外的源码、`Package.swift`、`Scripts/check.sh`、既有测试均不得改动：

1. `Scripts/build-app.sh`（修改：`CFBundleIconFile`、`Resources/AppIcon.icns`、`sips`/`iconutil` 管线、保持签名在最后）
2. `Scripts/install-app.sh`（新增：安装 + 内嵌 C 经典替身生成工具 + 参数/安全/幂等契约，`chmod +x`）
3. `Scripts/render-app-icon.swift`（新增：三概念或选定概念的 AppKit 参数化绘制脚本，命令行契约见 §4.1）
4. `Assets/Icon/AppIcon-1024.png`（新增：主人选定概念对应的 1024×1024 主源 PNG，由上述脚本生成）
5. `Scripts/check.d/80-desktop-icon-launcher.sh`（新增：自动验收子脚本，7 个精确测试函数，被 `Scripts/check.sh` 自动执行；`chmod +x` 可选，因 `check.sh` 用 `sh` 调用）
6. `README.md`（修改：新增「日常使用：安装与桌面双击启动（含图标说明、默认安装位置、`--dest-dir`/`--desktop-dir`、非 admin 用 `$HOME/Applications`）」段落；明确保留「在临时目录试用」的 `LOVELIFE_DATA_DIR` 隔离调试步骤）
7. `docs/architecture.md`（修改：在「持久化」或桌面相关位置补充一句已实现的桌面打包/启动事实——`LoveLife.app` 通过 `CFBundleIconFile` + `Contents/Resources/AppIcon.icns` 携带品牌图标，桌面入口为指向 `/Applications/LoveLife.app`（或指定 `--dest-dir`）的 Finder 替身，不注入 `LOVELIFE_DATA_DIR`，默认读写 `~/Library/Application Support/LoveLife/LoveLife.sqlite`；不改动任何 Core/CLI 契约表）
8. `docs/roadmap.md`（修改：在后续/实施状态处补一条 #18 的交付状态与证据链接；**保持 v0.1 已有两个 GUI 补验勾选/条目的原有未勾选/待补验状态不变**，仅补充 #18 自己的验收状态）
9. `docs/superpowers/specs/2027-01-01-lovelife-desktop-icon-launcher-design.md`（实现完成后按实际结果回写定稿状态与合理偏差）
10. `docs/superpowers/plans/2027-01-01-lovelife-desktop-icon-launcher-plan.md`（实现完成后勾选已完成步骤 `- [x]` 并记录实测证据/偏差）

> 关于三份 v0.1 源文档（`docs/superpowers/specs/2026-12-27-lovelife-requirements-design.md`、`docs/superpowers/specs/2026-12-27-lovelife-v0.1-technical-design.md`、`docs/superpowers/plans/2026-12-27-lovelife-v0.1-development-plan.md`）：#18 是独立增量工单，不改 v0.1 需求编号 R01–R15/A01–A15、不改技术契约与数据模型，故**不修改这三份 v0.1 文档**，避免触碰历史已定稿范围与未补验 checkbox。Issue #18 工单描述由协调者 Siri 在开工派工时回填：上方设计文档与实施计划路径链接、负责文件白名单、选定图标概念编号（A/B/C）与标签状态（按流程 `Planned` → `In Progress` → `In Review`）。

### 9.2 文档审阅与后续门禁衔接

- 本阶段（第一阶段）只提交上述 2 个 Markdown 文件并本地 commit（不 push、不建 PR）；3 个图标概念预览 PNG 由协调者附到 Issue #18 供主人挑选。
- 协调者组织独立只读审阅子代理审阅本文与配套计划，协调者复核修订至通过；同时请主人在 A / B / C 中选定一个图标概念。
- 审阅通过且图标选定后，Worker 在原 Worktree、原分支上按计划执行红→绿→重构 TDD 实现，完成后提交标题为 `LL #18｜桌面一键启动图标与应用图标设计`、正文单独一行 `Closes #18` 的 Draft PR，不自行合并、不关单、不清理工作区。
