"""知识库发布管线：sites_seed.json（35 处遗址 RAG 全文资料）
-> 阿里云 OSS app/knowledge/sites_seed.json。

上传后任意设备部署的服务端通过 KNOWLEDGE_BASE_URL 从云端拉取同一份
知识库（服务端启动时 云端优先 -> 本地缓存 -> 随包种子 三级回退），
保证所有设备的 AI 问答基于一致且最新的遗址资料。

用法（PowerShell，项目任意目录）：
  python server/oss/upload_knowledge_base.py            自动模式：配置了 OSS 则上传
  python server/oss/upload_knowledge_base.py --force    内容相同时也覆盖上传

OSS 环境变量（与其他发布脚本共用，读取 server/app/.env）：
  OSS_ACCESS_KEY_ID / OSS_ACCESS_KEY_SECRET / OSS_ENDPOINT / OSS_BUCKET

请在 server/app/.env 中配置：
  KNOWLEDGE_BASE_URL=https://{bucket}.{endpoint}/app/knowledge/sites_seed.json
"""

import argparse
import json
import os
import sys
from pathlib import Path

SERVER_DIR = Path(__file__).resolve().parents[1]
APP_DIR = SERVER_DIR / 'app'
SITES_SEED = (SERVER_DIR.parent / 'entry' / 'src' / 'main' / 'resources'
              / 'rawfile' / 'sites_seed.json')
OSS_KEY = 'app/knowledge/sites_seed.json'


def _load_local_env() -> None:
    """加载 server/app/.env（gitignored），让 OSS 凭据免手动 export。"""
    try:
        from dotenv import load_dotenv
        load_dotenv(APP_DIR / '.env')
    except ImportError:
        pass


def _oss_configured() -> bool:
    return all(os.environ.get(k) for k in (
        'OSS_ACCESS_KEY_ID', 'OSS_ACCESS_KEY_SECRET',
        'OSS_ENDPOINT', 'OSS_BUCKET'))


def publish_oss(force: bool) -> str:
    try:
        import oss2
    except ImportError:
        print('ERROR: oss2 未安装; pip install oss2', file=sys.stderr)
        sys.exit(1)
    if not _oss_configured():
        print('ERROR: OSS_ACCESS_KEY_ID/SECRET/ENDPOINT/BUCKET 未配置', file=sys.stderr)
        sys.exit(1)
    if not SITES_SEED.is_file():
        print('ERROR: 知识库源文件不存在: %s' % SITES_SEED, file=sys.stderr)
        sys.exit(1)
    # 源数据合法性检查：必须是 35 条遗址记录
    data = json.loads(SITES_SEED.read_text(encoding='utf-8'))
    if not isinstance(data, list) or not data:
        print('ERROR: sites_seed.json 不是非空数组', file=sys.stderr)
        sys.exit(1)

    endpoint = os.environ['OSS_ENDPOINT']
    bucket_name = os.environ['OSS_BUCKET']
    bucket = oss2.Bucket(oss2.Auth(os.environ['OSS_ACCESS_KEY_ID'],
                                   os.environ['OSS_ACCESS_KEY_SECRET']),
                         endpoint, bucket_name)
    url = 'https://%s.%s/%s' % (bucket_name, endpoint, OSS_KEY)

    remote_md5 = None
    if not force and bucket.object_exists(OSS_KEY):
        import hashlib
        local_md5 = hashlib.md5(SITES_SEED.read_bytes()).hexdigest()
        remote = bucket.head_object(OSS_KEY)
        remote_md5 = getattr(remote, 'etag', '').strip('"').lower()
        if remote_md5 == local_md5:
            print('[跳过] OSS 知识库已是最新（md5=%s）: %s' % (local_md5, url))
            return url
    print('[上传] %s -> oss://%s/%s（%d 处遗址）' % (
        SITES_SEED.name, bucket_name, OSS_KEY, len(data)))
    bucket.put_object_from_file(OSS_KEY, str(SITES_SEED))
    print('oss uploaded: %s' % url)
    print('注意：请确认该对象为公共读，否则服务端无法拉取')
    return url


def main():
    ap = argparse.ArgumentParser(description='发布 RAG 知识库到阿里云 OSS')
    ap.add_argument('--force', action='store_true', help='内容相同也覆盖上传')
    args = ap.parse_args()

    _load_local_env()
    url = publish_oss(args.force)
    print('')
    print('请确认 server/app/.env 中已配置：')
    print('  KNOWLEDGE_BASE_URL=%s' % url)
    return 0


if __name__ == '__main__':
    sys.exit(main())
