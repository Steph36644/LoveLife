# LoveLife 应用图标与桌面一键启动 TDD 实施计划（LL #18）

> **执行方式与最新范围（2027-01-01 按主人事项 #34 决定调整）**：安装脚本、替身工具、回滚与测试安全契约按定稿继续严格执行；图标美术按主人在事项 #34 的决定改由主人在 Figma 自行绘制（原话：「我在 figma 画完发给你吧，你先别动了，设计就别管了，你把其他部分做完先」），**取消程序绘制脚本 `Scripts/render-app-icon.swift`**，统一改由单一资产输入槽 `Assets/Icon/AppIcon-1024.png` 驱动。本阶段实现非美术部分（`.icns` 打包与 `build-app.sh` 集成、`install-app.sh`、TDD 测试与文档），并在收尾阶段已将主源图替换为**主人在 Figma 绘制的正式图标**（960×960 原稿重采样至 1024×1024 的 RGBA PNG），重新打包、测试与截图。
>
> 历史记录说明：本计划早期版本曾包含程序内概念绘制与像素比例指标，现已按主人在事项 #34 的决定全部移除，统一改为纯资产输入槽（见上方执行方式与设计 §10 调整记录）；安装、C 替身工具、回滚与测试安全架构维持审阅定稿规则不变。
>
> 关联工单：Issue #18（`LL #18｜桌面一键启动图标与应用图标设计`）。
>
> **Spec**：
> - 详细设计：`docs/superpowers/specs/2027-01-01-lovelife-desktop-icon-launcher-design.md`（下称「设计」，§编号均指该文件；需求 `R18-01`–`R18-06`、验收 `AC18-01`–`AC18-06`）
> - 仓库契约：根 `AGENTS.md`、`Sources/LoveLifeDesktop/AGENTS.md`、`docs/architecture.md`、`README.md`

**Goal:** 在不改 `Package.swift`、不改任何 `Sources/**/*.swift`、不改 `Scripts/check.sh` 的前提下，为 LoveLife 桌面 App 生成并打包多尺寸原创品牌图标（`.icns` + `CFBundleIconFile`），提供可幂等执行、无 `sudo`、无 AppleScript 权限弹窗的 `Scripts/install-app.sh`（默认装到 `/Applications/LoveLife.app` 并在桌面生成经典 Finder 替身 `爱生活`），使入口启动使用默认日常库 `~/Library/Application Support/LoveLife/LoveLife.sqlite` 的正式桌面 App，并更新 README 与相关文档。已实测的启动证据为 `open`（LaunchServices）拉起目标 App；Finder 物理鼠标双击列入解锁会话人工验收，不提前冒充已实测。

**Architecture:** 保持 `LoveLifeDesktop`（SwiftUI）与 `lovelife`（CLI）各自链接 `LoveLifeCore.PlannerService` 的现有架构不变。图标资产来自单一入库文件 `Assets/Icon/AppIcon-1024.png`（主人 Figma 正式图标，960×960 原稿重采样至 1024×1024，后续更新同名覆盖即可），不在程序内绘制概念；`build-app.sh` 清理旧包后用系统 `sips` + `iconutil` 产出 `AppIcon.icns` 放进 `Contents/Resources/` 并写 `CFBundleIconFile` 后才做 ad-hoc `codesign`。安装脚本用 `ditto` 同卷 staging 后移动替换并带失败回滚与重签验证；桌面入口用内嵌 C 源码（CoreServices 经典 `alis` 替身文件 API）生成真 Finder 替身，不经 AppleScript，不注入环境变量。

**Tech Stack:** macOS 14+ 兼容、`sips`、`iconutil`、POSIX shell（`#!/bin/sh`、`set -eu`、不用非 POSIX `local`）、`plutil`、`codesign`、`ditto`、`xcrun clang`（CoreServices + Foundation 框架，带 `-Wno-deprecated-declarations`）、`open`（隔离启动强制 `-n --env`）、`ps`/`awk`、`sqlite3`、`tr`。零第三方依赖。

**前置条件（Task 0 开工确认）**
- [x] 确认非美术范围调整已写入两份文档并单独本地提交（取消绘制脚本、白名单 9 文件、占位图输入槽）；文档中原先主人选定图标概念的前置条件已被事项 #34 取代（最终美术由主人 Figma 后补）。
- [x] 核对当前分支与基线：`git status --short --branch` 干净，`git rev-parse --show-toplevel` 为 #18 专属 Worktree，分支为 `Steph36644/ll-18-icon-launcher` 或协调者指定的原任务分支。
- [x] 确认 Xcode 或 Command Line Tools 可用（`xcode-select -p`、`clang --version` 可运行），屏幕录制/辅助功能仅在需要人工截图的阶段使用。

## Global Constraints（所有 Task 与 Step 隐式遵守）

1. **文件白名单硬约束**（与 Issue #18 回填一致，供 Siri 核对 PR diff）——只允许触碰以下 9 个文件（取消 `Scripts/render-app-icon.swift`，详见设计 §10）：
   - 修改：`Scripts/build-app.sh`、`README.md`、`docs/architecture.md`、`docs/roadmap.md`
   - 修改（回写执行状态/勾选）：`docs/superpowers/specs/2027-01-01-lovelife-desktop-icon-launcher-design.md`、`docs/superpowers/plans/2027-01-01-lovelife-desktop-icon-launcher-plan.md`
   - 新增：`Scripts/install-app.sh`（`chmod +x`，Git `100755`）、`Assets/Icon/AppIcon-1024.png`（主人 Figma 正式图标资产）、`Scripts/check.d/80-desktop-icon-launcher.sh`（`chmod +x`，Git `100755`；测试与 `check.sh` 统一用 `sh` 调用）
   - **严禁改动**：`Package.swift`、任何 `Sources/**/*.swift`、任何 `Tests/**`、`Scripts/check.sh`、`.gitignore`、其他 `Scripts/check.d/*.sh`、三份 `2026-12-27` v0.1 源文档；**严禁勾选或改动** `README.md` / `docs/roadmap.md` 中 v0.1 已有的 2 个 GUI 补验条目原有状态。
2. **安装脚本参数与路径契约一致**（与设计 §5.2 完全一致）：
   - `Scripts/install-app.sh`：`#!/bin/sh`、`set -eu`，只接受 `--dest-dir <目录>`（默认 `/Applications`）、`--desktop-dir <目录>`（默认 `$HOME/Desktop`）、`--help` / `-h`；不支持 `--flag=value`、不支持未知 flag 或裸位置参数。
   - 安装目标 `<dest-dir>/LoveLife.app`；桌面经典 Finder 替身 `<desktop-dir>/爱生活`（固定名 `爱生活`）。`dest_dir` 与 `desktop_dir` 不存在时都自动 `mkdir -p` 创建（`desktop_dir` 在 `mktemp` 桌面临时子目录前创建）。
   - 路径校验（在任何编译/构建/目录创建之前）：非空、不为 `/`、以 `/` 开头、不含 LF/CR/TAB（用 `LC_ALL=C` + `tr` 字节长度比较实现，见 Step 3.3；不回显原始非法参数）。
   - 退出码与输出（两边统一，测试严格按此断言）：
     - `--help`/`-h`：exit `0`，stdout 含 `--dest-dir` 与 `--desktop-dir`。
     - 参数/路径校验失败：exit `2`、stdout 0 字节、stderr **恰 1 行**且以 `install-app: ` 开头。
     - 运行期失败（含冲突、不可写、`mktemp`/`xcrun`/`clang`/`build-app.sh`/`ditto`/`codesign`/`create`/`resolve` 失败）：**统一 exit `1`**、stdout 0 字节、stderr **非空且首行以 `install-app: ` 开头**（所有子命令 stderr 先捕获到临时日志文件，失败时先打印 `install-app: <固定说明>` 再追加底层日志尾部，避免 `set -e` 裸退或底层 stderr 抢在第一行）。
     - 成功：exit `0`，stdout 恰 2 行规范化物理路径（第 1 行 `$(cd "$dest_dir" && pwd -P)/LoveLife.app`，第 2 行 `$(cd "$desktop_dir" && pwd -P)/爱生活`），成功 stderr 不断言。
3. **签名顺序**：`.app` 内可执行文件、`Info.plist`、`Resources/AppIcon.icns` 全部就位后，才执行 `codesign --force --sign -` 与 `codesign --verify --strict`。`CFBundleIconFile` = `AppIcon`，资源文件名 `AppIcon.icns`。
4. **既有门禁与 `Info.plist` 契约**：`Info.plist` 中 `<key>CFBundleShortVersionString</key><string>0.1.0</string>` 保持同行（保证 `70-release-consistency.sh` 的 `grep -A1` 通过）；保留设计 §1.4 的 **9 个既有键**原值（测试 2 与测试 4 全部断言），新增 `CFBundleIconFile`，**禁止 `LSEnvironment` 键**。
5. **测试纪律与 `|| true` 边界（check.d 子脚本约定）**：
   - `Scripts/check.d/80-desktop-icon-launcher.sh` 以 `#!/bin/sh`、`set -eu` 开头，`cli="$1"`；在 `cd` 前把 `cli` 转为绝对路径（`case "$cli" in /*) ;; *) cli="$(pwd)/$cli" ;; esac`），保存 `repo_root` 后 `cd "$repo_root"`，检查 `[ -x "$cli" ]`（不满足则 `fail`），再 `scratch="$(mktemp -d)"` 与 `trap` EXIT 清理。
   - **业务断言与正常执行步骤禁用 `|| true` 或 `|| :`**；捕获预期失败退出码只用 `actual=0; <cmd> || actual=$?`（或 `if <cmd>; then fail ...; fi`）。**唯一允许 `|| true` 的位置是 EXIT trap 内的进程信号与清理容错**（处理 `kill -0` 与 `kill` 之间进程已退出的 ESRCH 竞态及临时清理，代码注释标明用途，trap 内绝不调用 `fail` 或 `exit`）。轮询 `sqlite3` 取值可用 `|| printf 'err'` 输出哨兵字符串供后续比较判断。
   - **绝不省略 `--dest-dir` 与 `--desktop-dir` 去实跑默认路径安装**；绝不写真实默认日常库、真实 `~/Desktop`、真实 `/Applications`。未获主人单独确认前，测试与 PR 阶段也不执行真实安装到 `/Applications` 或真实桌面。`Scripts/build-app.sh` 只写仓库内 `.build/`。
   - 测试 3 所有 `sh Scripts/install-app.sh` 调用一律加 `HOME="$scratch/fake-home"` 环境前缀并放在 `$scratch` 工作目录下执行，且先给 `--dest-dir`/`--desktop-dir` 安全沙箱值、畸形 token 放在其后。
   - 任何用 `open` 隔离库启动 App 的地方一律写 **`open -n --env LOVELIFE_DATA_DIR=<隔离目录> <替身路径>`**（`-n` 防止复用默认库实例导致 `--env` 被忽略，设计 §2.4 已实测风险）。测试脚本内**所有调用 `install-app.sh` 都显式传 `--dest-dir` 和 `--desktop-dir`**（包括测试 3 的负例、测试 5 的异常父目录用例，保证即使脚本参数预检有 bug 也绝不落向默认目录）。
   - 测试间**不依赖非 POSIX `local`**（变量加测试编号前缀或直接顺序使用并显式赋值）；测试 5、6 自给自足，不假定其他测试留下的全局变量或预先编译好的工具。替身解析验证用 `resolve`（不依赖 Spotlight `mdls` 索引延迟）。
