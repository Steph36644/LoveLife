# LoveLife 应用图标与桌面一键启动 TDD 实施计划（LL #18）

> **执行方式**：按根 `AGENTS.md`「文档 → 工单 → TDD 实现」路径 B 执行。设计文档经独立审阅通过、且主人在 A/B/C 三个图标概念中选定一个后，在原 Worktree、原分支由原 Worker 按本计划逐个勾选 `- [ ]` 步骤执行。
>
> 2027-01-01 同步修订：并入主人补充视觉准则（积极向上、绝对禁用心形/爱心/闹钟/蓝色对勾商标、teal 青绿锚定界面色、参考 TickTick 极简几何风格但不抄其图形），图标概念已重做并替换为设计 §3.2「青芽向上」/ §3.3「舒展日页」/ §3.4「晨光跃升」；旧珊瑚红与心形初稿全部作废。
>
> 关联工单：Issue #18（`LL #18｜桌面一键启动图标与应用图标设计`）。
>
> **Spec**：
> - 详细设计：`docs/superpowers/specs/2027-01-01-lovelife-desktop-icon-launcher-design.md`（下称「设计」，§编号均指该文件；需求 `R18-01`–`R18-06`、验收 `AC18-01`–`AC18-06`）
> - 仓库契约：根 `AGENTS.md`、`Sources/LoveLifeDesktop/AGENTS.md`、`docs/architecture.md`、`README.md`

**Goal:** 在不改 `Package.swift`、不改任何 `Sources/**/*.swift`、不改 `Scripts/check.sh` 的前提下，为 LoveLife 桌面 App 生成并打包多尺寸原创品牌图标（`.icns` + `CFBundleIconFile`），提供可幂等执行、无 `sudo`、无 AppleScript 权限弹窗的 `Scripts/install-app.sh`（默认装到 `/Applications/LoveLife.app` 并在桌面生成经典 Finder 替身 `爱生活`），双击即可启动使用默认日常库 `~/Library/Application Support/LoveLife/LoveLife.sqlite` 的正式桌面 App，并更新 README 与相关文档。

**Architecture:** 保持 `LoveLifeDesktop`（SwiftUI）与 `lovelife`（CLI）各自链接 `LoveLifeCore.PlannerService` 的现有架构不变。图标由 `Scripts/render-app-icon.swift`（系统 AppKit/CoreGraphics 纯几何绘制）生成 1024×1024 主源 PNG 入库；`build-app.sh` 在打包阶段用系统 `sips` + `iconutil` 产出 `AppIcon.icns` 放进 `Contents/Resources/` 并写 `CFBundleIconFile` 后才做 ad-hoc `codesign`。安装脚本用 `ditto` + 同卷 `mktemp` staging 原子替换并重新签名验证；桌面入口用内嵌 C 源码（CoreServices 经典 `alis` 替身文件 API）生成真 Finder 替身，不经 AppleScript，不带任何环境变量。

**Tech Stack:** macOS 14+ 兼容（本机实测系统 27.3、Swift 6.1）、Swift 脚本用 `swiftc` 编译、POSIX shell（`#!/bin/sh`、`set -eu`）、`sips`、`iconutil`、`plutil`、`codesign`、`ditto`、`clang`（CoreServices + Foundation 框架）、`open`（带 `-n` 与 `--env`）、`ps`/`awk`、`sqlite3`。零第三方依赖。

**前置条件（Task 0 开工确认）**
- [ ] 确认本设计文档与实施计划已经协调者组织审阅通过并定稿；主人已选定图标概念（记录为 `A` / `B` / `C` 之一，对应绘制参数 `a` / `b` / `c`），且选定编号已由协调者回填到 Issue #18。
- [ ] 核对当前分支与基线：`git status --short --branch` 干净（仅有本任务已提交的设计/计划文档提交），`git rev-parse --show-toplevel` 为 #18 专属 Worktree；`git log --oneline -1` 基于 `3c7444d` 或经协调者同步的主线。
- [ ] 确认当前环境存在 Xcode 或 Command Line Tools（`xcode-select -p`、`clang --version` 可运行），且屏幕录制/辅助功能仅在需要人工截图的阶段使用。

## Global Constraints（所有 Task 与 Step 隐式遵守）

1. **文件白名单硬约束**（与 Issue #18 回填一致，供 Siri 核对 PR diff）——只允许触碰以下 10 个文件：
   - 修改：`Scripts/build-app.sh`、`README.md`、`docs/architecture.md`、`docs/roadmap.md`
   - 修改（回写执行状态/勾选）：`docs/superpowers/specs/2027-01-01-lovelife-desktop-icon-launcher-design.md`、`docs/superpowers/plans/2027-01-01-lovelife-desktop-icon-launcher-plan.md`
   - 新增：`Scripts/install-app.sh`（可执行位 `100755`）、`Scripts/render-app-icon.swift`、`Assets/Icon/AppIcon-1024.png`、`Scripts/check.d/80-desktop-icon-launcher.sh`（建议 `100755`，门禁以 `sh` 执行）
   - **严禁改动**：`Package.swift`、任何 `Sources/**/*.swift`、任何 `Tests/**`、`Scripts/check.sh`、`.gitignore`、其他 `Scripts/check.d/*.sh`、三份 `2026-12-27` v0.1 源文档；**严禁勾选或改动** `README.md` / `docs/roadmap.md` 中 v0.1 已有的 2 个 GUI 补验条目原有状态。
2. **默认路径与参数契约一致**（与设计 §5.2 完全一致）：
   - 脚本：`Scripts/install-app.sh`（`#!/bin/sh`、`set -eu`）。
   - 支持参数仅为 `--dest-dir <目录>`（默认 `/Applications`）、`--desktop-dir <目录>`（默认 `$HOME/Desktop`）、`--help` 或 `-h`。不支持 `--flag=value`、不支持其他 flag。
   - 安装目标 `<dest-dir>/LoveLife.app`；桌面经典 Finder 替身 `<desktop-dir>/爱生活`（固定名 `爱生活`，无扩展名）。
   - 路径校验（在任何编译/构建/目录创建之前）：非空、长度 ≥ 2（拒绝 `/`）、以 `/` 开头（拒绝相对路径与 `~`）、不含换行/回车/TAB 等控制字符。
   - 退出码/输出：`--help`/`-h` exit `0`（stdout 含 `--dest-dir` 和 `--desktop-dir`）；参数/路径校验失败 exit `2`（stdout 0 字节，stderr 恰 1 行且以 `install-app: ` 开头）；运行期失败（目录冲突、不可写、工具失败）exit **非零**（冲突保护显式 `exit 1`，测试只断言非零），stdout 0 字节、stderr 非空；成功 exit `0`，stdout 恰 2 行规范化物理路径：第 1 行 `$(cd "$dest_dir" && pwd -P)/LoveLife.app`，第 2 行 `$(cd "$desktop_dir" && pwd -P)/爱生活`。
