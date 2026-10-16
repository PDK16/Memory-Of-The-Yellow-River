"""One-off dev helper: insert extra test announcements into the business DB.

Usage (PowerShell):
  .venv/Scripts/python.exe seed_test_announcements.py
"""

import sys
from datetime import datetime
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from config import load_settings  # noqa: E402
from database import Announcement, create_session_factory  # noqa: E402

TEST_ANNOUNCEMENTS = [
    ('【测试】AI 导游小黄河上线试运行',
     'AI 导游「小黄河」已上线试运行，可在首页悬浮球中随时唤醒。'
     '她能回答黄河流域遗址的历史、文化、地理问题，还支持多轮对话。'
     '试运行期间每日限 50 次，欢迎体验并反馈意见。',
     '2026-10-15 08:30:00'),
    ('【测试】国庆打卡活动获奖名单公示',
     '「我与黄河合个影」国庆打卡活动已结束，共收到投稿 1286 份。'
     '经评审，一等奖 1 名、二等奖 3 名、三等奖 10 名，完整名单见官方公众号。'
     '奖品将在 7 个工作日内寄出，请注意查收短信通知。',
     '2026-10-12 18:00:00'),
    ('【测试】遗址图集新增 200+ 高清史料图',
     '本次更新补齐了仰韶、龙山、二里头、殷墟四个文化期共 212 张高清史料图，'
     '均标注了出土信息与馆藏来源。会员可在遗址详情页「图集」标签页中查看原图。',
     '2026-10-10 09:45:00'),
    ('【测试】系统维护通知',
     '平台将于本周日 02:00-04:00 进行数据库升级维护，期间云同步、'
     'AI 问答与会员服务可能出现短暂不可用，本地收藏与笔记不受影响。',
     '2026-10-09 14:20:00'),
    ('【测试】短消息',
     '这是一条用于测试短内容展示效果的消息。',
     '2026-10-08 11:11:00'),
    ('【测试·二轮】知识图谱功能内测招募',
     '「黄河知识图谱」功能启动第二轮内测招募，本期开放 200 个名额。'
     '图谱将 35 处遗址的人物、文物、事件关联成网，支持关系漫游与时间轴回放。'
     '报名入口：我的-设置-内测体验。期待你的反馈！',
     '2026-10-16 10:00:00'),
    ('【测试·二轮】本周新增遗址：喇家遗址',
     '本周图集新增「喇家遗址」专题：位于青海民和的齐家文化遗址，'
     '因 4000 年前一场大地震与洪水被完整掩埋，被称为「东方庞贝」。'
     '已收录出土器物图 32 张、还原场景视频 1 部。',
     '2026-10-16 09:30:00'),
    ('【测试·二轮】夜间模式适配进展',
     '夜间深色模式已完成 80% 页面适配，剩余 3D 孪生空间与知识图谱页面正在调整，预计下周全量上线。',
     '2026-10-15 20:00:00'),
]


def main():
    settings = load_settings()
    factory = create_session_factory(settings)
    db = factory()

    inserted = 0
    for title, content, publish_at in TEST_ANNOUNCEMENTS:
        if db.query(Announcement).filter_by(title=title).one_or_none() is None:
            db.add(Announcement(title=title, content=content,
                                publish_at=datetime.fromisoformat(publish_at),
                                status=1))
            inserted += 1
    db.commit()

    total = db.query(Announcement).filter_by(status=1).count()
    print(f'{inserted} test announcements inserted, {total} published in total')

    db.close()


if __name__ == '__main__':
    main()
