# 共享核心与本地存储

- 负责 `PlannerService`、模型、校验、目录和 SQLite 迁移。只依赖 Foundation 与系统 SQLite3。保持独立于 SwiftUI、参数解析和网络。
- 核心内部仅存储层操作 SQLite，输入用参数绑定。迁移末尾追加，事务内更新版本，保护原数据。测试夹具可在独立临时库构造旧版本。
- 服务或错误类型变化需核对桌面和 CLI 两条路径，更新 [契约](../../docs/architecture.md)。
- 仓库根目录运行 `swift build --target LoveLifeCore`、`swift test`、`Scripts/check.sh`。交接说明变更版本、兼容范围、失败行为和重启验证。