3. **签名顺序**：`.app` 内可执行文件、`Info.plist`、`Resources/AppIcon.icns` 等全部就位后，才执行 `codesign --force --sign -` 与 `codesign --verify --strict`；安装拷贝后再次重签与严格验证。`CFBundleIconFile` 固定写 `AppIcon`（无扩展名），资源文件名 `AppIcon.icns`。
4. **既有门禁兼容**：`Info.plist` 中 `<key>CFBundleShortVersionString</key><string>0.1.0</string>` 保持同一行写法，保证 `Scripts/check.d/70-release-consistency.sh` 第 20 行 `grep -A1 CFBundleShortVersionString Scripts/build-app.sh | grep -q '0.1.0'` 继续通过。`Info.plist` 中**不得出现 `LSEnvironment` 键**（防止经 `Info.plist` 注入 `LOVELIFE_DATA_DIR`）。
5. **测试纪律（check.d 子脚本约定）**：
   - `Scripts/check.d/80-desktop-icon-launcher.sh` 以 `#!/bin/sh` 与 `set -eu` 开头，首段 `cli="$1"`（第 4 行直接 `cd "$(dirname "$0")/../.."` 前先保存仓库根绝对路径 `repo_root="$(cd "$(dirname "$0")/../.." && pwd -P)"` 供后续使用），随后 `scratch="$(mktemp -d)"` 与 `trap '...' EXIT` 清理。
   - 全程不用 `|| true` 或 `|| :` 放水；捕获预期失败退出码只用 `actual=0; <cmd> || actual=$?`（或 `if <cmd>; then fail ...; fi`）；测试失败经统一 `fail()` 输出到 stderr 并 `exit 1`。
   - **绝不省略 `--dest-dir` 与 `--desktop-dir` 去实跑默认路径安装**；绝不写真实默认日常库 `~/Library/Application Support/LoveLife/`、真实 `~/Desktop`、真实 `/Applications`。`Scripts/build-app.sh` 只写仓库内 `.build/`。
   - 自动 `open` 测试强制写成 `open -n --env LOVELIFE_DATA_DIR="$scratch/open-launch-data" <临时桌面替身>`，利用 `--env` 覆盖任何外部 `LOVELIFE_DATA_DIR`（设计 §2.4 已实测 `--env` 优先级高于外部 export）。清理进程只匹配本次 `$scratch` 内精确二进制物理路径，绝不 `pkill` / `killall`。
   - 测试文件与替身验证**不依赖 Spotlight `mdls` 的即时索引**（避免索引延迟 flaky），替身指向验证统一调用 `make-finder-alias resolve`。
6. **Git 与汇报纪律**：所有截图、临时 SQLite、构建中间物均放仓库外临时目录或 `.build/`（已忽略），绝不提交进 Git。Draft PR 标题固定为 `LL #18｜桌面一键启动图标与应用图标设计`，正文单独一行 `Closes #18`。Worker 完成自测并提交 Draft PR 后立即停止：不合并、不关单、不清理 Worktree。
7. **视觉设计红线（主人 2027-01-01 补充，定稿硬约束，设计 §3.0）**：
   - **绝对禁止心形/爱心及心形变体、桃花心形、俗套闹钟堆叠、蓝色大对勾或任何 TickTick 商标造型**；`Scripts/render-app-icon.swift` 源码内**连 `heart` 字符串（不分大小写）都不得出现**（便于自动测试静态断言）。
   - 气质积极向上（朝上生长/舒展/新一天晨光）、极简干净克制（主视觉部件 ≤ 3 个、无文字与细碎线）。
   - 配色以 teal 锚点色阶（`#157A78`、`#1FA3A0`、`#2BB5AC`）为主色，配 `#F7F6F2`/`#FBF9F4` 暖米白、`#FFFFFF` 或浅青 `#D8F6F2`，少量暖金 `#FFC15E`（A/B 点缀）或 `#F6AC3D`/`#FFD06B`（C 日出主视觉）；**严禁沿用已作废初稿的珊瑚红/桃色/陶盆/蓝紫星轨色值**。
   - 定稿 `Assets/Icon/AppIcon-1024.png` 必须与 `render-app-icon.swift` 的默认概念（`defaultConcept` = 主人选定的小写 `a`/`b`/`c`）字节级一致（`shasum -a 256` 相同），且只能使用设计 §3.2/§3.3/§3.4 对应的新几何参数与色表。

## 契约速查（实现与测试共同对照）

### A. `Scripts/render-app-icon.swift` CLI 契约（设计 §4.1）

- 用 `swiftc -O Scripts/render-app-icon.swift -o .build/tools/render-app-icon` 编译。
- `render-app-icon <output.png>`：用内置 `defaultConcept`（主人选定概念的小写 `a`/`b`/`c`）输出 1024×1024 sRGB RGBA PNG。
- `render-app-icon --concept <a|b|c> <output.png>`：输出指定概念；非法概念（如 `d`）、缺参数、多余参数时 stderr 非空、exit 非零，且不产生有效输出 PNG。
- 绘制参数与精确色值严格按设计 §3.2（A 青芽向上）/ §3.3（B 舒展日页）/ §3.4（C 晨光跃升）的超椭圆 squircle（inset 100，`n=5`）、构图坐标与 teal 色表实现，直接采用本阶段重做后已验证的三套新绘制函数与色值（不含 `drawHeart`、不含任何 `heart` 字样、不含旧珊瑚红或蓝紫初稿色值）。源码内需保留 `defaultConcept` 默认常量及 `test_master_icon_source` 所需 teal 锚点 HEX 字面量。

### B. `Scripts/install-app.sh` 内嵌 C 工具契约（设计 §5.4）

- 由脚本在运行时通过 heredoc 写入临时 `.c` 文件并编译到 `.build/tools/.make-finder-alias.tmp.$$`，成功后 `mv` 到 `.build/tools/make-finder-alias`（每次运行重编译再原子替换，本机实测约 0.2–0.5 秒；编译参数 `-O2 -Wno-deprecated-declarations -framework CoreServices -framework Foundation`；编译器优先 `$(xcrun --find clang)`，无 `xcrun` 时用 PATH 中 `clang`）。编译后删除临时 `.c` 文件（纳入脚本临时清理逻辑，路径在 `mktemp` 目录或 `.build` 内）。
- 子命令：
  - `create <targetAppPath> <newAliasPath>`：`<newAliasPath>` 不存在（由脚本 staging `mktemp -d` 子目录保证）。按设计 §5.4 用 `FSNewAliasMinimal` → `CFString` 转 UTF-16 `UniChar` → `FSGetResourceForkName` 取 `HFSUniStr255` → `FSCreateResourceFile`（传资源叉名 `rStr.length, rStr.unicode`）→ `FSGetCatalogInfo` + `FInfo`（`fdType='alis'`、`fdCreator='MACS'`、`fdFlags=0x8000`）`memcpy` 进 `info.finderInfo` 后 `FSSetCatalogInfo` → `FSOpenResourceFile`（传 `rStr.length, rStr.unicode` 与 `fsRdWrPerm`，**禁止传 NULL 叉名**）→ `UseResFile` → `AddResource((Handle)aliasH, 'alis', 0, NULL)` → `CloseResFile(refNum)`。每步检查 `st == noErr`，失败写 stderr 并非零退出，成功 exit `0`。
  - `resolve <aliasPath>`：`FSPathMakeRef` + `FSResolveAliasFile(&ref, true, &isDir, &wasAliased)`，要求 `st == noErr` 且 `wasAliased == true`；满足则 `FSRefMakePath` 取路径输出 `printf("%s\n", buf)` 并 exit `0`，否则 stderr 一行并非零退出（exit `1`）。`resolve` 绝不启动目标程序。

### C. `Scripts/check.d/80-desktop-icon-launcher.sh` 测试基础设施与函数清单

脚本结构骨架（所有测试函数在文件前部定义，末尾按下面固定顺序逐个显式调用，每个调用前设 `CURRENT_CASE="..."` 以便失败定位）：

```sh
#!/bin/sh
set -eu
cli="$1"
repo_root="$(CDPATH= cd "$(dirname "$0")/../.." && pwd -P)"
cd "$repo_root"
scratch="$(mktemp -d)"
CURRENT_CASE="setup"

fail() {
    echo "FAIL(${CURRENT_CASE}): $*" >&2
    exit 1
}

cleanup() {
    # 只清理本次测试唯一安装路径下的进程与 mktemp 临时目录，绝不动外部进程
    if [ -n "${open_test_app_bin:-}" ]; then
        pids="$(ps -axo pid=,command= | awk -v b="$open_test_app_bin" '
            { line=$0; sub(/^[[:space:]]+/, "", line); split(line, a, " ");
              cmd=line; sub(/^[^[:space:]]+[[:space:]]+/, "", cmd);
              if (cmd == b || index(cmd, b " ") == 1) print a[1] }')"
        for p in $pids; do
            if kill -0 "$p" 2>/dev/null; then kill "$p" 2>/dev/null || fail "failed to terminate test app pid $p"; fi
        done
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT

expect_arg_error() {
    # 用法: expect_arg_error <label> <args...>
    label="$1"; shift
    actual=0
    sh Scripts/install-app.sh "$@" >"$scratch/arg.out" 2>"$scratch/arg.err" || actual=$?
    [ "$actual" -eq 2 ] || fail "$label: expected exit 2, got $actual"
    [ ! -s "$scratch/arg.out" ] || fail "$label: stdout must be empty"
    [ -s "$scratch/arg.err" ] || fail "$label: stderr must be non-empty"
    [ "$(wc -l < "$scratch/arg.err" | tr -d ' ')" -eq 1 ] || fail "$label: stderr must be one line"
    grep -q '^install-app: ' "$scratch/arg.err" || fail "$label: stderr must start with 'install-app: '"
}
```