6. **进程清理规则**：只针对 `ps -axo pid=,comm=` 中 `comm` 精确等于本测试沙箱安装副本二进制物理路径（统一 `/var` 与 `/private/var` 前缀后比较）的进程 PID：先 `TERM` → 有界等待最多 8 秒 → 仍存活发 `kill -KILL` → 再等待最多 5 秒 → **确认进程已退出后**才 `rm -rf "$scratch"`。严禁 `pkill`/`killall`，不用 `lsof` 查库文件找常驻进程（`PlannerService` 短连接）。测试启动桌面 App 会短暂激活窗口并可能抢焦点，属预期行为。
7. **图标资产输入约束（当前为 Figma 正式图标，设计 §3、§10）**：
   - 唯一图标输入为 `Assets/Icon/AppIcon-1024.png`（1024×1024、带 alpha 的普通 PNG）。交付版本该文件为**主人在 Figma 绘制的正式图标**（960×960 原稿重采样至 1024×1024，SHA-256 `a6f88cc9b3c216b95c4a98c8a86f4bf70f306bad7942b846d7b43b41ddbe52fd`），不创建绘制脚本 `Scripts/render-app-icon.swift`。
   - `test_master_icon_source` 只断言源 PNG 尺寸/alpha/普通文件及 iconset 10 尺寸、`.icns` 格式与往返（不测概念专属像素比例、不测 `--concept`/`--stats`/`--verify`），使资产替换无需改测试。
   - README、PR 与路线图如实注明当前主源图为**主人在 Figma 绘制的正式图标（960×960 原稿重采样至 1024×1024）**，后续更新同名覆盖即可。

8. **Git 与汇报纪律**：截图、临时 SQLite、构建中间物均放系统临时目录或 `.build/`，绝不提交进 Git；仓库文档正文不写本机临时或用户目录绝对路径。Draft PR 标题 `LL #18｜桌面一键启动图标与应用图标设计`，正文单独一行 `Closes #18`。Worker 完成 Draft PR 后立即停止：不合并、不关单、不清理 Worktree。

## 契约速查（实现与测试共同对照）

### A. 图标资产输入槽契约（设计 §3、§4.1、§4.2）

- 唯一输入文件：`Assets/Icon/AppIcon-1024.png`（1024×1024、`sips` 检测 `hasAlpha: yes`、普通文件），为主人 Figma 绘制的正式图标（960×960 原稿重采样至 1024×1024），后续更新同名覆盖即可。
- 不创建任何绘制脚本，不执行 `swiftc` 绘制工具编译；`build-app.sh` 直接从该 PNG 用 `sips` 生成 10 个标准尺寸 PNG 到 `.build/icon-build/AppIcon.iconset/`，再用 `iconutil -c icns` 生成 `AppIcon.icns`（10 个文件名与像素尺寸严格按设计 §4.2 表）。
- `Scripts/install-app.sh` 内嵌 C 替身工具编译仍需 `clang`（用契约速查 B 的 `run_or_fail` 与 `mktemp` 包装）。

### B. `Scripts/install-app.sh` 内嵌 C 工具契约（设计 §5.4）

- 编译：脚本 heredoc 写 C 源到 `$work_tmp/make-finder-alias.c`（`work_tmp` 为 `mktemp -d` 创建的系统临时目录），输出编译到 `.build/tools/.make-finder-alias.tmp.$$` 再 `mv` 到 `.build/tools/make-finder-alias`（每次运行重编译再替换，约 0.2–0.5 秒）。编译由助手 `compile_alias_tool()` 执行（`xcrun` 存在时调 `xcrun clang "$@"`，否则调 `clang "$@"`），经 `run_or_fail "compile finder alias tool"` 包装；参数固定 `-O2 -Wno-deprecated-declarations -framework CoreServices -framework Foundation`。实测注意：直接调用 `xcrun --find clang` 返回的工具链内部二进制不带 SDK sysroot 会找不到 `CoreServices.h`，改用 `xcrun clang` 包装后通过；失败经 `run_or_fail` 保证 stderr 首行 `install-app: `、exit `1`。
- 子命令（C 退出码固定）：
  - `create <targetAppPath> <newAliasPath>`：按设计 §5.4 步骤实现。关键硬规则：
    - 资源句柄变量写 **`ResFileRefNum refNum = 0;`**（32 位 `int`，**严禁 `SInt16`**，防栈溢出 Bus error）；
    - `FSOpenResourceFile` 传 `rStr.length, rStr.unicode`（`FSGetResourceForkName` 资源叉名）与 `fsRdWrPerm` 并检查返回 `OSStatus == noErr`；**禁止 NULL 叉名**（否则写进数据叉）；
    - 另设 `Boolean resFileOpen = false;`：`FSOpenResourceFile` 成功后置 `true`；`UseResFile(refNum)` 后检查 `ResError() == noErr`；`AddResource((Handle)aliasH, 'alis', 0, NULL)` 后**立即检查 `ResError() == noErr`**（这两个函数返回 `void`）；成功路径在 `ResError` 检查通过后才 `CloseResFile(refNum)` 并把 `resFileOpen = false`（关闭后不再对句柄查 `ResError`）；**失败清理路径若 `resFileOpen` 仍为真，先读取记录 `ResError()` 判断并调用 `CloseResFile(refNum)`（置 `resFileOpen=false`），再做 `DisposeHandle`/释放引用并清理残缺目标文件**，确保不重复关叉、不漏关叉；
    - `FinderInfo` 用 `FSGetCatalogInfo` + `FInfo`（`fdType='alis'`、`fdCreator='MACS'`、`fdFlags=0x8000`）`memcpy` 进 `info.finderInfo` 后 `FSSetCatalogInfo`；
    - 所有权与释放：`AddResource` 成功（`ResError()==noErr`）后句柄归资源文件，置 `aliasH = NULL`；失败路径在统一清理处对非空 `aliasH` `DisposeHandle((Handle)aliasH)`、`CFRelease` `CFString`、释放 `malloc` 缓冲区，并尽力删除本次 `create` 新建的不完整目标文件；
    - 成功 **stdout 为空**、exit `0`；失败 stderr 写 `make-finder-alias: ...` 并 exit `1`。
  - `resolve <aliasPath>`：`FSPathMakeRef` + `FSResolveAliasFile(&ref, false, &isDir, &wasAliased)`——**`bMount` 传假值（`false` 或 `(Boolean)0`）禁止触发挂载**；`st == noErr && wasAliased` 时 `FSRefMakePath` 输出一行路径到 stdout 并 exit `0`；否则 stderr 一行并**固定 exit `1`**（退出码固定为 `1`，不取其他值）。
  - `is-alias <path>`：只检查文件 `FInfo`（`FSGetCatalogInfo` 读取 `finderInfo` 后 `memcpy` 到 `FInfo`），`fi.fdType == 'alis' && (fi.fdFlags & 0x8000) != 0` 时 **stdout 空、exit `0`**；否则 **stdout 空、exit `1`**（stderr 可空或一行）。不调用 `FSResolveAliasFile`，不解析目标存在性，**悬空旧替身仍返回 exit 0**。
- 脚本内错误包装统一助手（写进 `install-app.sh`）：
  ```sh
  run_or_fail() {
      # 用法固定为 run_or_fail "<非空label>" <cmd...>：所有调用点必须带 label，禁止省略 label 直接跟命令
      rof_label="$1"
      shift
      if ! "$@" >"$work_tmp/step.out" 2>"$work_tmp/step.err"; then
          printf 'install-app: %s failed\n' "$rof_label" >&2
          cat "$work_tmp/step.err" >&2
          exit 1
      fi
  }
  ```
  `resolve` 自检单独捕获 stdout 到变量：`if ! resolved_path="$(.build/tools/make-finder-alias resolve "$tmp_new_alias" 2>"$work_tmp/resolve.err")"; then printf 'install-app: alias resolve check failed\n' >&2; cat "$work_tmp/resolve.err" >&2; exit 1; fi`（`resolve` stdout 只进变量，不漏进脚本 stdout）。
- **`mktemp` 与极早期命令包装（R4：`$work_tmp` 尚未创建时不往 `$work_tmp` 写日志）**：首次创建 `work_tmp` 以及创建 `$tmp_stage`/`$tmp_desk` 等目录时，用命令替换把子命令 stderr 合并进捕获变量（`2>&1`），失败时 `install-app:` 行先输出、再输出捕获的底层信息并 exit 1，绝不往尚未存在的目录里重定向日志；成功后再把输出赋给正式目录变量（失败分支正式变量保持空串，防 trap 误删）：
  ```sh
  if ! mk_out="$(mktemp -d 2>&1)"; then
      printf 'install-app: create work tmp directory failed\n' >&2
      printf '%s\n' "$mk_out" >&2
      exit 1
  fi
  work_tmp="$mk_out"
  ```
  `tmp_stage`、`backup_dir`、`tmp_desk` 同理用独立输出变量捕获后赋值。`compile_alias_tool` 编译在 `work_tmp` 建好后由 `run_or_fail` 包装执行。所有 staging/替换/清理阶段的 `mkdir`、`mv`、`codesign`、`ditto`、`rm` 与 `mktemp` 全部用带 label 的 `run_or_fail "<label>" ...` 或上述 `if !` 完整形式包装，无一裸退。

### C. `Scripts/check.d/80-desktop-icon-launcher.sh` 测试基础设施与函数清单

脚本头部、断言与清理骨架（可直接照此写，下面所有测试函数都使用此处的助手）：

```sh
#!/bin/sh
set -eu
cli="$1"
case "$cli" in
    /*) ;;
    *) cli="$(pwd)/$cli" ;;
esac
repo_root="$(CDPATH= cd "$(dirname "$0")/../.." && pwd -P)"
cd "$repo_root"

CURRENT_CASE="setup"
open_test_app_bin=""

fail() {
    echo "FAIL(${CURRENT_CASE}): $*" >&2
    exit 1
}
```

随后先 `[ -x "$cli" ] || fail "lovelife CLI not executable (run swift build first): $cli"`，再 `scratch="$(mktemp -d)"` 并定义 `app_pids_for_bin`、`terminate_test_app`（正常收尾用，可 `fail`）、`force_cleanup`（trap 专用）与 `trap force_cleanup EXIT`，以及 `expect_arg_error`：

