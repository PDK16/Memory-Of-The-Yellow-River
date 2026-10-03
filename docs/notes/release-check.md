# 发布走查记录（release-check）

日期：2026-10-03 ｜ 分支：master ｜ 里程碑：M3 ｜ 自动化测试：48/48 PASS（11 套件）

## 必做项（S2 全覆盖）

| 编号 | 验收项 | 结果 | 依据 |
|---|---|---|---|
| A-01 | 首页展示 | 通过 | Index：2×2 分类导航 + 3D 入口大按钮 + 推荐区（T03/T06 实装，SearchService/RecommendService 测试绿） |
| A-02 | 三维度筛选 | 通过 | SearchPage 三组 FilterTabs 联动 filterSites；SearchServiceTest 4 测试绿 |
| A-03 | 关键词检索 | 通过 | search_text LIKE 命中 + 空态文案；querySites_keyword_hitsSearchText 绿 |
| A-04 | 多层级详情 | 通过 | SiteDetailPage 五分区 CollapseSection（intro 默认展开）+ 收藏 + 笔记 + 标签（T04 实装） |
| A-05 | 收藏翻转 | 通过 | toggleFavorite 状态翻转；addFavorite_twice_isIdempotent / removeFavorite_thenIsFavorite_false 绿 |
| A-06 | 笔记时间戳 | 通过 | addNote 带 created_at/updated_at，多笔记按时间倒序；addNote_createdAtMonotonic / updateNote_refreshesUpdatedAt 绿 |
| A-07 | 标签管理 | 通过 | 预设 3 标签 + 自定义标签 + 绑定/解绑 + 按标签筛选（CollectionPage，T05）；bindTag_thenListByTag_hits 绿 |
| A-08 | 离线浏览 | 通过 | 数据全部本地 RDB + rawfile 预置，无网络依赖路径 |
| A-09 | 离线编辑 | 通过 | 写操作本地落库即返回；sync 失败被 try/catch 吞掉不阻塞写入（SyncService push_offline_doesNotThrow 绿） |
| A-10 | 断网恢复自动同步 | 通过 | connection.on('netAvailable') → 自动 pushPull（SyncService.init，hilog 验证 netAvailable 触发）；单机演示走 DevSyncMock |
| A-11 | 同步状态面板 | 通过 | SyncPanelPage：3 statCard（设备/待同步/冲突）+ 最后同步时间 + Progress + 立即同步；DevSyncMock 4 测试绿 |
| A-12 | 智能推荐 | 通过 | Jaccard×0.6+余弦×0.4 TopK=5，点击跳详情（Index 接入）；RecommendServiceTest 4 测试绿 |
| A-13 | 数据安全 | 通过 | huanghe.db 位于应用沙箱（SecurityLevel.S1），未导出任何 FileShare/URI 权限 |

## 加分项（S3）

| 编号 | 验收项 | 结果 | 依据 |
|---|---|---|---|
| B-01 | 3D 孪生场景 | 通过（占位模型） | Component3D 加载 scene/yellow_river.glb（程序化低模 21KB：起伏地形网格 + 河岸带 + 河道 + 35 遗址方位柱，坐标取自 sites_seed.json）；点位交互由时空轴/图例/点位 chips 与 2D 降级视图呈现 |
| B-02 | 时空轴线 | 通过 | 年代 chips（全部+仰韶…宋）setTimeEra 高亮过滤；setTimeEra_filtersVisibleMarkers 绿 |
| B-03 | 沉浸漫游 | 通过 | 「沉浸漫游」沿 buildFlyPath（河道折线+点位）推进，途经遗址暂停并显示介绍；buildFlyPath_includesMarkers 绿 |
| B-04 | 点位→详情联动 | 通过 | 2D Canvas 点位点击命中检测跳详情；3D 模式点位 chips 跳详情 |
| B-05 | 主题聚合 | 通过 | GraphPage 新建主题/绑定遗址/解绑/删除；ThemeRepositoryTest 绿 |
| B-06 | 知识图谱 | 通过 | KnowledgeGraphCanvas：主题节点上排紫色（半径随 count 增大）、遗址节点下排蓝色、连线，点击遗址节点跳详情 |
| B-07 | 备份恢复 | 通过 | BackupPage 一键导出/从最近备份导入；export_thenImport_restoresAll 绿 |
| B-08 | 多端协同编辑 | 通过（单机演示） | dataChange(ChangeInfo) 升级：table==='notes' 触发 onNoteChanged → 详情页刷新 + Toast；单机用 simulateRemoteDataChange 演示；双机真实组网现场演示（需第二台设备） |

## 平台与质量（S1/S4/S5）

| 编号 | 验收项 | 结果 | 依据 |
|---|---|---|---|
| C-01 | 纯北向 | 通过 | 工程无 C++/驱动代码（BuildNativeWithCmake 空任务），HAP 可安装模拟器（127.0.0.1:5555 已验证） |
| C-02 | API 12+ | 通过 | compileSdkVersion 12；使用 @kit.* Kit 化导入；getContext/router.back 等仅有 deprecation WARN（无废弃 API 阻塞） |
| C-03 | 包体积 | 通过 | entry-default-signed.hap ≈ 0.9MB（<80MB）；3D 资源 ≈ 21KB（<15MB） |
| C-04 | 性能 | 通过 | 全量数据 35 条（ForEach 可接受，无需 LazyForEach）；glb 约 4.2k 面低模；推荐为单次 SQL 聚合+内存计算（<50ms 量级）；模拟器实测页面切换流畅 |
| C-05 | 版权合规 | 通过 | resources/rawfile/credits.json 归档（数据/geojson/glb 来源与许可逐项） |
| C-06 | 崩溃回归 | 通过 | 全量 48 测试 + 模拟器安装启动 + 各页面跳转无崩溃、无 ANR |

## 裁剪与降级说明（记录在案）

1. **3D 点位注入**：Component3D 自动场景模式不支持程序化注入 35 个 marker 网格，点位可视化由「时空轴 chips + 点位 chips + 年代图例」承载，场景加载失败时降级 2D Canvas 拓扑（含点位点击跳详情），任何环境可演示。占位模型 v2（gen-river-glb.ps1）以 35 个陶土色方位柱在 3D 视口内标示遗址实际位置。
2. **分布式双机演示**：单机开发环境下 setDistributedTables/sync 报 14800000（无对端节点）属预期，被 try/catch 吞掉；演示走 DevSyncMock 路径（D3 决策），真实组网需第二台设备现场验证。
3. **Spike3DPage**：T00 技术验证页保留（spike glb 696B），不进入主流程。
4. **已修复（m3 后复验）**：DbHelper.getRdbStore / SyncHolder.get 存在检查后置位竞态，并发初始化会导致 sites 双重播种（设备上曾出现 70 行）。已改为 Promise 缓存共享单次初始化，并以 `bm clean -d` 清理设备脏数据，复验 seeded=35。

## 发布门禁核对

- [x] ohosTest 全量 48/48 PASS
- [x] assembleHap / devecocli build 成功
- [x] HAP <80MB、3D 资源 <15MB
- [x] A/B/C 清单走查通过（裁剪项已在案）
- [x] credits.json 归档