调用顺序（函数名精确如下，供审阅与协调者核对，禁止改名）：

1. `test_master_icon_source`
2. `test_build_app_icon_bundle_and_signature`
3. `test_install_help_and_invalid_args`
4. `test_install_to_override_dirs_idempotent`
5. `test_install_collision_protection`
6. `test_desktop_launcher_open_isolated_data_dir`
7. `test_readme_documents_install_and_isolation`

> 说明：测试脚本运行时，`Scripts/install-app.sh` 编译的 `.build/tools/make-finder-alias` 已由前面的 `test_install_to_override_dirs_idempotent` 生成；`test_install_help_and_invalid_args` 与 `test_install_collision_protection` 都在它之前或之后调用时，不得依赖「测试外预先手工放好工具」，全部由测试内调用 `sh Scripts/install-app.sh ...` 触发生成。`test_install_collision_protection` 若需引用替身工具做预检，只通过运行 `Scripts/install-app.sh` 间接使用，不直接调用未保证存在的二进制。

## Review Focus（最容易漏测而线上踩坑的点 → 对应钉死测试）

1. **先签名后加图标导致签名校验失败，或只检查 `CFBundleIconFile` 字符串不检查 `.icns` 实际有效**：钉死 `test_build_app_icon_bundle_and_signature`（校验 `icns` 4 字节 magic、`sips` format、`iconutil -c iconset` 反解 10 尺寸、最终 `.app` 跑 `codesign --verify --strict`）。
2. **误用 Foundation `bookmarkData` 或 `ln -s` 导致双击打开文本编辑器/文件夹而非 App**：钉死 `test_install_to_override_dirs_idempotent`（断言桌面项非符号链接 `test ! -L`、经典替身工具 `resolve` 解析出的物理路径精确等于已安装 `LoveLife.app`）与 `test_desktop_launcher_open_isolated_data_dir`（经 `open` 对替身真实拉起 App 进程并建指定隔离库）。
3. **内嵌 C 代码把 `fdFlags` 字节写反或把 `alis` 写进数据叉，导致替身不被识别**：实现按契约速查 B 的 `FInfo` 结构体与 `FSGetResourceForkName` 写法；由 `resolve`（内部 `FSResolveAliasFile` 要求 `wasAliased=true`）与 `open` 实启双重钉死。
4. **测试里的 `open` 复用了主人已经开着的 `/Applications` 正式实例或透传了外部 `LOVELIFE_DATA_DIR` 而碰到默认库**：钉死 `test_desktop_launcher_open_isolated_data_dir` 使用 `open -n --env LOVELIFE_DATA_DIR="$iso_data"`，并断言 `$iso_data/LoveLife.sqlite` 从无到有且 `user_version=2`；`LSEnvironment` 不存在断言钉在测试 2、4。
5. **桌面同名普通文件/目录/符号链接被覆盖删除，或参数错误时已建目录/已启动慢速编译**：钉死 `test_install_collision_protection`（预检在写盘前，原文件字节不变、无临时目录残留）与 `test_install_help_and_invalid_args`（断言参数错误时目标临时目录根本未创建）。
6. **`build-app.sh` 改 plist 排版踩中 `70-release-consistency.sh` 的版本 grep**：保持 `CFBundleShortVersionString` 与 `0.1.0` 同行，最后通过 `Scripts/check.sh` 全量回归钉死。
7. **实现阶段误把旧版心形或珊瑚红初稿绘制代码带回定稿，违背主人视觉红线**：钉死 `test_master_icon_source` 的源码静态断言（无 `heart`、无旧色值、有 teal 锚点）及默认生成图与主源图 `shasum -a 256` 字节一致，并在 Task 8 PR 截图中人工核对实际 Dock 图标。

---

## Task 1（Cycle 1）：图标绘制脚本与 1024 主源 PNG（R18-01，AC18-01）

- [ ] **Step 1.1（红：先写失败测试）** 新建 `Scripts/check.d/80-desktop-icon-launcher.sh`（`chmod +x`），按「契约速查 C」写好 `set -eu`、头部与 `fail`/`cleanup`/`trap`，只实现并调用 `test_master_icon_source`（其余 6 个函数和调用**暂不添加**，保证每个循环都是可执行的最小测试文件）。
  `test_master_icon_source` 精确断言：
  1. `src="Assets/Icon/AppIcon-1024.png"` 满足 `test -f "$src"`（否则 `fail "missing master icon source"`）。
  2. `[ "$(sips -g pixelWidth "$src" | awk '/pixelWidth:/ {print $2}')" = "1024" ]`。
  3. `[ "$(sips -g pixelHeight "$src" | awk '/pixelHeight:/ {print $2}')" = "1024" ]`。
  4. `[ "$(sips -g format "$src" | awk '/format:/ {print $2}')" = "png" ]`。
  5. `bytes="$(stat -f %z "$src")"` 且 `[ "$bytes" -gt 20000 ]`（防止纯色/全透明空白占位图蒙混过关；本版三个 teal 候选 1024 主图实测约 393 KB–507 KB）。
  6. 视觉红线静态源码门禁（防误把旧心形或珊瑚红初稿代码拷回）：
     `if grep -qi 'heart' Scripts/render-app-icon.swift; then fail "icon source must not contain any heart element/code"; fi`
     `if grep -Eiq '#(FF965E|FA5B63|E73866|FF6F59|EC3B63|E83E63|FFFBF2|F3E5CB|2BB27E|137051|4065DA|4D46C0|703EB6|FFE27D|FFAC2F)' Scripts/render-app-icon.swift; then fail "icon source contains retired draft palette"; fi`
     `grep -q '#1FA3A0' Scripts/render-app-icon.swift || fail "icon source missing primary teal anchor #1FA3A0"`
     `grep -Eq '#(157A78|2BB5AC)' Scripts/render-app-icon.swift || fail "icon source missing secondary teal anchor";`
  7. 自编译脚本自检（不依赖 `.build/tools` 预先存在，保证干净克隆跑 `Scripts/check.sh` 也成立）：
     `mkdir -p "$scratch/icon-tool"` 后执行 `swiftc -O Scripts/render-app-icon.swift -o "$scratch/icon-tool/render-app-icon"`（编译失败即测试失败）；
     用 `"$scratch/icon-tool/render-app-icon" "$scratch/regen-default.png"` 再生成一张默认概念图，断言它是 1024×1024 PNG 且与 `Assets/Icon/AppIcon-1024.png` 的 `shasum -a 256` 哈希完全一致（证明提交的主源图与脚本默认概念同源同步）；
     负例：`actual=0; "$scratch/icon-tool/render-app-icon" --concept d "$scratch/bad-concept.png" >"$scratch/rico" 2>"$scratch/rie" || actual=$?`，断言 `[ "$actual" -ne 0 ]`、`[ ! -e "$scratch/bad-concept.png" ]`、`[ -s "$scratch/rie" ]`（参数拒绝发生在写文件前）。
- [ ] **Step 1.2（确认红）** 在 Worktree 根目录执行：
  `cli_tmp="$(swift build --show-bin-path)/lovelife"; sh Scripts/check.d/80-desktop-icon-launcher.sh "$cli_tmp"`
  预期：非零退出，stderr 含 `FAIL(test_master_icon_source): missing master icon source`，退出码非零（因 `fail` exit 1）。