```sh
app_pids_for_bin() {
    # 用法: app_pids_for_bin <二进制物理路径>；按 ps 的 comm（无参数路径）精确匹配，兼容 /var 与 /private/var 前缀
    apb_bin="$1"
    ps -axo pid=,comm= | awk -v b="$apb_bin" '
        BEGIN { if (b ~ /^\/private\/var\//) sub(/^\/private\/var\//, "/var/", b) }
        {
            line = $0
            sub(/^[[:space:]]+/, "", line)
            pid = line
            sub(/[^0-9].*$/, "", pid)
            sub(/^[^[:space:]]+[[:space:]]+/, "", line)
            if (line ~ /^\/private\/var\//) sub(/^\/private\/var\//, "/var/", line)
            if (line == b && pid != "") print pid
        }'
}

alive_pids_from_list() {
    # 用法: alive_pids_from_list <pid 空格列表>；仅输出当前仍存在的 PID（不在循环内用 local）
    for ap_l_pid in $1; do
        if kill -0 "$ap_l_pid" 2>/dev/null; then printf '%s\n' "$ap_l_pid"; fi
    done
}

terminate_test_app() {
    # 正常测试收尾：TERM 最多 8s -> KILL 最多再等 5s -> 确认退出，残留则 fail；调用前须已设置 open_test_app_bin
    [ -n "${open_test_app_bin:-}" ] || return 0
    st_pids="$(app_pids_for_bin "$open_test_app_bin")"
    for p in $st_pids; do
        if ! kill "$p" 2>/dev/null; then
            if kill -0 "$p" 2>/dev/null; then fail "failed to send TERM to test app pid $p"; fi
        fi
    done
    i=0
    while [ "$i" -lt 16 ]; do
        st_left="$(alive_pids_from_list "$st_pids" | tr '\n' ' ')"
        [ -z "$st_left" ] && break
        sleep 0.5
        i=$((i + 1))
    done
    st_left="$(alive_pids_from_list "$st_pids" | tr '\n' ' ')"
    for p in $st_left; do
        if ! kill -KILL "$p" 2>/dev/null; then
            if kill -0 "$p" 2>/dev/null; then fail "failed to send KILL to test app pid $p"; fi
        fi
    done
    j=0
    while [ "$j" -lt 20 ]; do
        st_left="$(alive_pids_from_list "$st_pids" | tr '\n' ' ')"
        [ -z "$st_left" ] && break
        sleep 0.25
        j=$((j + 1))
    done
    st_left="$(alive_pids_from_list "$st_pids" | tr '\n' ' ')"
    [ -z "$st_left" ] || fail "test app processes still running after TERM+KILL: $st_left"
    open_test_app_bin=""
}

force_cleanup() {
    trap - EXIT
    fc_check=""
    case "${open_test_app_bin:-}" in
        "$scratch"/*)
            fc_pids="$(app_pids_for_bin "$open_test_app_bin")"
            for p in $fc_pids; do
                try_quiet kill "$p"
            done
            sleep 1
            fc_left="$(app_pids_for_bin "$open_test_app_bin")"
            for p in $fc_left; do
                try_quiet kill -KILL "$p"
            done
            fc_n=0
            while [ "$fc_n" -lt 20 ]; do
                fc_check="$(app_pids_for_bin "$open_test_app_bin")"
                [ -z "$fc_check" ] && break
                sleep 0.25
                fc_n=$((fc_n + 1))
            done
            fc_check="$(app_pids_for_bin "$open_test_app_bin")"
            ;;
    esac
    if [ -z "$fc_check" ] && [ -n "${scratch:-}" ] && [ -d "$scratch" ]; then
        try_quiet rm -rf "$scratch"
    fi
}
trap force_cleanup EXIT

expect_arg_error() {
    # 用法: expect_arg_error <label> <args...>
    label="$1"; shift
    actual=0
    ( cd "$scratch" && HOME="$scratch/fake-home" sh "$repo_root/Scripts/install-app.sh" "$@" ) >"$scratch/arg.out" 2>"$scratch/arg.err" || actual=$?
    [ "$actual" -eq 2 ] || fail "$label: expected exit 2, got $actual"
    [ ! -s "$scratch/arg.out" ] || fail "$label: stdout must be empty"
    [ -s "$scratch/arg.err" ] || fail "$label: stderr must be non-empty"
    [ "$(wc -l < "$scratch/arg.err" | tr -d ' ')" -eq 1 ] || fail "$label: stderr must be one line"
    grep -q '^install-app: ' "$scratch/arg.err" || fail "$label: stderr must start with 'install-app: '"
}
```

> 实现落地补充（已按此实现并通过门禁）：脚本 `scratch` 在 `mktemp -d` 后立即用 `cd "$scratch" && pwd -P` 规范化为物理路径，与二进制 `pwd -P` 路径一致（防止 `/var` 与 `/private/var` 前缀差异使沙箱守卫误判）；`terminate_test_app` 遇到非沙箱路径直接 `fail` 而非清空跳过，测试 6 后置断言使用独立保存的 `t6_bin` 变量。`force_cleanup` 与正常清理统一用 `try_quiet()`（`if "$@" >/dev/null 2>&1; then :; fi`）执行，因此整个 `Scripts/check.d/` 满足零 `|| true` 字面量门禁。
>
> `expect_arg_error` 自带 `HOME="$scratch/fake-home"` 环境前缀并把子 shell 工作目录切到 `$scratch` 后调用安装脚本；测试 3 所有 `--help`/`-h` 调用同样加 `HOME="$scratch/fake-home"` 前缀。
>
> `try_quiet` 约定：`try_quiet()`（`if "$@" >/dev/null 2>&1; then :; fi`）仅用于 EXIT trap 内的清理信号/删目录容错与清理动作，业务断言与正常步骤零放水、完全不用 `try_quiet` 或 `|| true`；整个 `Scripts/check.d/` 目录保持零 `|| true` 字面量。`force_cleanup` 内也不调用 `fail`/`exit`，且只有确认进程列表为空后才删 `$scratch`。正常路径由 `terminate_test_app`（不用 `try_quiet` 包断言）确认全部退出后才结束。

调用顺序（函数名精确如下，禁止改名；每个调用前设 `CURRENT_CASE` 为对应函数名）：

1. `test_master_icon_source`
2. `test_build_app_icon_bundle_and_signature`
3. `test_install_help_and_invalid_args`
4. `test_install_to_override_dirs_idempotent`
5. `test_install_collision_protection`
6. `test_desktop_launcher_open_isolated_data_dir`
7. `test_readme_documents_install_and_isolation`

> 测试独立性规则：测试 3 与测试 5 **从不直接调用** `make-finder-alias` 二进制，只通过 `sh Scripts/install-app.sh` 间接使用安装脚本内部逻辑（测试 5 末尾「悬空替身被替换后」的 `resolve` 断言，所用工具是测试 5 **自己**先调用 `install-app.sh` 安装时编译到 `.build/tools/` 的，也不依赖测试 4 是否已执行）。测试 6 在函数内自行拼自己的沙箱 `dest`/`desk` 并自己调用一次 `install-app.sh` 安装，不读取测试 4 的全局变量。任何单独运行或调整顺序都不破坏测试。

## Review Focus（最容易漏测而线上踩坑的点 → 对应钉死测试）

1. **先签名后加图标或旧包残留导致签名校验失败**：钉死 `test_build_app_icon_bundle_and_signature`（含 10 尺寸反解与 `codesign --verify --strict`）与 `build-app.sh` 先 `rm -rf` 固定 `.build/LoveLife.app` 再组装。
2. **误用 `bookmarkData`（被文本编辑器打开）或符号链接（物理双击可能打开目录）代替替身**：钉死测试 4（`test ! -L`、`resolve` 物理路径精确等于安装目标）与测试 6（`open -n --env` 拉起替身目标并在隔离库建表）。
3. **内嵌 C 类型写 `SInt16` 栈溢出、`alis` 写进数据叉、`fdFlags` 字节序反、`ResError` 漏查**：按契约速查 B 钉死 `ResFileRefNum`/`ResError`/`FInfo`/`rStr` 写法，由测试 4/5 的替身安装与 `resolve` 断言覆盖。
4. **测试或人工隔离库 `open` 漏 `-n` 复用默认库实例导致虚构数据写进日常库**：自动测试与 README/人工步骤统一 `open -n --env LOVELIFE_DATA_DIR=...`；测试 6 断言 `$iso_data` 库从无到有；人工流程要求 A 核对后先 `⌘Q` 并确认进程退出再做 B、B 先确认隔离库存在再录入。
5. **桌面同名普通文件/悬空替身处理颠倒或目录冲突留下半成品**：钉死测试 5（`is-alias` 放行悬空旧替身、拒绝普通文件且 `$dest/LoveLife.app` 不生成）。
6. **测试启动的 GUI 进程 TERM 后未退出就成孤儿或误杀主人实例**：钉死测试基础设施 `app_pids_for_bin`（精确 `comm` 路径）+ `terminate_test_app`（TERM 8s → KILL → 确认退出）与 `force_cleanup` trap。
7. **图标源 PNG 尺寸/alpha 不合格或打包 iconset/icns 尺寸与格式不对**：钉死 `test_master_icon_source` 的 1024×1024、`hasAlpha=yes`、10 尺寸标准文件与 `.icns` 往返断言；README 需含 `Figma` 来源且不得把当前图标写成「临时占位」。
8. **非 admin 默认 `/Applications` 不可写或参数含 CR/LF 绕过校验**：钉死测试 3 的 LF/CR/TAB 用例与测试 4 自动创建嵌套目录、错误 stderr 前缀断言。

---

## Task 1（Cycle 1）：资产输入槽主源 PNG 与 `.iconset`/`.icns` 契约（R18-01，AC18-01）

- [x] **Step 1.1（红：先写失败测试）** 新建 `Scripts/check.d/80-desktop-icon-launcher.sh`（`chmod +x`，统一 `sh` 调用），按契约速查 C 写好头部、`cli` 绝对化与可执行检查、`scratch`/`trap` 与各助手（所有 `install-app.sh` 调用均显式双沙箱目录并带 `HOME="$scratch/fake-home"` 兜底），只实现并调用 `test_master_icon_source`（其余 6 个函数暂不添加）。
  `test_master_icon_source` 精确断言（纯资产与格式契约，不画概念、不测像素配色比例）：
  1. `src="Assets/Icon/AppIcon-1024.png"`：`[ -f "$src" ] || fail "missing icon asset source"`，`[ ! -L "$src" ] || fail "asset source must be a regular file"`。
  2. 尺寸与 alpha：`[ "$(sips -g pixelWidth "$src" | awk '/pixelWidth:/ {print $2}')" = "1024" ]`、`[ "$(sips -g pixelHeight "$src" | awk '/pixelHeight:/ {print $2}')" = "1024" ]`、`[ "$(sips -g hasAlpha "$src" | awk '/hasAlpha:/ {print $2}')" = "yes" ]`。
  3. 由它直接生成测试 iconset 与 icns 验证可打包性：在 `$scratch/iconset-check/AppIcon.iconset` 中用 `sips -s format png -z <H> <W>` 生成标准 10 尺寸文件（`icon_16x16.png` 16×16、`icon_16x16@2x.png` 32×32、`icon_32x32.png` 32×32、`icon_32x32@2x.png` 64×64、`icon_128x128.png` 128×128、`icon_128x128@2x.png` 256×256、`icon_256x256.png` 256×256、`icon_256x256@2x.png` 512×512、`icon_512x512.png` 512×512、`icon_512x512@2x.png` 1024×1024）；断言 iconset 目录文件数恰为 10（`[ "$(ls "$is_dir" | wc -l | tr -d ' ')" = "10" ]`）且 10 个文件名逐一 `test -s`。
  4. `iconutil -c icns "$is_dir" -o "$scratch/AppIcon-test.icns"` 产出非空文件（`test -s`），头 4 字节为 `icns`（`dd bs=4 count=1`）且 `sips -g format` 输出 `icns`。
  5. 反解验证：`iconutil -c iconset "$scratch/AppIcon-test.icns" -o "$scratch/roundtrip.iconset"` exit 0，目录文件数恰为 10 且 10 个标准文件名均非空。
- [x] **Step 1.2（确认红）** 先执行 `swift build`，再运行 `sh Scripts/check.d/80-desktop-icon-launcher.sh "$(swift build --show-bin-path)/lovelife"`。
  预期：非零退出，stderr 含 `FAIL(test_master_icon_source): missing icon asset source`。
- [x] **Step 1.3（绿：生成资产输入槽主源 PNG）** 在 Cycle 1 当时先用单色几何测试块（单色 teal `#1FA3A0` 圆角块，1024×1024 RGBA）写入 `Assets/Icon/AppIcon-1024.png` 打通管线（临时测试产物，未留在交付中）；**收尾已逐字节替换为主人在 Figma 绘制的正式图标（960×960 原稿重采样至 1024×1024）并重新验证全部门禁与截图**。全程不在仓库创建 `Scripts/render-app-icon.swift`。
- [x] **Step 1.4（确认绿）** 重跑 Step 1.2 命令，预期 exit 0（资产与 iconset/icns 格式契约全通过）。本地 commit（不 push，可在文档/测试节点分步或最终一起普通 commit，保留历史不 rebase）。
- [x] **Step 1.5（重构/核对）** 确认 `git status --short` 中没有临时绘制脚本或 `.icns`/`.iconset` 文件进入工作区跟踪，只有白名单内 `Assets/Icon/AppIcon-1024.png` 与 `Scripts/check.d/80-desktop-icon-launcher.sh` 新增。

