"""遗迹官方导览视频发布管线：
桌面"遗址视频"文件夹 -> 阿里云 OSS / 内置服务器静态目录 -> MySQL site_videos 表。

35 个视频文件名（去 .mp4 后缀）与 sites_seed.json 中的遗迹名称一一对应，
按名称映射到 site_id（seed 顺序 1..35）。

用法（PowerShell，项目根目录或任意目录均可）：
  python server/oss/upload_site_videos.py
      自动模式：已配置 OSS 环境变量则直传 OSS，否则复制到本地静态目录；
      两种模式最后都会把 video_url 登记进 MySQL site_videos 表。
  python server/oss/upload_site_videos.py --local
      强制本地静态模式（内置服务器 /assets/site_videos/ 直接服务，无需 OSS）。
  python server/oss/upload_site_videos.py --oss
      强制 OSS 模式。
  python server/oss/upload_site_videos.py --force
      跳过"已存在则跳过"检查，强制重新上传/复制。
  python server/oss/upload_site_videos.py --videos "D:\\某个文件夹"
      指定视频源目录（默认桌面"遗址视频"）。

OSS 环境变量（仅 OSS 模式需要，与 /assets/upload-sign 共用）：
  OSS_ACCESS_KEY_ID / OSS_ACCESS_KEY_SECRET / OSS_ENDPOINT / OSS_BUCKET
  （建议 Bucket 开公共读；App 通过公网 https 链接直接播放）

本地静态模式的 video_url 存相对路径 assets/site_videos/{siteId}.mp4，
由 App 端按 SERVER_BASE 拼接完整地址，cpolar 隧道地址变化后无需重新登记。
"""

import argparse
import json
import os
import shutil
import sys
from pathlib import Path

SERVER_DIR = Path(__file__).resolve().parents[1]
APP_DIR = SERVER_DIR / 'app'
STATIC_ASSETS = SERVER_DIR / 'static' / 'assets'
SITES_SEED = (SERVER_DIR.parent / 'entry' / 'src' / 'main' / 'resources'
              / 'rawfile' / 'sites_seed.json')
def _default_video_dir() -> Path:
    """默认视频目录：兼容桌面重定向（PSAppDeployToolkit\\Desktop）与常规 Desktop。"""
    for candidate in (Path.home() / 'PSAppDeployToolkit' / 'Desktop' / '遗址视频',
                      Path.home() / 'Desktop' / '遗址视频'):
        if candidate.is_dir():
            return candidate
    return Path.home() / 'Desktop' / '遗址视频'


DEFAULT_VIDEO_DIR = _default_video_dir()
OSS_KEY_PREFIX = 'app/site_videos'


def _load_local_env() -> None:
    """加载 server/app/.env（gitignored），让 OSS/DB 凭据免手动 export。"""
    try:
        from dotenv import load_dotenv
        load_dotenv(APP_DIR / '.env')
    except ImportError:
        pass


def _oss_configured() -> bool:
    return all(os.environ.get(k) for k in (
        'OSS_ACCESS_KEY_ID', 'OSS_ACCESS_KEY_SECRET',
        'OSS_ENDPOINT', 'OSS_BUCKET'))


def load_site_mapping() -> dict:
    """sites_seed.json -> {遗迹名: (site_id, intro)}（顺序即 id，1..35）。"""
    data = json.loads(SITES_SEED.read_text(encoding='utf-8'))
    mapping = {}
    for idx, site in enumerate(data):
        mapping[site['name']] = (idx + 1, site.get('intro', ''))
    return mapping


def scan_videos(video_dir: Path, mapping: dict) -> list:
    """扫描视频目录，返回 [(site_id, name, intro, mp4路径)]，未匹配的文件打印警告。"""
    if not video_dir.is_dir():
        print('ERROR: 视频目录不存在: %s' % video_dir, file=sys.stderr)
        sys.exit(1)
    results = []
    for f in sorted(video_dir.glob('*.mp4')):
        stem = f.stem.strip()
        if stem not in mapping:
            print('WARN: 跳过未匹配文件（sites_seed.json 中无此遗迹名）: %s' % f.name)
            continue
        site_id, intro = mapping[stem]
        results.append((site_id, stem, intro, f))
    if not results:
        print('ERROR: 目录中没有可匹配的视频: %s' % video_dir, file=sys.stderr)
        sys.exit(1)
    return results


def publish_local(entries: list, force: bool) -> dict:
    """复制到 server/static/assets/site_videos/，返回 {site_id: 相对路径 url}。"""
    dest_dir = STATIC_ASSETS / 'site_videos'
    dest_dir.mkdir(parents=True, exist_ok=True)
    urls = {}
    for site_id, name, _intro, src in entries:
        dest = dest_dir / ('%d.mp4' % site_id)
        if dest.is_file() and not force and dest.stat().st_size == src.stat().st_size:
            print('  [跳过] %s 已存在: %s' % (name, dest.name))
        else:
            print('  [复制] %s -> %s (%.1f MB)' % (
                name, dest.name, src.stat().st_size / 1048576))
            shutil.copy2(str(src), str(dest))
        urls[site_id] = 'assets/site_videos/%d.mp4' % site_id
    return urls


