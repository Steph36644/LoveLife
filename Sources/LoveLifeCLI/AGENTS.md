# 命令行与 Agent 接口

- 负责参数、帮助、版本、输出和退出码。只调用 `LoveLifeCore.PlannerService`，禁止依赖桌面进程、直接访问数据库或复制业务规则。
- 保持 [CLI 契约](../../docs/architecture.md#cli)。成功结果与错误分别写 stdout 和 stderr。保留 `--json` 与 `--` 字面参数，不输出调试信息或个人路径。变更同时核对人工路径。
- 从仓库根目录执行 `swift build --product lovelife`、`.build/debug/lovelife --help` 和 `Scripts/check.sh`。补充脚本覆盖成功、失败与跨进程读回。交接说明兼容性、示例、退出码和未测情形。