## Task 2（Cycle 2）：`build-app.sh` 集成 `.icns` 与 `CFBundleIconFile`（R18-01、R18-02，AC18-01/02）

- [x] **Step 2.1（红）** 新增 `test_build_app_icon_bundle_and_signature`（第 2 位调用），精确断言：
  1. `sh Scripts/build-app.sh >"$scratch/build.out" 2>"$scratch/build.err"` exit 0，`app=".build/LoveLife.app"`。
  2. `plutil -lint "$app/Contents/Info.plist"` 通过；`CFBundleIconFile` = `AppIcon`；**§1.4 全部 9 个既有键**用 `plutil -extract <key> raw -o -` 逐一断言：`CFBundleIdentifier`=`local.lovelife.desktop`、`CFBundleName`=`LoveLife`、`CFBundleDisplayName`=`爱生活`、`CFBundleExecutable`=`LoveLifeDesktop`、`CFBundlePackageType`=`APPL`、`CFBundleShortVersionString`=`0.1.0`、`CFBundleVersion`=`1`、`CFBundleDevelopmentRegion`=`zh_CN`、`LSMinimumSystemVersion`=`14.0`。
  3. `LSEnvironment` 不存在：`if plutil -extract LSEnvironment raw -o - "$app/Contents/Info.plist" >/dev/null 2>&1; then fail "LSEnvironment must not exist"; fi`。
  4. `icns="$app/Contents/Resources/AppIcon.icns"`：`test -s "$icns"`、`[ "$(dd if="$icns" bs=4 count=1 2>/dev/null)" = "icns" ]`、`sips -g format` 为 `icns`。
  5. `iconutil -c iconset "$icns" -o "$scratch/roundtrip.iconset"` 后 10 个标准文件名（`icon_16x16.png icon_16x16@2x.png icon_32x32.png icon_32x32@2x.png icon_128x128.png icon_128x128@2x.png icon_256x256.png icon_256x256@2x.png icon_512x512.png icon_512x512@2x.png`）逐一 `test -s`；`icon_16x16.png` 为 16×16、`icon_512x512@2x.png` 为 1024×1024。
  6. `codesign --verify --strict "$app"` 通过。
  7. 残留旧文件清理验证：先在 `$app/Contents/Resources/` 人为放一个 `stale-leftover.txt`（模拟旧包残留），再跑一次 `sh Scripts/build-app.sh >/dev/null 2>"$scratch/build2.err"`，断言 `[ ! -e "$app/Contents/Resources/stale-leftover.txt" ]` 且 `codesign --verify --strict "$app"` 仍通过（证明先清旧包再重建）。把这条放在首次断言通过后执行（若首跑 plist 已红则先跑首红）。
- [x] **Step 2.2（确认红）** 运行测试脚本（`swift build` 已跑过），预期 `test_master_icon_source` 绿，`test_build_app_icon_bundle_and_signature` 因 `CFBundleIconFile` 缺失失败。
- [x] **Step 2.3（绿：最小实现）** 修改 `Scripts/build-app.sh`：
  - `app=.build/LoveLife.app` 后加 `[ "$app" = ".build/LoveLife.app" ]` 自检与 `rm -rf "$app"` 清旧包，再 `mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"`。
  - `Info.plist` 保持 9 键原值（`CFBundleShortVersionString` 同行）并加 `<key>CFBundleIconFile</key><string>AppIcon</string>`。
  - 写 plist 后、签名前生成 `.build/icon-build/AppIcon.iconset`（先清理该固定目录再建 10 个 PNG，尺寸按设计 §4.2 表）→ `iconutil -c icns` → `cp` 到 `$app/Contents/Resources/AppIcon.icns`。
  - 最后才 `codesign --force --sign - "$app"` 与 `codesign --verify --strict "$app"`，末尾 `echo "$app"` 不变。
- [x] **Step 2.4（确认绿）** 重跑测试脚本前 2 个函数绿；再跑 `sh Scripts/check.d/70-release-consistency.sh "$(swift build --show-bin-path)/lovelife"` 确认既有版本 grep 门禁绿。提交（不 push）。

## Task 3（Cycle 3）：`install-app.sh` 参数解析、路径校验与 `--help`（R18-05，AC18-05）

- [x] **Step 3.1（红）** 新增 `test_install_help_and_invalid_args`（第 3 位调用）。
  先写 `test -f Scripts/install-app.sh || fail "missing Scripts/install-app.sh"`。精确断言（R3：所有负例先把安全沙箱双参数写在前面、畸形 token 放最后；所有 `sh` 调用一律带 `HOME="$scratch/fake-home"` 环境前缀；`expect_arg_error` 已在 `$scratch` 工作目录的子 shell 中执行，因此即便解析器 bug 忽略尾部畸形 token 意外执行安装，落点也只在临时沙箱内，绝不碰真实 `/Applications`、真实 `$HOME` 或仓库工作区）：
  1. `HOME="$scratch/fake-home" sh Scripts/install-app.sh --help >"$scratch/help.out" 2>"$scratch/help.err"` exit 0，stdout 含 `--dest-dir` 与 `--desktop-dir`；`HOME="$scratch/fake-home" sh Scripts/install-app.sh -h` exit 0（均不触碰文件）。
  2. 用 `expect_arg_error` 逐个调用（参数列表里完整的安全沙箱双目录参数在前，畸形参数在后）：
     - `dest-relative`：`--desktop-dir "$scratch/safe-desk" --dest-dir "ll18-relative-test/d"`（相对路径字符串独特固定，并额外断言 `$repo_root/ll18-relative-test` 不存在）
     - `dest-empty`：`--desktop-dir "$scratch/safe-desk" --dest-dir ""`
     - `dest-root`：`--desktop-dir "$scratch/safe-desk" --dest-dir /`
     - `desk-relative`：`--dest-dir "$scratch/safe-d" --desktop-dir "ll18-relative-test/desk"`
     - `desk-empty`：`--dest-dir "$scratch/safe-d" --desktop-dir ""`
     - `desk-root`：`--dest-dir "$scratch/safe-d" --desktop-dir /`
     - 控制字符 3 用例（把 LF/CR/TAB 嵌进 `$scratch` 内路径，路径本身也在沙箱中）：
       `--desktop-dir "$scratch/safe-desk" --dest-dir "$(printf '%s/bad_lf\npath' "$scratch")"`
       `--desktop-dir "$scratch/safe-desk" --dest-dir "$(printf '%s/bad_cr\rpath' "$scratch")"`（**回车 CR 单独用例**）
       `--desktop-dir "$scratch/safe-desk" --dest-dir "$(printf '%s/bad_tab\tpath' "$scratch")"`
     - 未知参数（尾部畸形）：`--dest-dir "$scratch/safe-d" --desktop-dir "$scratch/safe-desk" --unknown-flag`
     - 缺值重复参数（安全值先给，最后跟一个缺值 flag）：`--desktop-dir "$scratch/safe-desk" --dest-dir "$scratch/safe-d" --dest-dir` 与 `--dest-dir "$scratch/safe-d" --desktop-dir "$scratch/safe-desk" --desktop-dir`
     - 裸位置参数（尾部畸形）：`--dest-dir "$scratch/safe-d" --desktop-dir "$scratch/safe-desk" /some/positional`
  3. 全程沙箱兜底断言：所有用例跑完后断言 `[ ! -e "$scratch/fake-home/Desktop" ]` 且 `[ ! -e "$scratch/fake-home/Applications" ]` 且 `[ ! -e "$repo_root/ll18-relative-test" ]`（证明未落到 fake HOME 默认桌面/应用目录或仓库相对路径）。**不断言 `$scratch/safe-d` 或 `$scratch/safe-desk` 不存在**——因为测试红阶段若被测脚本 bug 忽略了尾部畸形 token 而意外执行安装，允许它在沙箱内创建这两个目录（由 `trap` 统一清理），测试靠 exit code 必须等于 2 的断言正常报红即可；只要落点没有越出沙箱就不影响安全。
  4. 本函数**只调用 `sh Scripts/install-app.sh ...`**，从不直接调用 `make-finder-alias`。
- [x] **Step 3.2（确认红）** 运行测试脚本，预期前 2 个绿、第 3 个因缺 `Scripts/install-app.sh` 失败。
- [x] **Step 3.3（绿：最小实现）** 新建 `Scripts/install-app.sh`（`chmod +x`），`#!/bin/sh` + `set -eu` + `cd "$(dirname "$0")/.."`。先实现参数解析与校验，最后 happy path 暂以 `printf 'install-app: install not implemented\n' >&2; exit 1` 占位（保证 Task 4 先红；**安全冲突保护在 Task 4 实现真实安装时一次写对**）：
  - `arg_fail()` 固定写法：`arg_fail() { printf 'install-app: %s\n' "$1" >&2; exit 2; }`（只接固定英文/中文说明常量，不回显 `$p` 原始值）。
  - 解析循环：`while [ $# -gt 0 ]; do case "$1" in --help|-h) ... print_help; exit 0 ;; --dest-dir|--desktop-dir) [ $# -ge 2 ] || arg_fail "missing value for option"; case "$1" in --dest-dir) dest_dir="$2" ;; *) desktop_dir="$2" ;; esac; shift 2 ;; *) arg_fail "unknown or unsupported argument" ;; esac; done`。注意：`--help` 只在单独或组合参数出现时如何处理要统一——规定只要出现 `--help`/`-h` 先打印帮助 exit 0 也合法，但测试只对单独 `--help`/`-h` 断言（保持一致）。
  - 默认值：`dest_dir="/Applications"`，`desktop_dir="${HOME:+${HOME}/Desktop}"`；解析后若 `[ -z "$desktop_dir" ]` 则 `arg_fail "desktop directory is empty (HOME unset)"`。
  - `validate_dir_arg()`（可直接照写，**消除内嵌跨行控制字符引号 bug**）：
    ```sh
    validate_dir_arg() {
        vda_p="$1"
        [ -n "$vda_p" ] || arg_fail "directory argument must not be empty"
        [ "$vda_p" != "/" ] || arg_fail "root directory is not allowed"
        case "$vda_p" in
            //*) arg_fail "directory argument must not start with double slash" ;;
        esac
        case "$vda_p/" in
            */../*) arg_fail "directory argument must not contain .. path segments" ;;
        esac
        case "$vda_p" in
            /*) ;;
            *) arg_fail "directory argument must be an absolute path" ;;
        esac
        vda_raw="$(LC_ALL=C printf '%s' "$vda_p" | wc -c | tr -d ' ')"
        vda_clean="$(LC_ALL=C printf '%s' "$vda_p" | LC_ALL=C tr -d '\n\r\t' | wc -c | tr -d ' ')"
        [ "$vda_raw" = "$vda_clean" ] || arg_fail "directory argument contains forbidden control characters"
    }
    ```
    分别对 `dest_dir` 与 `desktop_dir` 调用 `validate_dir_arg`。
- [x] **Step 3.4（确认绿）** 重跑测试脚本，预期前 3 个测试函数全绿（CR/LF/TAB 各用例均 exit 2 且 stderr 恰 1 行）。提交（不 push）。

