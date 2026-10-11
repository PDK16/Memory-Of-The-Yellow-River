# 会话记录：MySQL 部署初始化（2026-10-09）

## 1. 背景

项目：`D:\yellow_river\Memory-Of-The-Yellow-River`（「黄河记忆」HarmonyOS App + FastAPI 业务服务器）
本次会话目标：已有 OSS、MySQL、已写好的 Python 服务器，规划并执行部署行动流程，本次先完成 MySQL 部分。

## 2. 全量代码阅读结论

- **App 端**（ArkTS/ArkUI，API 26）：12 个页面（首页/检索/详情/收藏/图谱/3D 孪生/同步面板/备份/登录/会员/数据来源/3D Spike），RDB 本地库（DbHelper 单例 + 8 张表），服务层含 JWT 加密存储（AES-256-GCM）、分布式同步、本地推荐（Jaccard+余弦）、云端业务封装、GLB 资产同步（MD5 校验、离线降级）。
- **Server 端**（FastAPI + SQLAlchemy）：auth（JWT+bcrypt）/ announcements / vip / assets / recommend（LangChain + Mimo，未配置时 503，App 自动降级本地算法），pytest 内存 SQLite 测试齐全。
- **管线**：`gen_glb.py` 纯标准库 GeoJSON→GLB 生成器；`sync_assets.py` 支持本地静态 / OSS / MySQL 清单注册。

## 3. 规划的行动流程

1. **阶段 1 MySQL 初始化**（本次已完成）
2. **阶段 2 服务器配置与启动**：`.env` → `uvicorn main:app --host 0.0.0.0 --port 8000` → 验证 `/health`、demo 登录、`/announcements`、`/vip/plans`、`/assets/latest`
3. **阶段 3 OSS 资产发布**：`gen_glb.py` 生成 GLB → `sync_assets.py --local --oss --register`（需 OSS 四个环境变量 + DATABASE_URL）→ OSS 控制台开公共读 + CORS → `ASSETS_BASE_URL` 切换为 OSS 公网地址
4. **阶段 4 App 端配置**：`Constants.ets` 的 `SERVER_BASE` 改为服务器可达地址；配置签名（docs/SIGNING.md）
5. **阶段 5 端到端验证**：公告显示、demo 登录、云端 AI 推荐（收藏后首页出现「云端 AI」标签）、VIP 购买、3D 孪生页显示「云端场景 v3」角标、断网降级路径

## 4. MySQL 部分执行记录（本次会话完成）

### 4.1 环境探测结果

| 检查项 | 结果 |
|---|---|
| Docker | 未安装（docker-compose.yml 方案不可用） |
| 本机 3306 端口 | 有 MySQL 在运行 |
| MySQL 版本 | 8.0.46（Community Server，安装于 `C:\Program Files\MySQL\MySQL Server 8.0\`） |
| mysql CLI | 不在 PATH，需用完整路径 `& "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe"` |
| root 密码 | 用户提供：`090807`（项目默认 `hhjy_root_2026` 不适用） |
| server/app | `.venv` 不存在、`requirements.txt` 存在、`.env` 不存在 |

### 4.2 执行的命令

```powershell
$MYSQL = "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe"

# 1) 建库建表
& $MYSQL -uroot -p090807 --default-character-set=utf8mb4 `
  -e "source D:/yellow_river/Memory-Of-The-Yellow-River/server/db/schema.sql"

# 2) 种子数据
& $MYSQL -uroot -p090807 --default-character-set=utf8mb4 `
  -e "source D:/yellow_river/Memory-Of-The-Yellow-River/server/db/seed.sql"

# 3) 验证
& $MYSQL -uroot -p090807 --default-character-set=utf8mb4 hhjy_business `
  -e "SHOW TABLES; SELECT COUNT(*) FROM users; ..."
```

### 4.3 验证结果

- 库 `hhjy_business` 创建成功，5 张表：`announcements`、`asset_manifest`、`user_membership`、`users`、`vip_plans`
- 种子数据：公告 3 条、VIP 套餐 3 档、资产清单 1 条（v3）、用户 1 个（demo）
- demo 账号 `password_hash` 为 sentinel 占位值 `$2b$12$REPLACE_VIA_SERVER_STAR...`，**服务端首次启动时由 `fix_demo_user_password()` 自动改写**为 `huanghe2026` 的 bcrypt 哈希，无需手动处理

### 4.4 生成的文件

`server/app/.env`（依据 `.env.example` 修改）：

```ini
DATABASE_URL=mysql+pymysql://root:090807@127.0.0.1:3306/hhjy_business?charset=utf8mb4
JWT_SECRET=hhjy-jwt-2026-x7q9x
JWT_EXPIRE_DAYS=7
ASSETS_BASE_URL=http://127.0.0.1:8000/   # 接入 OSS 后改为 OSS 公网地址
MIMO_BASE_URL=
MIMO_API_KEY=
MIMO_MODEL=
```

注意事项：
- `.env` 含真实密码，**切勿提交进仓库**（`.env.example` 中已有提醒，`.gitignore` 应已覆盖，可再确认）
- `ASSETS_BASE_URL` 当前指向本机静态目录，决定 App 从哪里下载 GLB；切 OSS 后必须同步修改

## 5. 待办（下一步）

- [ ] 启动 Python 服务器验证（先 `pip install -r requirements.txt` 建 venv，再 uvicorn 启动，curl `/health`）
- [ ] OSS 资产发布：`gen_glb.py` → `sync_assets.py --local --oss --register`（需 OSS_ACCESS_KEY_ID / SECRET / ENDPOINT / BUCKET）
- [ ] OSS 控制台：Bucket 公共读 + CORS 放行 GET
- [ ] `ASSETS_BASE_URL` 切换为 OSS 公网地址
- [ ] （可选）配置 MIMO 三项启用云端 AI 推荐
- [ ] App 端 `Constants.ets` SERVER_BASE 修改 + 签名配置
- [ ] 端到端验证清单（见阶段 5）
