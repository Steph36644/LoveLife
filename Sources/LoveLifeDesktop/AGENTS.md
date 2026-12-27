# 桌面前端

- 负责 SwiftUI 视图、导航、焦点、可访问性和中文反馈。只经 `LoveLifeCore.PlannerService` 访问数据，禁止 SQL、调用 CLI 或自行计算数据库路径。
- 使用真实数据和可操作控件。区分空态、读取失败与过期显示。日期标签应明确含义。新增人工操作时同步评估 CLI 能力，业务规则下沉核心。
- 从仓库根目录执行 `swift build --product LoveLifeDesktop` 和 `Scripts/check.sh`。按 [隔离试用步骤](../../README.md) 验证键盘录入、日期切换、⌘R、CLI 互读与重启。交接说明实际操作路径和未测状态。