## Task 4（Cycle 4）：安装、自动建目录、经典替身生成、冲突保护与失败回滚一次写全（R18-03/04/05，AC18-03/04/05）

> 按审阅要求，安全冲突保护在首次实现真实安装时**一次写对**，不在 Task 4 故意留「允许覆盖普通文件」的漏洞；测试 5 在下一 Task 作为安全契约的回归与敏感性验收加入。

- [x] **Step 4.1（红）** 新增 `test_install_to_override_dirs_idempotent`（第 4 位调用）。
  精确断言：
  1. 设定尚不存在的嵌套目录（**本测试绝不提前 `mkdir -p` 它们**）：`dest="$scratch/dest parent/apps"`，`desk="$scratch/desktop parent/new desk"`；断言启动前 `[ ! -e "$dest" ] && [ ! -e "$desk" ]`。
  2. 第 1 次安装：`sh Scripts/install-app.sh --dest-dir "$dest" --desktop-dir "$desk" >"$scratch/install1.out" 2>"$scratch/install1.err"`，非零则 `fail` 并打印 `install1.err` 尾部。断言 `[ -d "$dest" ]`、`[ -d "$desk" ]`（自动创建成功）；stdout 恰 2 行：`wc -l` 去空格等于 `2`；`dest_phys="$(cd "$dest" && pwd -P)"`、`desk_phys="$(cd "$desk" && pwd -P)"`，`[ "$(sed -n '1p' "$scratch/install1.out")" = "$dest_phys/LoveLife.app" ]`、`[ "$(sed -n '2p' "$scratch/install1.out")" = "$desk_phys/爱生活" ]`。
  3. 安装后 `.app`：`installed="$dest/LoveLife.app"`；`test -d "$installed"`、`test -x "$installed/Contents/MacOS/LoveLifeDesktop"`、`codesign --verify --strict "$installed"`；§1.4 **9 个既有键** + `CFBundleIconFile=AppIcon` 全部 `plutil` 断言；`LSEnvironment` 不存在；`test -s "$installed/Contents/Resources/AppIcon.icns"` 且 `sips -g format` 为 `icns`。
  4. 桌面替身：`link="$desk/爱生活"`；`test -f "$link"`；`[ ! -L "$link" ] || fail "must be Finder alias not symlink"`；工具 `tool_alias="$repo_root/.build/tools/make-finder-alias"` 已由本测试第 1 次 `install-app.sh` 编译好，`test -x "$tool_alias"`；`resolved_path="$("$tool_alias" resolve "$link" 2>"$scratch/resolve1.err")"`（exit 0，stdout 只进变量），断言 `[ "$(cd "$resolved_path" && pwd -P)" = "$(cd "$installed" && pwd -P)" ]`。
  5. 放入用户文件后做第 2 次幂等：`mkdir -p "$desk/keep folder"`，`printf 'top-keep' > "$desk/keep.txt"`，`printf 'nested-keep' > "$desk/keep folder/note.txt"`；重跑同参数安装期望 exit 0 且 stdout 仍恰那两行；`codesign --verify --strict "$installed"` 再次通过；`keep.txt` 与 `note.txt` 字节不变；无临时残留：`[ "$(LC_ALL=C ls -A "$desk" | LC_ALL=C sort)" = "$(printf 'keep folder\nkeep.txt\n爱生活' | LC_ALL=C sort)" ]`，且 `[ "$(ls -A "$dest")" = "LoveLife.app" ]`（证明 `$tmp_stage` 与 `$backup_dir` 都清理干净）。
  6. 安装脚本自身 stdout 泄漏检查：上面已断言 stdout 恰 2 行，可捕获 `create`/`resolve` 泄漏（若工具路径混进 stdout 行数会 >2 而失败）。
- [x] **Step 4.2（确认红）** 运行测试脚本，预期测试 4 因 `install not implemented`（exit 1）失败。
- [x] **Step 4.3（绿：最小实现但安全一次写全）** 实现完整安装逻辑（替换占位 `exit 1`），严格按设计 §5.3 与契约速查 B（所有 `run_or_fail` 调用点全部写成 `run_or_fail "<非空label>" <cmd...>` 完整形式，定义端为 `rof_label="$1"; shift;` 后执行 `"$@"`，一一对应）：
  - 脚本前部初始化回滚状态 `install_verified=0`、`tmp_stage=""`、`backup_dir=""`、`tmp_desk=""`、`work_tmp=""` 并注册 `trap cleanup_install EXIT` 与 `trap 'exit 1' HUP INT TERM`；`work_tmp` 用契约速查 B 的 `if ! mk_out="$(mktemp -d 2>&1)"` 方式创建（不把日志写进尚未创建的 `$work_tmp`），成功后 `work_tmp="$mk_out"`。
  - 先编译内嵌 C 工具（`create`/`resolve`/`is-alias` 三个子命令全写对：`ResFileRefNum refNum = 0;`、`resFileOpen` 跟踪与失败先关叉、`UseResFile`/`AddResource` 后查 `ResError()` 再 `CloseResFile`、失败 `DisposeHandle`/`CFRelease`/清理残缺文件、`bMount=false`、`is-alias` 用 `FInfo` 类型与标志判断）到 `.build/tools/make-finder-alias.tmp.$$` 后 `mv` 到正式路径；`mkdir -p .build/tools`、编译与 `mv` 全部用 `run_or_fail "<label>" ...` 完整包装（例：`run_or_fail "compile finder alias tool" compile_alias_tool -O2 -Wno-deprecated-declarations -framework CoreServices -framework Foundation "$c_src" -o "$tmp_tool"`；`run_or_fail "install finder alias tool" mv "$tmp_tool" .build/tools/make-finder-alias`）。
  - 冲突预检（在 `build-app.sh` 之前）：`dest_dir` 存在但非目录 → `install-app:` 前缀 exit 1；`desktop_entry` 为链接或目录 → exit 1；存在普通文件且 `is-alias` 非 0（用 `if .build/tools/make-finder-alias is-alias "$desktop_entry" >/dev/null 2>&1; then :; else ... exit 1; fi` 包装判断）→ 非替身普通文件拒绝 exit 1；`desktop_dir` 存在但非目录 → exit 1。以上每个失败分支都 `printf 'install-app: ...\n' >&2; exit 1`。
  - 构建与 staging（每个 `mktemp`/`mv`/`rm`/`ditto`/`codesign` 都带 label 完整调用）：
    `run_or_fail "mkdir dest dir" mkdir -p "$dest_dir"`
    `if ! sh Scripts/build-app.sh >"$work_tmp/build.log" 2>&1; then printf 'install-app: build-app failed\n' >&2; tail -n 40 "$work_tmp/build.log" >&2; exit 1; fi`
    `tmp_stage` 与 `backup_dir` 分别用 `if ! mk_out="$(mktemp -d "$dest_dir/.lovelife-stage.XXXXXX" 2>&1)"` 与 `.lovelife-backup.XXXXXX` 捕获包装创建（失败先打 `install-app:` 再打印底层信息并 exit 1，成功后赋值）。
    `run_or_fail "ditto app bundle" ditto ".build/LoveLife.app" "$tmp_stage/LoveLife.app"`
    `run_or_fail "sign staged app" codesign --force --sign - "$tmp_stage/LoveLife.app"`
    `run_or_fail "verify staged app" codesign --verify --strict "$tmp_stage/LoveLife.app"`
    若 `[ -e "$installed_app" ]` 则 `run_or_fail "move old app to backup" mv "$installed_app" "$backup_dir/LoveLife.app"`；然后 `run_or_fail "install new app" mv "$tmp_stage/LoveLife.app" "$installed_app"`；最后 `run_or_fail "verify installed app signature" codesign --verify --strict "$installed_app"`，**成功后立即 `install_verified=1`**，再执行 `run_or_fail "clean backup dir" rm -rf "$backup_dir"` 与 `run_or_fail "clean staging dir" rm -rf "$tmp_stage"` 并分别置 `backup_dir=""`、`tmp_stage=""`（`install_verified` 已是 1，清理阶段失败不会误触发回滚）。
  - 桌面生成：`run_or_fail "mkdir desktop dir" mkdir -p "$desktop_dir"` 自动建目录；`tmp_desk` 用 `if ! mk_out="$(mktemp -d "$desktop_dir/.lovelife-install.XXXXXX" 2>&1)"` 包装创建；`run_or_fail "create finder alias" .build/tools/make-finder-alias create "$installed_app_phys" "$tmp_desk/爱生活"`（`run_or_fail` 把 `create` stdout 重定向到文件，不进脚本 stdout）；`resolved_path` 用显式 `if ! resolved_path="$(.build/tools/make-finder-alias resolve "$tmp_desk/爱生活" 2>"$work_tmp/resolve.err")"` 捕获并核对与 `installed_app_phys` 规范化后完全一致；`run_or_fail "install desktop alias" mv -f "$tmp_desk/爱生活" "$desktop_entry"`；`run_or_fail "clean desktop temp" rm -rf "$tmp_desk"` 并置空 `tmp_desk=""`。
  - 脚本 `trap` 回滚与清理函数 `cleanup_install()`（写入脚本并要求完整照此逻辑，设计 §5.3 步骤 4 同口径）：
    ```sh
    cleanup_install() {
        # EXIT trap 专用：不调 fail / arg_fail / run_or_fail，不调用 exit；捕获原退出码并在末尾用 return 原样回传
        ci_rc=$?
        trap - EXIT
        ci_restored=1
        if [ -n "${backup_dir:-}" ] && [ -d "$backup_dir/LoveLife.app" ] && [ "${install_verified:-0}" != "1" ]; then
            # 未完成最终验证（含信号中断/替换中途失败/最终签名校验失败）：移走当前目标并恢复旧包
            if [ -e "$installed_app" ] || [ -L "$installed_app" ]; then
                if [ -n "${tmp_stage:-}" ] && [ -d "$tmp_stage" ]; then
                    mv "$installed_app" "$tmp_stage/rollback-unverified.app" 2>/dev/null || true
                fi
                if [ -e "$installed_app" ] || [ -L "$installed_app" ]; then
                    rm -rf "$installed_app" 2>/dev/null || true
                fi
            fi
            if mv "$backup_dir/LoveLife.app" "$installed_app" 2>/dev/null; then
                ci_restored=1
            else
                ci_restored=0
            fi
        fi
        for ci_dir in "${tmp_stage:-}" "${tmp_desk:-}"; do
            case "$ci_dir" in
                */.lovelife-stage.*|*/.lovelife-install.*)
                    if [ -n "$ci_dir" ] && [ -d "$ci_dir" ]; then rm -rf "$ci_dir" 2>/dev/null || true; fi
                    ;;
            esac
        done
        case "${backup_dir:-}" in
            */.lovelife-backup.*)
                if [ "${install_verified:-0}" = "1" ] || [ ! -e "$backup_dir/LoveLife.app" ]; then
                    if [ -d "$backup_dir" ]; then rm -rf "$backup_dir" 2>/dev/null || true; fi
                elif [ "$ci_restored" -eq 0 ]; then
                    printf 'install-app: backup retained at %s\n' "$backup_dir" >&2
                fi
                ;;
        esac
        rm -f ".build/tools/.make-finder-alias.tmp.$$" 2>/dev/null || true
        if [ -n "${work_tmp:-}" ] && [ "$work_tmp" != "/" ] && [ -d "$work_tmp" ]; then
            rm -rf "$work_tmp" 2>/dev/null || true
        fi
        return "$ci_rc"
    }
    ```
    末尾 `printf '%s\n%s\n' "$installed_app_phys" "$desktop_entry_phys"` 为脚本正常流程最后一步，之后自然 exit 0（`cleanup_install` 不回滚已 `install_verified=1` 的安装）。