- [ ] **Step 1.3（绿：最小实现）** 新增 `Scripts/render-app-icon.swift`，按契约速查 A 实现命令行解析与三个概念绘制函数（`defaultConcept` 设为主人选定的小写 `a`/`b`/`c`）。用临时编译目录编译并生成主源图：
  `mkdir -p .build/tools`
  `swiftc -O Scripts/render-app-icon.swift -o .build/tools/render-app-icon`
  `.build/tools/render-app-icon Assets/Icon/AppIcon-1024.png`（走默认概念入口，与显式 `--concept` 共用同一 `writePNG` 写出函数，保证主源图与默认入口字节一致）
  自检 `sips -g pixelWidth -g pixelHeight` 为 1024×1024，并用图片查看工具（ReadMediaFile）肉眼确认与选定概念预览一致、非空白。
- [ ] **Step 1.4（确认绿）** 重跑 Step 1.2 命令，预期 exit 0（测试全部断言全绿：尺寸/格式/非空、视觉红线静态源码门禁通过、脚本可编译、默认输出与主源图 `shasum -a 256` 一致、`--concept d` 拒绝且不写文件）。确认 `test_master_icon_source` 所有断言在 Step 1.2 缺脚本/缺主图时均已经历失败路径（因 Step 1.2 第 1 条即失败，Worker 可在实现过程中临时只写主图不提交脚本看其第 6 条失败，确保自检段也见过红），记录结果。
- [ ] **Step 1.5（重构）** 检查 `render-app-icon.swift` 无硬编码个人路径、无网络/第三方 import，色值与设计 §3 表格一致；重跑测试保持全绿。单独提交（可选 commit：`feat: add app icon renderer and master icon for LL #18`），不 push。

## Task 2（Cycle 2）：`build-app.sh` 集成 `.icns` 与 `CFBundleIconFile`（R18-01、R18-02，AC18-01/02）

- [ ] **Step 2.1（红）** 在 `Scripts/check.d/80-desktop-icon-launcher.sh` 中新增 `test_build_app_icon_bundle_and_signature` 并在 `test_master_icon_source` 后调用（设 `CURRENT_CASE="test_build_app_icon_bundle_and_signature"`）。
  精确断言：
  1. 执行 `sh Scripts/build-app.sh >"$scratch/build.out" 2>"$scratch/build.err"`（非零则 `fail`，stderr 输出 build.err 尾部供诊断），`app=".build/LoveLife.app"`。
  2. `plutil -lint "$app/Contents/Info.plist"` 通过；`plutil -extract CFBundleIconFile raw -o - "$app/Contents/Info.plist"` 等于 `AppIcon`。
  3. 既有字段不变：`CFBundleIdentifier` = `local.lovelife.desktop`、`CFBundleShortVersionString` = `0.1.0`、`CFBundleDisplayName` = `爱生活`（均用 `plutil -extract <key> raw -o -` 取值比较）。
  4. 不含环境注入键：`if plutil -extract LSEnvironment raw -o - "$app/Contents/Info.plist" >/dev/null 2>&1; then fail "LSEnvironment must not exist"; fi`。
  5. `icns="$app/Contents/Resources/AppIcon.icns"`：`test -s "$icns"`；`[ "$(dd if="$icns" bs=4 count=1 2>/dev/null)" = "icns" ]`；`sips -g format "$icns"` 中 format 值为 `icns`。
  6. 反解多尺寸：`iconutil -c iconset "$icns" -o "$scratch/roundtrip.iconset"`，循环对下列 10 个文件名逐一 `test -s`：`icon_16x16.png icon_16x16@2x.png icon_32x32.png icon_32x32@2x.png icon_128x128.png icon_128x128@2x.png icon_256x256.png icon_256x256@2x.png icon_512x512.png icon_512x512@2x.png`。并断言 `icon_16x16.png` 像素 16×16、`icon_512x512@2x.png` 像素 1024×1024。
  7. 最终签名严格有效：`codesign --verify --strict "$app"`。
- [ ] **Step 2.2（确认红）** 运行 `sh Scripts/check.d/80-desktop-icon-launcher.sh "$(swift build --show-bin-path)/lovelife"`。
  预期：`test_master_icon_source` 通过，`test_build_app_icon_bundle_and_signature` 因 `CFBundleIconFile` 缺失或 `plutil` 非零退出失败（stderr 显示对应失败原因）。
- [ ] **Step 2.3（绿：最小实现）** 修改 `Scripts/build-app.sh`：
  - 在 `Info.plist` heredoc 中加 `<key>CFBundleIconFile</key><string>AppIcon</string>`（放在 `CFBundleExecutable` 之后即可；保持 `CFBundleShortVersionString` 同行不变）。
  - 在写 plist 后、签名前插入 `.iconset` 生成（10 条 `sips` 命令严格按设计 §4.2 尺寸表）、`iconutil -c icns "$iconset" -o .build/icon-build/AppIcon.icns`、`mkdir -p "$app/Contents/Resources"` 与 `cp .build/icon-build/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"`。
  - 重新生成前如需清理旧 iconset，只对固定路径 `.build/icon-build/AppIcon.iconset` 执行 `rm -rf` 再 `mkdir -p`（避免旧残留混进新包）。
  - 保持 `codesign --force --sign - "$app"` 与 `codesign --verify --strict "$app"` 在所有资源与 plist 写完之后，末尾 `echo "$app"` 不变。
- [ ] **Step 2.4（确认绿）** 重跑子脚本 `sh Scripts/check.d/80-desktop-icon-launcher.sh "$(swift build --show-bin-path)/lovelife"` 预期 exit 0；再单独跑 `sh Scripts/check.d/70-release-consistency.sh "$(swift build --show-bin-path)/lovelife"` 确认既有版本 grep 与发布一致性门禁仍绿。
- [ ] **Step 2.5（重构）** 把 iconset 尺寸生成整理成 `set -- ...` 或清晰的两列参数循环（避免 10 行复制粘贴 typo；若用循环则断言循环次数恰为 10 组 `name width height`），保持 POSIX sh 简洁。重跑子脚本绿后提交（如 `feat: embed AppIcon.icns in app bundle build`）。

## Task 3（Cycle 3）：`install-app.sh` 参数解析、路径校验与 `--help`（R18-05，AC18-05）

- [ ] **Step 3.1（红）** 在测试脚本新增 `test_install_help_and_invalid_args`（排在第 3 位调用）。
  精确断言：
  1. `sh Scripts/install-app.sh --help >"$scratch/help.out" 2>"$scratch/help.err"` 退出码 0；`grep -q -- '--dest-dir' "$scratch/help.out"`、`grep -q -- '--desktop-dir' "$scratch/help.out"`；`sh Scripts/install-app.sh -h` 同样 exit 0。
  2. 用 `expect_arg_error` 逐一调用以下负例（全部期望 exit `2`、stdout 0 字节、stderr 恰 1 行且以 `install-app: ` 开头）：
     - `dest-relative`: `--dest-dir relative/dir --desktop-dir "$scratch/no-create-d1"`
     - `dest-empty`: `--dest-dir "" --desktop-dir "$scratch/no-create-d1"`
     - `dest-root`: `--dest-dir / --desktop-dir "$scratch/no-create-d1"`
     - `desk-relative`: `--dest-dir "$scratch/no-create-d2" --desktop-dir relative`
     - `desk-empty`: `--dest-dir "$scratch/no-create-d2" --desktop-dir ""`
     - `desk-root`: `--dest-dir "$scratch/no-create-d2" --desktop-dir /`
     - `dest-newline`: `--dest-dir "$(printf '/bad_dir_with\nnewline')"`（注意生成的是以 `/` 开头但含换行的字符串；桌面参数给 `"$scratch/no-create-d1"`）
     - `unknown-flag`: `--unknown-flag`
     - `dest-missing-value`: `--dest-dir`（无第二个 token）
     - `desk-missing-value`: `--dest-dir "$scratch/no-create-d2" --desktop-dir`
     - `positional-only`: `/some/dir`（裸位置参数不支持）
  3. 前置校验证据：`[ ! -e "$scratch/no-create-d1" ] && [ ! -e "$scratch/no-create-d2" ]`，证明非法参数在创建目录/编译/构建前即被拒绝。
