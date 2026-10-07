-- 黄河记忆 · 业务库种子数据
USE hhjy_business;

-- 公告（3 条示例）
INSERT INTO announcements (title, content, publish_at, status) VALUES
('欢迎使用黄河记忆', '黄河记忆带你纵览仰韶至宋代 35 处黄河流域遗址，支持收藏、笔记与知识图谱。当前为首个云端增强版本。', '2026-10-01 09:00:00', 1),
('3D 数字孪生场景全新升级', '基于真实 GeoJSON 河道数据重新生成 3D 地形，新增年代配色遗址方位柱，欢迎进入数字孪生空间体验沉浸漫游。', '2026-10-07 10:00:00', 1),
('数据来源与版权说明', '遗址数据、河道 GeoJSON 与图片素材的来源及许可详见「设置-数据来源」页面。', '2026-09-20 12:00:00', 1);

-- VIP 套餐（3 档）
INSERT INTO vip_plans (name, price, duration_days, benefits) VALUES
('体验会员', 6.00, 30, '["高清遗址图集", "AI 智能推荐（每日 20 次）"]'),
('年费会员', 68.00, 365, '["高清遗址图集", "AI 智能推荐（不限次）", "3D 漫游高清纹理", "专属知识图谱主题"]'),
('终身会员', 198.00, 36500, '["年费会员全部权益", "后续新增场景免费", "优先参与新功能内测"]');

-- 3D 资产清单（登记 Phase 1 管线产物 v3）
INSERT INTO asset_manifest (version, glb_url, geojson_url, md5, size_bytes) VALUES
(3, 'assets/v3/yellow_river_v3.glb', 'assets/v3/yellow_river.geojson',
 '4dce23b71abcdcc7dba68f771747b596', 163812);

-- 演示账号（密码均为 huanghe2026，bcrypt 哈希由服务端注册接口同款算法生成；
-- 首次部署后请通过 POST /auth/register 创建真实账号，此演示行可删除）
-- 明文占位，服务端启动时若发现 sentinel 值会自动改写为 bcrypt 哈希
INSERT INTO users (username, password_hash) VALUES
('demo', '$2b$12$REPLACE_VIA_SERVER_STARTUP_HASH');