- [x] **Step 4.4（确认绿）** 重跑测试脚本前 4 个函数绿；`git status --short` 确认无 `.build/` 入库。

## Task 5（Cycle 5）：桌面同名冲突保护、悬空替身替换与退出码/stderr 契约验收（R18-05，AC18-05）

- [x] **Step 5.1（红/验收测试）** 新增 `test_install_collision_protection`（第 5 位调用）。由于 Task 4 已把安全分支一次写全，本测试首次在真实工作区跑可能直接变绿——按审阅要求**不修改工作区源码去制造红**，而是在 **`$scratch` 临时沙箱副本**里做敏感性验证（见 Step 5.2）。测试本身断言如下（所有 `sh Scripts/install-app.sh` 调用均显式带 `--dest-dir` 与 `--desktop-dir` 沙箱参数；所有负例期望 **exit `1`**、stdout 0 字节、stderr **首行**以 `install-app: ` 开头）：
  1. **同名普通非替身文件**：`deskA="$scratch/deskA"`，`mkdir -p "$deskA"`，`printf 'USER-DATA' > "$deskA/爱生活"`；`destA="$scratch/destA"`（未预建）。执行安装，`actual=0; sh Scripts/install-app.sh --dest-dir "$destA" --desktop-dir "$deskA" >"$scratch/c.out" 2>"$scratch/c.err" || actual=$?`。断言 `[ "$actual" -eq 1 ]`、`[ ! -s "$scratch/c.out" ]`、`[ -s "$scratch/c.err" ]`；首行检查写为可执行 POSIX 代码：`IFS= read -r first_line < "$scratch/c.err"`，`case "$first_line" in "install-app: "*) ;; *) fail "stderr first line must start with install-app: got $first_line" ;; esac`。再断言 `[ "$(cat "$deskA/爱生活")" = "USER-DATA" ]`、`[ "$(LC_ALL=C ls -A "$deskA")" = "爱生活" ]`、`[ ! -e "$destA/LoveLife.app" ]`（冲突预检在 `build-app.sh` 前，未留下安装产物）。
  2. **同名目录**：预建 `$deskB/爱生活/inside.txt`（内容 `DIR-KEEP`），`destB="$scratch/destB"`。期望 `actual -eq 1`、stdout 空、`c.err` 非空且首行 `install-app: `；`inside.txt` 内容不变、`$destB/LoveLife.app` 不存在、`ls -A "$deskB"` 只有 `爱生活`。
  3. **同名符号链接**：`ln -s "$scratch/some-target" "$deskC/爱生活"`，`destC="$scratch/destC"`。期望同上；`test -L` 仍真、`readlink` 不变、`$destC/LoveLife.app` 不存在。
  4. **目标父目录为普通文件**：`$scratch/not-a-dir` 为普通文件（内容 `plain`），`desk_ok="$scratch/desk-ok"` 预建空目录；期望非零（按契约 exit `1`）、stdout 空、stderr 首行 `install-app: `、`not-a-dir` 内容不变、`[ -z "$(ls -A "$desk_ok")" ]`。
  5. **悬空旧替身允许重装替换（正例，测试 5 自给自足）**：
     - `d_dest="$scratch/dangling dest"`、`d_desk="$scratch/dangling desk"`（均不预建）；先执行一次正常安装 `sh Scripts/install-app.sh --dest-dir "$d_dest" --desktop-dir "$d_desk" >"$scratch/d1.out" 2>"$scratch/d1.err"`（期望 exit 0，顺带在本测试内编译出工具并生成真替身）。
     - 制造悬空：把目标 App 移走 `mv "$d_dest/LoveLife.app" "$d_dest-moved-backup.app"`，此时 `$d_desk/爱生活` 仍是经典替身但目标已不存在（`resolve` 会失败）。
     - 重跑安装 `sh Scripts/install-app.sh --dest-dir "$d_dest" --desktop-dir "$d_desk" >"$scratch/d2.out" 2>"$scratch/d2.err"`：**期望 exit `0` 成功替换悬空替身**（碰撞检查用 `is-alias` 而非 `resolve`）。
     - 验证新替身指向：用测试 5 自己上述调用生成的 `$repo_root/.build/tools/make-finder-alias resolve "$d_desk/爱生活"` 捕获 `d_resolved`（非零则 fail），断言 `(cd "$d_resolved" && pwd -P)` == `(cd "$d_dest/LoveLife.app" && pwd -P)`，且 `codesign --verify --strict "$d_dest/LoveLife.app"` 通过。
- [ ] **Step 5.2（沙箱副本变异敏感性验证，不改工作区源码）** 验证测试 5 对「未做普通文件保护」确实能变红：把整个仓库测试脚本与 `Scripts/install-app.sh` 复制到 `mktemp -d` 沙箱镜像目录中（或在沙箱中放一个被替换 `is-alias` 判断分支的 `install-app.sh` 副本并相应调整路径），在沙箱副本里将「非替身普通文件拒绝覆盖」条件分支改成直接放行，运行沙箱内测试确认 `test_install_collision_protection` 变红（能抓到用户文件被覆盖或退出码非预期 1），记录结果后删除沙箱目录；**工作区 `Scripts/install-app.sh` 全程未改动**。随后在工作区跑完整测试脚本确认前 5 个函数绿。【本步未执行：未在沙箱做源码变异；测试 5 在安装未实现时以正例失败（`setup install for dangling alias failed`）确认过红，负例断言含原文件字节逐字节比对。】
- [x] **Step 5.3（绿与提交）** 若沙箱外真实实现因测试 5 发现边界 bug 需修复，修复后重跑全绿并提交（不 push）。

## Task 6（Cycle 6）：桌面替身经 LaunchServices 启动与隔离库读写（R18-04，AC18-04）

- [x] **Step 6.1（测试步骤）** 新增 `test_desktop_launcher_open_isolated_data_dir`（第 6 位调用）。函数内自给自足、不依赖测试 4 的全局变量：
  1. 自行设定路径并自己安装一次（变量加 `t6_` 前缀，不用 `local`）：`t6_dest="$scratch/t6 dest"`、`t6_desk="$scratch/t6 desk"`；`HOME="$scratch/fake-home" sh Scripts/install-app.sh --dest-dir "$t6_dest" --desktop-dir "$t6_desk" >"$scratch/t6-install.out" 2>"$scratch/t6-install.err"`（非零 `fail`）。函数内赋值 `installed="$t6_dest/LoveLife.app"`、`link="$t6_desk/爱生活"` 并断言 `test -d "$installed"`、`test -x "$installed/Contents/MacOS/LoveLifeDesktop"`、`test -f "$link"`。
  2. `iso_data="$scratch/open-launch-data"`，断言启动前 `[ ! -e "$iso_data/LoveLife.sqlite" ]`。
  3. `bin_dir_phys="$(cd "$installed/Contents/MacOS" && pwd -P)"`，设置全局 `open_test_app_bin="$bin_dir_phys/LoveLifeDesktop"`（供 `terminate_test_app` 与 EXIT trap 清理）。
  4. 启动隔离实例（带 `-n` 与 `--env`）：`open -n --env LOVELIFE_DATA_DIR="$iso_data" "$link" >"$scratch/open.out" 2>"$scratch/open.err"`，非零则 `fail`。
  5. 轮询等待隔离库创建与 schema 就绪（最多 30 秒，60 次 × 0.5 秒）：循环直到 `sqlite3` 查询 `PRAGMA user_version;` 得 `2` 且 `tasks` 表计数为 `1`（每次查询写 `v1="$(sqlite3 "$iso_data/LoveLife.sqlite" 'PRAGMA user_version;' 2>/dev/null || printf 'err')"`，`v2` 同理，比较字符串；文件不存在时跳过循环体直接 sleep），超时 `fail`。
  6. 进程存在验证：`t6_pids="$(app_pids_for_bin "$open_test_app_bin")"`，断言非空（证明替身经 LaunchServices 拉起了本次安装路径的 App）。
  7. 跨进程一致性（`$cli` 显式带同一隔离目录）：
     `new_json="$(env LOVELIFE_DATA_DIR="$iso_data" "$cli" --json add '双击隔离库验证' --date 2027-01-15)"`
     `tid="$(printf '%s' "$new_json" | plutil -extract id raw -o - -)"`
     `got_title="$(env LOVELIFE_DATA_DIR="$iso_data" "$cli" --json task "$tid" | plutil -extract title raw -o - -)"`
     断言 `got_title` = `双击隔离库验证`。
  8. 安全清理与退出确认：调用 `terminate_test_app`（内部 TERM 8 秒 → KILL → 再等最多 5 秒 → 残留则 `fail`，成功退出后把 `open_test_app_bin=""` 置空，EXIT trap 不再重复处理）；然后断言 `[ -s "$iso_data/LoveLife.sqlite" ]`（库文件在 `$scratch` 内且完整存在）、`[ -z "$(app_pids_for_bin "$bin_dir_phys/LoveLifeDesktop")" ]` 确认无本测试残留进程。**不写 `stat` mtime/size 不变的断言**（避免把文件系统元数据当成隔离证据）。
- [x] **Step 6.2（可证伪敏感性验证，不改工作区源码）** 在测试函数或独立沙箱验证中，对 `$scratch/nonexistent-alias-path` 单独执行 `open -n --env LOVELIFE_DATA_DIR="$iso_data" "$scratch/nonexistent-alias-path"`（`actual=0; ... || actual=$?`）断言 `open` 对不存在替身确实返回非零，证明第 4 步 `open` 失败检查不是空转；该验证不修改工作区任何脚本。随后重跑完整脚本前 6 个函数绿，并用 `ps -axo pid=,comm=` 确认无 `$scratch` 路径残留进程。

## Task 7（Cycle 7）：README 文档红绿与全量门禁回归（R18-06，AC18-06）

- [x] **Step 7.1（红）** 新增 `test_readme_documents_install_and_isolation`（第 7 位最后调用）：
  1. `grep -q 'Scripts/install-app.sh' README.md`。
  2. `grep -q -- '--dest-dir' README.md` 与 `grep -q -- '--desktop-dir' README.md`。
  3. `grep -q '/Applications/LoveLife.app' README.md`。
  4. `grep -q 'LOVELIFE_DATA_DIR' README.md`。
  5. `grep -q 'AppIcon' README.md` 与 `grep -q 'Figma' README.md` 通过，且 `if grep -q '临时占位' README.md; then fail ...; fi` 断言 README 不把当前正式图标描述为临时占位。
  6. `grep -q '桌面人工复核入口' README.md`（保留原小节）。