def publish_oss(entries: list, force: bool) -> dict:
    """直传阿里云 OSS app/site_videos/{siteId}.mp4，返回 {site_id: 公网 https url}。"""
    try:
        import oss2
    except ImportError:
        print('ERROR: oss2 未安装; pip install oss2', file=sys.stderr)
        sys.exit(1)
    if not _oss_configured():
        print('ERROR: OSS_ACCESS_KEY_ID/SECRET/ENDPOINT/BUCKET 未配置', file=sys.stderr)
        sys.exit(1)
    endpoint = os.environ['OSS_ENDPOINT']
    bucket_name = os.environ['OSS_BUCKET']
    bucket = oss2.Bucket(oss2.Auth(os.environ['OSS_ACCESS_KEY_ID'],
                                   os.environ['OSS_ACCESS_KEY_SECRET']),
                         endpoint, bucket_name)
    urls = {}
    for site_id, name, _intro, src in entries:
        key = '%s/%d.mp4' % (OSS_KEY_PREFIX, site_id)
        if not force and bucket.object_exists(key):
            print('  [跳过] %s 已在 OSS: %s' % (name, key))
        else:
            print('  [上传] %s -> oss://%s/%s (%.1f MB)' % (
                name, bucket_name, key, src.stat().st_size / 1048576))
            bucket.put_object_from_file(key, str(src))
        urls[site_id] = 'https://%s.%s/%s' % (bucket_name, endpoint, key)
    print('注意：请确认 OSS Bucket 为公共读，否则 App 无法直接播放')
    return urls


def register(urls: dict, entries: list) -> None:
    """把 video_url 登记进 MySQL site_videos 表（按 site_id upsert）。"""
    sys.path.insert(0, str(APP_DIR))
    from config import load_settings  # noqa: E402
    from database import SiteVideo, create_session_factory  # noqa: E402

    settings = load_settings()
    factory = create_session_factory(settings)
    db = factory()
    try:
        # 表不存在时补建（AUTO_CREATE_TABLES 未开也生效）
        from database import Base
        from sqlalchemy import create_engine
        engine = create_engine(settings.database_url)
        SiteVideo.__table__.create(bind=engine, checkfirst=True)
        engine.dispose()

        for site_id, name, intro, src in entries:
            if site_id not in urls:
                continue
            row = db.query(SiteVideo).filter_by(site_id=site_id).one_or_none()
            if row is None:
                db.add(SiteVideo(
                    site_id=site_id, name=name,
                    title='%s · 官方导览' % name,
                    description=intro, video_url=urls[site_id],
                    size_bytes=src.stat().st_size, sort=site_id))
                print('  [登记] 新增 site_id=%d %s' % (site_id, name))
            else:
                row.name = name
                row.title = '%s · 官方导览' % name
                row.description = intro
                row.video_url = urls[site_id]
                row.size_bytes = src.stat().st_size
                row.sort = site_id
                print('  [登记] 更新 site_id=%d %s' % (site_id, name))
        db.commit()
        print('site_videos 登记完成，共 %d 条' % len(urls))
    finally:
        db.close()


def main():
    ap = argparse.ArgumentParser(description='发布遗迹官方导览视频')
    ap.add_argument('--videos', default=str(DEFAULT_VIDEO_DIR),
                    help='视频源目录（默认桌面"遗址视频"）')
    ap.add_argument('--oss', action='store_true', help='强制 OSS 直传')
    ap.add_argument('--local', action='store_true', help='强制本地静态目录')
    ap.add_argument('--force', action='store_true', help='强制重新上传/复制')
    args = ap.parse_args()

    _load_local_env()
    mapping = load_site_mapping()
    entries = scan_videos(Path(args.videos), mapping)
    print('匹配到 %d 个遗迹视频:' % len(entries))

    if args.oss and args.local:
        print('ERROR: --oss 与 --local 互斥', file=sys.stderr)
        return 1
    if args.oss:
        urls = publish_oss(entries, args.force)
    elif args.local:
        urls = publish_local(entries, args.force)
    elif _oss_configured():
        print('检测到 OSS 已配置，走 OSS 直传模式')
        urls = publish_oss(entries, args.force)
    else:
        print('OSS 未配置，走内置服务器本地静态模式（配好 OSS 凭据后重跑即可迁移上云）')
        urls = publish_local(entries, args.force)

    register(urls, entries)
    return 0


if __name__ == '__main__':
    sys.exit(main())