- [ ] **Step 3.2（确认红）** 运行测试脚本，预期在 `test_install_help_and_invalid_args` 失败（`Scripts/install-app.sh` 不存在，`sh` 返回非零，首个 `expect_arg_error` 中 `$actual` 非 2——注意 `sh` 找不到脚本返回 127，满足 `$actual -eq 2` 失败而触发 `fail`；若脚本不存在导致 `--help` 在 Step 3.1 第 1 条先失败退出，同样确认非零失败退出码，红成立）。为让红输出干净定位，测试里先检查 `test -f Scripts/install-app.sh || fail "missing Scripts/install-app.sh"`。
- [ ] **Step 3.3（绿：最小实现）** 新建 `Scripts/install-app.sh`（`chmod +x`），`#!/bin/sh` + `set -eu` + `cd "$(dirname "$0")/.."`：
  - 实现 `--help` / `-h`（exit 0 打印用法，且不触碰任何目录或编译）。
  - `while [ $# -gt 0 ]` 解析 `--dest-dir` / `--desktop-dir`（检查 `[ $# -ge 2 ]` 再 shift 2），其余全部走 `arg_fail()`（`echo "install-app: <固定说明>" >&2; exit 2`；**不回显原始路径参数**，特别是含换行的非法路径，否则 stderr 会变成 2 行违反单行契约）。
  - 默认值 `dest_dir="/Applications"`，`desktop_dir="${HOME:+${HOME}/Desktop}"`（若 `desktop_dir` 为空且未显式给 `--desktop-dir` 则 `arg_fail`）。
  - `validate_dir_arg()` 校验非空、`[ "$1" != "/" ]`、`case "$1" in /*) ;; *) arg_fail ...;; esac`，并用 `case "$1" in *'
'*|*'
'*|*'	'*) arg_fail ...;; esac` 拒绝换行、回车、TAB。
  - **Cycle 3 最小骨架到此为止**：参数校验通过后，暂执行 `echo "install-app: install not implemented" >&2; exit 1` 退出，把 happy path 留给 Task 4 先红后绿。
- [ ] **Step 3.4（确认绿）** 重跑测试脚本，预期前 3 个测试函数全绿。提交（如 `feat: add install-app argument validation and help`）。

## Task 4（Cycle 4）：安装到覆盖目录 + 经典 Finder 替身生成与幂等（R18-03、R18-04、R18-05，AC18-03/04/05）

- [ ] **Step 4.1（红）** 在测试脚本新增 `test_install_to_override_dirs_idempotent`（排在第 4 位调用）。
  精确断言：
  1. 准备带空格的临时目录：`dest="$scratch/dest dir"`，`desk="$scratch/desktop dir"`，`mkdir -p "$desk/keep folder"`；`printf 'top-keep' > "$desk/keep.txt"`，`printf 'nested-keep' > "$desk/keep folder/note.txt"`。
  2. 第 1 次安装：`sh Scripts/install-app.sh --dest-dir "$dest" --desktop-dir "$desk" >"$scratch/install1.out" 2>"$scratch/install1.err"`（若退出码非零则打印 `install1.err` 尾部并 `fail`）。stdout 断言恰 2 行：行数 `[ "$(wc -l < "$scratch/install1.out" | tr -d ' ')" -eq 2 ]`；`dest_phys="$(cd "$dest" && pwd -P)"`、`desk_phys="$(cd "$desk" && pwd -P)"`，`sed -n '1p' "$scratch/install1.out"` == `"$dest_phys/LoveLife.app"`，`sed -n '2p'` == `"$desk_phys/爱生活"`。
  3. 安装后 `.app` 断言：`installed="$dest/LoveLife.app"`；`test -d "$installed"`；`test -x "$installed/Contents/MacOS/LoveLifeDesktop"`；`codesign --verify --strict "$installed"`；`plutil -extract CFBundleIconFile raw -o - "$installed/Contents/Info.plist"` == `AppIcon`；`test -s "$installed/Contents/Resources/AppIcon.icns"` 且 `sips -g format` 为 `icns`；`LSEnvironment` 不存在（`if plutil ...; then fail; fi`）。
  4. 桌面经典替身断言：`link="$desk/爱生活"`；`test -f "$link"`；`[ ! -L "$link" ] || fail "default desktop entry must be Finder alias, not symlink"`；`.build/tools/make-finder-alias resolve "$link"` 成功 exit 0 且输出非空一行；`resolved_app="$(sed -n '1p' ...)"`（直接 `resolved_path="$("$repo_root/.build/tools/make-finder-alias" resolve "$link")"`），断言 `(cd "$resolved_path" && pwd -P)` 等于 `(cd "$installed" && pwd -P)`（证明替身解析后精确指向安装目标，而非替身自身或某父目录）。
  5. 第 2 次幂等重跑：同参数再执行一次期望 exit 0；`codesign --verify --strict "$installed"` 再次通过；桌面其他文件原样保留：`[ "$(cat "$desk/keep.txt")" = "top-keep" ]`、`[ "$(cat "$desk/keep folder/note.txt")" = "nested-keep" ]`；目录无残留临时项：`[ "$(LC_ALL=C ls -A "$desk" | LC_ALL=C sort)" = "$(printf 'keep folder\nkeep.txt\n爱生活' | LC_ALL=C sort)" ]`，安装父目录 `ls -A "$dest"` 恰为 `LoveLife.app` 一项。
- [ ] **Step 4.2（确认红）** 运行测试脚本，预期 `test_install_to_override_dirs_idempotent` 因 Cycle 3 骨架输出 `install not implemented` 失败（红明确指向安装逻辑未实现）。
- [ ] **Step 4.3（绿：最小实现）** 在 `Scripts/install-app.sh` 用真实安装流程替换 Task 3 末尾的占位 `exit 1`：
  - 参数校验后，预检 `dest_dir`（若存在且非目录则 `echo "install-app: ..." >&2; exit 1`）；对桌面目标 `desktop_entry="$desktop_dir/爱生活"` 只做本循环需要的分支：若已存在且为普通文件则允许替换（**普通非替身文件的拒绝保护留给 Task 5 加，保证 Task 5 先红**）；若已存在且为目录或符号链接可先拒绝 exit 1（Task 5 测试里再用目录/符号链接负例复核）。
  - 编译内嵌 C 工具（契约速查 B）到 `.build/tools/make-finder-alias`；把 `sh Scripts/build-app.sh` 输出重定向到临时日志（失败打 `install-app: build failed` 与日志尾部到 stderr 后非零退出）。
  - `mkdir -p "$dest_dir"`；`tmp_stage="$(mktemp -d "$dest_dir/.lovelife-stage.XXXXXX")"`；`ditto ".build/LoveLife.app" "$tmp_stage/LoveLife.app"` → 临时副本上 `codesign --force --sign -`（stdout `>/dev/null`）与 `codesign --verify --strict` → 替换旧 `$installed_app`（先 `mv` 进 `$tmp_stage/old-LoveLife.app` 备份，再 `mv` 新目录到位，失败时尝试恢复）→ 最终路径 `codesign --verify --strict "$installed_app"`。
  - 桌面替身：`tmp_desk="$(mktemp -d "$desktop_dir/.lovelife-install.XXXXXX")"` → `make-finder-alias create "$installed_app_phys" "$tmp_desk/爱生活"`（用物理路径目标避免链接文本混乱）→ 自检 `resolve` 成功 → `mv -f "$tmp_desk/爱生活" "$desktop_entry"` → 清理 staging 与桌面临时子目录。
  - 设置脚本内 `trap` 在异常退出时清理非空的 `$tmp_stage` / `$tmp_desk`（用 `if [ -n "${tmp_stage:-}" ] && [ -d "$tmp_stage" ]; then rm -rf "$tmp_stage"; fi` 形式，不带 `|| true`）。
  - 成功末尾用 `printf '%s\n%s\n' "$installed_app_phys" "$desktop_entry_phys"` 输出两行后 exit 0。
- [ ] **Step 4.4（确认绿）** 重跑 `80-desktop-icon-launcher.sh` 预期前 4 个测试函数全绿；`git status --short` 确认只有白名单文件变化，`.build/` 未入库。

## Task 5（Cycle 5）：桌面同名非替身文件/目录/符号链接防误删保护（R18-05，AC18-05）