- [x] **Step 7.2（确认红）** 运行测试脚本，预期最后第 7 个因 README 未提 `Scripts/install-app.sh` 而失败。
- [x] **Step 7.3（绿：更新文档）**
  - `README.md`：在「在临时目录试用」后新增小节（例如 `## 日常安装与桌面启动（应用图标）`），写清：
    - `Scripts/install-app.sh` 构建 `.app`、嵌入 `AppIcon` 品牌图标（源图 `Assets/Icon/AppIcon-1024.png`）并本机 ad-hoc 签名（README 写明当前 `Assets/Icon/AppIcon-1024.png` 为**主人在 Figma 绘制的正式图标（960×960 原稿重采样至 1024×1024）**，后续更新同名覆盖 PNG 后重跑脚本即换图）；默认安装到 `/Applications/LoveLife.app` 并在桌面 `~/Desktop/爱生活` 生成经典 Finder 替身；默认入口使用默认日常库 `~/Library/Application Support/LoveLife/LoveLife.sqlite`，不注入 `LOVELIFE_DATA_DIR`；隔离调试仍保留上文 `LOVELIFE_DATA_DIR` 用法。
    - 非 admin 用户 `/Applications` 不可写时不要用 `sudo`，改用 `Scripts/install-app.sh --dest-dir "$HOME/Applications" --desktop-dir "$HOME/Desktop"`；幂等与冲突保护说明（普通同名文件/目录/链接拒绝覆盖，旧替身含悬空可更新，不动桌面其他文件）。Dock 固定提示与图标缓存刷新（`lsregister`/`touch`）一句话。
    - 增加「自动安装/启动验收测试」说明：`Scripts/check.sh` 自动包含 `Scripts/check.d/80-desktop-icon-launcher.sh`；若要单独运行该子脚本，先执行 `swift build`（或 `swift build --product lovelife`）确保 `lovelife` 已构建，再运行 `sh Scripts/check.d/80-desktop-icon-launcher.sh "$(swift build --show-bin-path)/lovelife"`；该测试只在 `mktemp` 沙箱目录安装，隔离启动带 `open -n --env`，运行中会短暂激活测试桌面窗口并可能抢焦点、结束时自动关闭，不读写默认日常库或真实桌面。文档不写本机绝对临时路径。
    - **保留**「桌面人工复核入口」整节原文与 v0.1 未补验口径不变。
  - `docs/architecture.md`：在「持久化」小节补一段已实现桌面打包/启动事实（`CFBundleIconFile` + `AppIcon.icns`、Finder 替身指向安装路径、不注入 `LOVELIFE_DATA_DIR` 用默认库；不改 Core/CLI 表）。
  - `docs/roadmap.md`：补充 #18 交付状态、自动测试位置与人工验收/待主人拍板项的当前真实状态；**不改**表格 E、G 的 `GUI 待补验¹` 与脚注 ¹ 原有状态。
- [x] **Step 7.4（确认绿与全量门禁）** 依次运行并记录（全部 exit 0）：
  - `swift build`、`swift test`（合并 #20 后实测 62 项全绿）、`Scripts/build-app.sh`
  - `Scripts/check.sh`（含 `10`–`85` 全部子脚本（含 `80` 与 `85-task-delete.sh`），末尾输出预期成功行，无 `FAIL(`）
  - `git diff --exit-code Package.swift` 与 `git diff --exit-code Sources/` 确认零改动。
- [x] **Step 7.5（README 命令沙箱实跑验证）** 本步骤**只在 `mktemp` 沙箱参数下实跑**，严禁顺带写真实 `/Applications` 或真实 `~/Desktop`（真实安装需主人另行单独确认，见 Task 8）：
  - `iso_root="$(mktemp -d)"`；`sh Scripts/install-app.sh --dest-dir "$iso_root/apps" --desktop-dir "$iso_root/desk"` 期望 exit 0 两行路径正确。
  - 用 `open -n --env LOVELIFE_DATA_DIR="$iso_root/data" "$iso_root/desk/爱生活"` 启动隔离实例，确认 `$iso_root/data/LoveLife.sqlite` 出现且 `PRAGMA user_version` = 2，然后按 Task 6 的「精确 `comm` 路径 TERM → KILL → 确认退出」方式关闭该实例并确认退出后才 `rm -rf "$iso_root"`。
- [x] **Step 7.6（文档回写与提交前检查）**
  - 勾选本计划已完成步骤 `- [x]`（Task 8 未完成的人工项保持 `- [ ]` 并注明实际进度），记录实测结果与任何合理偏差。
  - 执行 `git status --short`、`git diff --check`、`git diff --cached --check`；核对改动严格在 9 个白名单文件内，无 SQLite/icns/截图/构建产物或本机绝对路径入仓库文档；本地 commit（不 push）。

### 全量门禁实测结果（2027-01-01 记录）

以下命令均已在 Worktree 根目录实跑并通过（exit 0）：
- `swift build`：通过。
- 初始 TDD 阶段（`3c7444d` 基线）`swift test` 为 52 项通过；本轮普通 `git merge origin/main` 同步含 #20 删除功能后实测 `Test run with 62 tests passed`（62 项全绿），`Scripts/check.sh` 执行 `10`–`85` 全部子脚本（含 `80` 与 `85-task-delete.sh`）全绿。
- `Scripts/check.sh`：包含自动循环执行 `Scripts/check.d/80-desktop-icon-launcher.sh`（7 个测试函数全通过），末尾输出 `CLI JSON, persistence, integrity and exit codes passed.`。
- `swift build --product LoveLifeDesktop` 与 `Scripts/build-app.sh`：均通过（输出 `.build/LoveLife.app`，`codesign --verify --strict` 通过）。
- `git diff --check`：无输出通过；`! grep -R -F "|| true" Scripts/check.d`：通过（`Scripts/check.d` 下 0 处 `|| true`）。

TDD 各循环红→绿实测摘要（退出码均为 1 的红记录）：
1. Cycle 1 红：`FAIL(test_master_icon_source): missing icon asset source` → 先生成单色测试块打通转绿（交付前已替换为正式 Figma 图标并回归全绿）。
2. Cycle 2 红：`FAIL(test_build_app_icon_bundle_and_signature): CFBundleIconFile must be AppIcon` → 改 `build-app.sh` 后转绿（且 `70-release-consistency.sh` 单独验证绿）。
3. Cycle 3 红：`FAIL(test_install_help_and_invalid_args): missing Scripts/install-app.sh` → 参数校验骨架后转绿。
4. Cycle 4/5 红：`FAIL(test_install_to_override_dirs_idempotent): first install-app failed`（输出 `install not implemented`），测试 5 单独红为 `FAIL(test_install_collision_protection): setup install for dangling alias failed` → 实现完整安装与替身脚本后 1–5 全绿。
5. Cycle 6：隔离 `open -n --env` 启动测试在实现后通过；首轮排查出上述 `scratch` 逻辑/物理路径不一致导致的孤儿清理假绿并修复，连续 3 次运行零沙箱进程残留。
6. Cycle 7 红：`FAIL(test_readme_documents_install_and_isolation): README missing Scripts/install-app.sh` → 更新 README 与相关文档后 7 个测试函数全绿。

---

## Task 8：真实桌面人工验收（需主人确认）、截图清单与 Draft PR 停止点

### 8.1 真实安装与真实桌面边界（主人单独确认才执行）

> 默认边界：测试与 PR 自动流程只用沙箱 `--dest-dir`/`--desktop-dir`。未经主人明确单独确认，Worker **不**执行默认路径真实安装（不写 `/Applications/LoveLife.app`、不写 `~/Desktop/爱生活`），也**不**向真实默认日常库写入测试任务。
> - 若主人明确单独确认授权安装到本机日常使用环境：执行 `sh Scripts/install-app.sh`（默认参数），随后用 `ls -ld` 确认目标存在，不碰桌面其他文件。截图与人工物理双击验收据此在真实入口进行。
> - 若未获授权写真实桌面/安装目录：把安装与替身都放在 `$SHOT_DIR` 下的沙箱 `--dest-dir`/`--desktop-dir` 中验收，并用访达打开该沙箱目录拍替身/`.app` 图标特写，PR 中**如实标注为沙箱路径下的入口**（与真实桌面生成逻辑完全相同），物理鼠标双击真实桌面留为待主人执行安装后的补验项，绝不冒称已在真实桌面物理双击。

### 8.2 默认日常库核对与隔离库全链路验证（设计 §6.3、§6.4）

在解锁且具屏幕录制权限的 GUI 会话执行：

1. **A. 默认库 `taskCount` 前后核对（不写任务数据；`status` 会正常维护 WAL/权限）**：
   - `swift build` 后执行 `env -u LOVELIFE_DATA_DIR .build/debug/lovelife --json status`，记录 `taskCount`（不含任务标题/备注）。
   - 若主人已授权真实桌面入口：在桌面物理双击 `爱生活` → 确认无终端窗口、Dock 显示品牌图标、「爱生活」窗口正常打开并显示默认库已有内容（不把窗口里显示的收集箱数或当日 items 数与全表 `taskCount` 硬比相等）。再用 `status` 复核 `taskCount` 前后不变（若有外部并发写入如实记录）。
   - **进入 B 前强制退出**：按 `⌘Q` 退出桌面，并用 `ps -axo pid=,comm=` 确认该安装路径的 `LoveLifeDesktop` 已无运行进程（无残留默认库实例）后才进入 B。
2. **B. 隔离库全链路写入 + 退出重开保留（全程强制 `open -n --env`）**：
   - `SHOT_DIR` 若未建则 `SHOT_DIR="$(mktemp -d)"`（仓库外）；`SHOT_DATA_DIR="$SHOT_DIR/isolated-data"`（新建子路径，确保启动前不存在旧库）；`ENTRY_ALIAS` 指向已安装替身路径（沙箱替身或经授权的真实桌面替身路径）。
   - 启动：`open -n --env LOVELIFE_DATA_DIR="$SHOT_DATA_DIR" "$ENTRY_ALIAS"`（完整命令，带 `-n`）。
   - **录入虚构任务前先确认隔离库就绪**：轮询 `[ -f "$SHOT_DATA_DIR/LoveLife.sqlite" ]` 且 `sqlite3 "$SHOT_DATA_DIR/LoveLife.sqlite" 'PRAGMA user_version;'` 输出 `2`（超时未建库立即停止，**绝不往当前已打开的默认库窗口里输测试数据**），确认后用 `ps` 确认新桌面进程在跑。在刚打开的隔离窗口收集箱输入一条虚构任务（如「纸船验收样例」）按回车保存。
   - CLI 查回：`LOVELIFE_DATA_DIR="$SHOT_DATA_DIR" .build/debug/lovelife --json list` 确认读到同一 ID 与标题。
   - `⌘Q` 退出并用 `ps` 确认该实例退出后，**完整执行重开命令**：`open -n --env LOVELIFE_DATA_DIR="$SHOT_DATA_DIR" "$ENTRY_ALIAS"`，核对窗口仍显示该虚构任务，最后 `⌘Q` 关闭。
3. **验收第 3 条口径按主人拍板结果记录（设计 §6.4）**：
   - 若主人选**选项 1**（认可隔离库替代）：在 PR 验收栏写明主人已确认选项 1，贴 A 的 `taskCount` 前后核对与 B 隔离库写入/CLI 查回/重开保留证据。
   - 若主人选**选项 2**（默认库保留写入，主人亲手真实任务）：请主人本人亲手在桌面双击启动的默认库窗口新增一条**自己真实需要的日常任务**，Worker 只用 `lovelife --json list` 按 ID/标题查回并核对退出重开保留（Worker 不代写虚构任务进默认库）。
   - 若开工到 PR 时主人尚未拍板：PR 对应验收项**保持未勾选**并写明「默认库写入方式待主人确认（选项 1/2）」，同时附上已完成的隔离库 B 证据，不擅自宣称满足。

### 8.3 截图清单（存仓库外 `$SHOT_DIR`，附 PR 或交 Siri 附到验收，绝不入库）

前置：屏幕未锁定、当前终端/宿主具屏幕录制权限。每张拍完用 ReadMediaFile 肉眼确认非全黑、构图清晰、无主人真实私人文件名或任务标题入镜。截图内任务数据一律用隔离库 `$SHOT_DATA_DIR` 里的**虚构数据**。

沙箱 UAT 截图清单（存仓库外截图目录 `$SHOT_DIR`；Markdown 文档内只写变量不写本机绝对路径。本轮实附 `02`、`03` 两张，`01` 因锁屏未拍）：

