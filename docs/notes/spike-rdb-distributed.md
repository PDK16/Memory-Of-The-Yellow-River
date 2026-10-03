# Spike: 分布式关系型数据库（Q1 结论冻结）

日期：2026-10-03 ｜ 验证代码：`entry/src/main/ets/spike/RdbSpike.ets`（TAG: `spike`）｜ 环境：Pura 90 Pro 模拟器 (HarmonyOS 7.0.0, API 26)

## 验证目标

1. `relationalStore` 能否创建分布式表（`setDistributedTables`）
2. `sync()` 单设备行为是否稳定（不崩溃）
3. `on('dataChange')` 事件订阅是否可用

## 结论

| 项 | 结果 |
|---|---|
| `getRdbStore` 建库建表 | OK |
| `setDistributedTables(['sites'])` | OK，无报错 |
| `sync(SyncMode.SYNC_MODE_PUSH)` / `SYNC_MODE_PULL`（单设备） | 返回 code=14800000 "Inner error"，**不崩溃、不影响后续 API 调用**。属预期：单设备无对端节点 |
| `on('dataChange', ...)` 订阅 | OK，注册成功 |

**Q1 结论：D1 方案可行——仅用 `relationalStore` 分布式表，不引入 `distributedRelationalStore`。**
单设备演示时 sync 报错需 try/catch 吞掉并记日志；DevSyncMock（D3）负责演示态兜底。

## 关键修正（贯穿 T07 SyncService）

SDK `relationalStore` 的 `SyncMode` **没有** `SYNC_MODE_PUSH_PULL`，只有：
- `SYNC_MODE_PUSH`
- `SYNC_MODE_PULL`

→ "push-pull" 语义 = **两次连续调用**：先 `SYNC_MODE_PUSH` 再 `SYNC_MODE_PULL`，各自 try/catch。

## 其他硬约束（来自官方文档）

- 多设备协同表模式下**不支持修改对端同步过来的数据**（UI/Repository 层只允许改本机行）
- 分布式表**不支持复合主键**（DDL 全部用单列 INTEGER PRIMARY KEY，关联表用唯一索引）
- 权限：`ohos.permission.DISTRIBUTED_DATASYNC`（已在 module.json5 声明，user_grant 需运行时申请）
- 分布式设备互联场景需设备组网（同账号/组网测试），模拟器单机无法验证真实同步，跨设备流程由 DevSyncMock 演示

## 测试运行方式（TDD 基建）

`hvigorw test` 走 LocalTest（previewer 本地单测）流程，该流程在此 hvigor 版本有 `.test` 脚手架拷贝缺陷（`intermediates/.test/testability/TestAbility.ets` 不生成）。
**改用设备端 instrumented 测试**：
`scripts/run-tests.ps1 [-TestClass 类名]` = assembleHap(ohosTest) → hdc install → `aa test`，结果解析 `OHOS_REPORT_RESULT`。