- [ ] **Step 5.1（红）** 新增 `test_install_collision_protection`（排在第 5 位调用）。
  精确断言（所有负例都期望**非零退出**、stdout 0 字节、stderr 非空，且原对象与安装目录均未被改动）：
  1. **同名普通非替身文件**：`deskA="$scratch/deskA"`，`mkdir -p "$deskA"`，`printf 'USER-DATA' > "$deskA/爱生活"`；`destA="$scratch/destA"`（预先不存在）。执行 `sh Scripts/install-app.sh --dest-dir "$destA" --desktop-dir "$deskA" >"$scratch/c.out" 2>"$scratch/c.err"`（`actual=0; ... || actual=$?`）。断言 `[ "$actual" -ne 0 ]`、`[ ! -s "$scratch/c.out" ]`、`[ -s "$scratch/c.err" ]`、`grep -q '^install-app: ' "$scratch/c.err"`；`[ "$(cat "$deskA/爱生活")" = "USER-DATA" ]`；`[ "$(LC_ALL=C ls -A "$deskA")" = "爱生活" ]`；且 **`[ ! -e "$destA/LoveLife.app" ]`**（证明桌面冲突预检发生在 App 安装/构建之前，失败不留下已安装半成品）。
  2. **同名目录**：`deskB="$scratch/deskB"`，预建 `$deskB/爱生活` 目录并在里面写 `inside.txt` 内容 `DIR-KEEP`；`destB="$scratch/destB"`。运行脚本 → 非零退出、stdout 为空，`inside.txt` 内容仍为 `DIR-KEEP`，`$destB/LoveLife.app` 不存在，`$deskB` 下无新增临时目录（`ls -A` 仅 `爱生活`）。
  3. **同名符号链接**：`deskC="$scratch/deskC"`，`mkdir -p "$deskC"`，`ln -s "$scratch/some-target" "$deskC/爱生活"`；`destC="$scratch/destC"`。运行脚本 → 非零退出，`test -L "$deskC/爱生活"` 仍为真且 `readlink` 仍为 `"$scratch/some-target"`，`$destC/LoveLife.app` 不存在。
  4. **目标父目录为普通文件异常**：把 `$scratch/not-a-dir` 写成普通文件（内容 `plain`），传 `--dest-dir "$scratch/not-a-dir"`、`--desktop-dir "$scratch/desk-ok"`（预建空目录）→ 非零退出、stdout 为空、`$scratch/not-a-dir` 内容仍为 `plain`、`[ -z "$(ls -A "$scratch/desk-ok")" ]` 空桌面未写入、stderr 非空。
- [ ] **Step 5.2（确认红）** 运行测试脚本。因 Task 4 最小实现允许替换普通文件（或用 `mv -f` 覆盖了同名普通文件），用例 1 会失败（退出码为 0 或用户文件被替换）。
  **变异自检要求**：若 Worker 在 Task 4 顺手把普通非替身保护也写全导致本测试首次运行即绿，必须先临时注释掉「非替身普通文件拒绝覆盖」分支、重跑确认 `test_install_collision_protection` 变红，再恢复实现确认变绿，并在 PR 自测说明里记录该变异验证。
- [ ] **Step 5.3（绿：最小实现）** 在 `Scripts/install-app.sh` 最前部（参数校验通过后、`mkdir`/`swift build`/编译 C 工具之前）实现统一桌面冲突预检函数 `check_desktop_slot()`：
  - 若 `[ -L "$desktop_entry" ] || [ -d "$desktop_entry" ]` → `echo "install-app: desktop entry conflict: $desktop_entry" >&2; exit 1`。
  - 若 `[ -e "$desktop_entry" ]`（普通文件）：此处需要 `resolve` 能力判断是否为可解析替身。由于替身工具编译在构建阶段，预检拆成两阶段或**先轻量判断文件特征再编译后确认**：最简且安全的顺序是「先做不依赖工具的目录/符号链接预检（在 build 前）→ 编译替身工具与 `ditto` 构建前（或放在构建前仅先编译替身工具，先不 `swift build`）做普通文件 `resolve` 预检 → 通过后才 `build-app.sh` 与安装」。本计划采用后者顺序，确保任何冲突都在 `build-app.sh` 之前失败：
    1. 参数校验后：拒绝 `dest_dir` 非目录；拒绝 `desktop_entry` 为符号链接或目录（直接 exit 1，无需工具）；`mkdir -p "$dest_dir"` 与编译 `make-finder-alias`（`mktemp` 临时 `.c` 放系统临时目录，失败不影响 `$dest_dir` 中除最终 App 外的内容——注意若刚 `mkdir` 了 `$dest_dir` 但未安装 App，`ls -A "$dest"` 断言在测试 5 中针对的是 `$dest/LoveLife.app` 不存在，符合断言）。
    2. 若 `[ -e "$desktop_entry" ]` 且 `make-finder-alias resolve "$desktop_entry"` 非零退出 → 非替身普通文件，stderr `install-app: refusing to overwrite non-alias file: ...` 并 `exit 1`。
    3. 全部冲突检查通过后，才调用 `sh Scripts/build-app.sh` 与后续安装/替换桌面替身。
- [ ] **Step 5.4（确认绿）** 重跑测试脚本，预期前 5 个测试函数全绿（含前面所有测试回归）。

## Task 6（Cycle 6）：桌面替身经 LaunchServices 启动与隔离库读写（R18-04，AC18-04）

- [ ] **Step 6.1（红）** 新增 `test_desktop_launcher_open_isolated_data_dir`（排在第 6 位调用）。
  精确断言与步骤：
  1. 使用测试 4 已创建的全局 `installed`（`$dest/LoveLife.app`）与 `link`（`$desk/爱生活`）；断言它们存在且 `test -x "$installed/Contents/MacOS/LoveLifeDesktop"`。
  2. 设定 `iso_data="$scratch/open-launch-data"`，启动前 `[ ! -e "$iso_data/LoveLife.sqlite" ]`。
  3. 计算被测 App 二进制物理路径：`bin_dir_phys="$(cd "$installed/Contents/MacOS" && pwd -P)"`，导出给清理函数使用的全局变量 `open_test_app_bin="$bin_dir_phys/LoveLifeDesktop"`（供脚本头部 `cleanup()` 在异常退出时也安全清理本测试实例）。
  4. 执行启动：`open -n --env LOVELIFE_DATA_DIR="$iso_data" "$link" >"$scratch/open.out" 2>"$scratch/open.err"`，若返回码非零则 `fail`。
  5. 轮询等待隔离库创建与 schema 就绪（最多 30 秒，60 次 × 0.5 秒）：
     - 前 40 次等 `$iso_data/LoveLife.sqlite` 文件出现；
     - 再循环等 `sqlite3 "$iso_data/LoveLife.sqlite" 'PRAGMA user_version;'` 输出为 `2` 且 `sqlite3 "$iso_data/LoveLife.sqlite" "SELECT count(*) FROM sqlite_master WHERE type='table' AND name='tasks';"` 输出为 `1`（把每次 `sqlite3` 查询包在 `v="$(sqlite3 ... 2>/dev/null || printf 'err')"` 中，不用 `|| true`）。
     - 超时则 `fail "isolated database was not created/initialized by launched app"`。
  6. 验证 App 进程确实在运行且路径精确为本次安装副本（证明是替身把 App 拉起来了，而不是别的进程碰巧建了库）：`ps -axo pid=,command=` 用 `awk` 按 `cmd == b || index(cmd, b " ") == 1`（其中 `b` 为 `open_test_app_bin` 完整二进制物理路径，允许后面带 LaunchServices 启动参数）能找到至少 1 个 PID（找不到 `fail`）。注意 SwiftUI App 的 `ps command` 首段是二进制完整路径，`awk` 去掉首个 pid 字段后按前缀匹配，路径含空格或带启动参数都能正确命中且不会误匹配其他目录进程。
  7. 跨进程数据一致性（用 `$cli` 与同一 `$iso_data`）：
     `new_json="$(env LOVELIFE_DATA_DIR="$iso_data" "$cli" --json add '双击隔离库验证' --date 2027-01-15)"`
     `tid="$(printf '%s' "$new_json" | plutil -extract id raw -o - -)"`
     `got_title="$(env LOVELIFE_DATA_DIR="$iso_data" "$cli" --json task "$tid" | plutil -extract title raw -o - -)"`
     断言 `got_title` 等于 `双击隔离库验证`。这证明被拉起的桌面 App 打开的 SQLite 库结构完整、WAL 跨进程可读写，与 `lovelife` CLI 一致。
  8. 安全清理本次测试 App：用与头部 `cleanup()` 相同的精确 `cmd == open_test_app_bin` 匹配方式找到 PID 列表并 `kill`（只允许非空列表时执行 `kill`），循环最多 20 次（每次 0.25 秒）等待这些 PID 不再存在（`kill -0` 失败视为已退出），若超时仍有残留则 `fail "test app failed to terminate"`；清空 `open_test_app_bin=""` 让 EXIT trap 跳过重复 kill。再断言 `$iso_data` 下的库文件仍在 `$scratch` 内且 `[ -s "$iso_data/LoveLife.sqlite" ]`。
