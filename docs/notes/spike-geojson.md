# Spike: GeoJSON 解析器（Q3 结论冻结）

日期：2026-10-03 ｜ 实现：`entry/src/main/ets/common/utils/GeoJsonParser.ets` ｜ 测试：`entry/src/ohosTest/ets/test/GeoJsonParserTest.ets`

## 验证目标

`JSON.parse` + 手写提取能否满足 T02 地图渲染对 GeoJSON 线/面数据的解析需求。

## 结论

**Q3 结论：可行，已实现并通过设备端测试（5/5 PASS）。**

- `GeoPoint { lng, lat }`；`GeoJsonParser.parse(raw: string): GeoPoint[][]`
- 仅提取 `LineString` / `MultiLineString` / `Polygon`（Polygon 取外环，首尾重复点保留由调用方处理）
- 越界坐标（|lng|>180 或 |lat|>90）**跳过该点**，不丢弃整条线
- 解析失败（非法 JSON / 空 / 无有效 geometry）返回 `[]`，**不抛异常**

## ArkTS 实现要点（后续 Parser 复用此模式）

- `JSON.parse(raw) as GeoJsonRaw` 一次性转换到具名 raw model，再逐字段校验拷贝到严格模型
- 禁 `any`/`obj[key]` 动态取值；嵌套 coordinates 用 `number[][]`/`number[][][]` 明确类型逐层校验
- 所有入口 try/catch，错误经 hilog 记录后返回空结果（graceful failure）

## TDD 基线

本文件同时是项目首个 TDD 闭环：RED（module not found）→ 实现 → 设备端 GREEN。
测试运行方式见 `docs/notes/spike-rdb-distributed.md` 末节与 `scripts/run-tests.ps1`。
