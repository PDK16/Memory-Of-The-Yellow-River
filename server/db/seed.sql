-- 黄河记忆 · 业务库种子数据（幂等版：可重复执行，不产生重复行、不覆盖已初始化的业务数据）
-- 依赖 schema.sql 中的唯一键：uk_users_username / uk_vip_plans_name / uk_asset_manifest_version；
-- announcements 无唯一键，按 title 去重插入（保护管理员对种子公告的后续编辑不被覆盖）。
USE hhjy_business;

-- 公告（3 条示例）
INSERT INTO announcements (title, content, publish_at, status)
SELECT t.title, t.content, t.publish_at, t.status
FROM (
  SELECT '欢迎使用黄河记忆' AS title,
         '黄河记忆带你纵览仰韶至宋代 35 处黄河流域遗址，支持收藏、笔记与知识图谱。当前为首个云端增强版本。' AS content,
         '2026-10-01 09:00:00' AS publish_at, 1 AS status
  UNION ALL
  SELECT '3D 数字孪生场景全新升级',
         '基于真实 GeoJSON 河道数据重新生成 3D 地形，新增年代配色遗址方位柱，欢迎进入数字孪生空间体验沉浸漫游。',
         '2026-10-07 10:00:00', 1
  UNION ALL
  SELECT '数据来源与版权说明',
         '遗址数据、河道 GeoJSON 与图片素材的来源及许可详见「设置-数据来源」页面。',
         '2026-09-20 12:00:00', 1
) AS t
WHERE NOT EXISTS (
  SELECT 1 FROM announcements a WHERE a.title = t.title
);

-- VIP 套餐（3 档；同名原地更新，保持 id 稳定以维护 user_membership 外键）
INSERT INTO vip_plans (name, price, duration_days, benefits) VALUES
  ('体验会员', 6.00, 30, '["高清遗址图集", "AI 智能推荐（每日 20 次）"]'),
  ('年费会员', 68.00, 365, '["高清遗址图集", "AI 智能推荐（不限次）", "3D 漫游高清纹理", "专属知识图谱主题"]'),
  ('终身会员', 198.00, 36500, '["年费会员全部权益", "后续新增场景免费", "优先参与新功能内测"]')
AS new
ON DUPLICATE KEY UPDATE
  price = new.price,
  duration_days = new.duration_days,
  benefits = new.benefits;

-- 3D 资产清单（登记 Phase 1 管线产物 v3；同版本原地更新）
INSERT INTO asset_manifest (version, glb_url, geojson_url, md5, size_bytes) VALUES
  (3, 'assets/v3/yellow_river_v3.glb', 'assets/v3/yellow_river.geojson',
   '4dce23b71abcdcc7dba68f771747b596', 163812)
AS new
ON DUPLICATE KEY UPDATE
  glb_url = new.glb_url,
  geojson_url = new.geojson_url,
  md5 = new.md5,
  size_bytes = new.size_bytes;

-- 演示账号（明文口令 huanghe2026；此行为 sentinel 占位，服务端启动时自动改写为 bcrypt 哈希。
-- INSERT IGNORE：demo 已存在则跳过，绝不把已改写的真实哈希覆盖回 sentinel）
-- 首次部署后请通过 POST /auth/register 创建真实账号，此演示行可删除
INSERT IGNORE INTO users (username, password_hash) VALUES
  ('demo', '$2b$12$REPLACE_VIA_SERVER_STARTUP_HASH');
