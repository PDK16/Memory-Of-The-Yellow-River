-- 黄河记忆 · 业务数据库（业务数据与用户隐私分离原则）
-- 业务数据：账号 / 公告 / VIP / 3D 资产清单
-- 用户隐私数据（笔记/收藏/标签）仅存于 App 本地 RDB，不入此库
--
-- 初始化方式（二选一）：
--   Docker:  docker compose up -d   （自动执行本目录 *.sql）
--   手动:    mysql -uroot -p < schema.sql && mysql -uroot -p hhjy_business < seed.sql

CREATE DATABASE IF NOT EXISTS hhjy_business
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_unicode_ci;

USE hhjy_business;

-- ---------------------------------------------------------------------------
-- 用户账号
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS users (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  username      VARCHAR(32)  NOT NULL,
  password_hash VARCHAR(100) NOT NULL COMMENT 'bcrypt',
  created_at    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uk_users_username (username)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------------
-- 公告
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS announcements (
  id         BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  title      VARCHAR(128) NOT NULL,
  content    TEXT         NOT NULL,
  publish_at DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  status     TINYINT      NOT NULL DEFAULT 1 COMMENT '0=下架 1=上架',
  KEY idx_announcements_status_publish (status, publish_at)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------------
-- VIP 套餐
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS vip_plans (
  id             BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  name           VARCHAR(64)   NOT NULL,
  price          DECIMAL(10,2) NOT NULL,
  duration_days  INT           NOT NULL COMMENT '会员时长，天数',
  benefits       TEXT          NOT NULL COMMENT '权益说明，JSON 数组字符串',
  UNIQUE KEY uk_vip_plans_name (name)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------------
-- 用户会员关系
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS user_membership (
  id        BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id   BIGINT UNSIGNED NOT NULL,
  plan_id   BIGINT UNSIGNED NOT NULL,
  start_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  expire_at DATETIME NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_user_membership_user (user_id, expire_at),
  CONSTRAINT fk_membership_user FOREIGN KEY (user_id) REFERENCES users (id),
  CONSTRAINT fk_membership_plan FOREIGN KEY (plan_id) REFERENCES vip_plans (id)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------------
-- 3D 资产清单（App 启动时拉取，比对 version/md5 决定是否下载）
-- url 存相对路径，由服务端按 OSS_BASE / 本地静态目录拼接完整地址
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS asset_manifest (
  id           BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  version      INT           NOT NULL,
  glb_url      VARCHAR(512)  NOT NULL,
  geojson_url  VARCHAR(512)  NOT NULL,
  md5          CHAR(32)      NOT NULL,
  size_bytes   BIGINT        NOT NULL,
  updated_at   DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP
                              ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uk_asset_manifest_version (version)
) ENGINE = InnoDB;
