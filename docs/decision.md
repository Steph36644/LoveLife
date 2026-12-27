# 决策 001 · 独立实现本机核心

**采用 SwiftUI + Swift Package + 系统 SQLite。** 桌面和命令行分别编译，直接调用同一个 Swift 服务。省去 Electron 和 JavaScript 运行环境，也放弃了上游已有的跨平台 UI、撤销及备份能力。本轮只交付可重启验证的最小任务读写。

## 核查范围

检查 [Goalloom v1.12.3 正式发布](https://github.com/thinkingjimmy/goalloom/releases/tag/v1.12.3)（[abcd431](https://github.com/thinkingjimmy/goalloom/tree/abcd43128f08532df8f757434a743588615ba7ba)）的公开清单和相关源码，未构建上游或访问托管服务。

| 问题 | 证据与判断 |
| --- | --- |
| 许可 | [README 许可说明](https://github.com/thinkingjimmy/goalloom/blob/v1.12.3/README.md#license) 将 MIT 范围限定于该版公开桌面端与共享包。托管后端单独维护，旧历史沿用原许可。复制软件或实质部分须保留[原版权与许可声明](https://github.com/thinkingjimmy/goalloom/blob/v1.12.3/LICENSE)，另核对[组件声明](https://github.com/thinkingjimmy/goalloom/blob/v1.12.3/apps/desktop/src/renderer/components/ui/LICENSE)和第三方依赖。 |
| 构建与本机存储 | [根清单](https://github.com/thinkingjimmy/goalloom/blob/v1.12.3/package.json) 要求 Node ≥ 22.12、pnpm 11.9.0。[桌面清单](https://github.com/thinkingjimmy/goalloom/blob/v1.12.3/apps/desktop/package.json) 使用 Electron 44、React 19、TypeScript、electron-vite。主进程通过 [node:sqlite](https://github.com/thinkingjimmy/goalloom/blob/v1.12.3/apps/desktop/src/main/storage/database.ts) 使用本地 SQLite、WAL 和事务。 |
| 周期关联 | [共享表结构](https://github.com/thinkingjimmy/goalloom/blob/v1.12.3/packages/schema/src/business.ts) 每项有一个周期位置，跨项关联与嵌套分存。[关系规则](https://github.com/thinkingjimmy/goalloom/blob/v1.12.3/apps/desktop/src/domain/relations.ts) 要求新父项周期更长。可借鉴职责划分，直接照搬会限制同一任务跨周、日视图的表达。 |
| 自动顺延 | **可关闭。** [日历设置](https://github.com/thinkingjimmy/goalloom/blob/v1.12.3/apps/desktop/src/renderer/features/shell/settings/CalendarPane.tsx) 可按周期设置 manual。[候选判定](https://github.com/thinkingjimmy/goalloom/blob/v1.12.3/apps/desktop/src/domain/rollover.ts) 仅允许 auto。爱生活规划保留原日期，不引入顺延作业。 |
| 独立 CLI、云与 AI | [store-core](https://github.com/thinkingjimmy/goalloom/blob/v1.12.3/packages/store-core/package.json) 有 Node 驱动，可在非 GUI 进程使用底层包。完整[写入入口](https://github.com/thinkingjimmy/goalloom/blob/v1.12.3/apps/desktop/src/main/workspace/repository.ts) 仍在桌面端，引用同步事件和智能辅助。[本地功能可独立用](https://github.com/thinkingjimmy/goalloom/blob/v1.12.3/README.md#download)，但要让 CLI 复用完整命令仍需拆分，桌面构建也包含云和 AI 依赖。 |

LoveLife 仅参考公开设计，未复制上游代码、许可证文本、品牌素材、付费端或 Git 历史。上游 MIT 说明仅指上述来源。
