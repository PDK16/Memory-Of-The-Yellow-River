
import argparse
import json
import sys
from pathlib import Path

SERVER_DIR = Path(__file__).resolve().parents[1]
PIPELINE_OUTPUT = SERVER_DIR / 'pipeline' / 'output'
STATIC_ASSETS = SERVER_DIR / 'static' / 'assets'
GEOJSON_SOURCE = (SERVER_DIR.parent / 'entry' / 'src' / 'main' / 'resources'
                  / 'rawfile' / 'geo' / 'yellow_river.geojson')


def _load_local_env() -> None:
    try:
        from dotenv import load_dotenv
        load_dotenv(SERVER_DIR / 'app' / '.env')
    except ImportError:
        pass


def load_pipeline_manifest():
    path = PIPELINE_OUTPUT / 'manifest.json'
    if not path.is_file():
        print('ERROR: %s not found; run server/pipeline/gen_glb.py first' % path,
              file=sys.stderr)
        sys.exit(1)
    return json.loads(path.read_text(encoding='utf-8'))


def publish_local(manifest: dict) -> Path:
    version_dir = STATIC_ASSETS / ('v%d' % manifest['version'])
    version_dir.mkdir(parents=True, exist_ok=True)
    glb_src = PIPELINE_OUTPUT / manifest['file']
    (version_dir / manifest['file']).write_bytes(glb_src.read_bytes())
    (version_dir / 'yellow_river.geojson').write_bytes(GEOJSON_SOURCE.read_bytes())
    print('local static published: %s' % version_dir)
    return version_dir


def publish_oss(manifest: dict) -> None:
    try:
        import oss2
    except ImportError:
        print('ERROR: oss2 not installed; pip install -r requirements.txt',
              file=sys.stderr)
        sys.exit(1)
    import os
    key_id = os.environ.get('OSS_ACCESS_KEY_ID', '')
    key_secret = os.environ.get('OSS_ACCESS_KEY_SECRET', '')
    endpoint = os.environ.get('OSS_ENDPOINT', '')
    bucket_name = os.environ.get('OSS_BUCKET', '')
    if not all([key_id, key_secret, endpoint, bucket_name]):
        print('ERROR: OSS_ACCESS_KEY_ID/SECRET/ENDPOINT/BUCKET must be set',
              file=sys.stderr)
        sys.exit(1)
    bucket = oss2.Bucket(oss2.Auth(key_id, key_secret), endpoint, bucket_name)
    version_dir = STATIC_ASSETS / ('v%d' % manifest['version'])
    uploads = [
        (version_dir / manifest['file'], 'assets/v%d/%s' % (manifest['version'], manifest['file'])),
        (version_dir / 'yellow_river.geojson', 'assets/v%d/yellow_river.geojson' % manifest['version']),
    ]
    for local, key in uploads:
        if not local.is_file():
            print('ERROR: %s missing; run with --local first' % local, file=sys.stderr)
            sys.exit(1)
        bucket.put_object_from_file(key, str(local))
        url = 'https://%s.%s/%s' % (bucket_name, endpoint, key)
        print('oss uploaded: %s -> %s' % (key, url))
    print('注意：请在 OSS 控制台为该 Bucket 配置 CORS（放行 App 的读取请求）与公共读')


def register_manifest(manifest: dict) -> None:
    import os
    import re
    url = os.environ.get('DATABASE_URL', '')
    if not url.startswith('mysql'):
        print('ERROR: --register needs DATABASE_URL (mysql+pymysql://...)', file=sys.stderr)
        sys.exit(1)
    try:
        import pymysql
    except ImportError:
        print('ERROR: pymysql not installed', file=sys.stderr)
        sys.exit(1)
    m = re.match(r'mysql\+pymysql://([^:]+):([^@]+)@([^:/]+)(?::(\d+))?/([^?]+)',
                 url)
    if not m:
        print('ERROR: cannot parse DATABASE_URL', file=sys.stderr)
        sys.exit(1)
    user, password, host, port, dbname = m.group(1), m.group(2), m.group(3), \
        int(m.group(4) or 3306), m.group(5)
    conn = pymysql.connect(host=host, port=port, user=user, password=password,
                           database=dbname, charset='utf8mb4')
    try:
        with conn.cursor() as cur:
            cur.execute(
                'INSERT INTO asset_manifest (version, glb_url, geojson_url, md5, size_bytes) '
                'VALUES (%s, %s, %s, %s, %s) '
                'ON DUPLICATE KEY UPDATE glb_url=VALUES(glb_url), '
                'geojson_url=VALUES(geojson_url), md5=VALUES(md5), '
                'size_bytes=VALUES(size_bytes)',
                (manifest['version'],
                 'assets/v%d/%s' % (manifest['version'], manifest['file']),
                 'assets/v%d/yellow_river.geojson' % manifest['version'],
                 manifest['md5'], manifest['size_bytes']))
        conn.commit()
        print('asset_manifest registered: version=%d md5=%s'
              % (manifest['version'], manifest['md5']))
    finally:
        conn.close()


def main():
    ap = argparse.ArgumentParser(description='Publish twin-scene assets')
    ap.add_argument('--local', action='store_true', help='copy to server/static/assets/')
    ap.add_argument('--oss', action='store_true', help='upload to Aliyun OSS')
    ap.add_argument('--register', action='store_true',
                    help='upsert asset_manifest row in MySQL')
    args = ap.parse_args()
    if not (args.local or args.oss or args.register):
        ap.print_help()
        return 1
    _load_local_env()
    manifest = load_pipeline_manifest()
    if args.local:
        publish_local(manifest)
    if args.oss:
        publish_oss(manifest)
    if args.register:
        register_manifest(manifest)
    return 0


if __name__ == '__main__':
    sys.exit(main())
