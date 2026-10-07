"""One-off dev helper: prepare a local sqlite DB with tables + seed rows.

Usage (PowerShell):
  $env:DATABASE_URL='sqlite:///D:/MemoryOfTheYellowRiver/server/hhjy_dev.db'
  $env:AUTO_CREATE_TABLES='true'
  .venv/Scripts/python.exe prepare_dev_db.py
"""

import sys
from datetime import datetime
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from config import load_settings  # noqa: E402
from database import (Announcement, AssetManifest, User, VipPlan,  # noqa: E402
                      create_session_factory)
from security import hash_password  # noqa: E402

GLB_MD5 = '4dce23b71abcdcc7dba68f771747b596'
GLB_SIZE = 163812

ANNOUNCEMENTS = [
    ('欢迎使用黄河记忆',
     '黄河记忆带你纵览仰韶至宋代 35 处黄河流域遗址，支持收藏、笔记与知识图谱。当前为首个云端增强版本。',
     '2026-10-01 09:00:00'),
    ('3D 数字孪生场景全新升级',
     '基于真实 GeoJSON 河道数据重新生成 3D 地形，新增年代配色遗址方位柱，欢迎进入数字孪生空间体验沉浸漫游。',
     '2026-10-07 10:00:00'),
    ('数据来源与版权说明',
     '遗址数据、河道 GeoJSON 与图片素材的来源及许可详见「设置-数据来源」页面。',
     '2026-09-20 12:00:00'),
]

VIP_PLANS = [
    ('体验会员', 6.00, 30, '["高清遗址图集", "AI 智能推荐（每日 20 次）"]'),
    ('年费会员', 68.00, 365,
     '["高清遗址图集", "AI 智能推荐（不限次）", "3D 漫游高清纹理", "专属知识图谱主题"]'),
    ('终身会员', 198.00, 36500,
     '["年费会员全部权益", "后续新增场景免费", "优先参与新功能内测"]'),
]


def main():
    settings = load_settings()
    factory = create_session_factory(settings)
    db = factory()

    if db.query(AssetManifest).filter_by(version=3).one_or_none() is None:
        db.add(AssetManifest(
            version=3,
            glb_url='assets/v3/yellow_river_v3.glb',
            geojson_url='assets/v3/yellow_river.geojson',
            md5=GLB_MD5,
            size_bytes=GLB_SIZE,
        ))
        db.commit()
        print('manifest row inserted')
    else:
        print('manifest row already present')

    if db.query(Announcement).count() == 0:
        for title, content, publish_at in ANNOUNCEMENTS:
            db.add(Announcement(title=title, content=content,
                                publish_at=datetime.fromisoformat(publish_at),
                                status=1))
        db.commit()
        print(f'{len(ANNOUNCEMENTS)} announcements inserted')
    else:
        print('announcements already present')

    if db.query(VipPlan).count() == 0:
        for name, price, days, benefits in VIP_PLANS:
            db.add(VipPlan(name=name, price=price, duration_days=days,
                           benefits=benefits))
        db.commit()
        print(f'{len(VIP_PLANS)} vip plans inserted')
    else:
        print('vip plans already present')

    if db.query(User).filter_by(username='demo').one_or_none() is None:
        db.add(User(username='demo', password_hash=hash_password('huanghe2026')))
        db.commit()
        print('demo user inserted (password: huanghe2026)')
    else:
        print('demo user already present')

    db.close()


if __name__ == '__main__':
    main()
