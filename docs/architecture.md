# 架构和模块契约

```text
人工操作 → LoveLifeDesktop ─┐
                          ├→ LoveLifeCore.PlannerService → SQLiteStore → 本机文件
外部 Agent → lovelife ─────┘
```

两个独立进程都链接 `LoveLifeCore`，无需启动另一端。只有核心访问 SQLite。桌面负责 SwiftUI 状态与按本地日历筛选添加时间，启动、恢复活跃及 ⌘R 时重读。CLI 负责解析和序列化。外部 Agent 只调用 CLI。以后如需 MCP，可将同一 CLI 契约包装成工具，本轮没有 MCP 或常驻服务。

## 共享服务

`PlannerService` 是 actor，同一实例串行执行。每次操作开短连接，跨进程利用 SQLite 锁，忙等待上限 3 秒。调用方用 `try await`，按 `PlannerError` 类型区分失败。

| 调用 | 返回与约束 |
| --- | --- |
| `add(title:)` | 单行、去首尾空白，拒绝空标题、内部换行和 NUL。写成功返回 `TaskRecord`，同名可重复。 |
| `list()` | `[TaskRecord]`，按写入 ID 降序，空库为空数组。 |
| `status()` | `StoreStatus`，含 schemaVersion 与 taskCount，不输出个人路径。 |

ID 在本库内稳定。创建时间以 UTC Unix 秒入库。界面的添加日期可随本地时区变化。计划日、日期范围和周关联仍待设计。

## 持久化

两端通过 `StoreLocation` 解析同一位置，默认取用户 Application Support 下的 `LoveLife/LoveLife.sqlite`。显式设置的 `LOVELIFE_DATA_DIR` 必须是绝对目录，空值与相对路径直接失败。帮助与版本不打开库。首次数据命令或桌面加载可建库。

`SQLiteStore.migrations` 只在末尾追加。空库从 0 升到 1，建立 `tasks(id, title, created_at)`。用 `application_id` 标识本项目，`user_version` 跟踪结构版本。升级在 `BEGIN IMMEDIATE` 内重读版本并依次执行，整批成功才提交，失败回滚。拒绝未知非空库或过新版本，不降级、不删库重建。修改已发布结构前需补旧库迁移与失败保护测试。

## CLI

使用 `lovelife [--json] <命令>`，可将 `--json` 放在命令后、字面分隔符 `--` 前。成功返回 0，stdout 为一份 UTF-8 JSON，末尾换行。失败时 stdout 为空，stderr 为 `{"error":"usage","message":"…"}` 形式。按退出码和 error 分支处理，忽略未知字段，不解析提示文本。

| 命令 | JSON 示例 |
| --- | --- |
| `--help`、`help`、`-h` 或无参数 | `{"help":"…"}` |
| `--version`、`version` | `{"version":"0.0.1"}` |
| `status` | `{"schemaVersion":1,"taskCount":0}` |
| `add "折纸船"` | `{"id":1,"title":"折纸船","createdAt":"2026-04-01T00:00:00Z"}` |
| `list` | 上述任务对象组成的数组，空库返回 `[]` |

| 退出码 | error | 建议 |
| --- | --- | --- |
| 1 | `output_error` | 输出编码失败，先核对写入结果。 |
| 2 | `usage`、`invalid_title`、`invalid_directory` | 检查命令、标题或环境变量。 |
| 3 | `storage_unavailable` | 检查权限、空间、文件与锁。 |
| 4 | `incompatible_database` | 停止写入，核对目录和版本。 |

Codex、Kimi 等调用时，使用参数数组传入用户标题，如 `["--json","add","--",title]`，避免拼接 shell。写入无去重语义，不盲目重试。输出可能含私人任务，调用方应限制日志和传输范围。