- [ ] **Step 6.2（确认红与可证伪自检）** 先单独验证该测试的可证伪性：在临时副本（或临时改测试变量）把 `link` 指向一个不存在的路径跑一次确认 `open` 或后续库断言失败，恢复后跑完整脚本；若前面 Task 4 实现已正确导致测试一次通过，按同样变异法把 `open` 路径临时改为不存在的替身路径确认 `fail` 触发后恢复。记录变异红→恢复绿结果。
- [ ] **Step 6.3（绿与边界核对）** 确认测试通过且运行期间没有触碰真实默认日常库：Worker 在测试前后用只读命令 `if [ -f "$HOME/Library/Application Support/LoveLife/LoveLife.sqlite" ]; then stat -f '%m %z' "$HOME/Library/Application Support/LoveLife/LoveLife.sqlite"; fi` 对比 mtime/大小未变化（只读 stat 元数据、不打开数据库、不修改字节），并 `ps` 确认没有遗留 `$scratch` 下的测试进程。把实测结论记录进 PR 验收区。

## Task 7（Cycle 7）：README 文档红绿与全量门禁回归（R18-06，AC18-06）

- [ ] **Step 7.1（红）** 新增 `test_readme_documents_install_and_isolation`（排在第 7 位最后调用）：
  1. `grep -q 'Scripts/install-app.sh' README.md`（README 给出安装脚本用法）。
  2. `grep -q -- '--dest-dir' README.md && grep -q -- '--desktop-dir' README.md`（说明两个覆盖参数，或 README 含参数说明块）。
  3. `grep -q '/Applications/LoveLife.app' README.md`（写明默认安装位置）。
  4. `grep -q 'LOVELIFE_DATA_DIR' README.md`（保留隔离库调试说明）。
  5. `grep -q 'CFBundleIconFile' README.md || grep -q 'AppIcon' README.md`（提到应用图标）。
  6. 防误改 v0.1 原 GUI 补验项：核对 `README.md` 中「桌面人工复核入口」标题仍存在（`grep -q '桌面人工复核入口' README.md`）。
- [ ] **Step 7.2（确认红）** 运行 `80-desktop-icon-launcher.sh`，预期前 6 个绿、最后 `test_readme_documents_install_and_isolation` 因 README 尚未提 `Scripts/install-app.sh` 而失败。
- [ ] **Step 7.3（绿：更新文档）**
  - `README.md`：在「在临时目录试用」之后新增小节（例如 `## 日常安装与桌面双击启动（应用图标）`），写清：
    - 执行 `Scripts/install-app.sh` 会构建 `.app`、嵌入 `AppIcon` 品牌图标（源图 `Assets/Icon/AppIcon-1024.png`）并完成本机 ad-hoc 签名，默认安装到 `/Applications/LoveLife.app` 并在桌面 `~/Desktop/爱生活` 生成指向它的经典 Finder 替身（不是终端脚本，双击不弹终端）。
    - 默认使用日常库 `~/Library/Application Support/LoveLife/LoveLife.sqlite`，与默认环境的 `lovelife` CLI 共用；双击入口不依赖 `LOVELIFE_DATA_DIR`；隔离调试/试用仍按上文「在临时目录试用」设置 `LOVELIFE_DATA_DIR`。
    - 自定义安装位置与桌面目录示例（使用参数形式）：
      `Scripts/install-app.sh --dest-dir "$HOME/Applications" --desktop-dir "$HOME/Desktop"`
      并说明 `/Applications` 对非 admin 用户不可写时无需也不应使用 `sudo`，改用上述 `~/Applications` 命令即可；重复执行幂等，会覆盖已安装的 `LoveLife.app` 与同名替身，但不会删除桌面其他文件；若桌面已有同名普通文件/目录/符号链接会拒绝覆盖并报错退出。
    - 首次双击无「已损坏」说明（本机 ad-hoc 构建无隔离属性）；如想把「爱生活」固定在 Dock，可在启动后右键 Dock 图标选择「在程序坞中保留」，重装后路径固定不丢。Dock/访达图标缓存刷新提示（`lsregister`/`touch`）一句话带过。
    - **保留**「桌面人工复核入口」整节原文与未补验口径不变，只在新小节补充「#18 桌面图标与双击入口的实测截图/验收状态见对应 PR」。
  - `docs/architecture.md`：在「持久化」小节末尾补充一段简短已实现事实（见设计 §9.1 第 7 项措辞要点），不改任何表格与接口签名。
  - `docs/roadmap.md`：在实施与验收状态表下方或后续边界前补充一行/小段说明 #18 交付内容、自动测试位置 `Scripts/check.d/80-desktop-icon-launcher.sh` 与人工截图/默认库验收状态（如实写实际已完成与待人工确认项）；**不改**表格 E、G 的 `GUI 待补验¹` 原文与脚注 ¹ 列表原意。
- [ ] **Step 7.4（确认绿与全量门禁）** 依次在 Worktree 根目录运行并记录结果（必须全部 exit 0）：
  - `swift build`
  - `swift test`（52 项现有测试保持全绿，不新增不改名）
  - `Scripts/build-app.sh`（独立直接运行也绿）
  - `Scripts/check.sh`（全量跑 Core/CLI 测试与 `check.d/10`–`80` 所有子脚本，含新增 `80`；确认末尾输出 `CLI JSON, persistence, integrity and exit codes passed.` 且无 `FAIL(`）
  - 核对 `Package.swift` 零改动：`git diff --exit-code Package.swift`；`Sources/` 零改动：`git diff --exit-code Sources/`。
- [ ] **Step 7.5（README 命令实跑验证）** 用 README 新小节的命令在隔离参数下实跑一遍（不跑默认 `/Applications` 写入以免污染真实环境；若主人在场且授权也可对真实 `/Applications` 执行一次正式安装——见 Task 8 说明）：
  - `iso_root="$(mktemp -d)"`；`sh Scripts/install-app.sh --dest-dir "$iso_root/apps" --desktop-dir "$iso_root/desk"`，预期 exit 0 且两行路径正确。
  - 用 `open -n --env LOVELIFE_DATA_DIR="$iso_root/data" "$iso_root/desk/爱生活"` 启动隔离实例，确认 `$iso_root/data/LoveLife.sqlite` 出现且 `PRAGMA user_version` = 2，然后按 Task 6 精确路径匹配方式关闭该实例并 `rm -rf "$iso_root"`。
- [ ] **Step 7.6（文档回写与提交前检查）**
  - 将 `docs/superpowers/plans/2027-01-01-lovelife-desktop-icon-launcher-plan.md` 已完成的 `- [ ]` 勾选为 `- [x]`（人工待做与 PR 步骤保持未勾选并在步骤旁注明实际状态），记录实测命令结果。
  - 回写设计文档头部状态与实现偏差（若有偏差如实写，不改白名单约定；若确需白名单外文件必须先停下问协调者）。
  - 执行 `git status --short`、`git diff --check`、`git diff --cached --check`，确认没有 `.sqlite`、`.icns`、截图、构建产物或本机临时目录绝对路径误提交，确认改动文件全部在 10 个白名单内。本地 commit（不 push）。