- [ ] `01-finder-icon-and-alias.png`（计划中的 Finder 图标视图实时大图截图）：未拍成并保持未勾选——截图时系统因 5 分钟空闲已自动锁屏（`CGSSessionScreenIsLocked=1`，需主人触控 ID/密码解锁）；按协调者指令不绕过锁屏、不干等，旧列表图（`01`）也已从截图目录删除不予引用。解锁后可补拍。
- [x] `02-dock-or-app-icon.png`：NSWorkspace 实测解析的图标展示图（非 Dock 实时截屏，与实测记录一致）
- [x] `03-installed-window.png`：经沙箱 `爱生活` 替身用 `open -n --env LOVELIFE_DATA_DIR=<沙箱隔离库>` 拉起的爱生活主窗口截图（隔离库数据，只含虚构或空态内容，证明替身启动窗口正常且无终端窗口）。

截图绝对路径清单写进 PR「界面实际效果」交协调者 Siri 查验后附到事项/PR（图片本身绝不 `git add` 入库）。

### 8.4 停止点：提交 Draft PR 后立即停止（不合并、不关单）

- [x] 再次运行 `swift build && swift test && Scripts/check.sh` 与 `Scripts/build-app.sh` 确认全绿；确认 `git status --short` 干净、`git diff --check` 与 `git diff --cached --check` 无输出、改动全在 9 文件白名单内（交付前最后一次全量门禁已实测通过）。
- [x] push 当前任务分支并创建 **Draft PR**（仅本 Task 8 允许 push 与建 Draft PR；已创建 Draft PR https://github.com/Steph36644/LoveLife/pull/22 ，base `main`，标题与 `Closes #18` 已核对）：
  - 标题固定：`LL #18｜桌面一键启动图标与应用图标设计`；正文按 `.github/pull_request_template.md`，**单独一行** `Closes #18`。
  - `## 变更`：9 个白名单文件改动摘要、非美术范围说明（图标美术为主人在 Figma 绘制的正式图标（960×960 原稿重采样至 1024×1024）已接入 `Assets/Icon/AppIcon-1024.png`）、经典 Finder 替身与 `/Applications` 默认位置选择理由（附 AppleScript 挂起、`bookmarkData` 文本编辑器打开等实测对比，`open`/LaunchServices 已验证与物理双击已验证分开陈述）。
  - `## 验收与测试`：逐项对照 Issue #18 验收清单与 `AC18-01`–`AC18-06` 如实标注（含主人拍板的验收第 3 条口径选项 1 或 2），粘贴 `swift build`、`swift test`、`Scripts/build-app.sh`、`Scripts/check.sh`（`80` 的 7 个测试函数全绿）与 README 沙箱实跑结果；验收第 3 条若主人未拍板则该项保持未勾选并明确写原因。
  - `## 界面实际效果`：本轮实附 **2 张干净截图**（`02` NSWorkspace 图标解析展示图、`03` 隔离库启动窗口实拍）的绝对路径与来源说明，并明确注明第 3 张计划的 Finder 图标视图实时大图（`01`）因屏幕自动锁屏未拍、未引用旧列表图；如实区分展示图与实拍、`open -n --env` 启动与物理双击，示意图不冒充实测图。
  - `## 文档偏差说明`（正文新增该小节）：写明取消程序绘制脚本与 `--concept` 接口改纯资产输入槽、主源图早期管线调试后已替换为主人 Figma 正式图标（960×960 原稿重采样至 1024×1024），后续更新同名覆盖即重打包换图；安装脚本参数、替身与测试安全契约不变。
  - `## 风险`：ad-hoc 本机签名无分发公证、Carbon API deprecated 但当前系统导出且已实测、`is-alias` 处理悬空替身、`open` 隔离启动必须 `-n --env`、Core 无删除任务接口故默认库写入按主人拍板选项执行、非 admin `/Applications` 不可写时提示 `--dest-dir "$HOME/Applications"`、测试桌面会短暂激活窗口抢焦点。
- [x] 核对 PR 存在且远端提交哈希与本地门禁通过提交一致（GitHub 报告 `MERGEABLE` / `CLEAN`；主线在开工后合入了 #20 至 `cafe32b`，按指令未擅自 rebase 或合并主线，由 Siri 协调合并先后）；工单 `In Review` 标签流转与集中代码审阅交协调者 Siri 处理。
- [ ] Worker 发送 `worker_done` 汇报 PR URL、提交哈希、测试结果摘要、截图路径列表与主人待确认/未验证项后**立即停止**——不合并、不关单、不清理 Worktree，保留会话等待返修。

### 正式 Figma 图标替换与回归记录（2027-01-01）

- 收到协调者正式图标交付通知后，执行逐字节 `cp` 将 1024×1024 正式图标复制到 `Assets/Icon/AppIcon-1024.png`，源与目标 SHA-256 均为 `a6f88cc9b3c216b95c4a98c8a86f4bf70f306bad7942b846d7b43b41ddbe52fd`（`cmp` 完全一致），尺寸 1024×1024、`hasAlpha=yes`，未做任何二次加工。
- 测试 1 因本已只断言资产尺寸/alpha 与 iconset/icns 格式而无需改动；测试 7 的 README 断言按新图标状态改为要求含 `Figma` 且不含「临时占位」描述。`README.md`、`docs/architecture.md`、`docs/roadmap.md` 及两份文档的当前图标表述已同步更新为正式 Figma 图标。
- 随后重新运行 `Scripts/build-app.sh`、全量门禁与全新沙箱路径下的安装/替身/隔离库 UAT 与截图（覆盖到原截图输出目录的同名交付截图，不含旧占位图截图）。

## 代码审阅返修与主线同步记录（2027-01-01）

### 本轮新增红→绿证据（严格先写测试见红再改实现）

1. **源图标早期校验（`build-app.sh`）**：先在 `test_build_app_icon_bundle_and_signature` 内加入 4 个沙箱夹具用例（把脚本复制到 `$scratch/build-src-<mode>/Scripts/` 并配 512×512、无 alpha、`hasAlpha=no`、缺失、符号链接源图，断言非零退出、stderr 含 `build-app: Assets/Icon/AppIcon-1024.png` 且 `.build` 未生成）。未改实现前实测红：脚本先跑 `swift build` 报 `Could not find Package.swift`，触发 `FAIL(test_build_app_icon_bundle_and_signature): build-app bad source (small) must emit clear build-app: error on stderr`（exit 1）。随后在 `build-app.sh` 的 `swift build` 前加入普通非链接文件 + `sips` 尺寸/alpha 早期校验（失败 `build-app: ...` exit 1），全部转绿。
2. **安装目标身份保护 Blocker（`install-app.sh`）**：先在 `test_install_collision_protection` 内加入 4 个安装目标负例（`$installed_app` 为含 `user-subdir/precious.txt` 的非 LoveLife 普通目录、普通文件、符号链接、`CFBundleIdentifier=com.example.other` 的目录），复用 `assert_runtime_fail`（期望 exit `1`、stdout 空、stderr 首行 `install-app: `）并断言原文件字节不动、无 `.lovelife-*` 残留。未改实现前实测红：`FAIL(test_install_collision_protection): dest-nonelove-dir: expected exit 1, got 0`（复现审查员所述会覆盖并删除同名目录数据的 Blocker）。随后加入目标身份预检（链接/非目录拒绝；目录须可读 `Info.plist` 且 `CFBundleIdentifier=local.lovelife.desktop` 与 `CFBundleExecutable=LoveLifeDesktop` 匹配，`plutil` 用 `if !` 捕获包装），转绿且原目录完好。
3. **最终验签失败回滚与 C 细节、路径与信号加固**：
   - 测试 5 新增「最终安装路径 `codesign --verify` 注入一次失败」用例：在沙箱 `fake-codesign-bin/codesign` 只对最后一个参数精确等于最终 `$installed_app` 且带 `--verify` 的调用返回 1，其余 `exec /usr/bin/codesign "$@"` 透传（不影响构建与 staging 签名验证）。断言返回 exit `1`、stdout 空、stderr 首行 `install-app: `、`/usr/bin/codesign --verify --strict` 验证旧包通过、**旧 `.app` 目录 inode 与二进制 sha256 前后一致**、`ls -A` 无 `.lovelife-stage.*`/`.lovelife-backup.*` 残留。
   - 测试 5 同时新增 C `create` 对已存在输出路径拒绝（非零退出、原文件内容不变）断言；实现侧加 `lstat` 前置检查，并将 `aliasH = NULL` 移到 `AddResource` 的 `ResError()` 确认成功之后。
   - 信号 trap 改为 `on_signal()`（先 `printf 'install-app: interrupted by signal\n' >&2` 再 `exit 1`）；`installed_app_phys`/`desktop_dir_phys` 的 `pwd -P` 赋值改为 `if !` 包装。`validate_dir_arg` 增拒 `//` 开头与 `..` 路径段，测试 3 先加 `dest-dotdot` 等 3 个负例确认红（`dest-dotdot: expected exit 2, got 0`）后实现转绿。
   - 测试 6 轮询后补显式 `v1=2` 且 `v2=1` 兜底断言。所有 `trap` 回滚逻辑核对：回滚 `mv` 失败时保留备份目录并输出 `install-app: backup retained at ...` 到 stderr，原退出码经 `ci_rc` 与 `return "$ci_rc"` 保持非零。

### 主线同步与全量范围

- 在干净工作区执行 `git fetch origin main` 与普通 `git merge origin/main`（合并提交 `cafe32b`，`ort` 策略自动合并 README/architecture/roadmap 无文本冲突，未 rebase、未强推）。README 同时保留 #20 的 `delete` 命令说明与本工单安装/正式图标说明。
- 合并后全量门禁实测：`swift build` 通过、`swift test` **62 项**全绿（52 + 10 删除测试）、`Scripts/check.sh` 通过（`Scripts/check.d/` 下 `10`–`85` 全部子脚本含 `80` 与 `85-task-delete.sh` 均通过）、`swift build --product LoveLifeDesktop` 与 `Scripts/build-app.sh` 通过、`git diff --check` 通过、`! grep -R -F "|| true" Scripts/check.d` 通过。
- `Assets/Icon/AppIcon-1024.png` 字节全程未再改动，SHA-256 保持 `a6f88cc9b3c216b95c4a98c8a86f4bf70f306bad7942b846d7b43b41ddbe52fd`。
- 默认库验收第 3 条补充说明：合并 #20 后 CLI 已具备 `delete` 命令可删除任务（因此即便在默认库测试也可由 CLI 清理新建任务 ID），但在未获主人授权前 Worker 仍不代写真实默认库；第 3 条仍列「主人亲手真实任务/默认可删测试任务核对」与「隔离库替代」请主人定夺。真实 `/Applications` 与真实 `~/Desktop` 默认路径安装、Finder 物理鼠标双击实拍与 Step 5.2 源码沙箱变异仍未执行，保持未勾选。

### 最终截图口径确认（2027-01-01 协调者指令）

截图收尾时屏幕已自动锁定（`CGSSessionScreenIsLocked=1`），按协调者指令不触碰也不绕过锁屏、不轮询等待。已删除旧的列表视图 `01` 截图，PR「界面实际效果」**只引用**干净且为 Figma 正式图标的 `02-dock-or-app-icon.png`（`NSWorkspace` 实测解析展示图，已注明非 Dock 实时截屏）与 `03-installed-window.png`（解锁会话实拍的经替身启动主窗口，仅含沙箱虚构任务），`01` 大图勾选项保持未勾选。`Assets/Icon/AppIcon-1024.png` 字节未再改动，SHA-256 保持 `a6f88cc9b3c216b95c4a98c8a86f4bf70f306bad7942b846d7b43b41ddbe52fd`。
