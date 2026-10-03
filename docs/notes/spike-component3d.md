# Spike: Component3D 加载 GLB（Q2 结论冻结）

日期：2026-10-03 ｜ 验证代码：`entry/src/main/ets/pages/Spike3DPage.ets` ｜ 资产：`resources/rawfile/spike/spike_triangle.glb`（696 字节）

## 验证目标

1. `Component3D` 能否加载 rawfile 下的 `.glb`
2. `Scene.load()` 程序化加载是否报 GLTF 解析错误

## 结论

**Q2 结论：D2 方案可行——3D 用 `Component3D` + glb，不引入 Three.js。**

- 自动场景模式：`Component3D({ scene: $rawfile('spike/spike_triangle.glb') })` — 自带默认相机/光源/手势交互，渲染正常（截图：`C:\Users\12425\AppData\Local\Temp\deveco\spike_3d.png`）
- 程序化验证：`Scene.load($rawfile(...))` 返回 `Promise<Scene>`，resolve 正常，无 GLTF 解析报错
- T10 的 `yellow_river.glb` 直接复用自动场景模式（`environment`/`camera` 可后接自定义）

## GLB 资产生成方法（PowerShell 程序化生成，T10 复用）

1. GLB = 12 字节 header + JSON chunk + BIN chunk；JSON 必须补空格 padding 至 4 字节对齐，BIN 同理
2. **PowerShell 陷阱**：`byte[] += byte` 会把数组退化成 `Object[]`，最终只写出 73 字节。必须显式 `byte[]` 构造（`New-Object byte[] (n)` + `[Array]::Copy` 或 `[byte[]]($list.ToArray())`）
3. 校验：`glTF` magic + `glTF` 2.0 version + 总长度字段，写入后回读比对

## 注意

- `@ohos.arkui.component3d` / `Scene` 来自 `@kit.ArkGraphics3D`；`Component3D` 组件本身是全局组件（无需 import）
- 模拟器软渲染可用；真机性能更佳，T10 验收以模拟器为准