## Task 8：真实桌面人工验收、截图清单与 Draft PR 停止点

### 8.1 真实安装与双击验收（在主人授权的本机桌面执行）

> 安全规则：未经主人明确授权，Worker **不**向真实 `/Applications` 安装、**不**向真实 `~/Desktop` 写入替身、**不**向真实默认日常库写入虚构测试任务。
> - 若协调者/主人授权安装到本机真实环境供主人日常使用：执行 `sh Scripts/install-app.sh`（默认 `/Applications/LoveLife.app` 与 `~/Desktop/爱生活`），执行后用 `ls -ld` 确认目录与替身存在，不碰桌面任何其他文件。
> - 若未获授权写入真实桌面/`/Applications`：在隔离临时目录做界面截图验收，并在 PR「未验证项/待人工补验」中如实写明「真实 `~/Desktop` 默认路径安装待主人执行 `Scripts/install-app.sh` 后双击复核」，绝不伪造。

### 8.2 默认日常库验证（对应 R18-04 / 工单验收第 3 条，设计 §6.2）

在解锁 GUI 会话按以下步骤执行并记录命令输出（脱敏，不记录真实任务标题/备注）：

1. **只读基线（默认库零写入）**：
   `swift build`
   `env -u LOVELIFE_DATA_DIR .build/debug/lovelife --json status`
   记录返回的 `{"schemaVersion":2,"taskCount":N}`（`status` 不含标题与备注）。说明：`env -u` 只作用于这条只读 `status` 命令以确认读到默认库；后续 GUI 测试启动不使用 `env -u` 而使用显式隔离 `--env`。
2. **双击桌面 `爱生活` 启动默认库（零写入核对）**：在桌面双击 `爱生活` 替身 → 确认无终端窗口弹出、Dock 显示定制品牌图标、出现「爱生活」主窗口；用 `env -u LOVELIFE_DATA_DIR .build/debug/lovelife --json status` 再读一次确认 CLI 可同时读默认库且计数与窗口一致。关闭测试 App（⌘Q）。
3. **写入/重开链路（隔离临时库，防删不掉残留）**：
   `SHOT_DIR="$(mktemp -d)"`（存仓库外，不入库）
   `open -n --env LOVELIFE_DATA_DIR="$SHOT_DIR/data" "$HOME/Desktop/爱生活"`（若未装到真实桌面，则用安装到 `$SHOT_DIR` 下的测试桌面替身路径）
   在打开的窗口收集箱输入一条虚构任务（如「纸船验收样例」）按回车保存 → 执行 `LOVELIFE_DATA_DIR="$SHOT_DIR/data" .build/debug/lovelife --json list` 确认读到同一 ID/标题 → ⌘Q 退出桌面 → 再次用相同 `--env` 打开确认任务仍在 → 关闭 App。
4. **若主人要求严格在默认库写入验收第 3 条**：请主人本人亲手在桌面双击打开的窗口里新增一条**自己真实需要的日常任务**，再用 `lovelife --json list` 查到该任务 ID 并退出重开核对仍在。Core/CLI 无删除任务接口，Worker 未经主人明确同意绝不代写虚构任务进默认库。PR 中如实记录采用了上述哪种方式及证据。

### 8.3 截图清单（全部存仓库外 `$SHOT_DIR`，附 PR 或交 Siri 附到验收，绝不入库）

前置：必须在**屏幕未锁定、当前终端/宿主已授予屏幕录制权限**的会话执行（本阶段第 1 阶段曾遇到 `screencapture` 全黑，不可把黑图当证据）。若用非交互 `screencapture -x "$SHOT_DIR/..."` 或交互窗口选择 `screencapture -W "$SHOT_DIR/..."`，拍完后 Worker 必须用 ReadMediaFile 逐张肉眼确认非全黑、构图清晰、无主人真实私人文件名/任务标题入镜。所有界面截图中的任务数据只用虚构示例（隔离库 `$SHOT_DIR/data`），PR 不附主人真实任务标题。

需拍 5 张（文件名固定，便于 PR 引用）：

- [ ] `01-desktop-icon.png`：桌面 `爱生活` 替身图标特写（含品牌图标、替身角标与「爱生活」标签；裁剪或窗口布局避免拍到主人其他私人桌面文件名称）。
- [ ] `02-finder-app-icon.png`：访达中安装目录（`/Applications` 或 `--dest-dir` 目录）的 `LoveLife.app` 图标特写，显示品牌图标而非默认空白图标。
- [ ] `03-dock-icon.png`：应用运行状态下 Dock 图标特写（显示品牌图标，悬停或标签显示「爱生活」）。
- [ ] `04-doubleclick-window.png`：经桌面 `爱生活` 入口启动后的「爱生活」主窗口截图（窗口内容为隔离库的**虚构示例数据**），证明双击能打开正常界面且无终端窗口伴随。
- [ ] `05-window-after-relaunch.png`（可选加分）或替换为 `05-status-check.png`：终端执行默认库只读 `status` 的输出文本截图（只含 `schemaVersion` 与 `taskCount`，不含任务明细），或隔离库退出重开后虚构任务仍在的窗口截图。

截图检查完成后保留在 `$SHOT_DIR`，PR 正文「界面实际效果」写明截图存放路径列表并说明已附/交协调者附到 PR（若 Worker 环境无 `gh` 上传图片权限，按协调者指示把绝对路径列表放进 `worker_done` 或 PR 说明交 Siri 附上，图片本身绝不 `git add`）。

### 8.4 停止点：提交 Draft PR 后立即停止（不合并、不关单）

- [ ] 再次运行 `swift build && swift test && Scripts/check.sh` 确认全绿，运行 `Scripts/build-app.sh` 确认通过；确认 `git status --short` 干净、`git diff --check` 与 `git diff --cached --check` 无输出。
- [ ] 推送当前任务分支到 origin 并创建 **Draft PR**（仅本 Task 8 允许 push 与建 Draft PR；前面阶段与本阶段实现过程中不提前 push）：
  - 标题固定：`LL #18｜桌面一键启动图标与应用图标设计`
  - 正文使用 `.github/pull_request_template.md` 模板，**单独一行**写 `Closes #18`，其余部分填写：
    - `## 变更`：列出 10 个白名单文件对应的改动、选定的图标概念编号与名称（A 青芽向上 / B 舒展日页 / C 晨光跃升）及三方案挑选记录链接（Issue #18 评论）、安装位置与经典 Finder 替身选择理由（简述 AppleScript 挂起/bookmark 误开文本编辑器/符号链接差异实测结论）。
    - `## 验收与测试`：逐项对照 Issue #18 验收清单与 `AC18-01`–`AC18-06`，粘贴 `swift build`、`swift test`、`Scripts/build-app.sh`、`Scripts/check.sh`（含 `80-desktop-icon-launcher.sh` 7 个测试函数全绿）与 README 命令实跑结果、默认库保护方式与未验证项。
    - `## 界面实际效果`：附真实桌面图标、访达图标、Dock 图标与启动窗口截图（脱敏、虚构数据），写明 `$SHOT_DIR` 路径及已附状态；示意图不冒充实测图。
    - `## 风险`：写明 ad-hoc 本机签名无分发公证、Carbon `FSNewAlias*` API 为系统已标记 deprecated 但当前 macOS 仍导出（已有自动测试钉死）、Core 无删除任务接口故默认库写入采用主人真实任务或隔离库替代验证、非 admin 默认 `/Applications` 不可写时需用 `--dest-dir "$HOME/Applications"`。
- [ ] 建 PR 后核对 PR URL 与编号存在，确认分支最新提交与本地通过门禁的提交哈希一致。
- [ ] 将工单标签状态变化（`In Review` 等）与后续集中代码审阅交由协调者 Siri 处理；Worker 发送 `worker_done` 汇报 PR 链接、提交哈希、实测证据摘要、截图路径列表与剩余人工确认项后**立即停止**——不合并、不关单、不清理 Worktree，保留会话等待审阅返修（如有返修在同一分支/Worktree/PR 上继续）。
