"""Server configuration loaded from environment / .env."""

import os
from dataclasses import dataclass
from pathlib import Path

try:
    from dotenv import load_dotenv
    load_dotenv(Path(__file__).resolve().parent / '.env')
except ImportError:
    pass

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_SITES_SEED = REPO_ROOT / 'entry' / 'src' / 'main' / 'resources' / 'rawfile' / 'sites_seed.json'
LOCAL_STATIC_DIR = Path(__file__).resolve().parents[1] / 'static' / 'assets'


@dataclass(frozen=True)
class Settings:
    database_url: str
    jwt_secret: str
    jwt_expire_days: int
    assets_base_url: str
    mimo_base_url: str
    mimo_api_key: str
    mimo_model: str
    sites_seed_path: Path
    auto_create_tables: bool
    oss_key_id: str
    oss_key_secret: str
    oss_endpoint: str
    oss_bucket: str


def load_settings() -> Settings:
    return Settings(
        database_url=os.environ.get(
            'DATABASE_URL',
            'mysql+pymysql://root:hhjy_root_2026@127.0.0.1:3306/hhjy_business?charset=utf8mb4'),
        jwt_secret=os.environ.get('JWT_SECRET', 'hhjy-dev-secret'),
        jwt_expire_days=int(os.environ.get('JWT_EXPIRE_DAYS', '7')),
        assets_base_url=os.environ.get('ASSETS_BASE_URL', 'http://127.0.0.1:8000/'),
        mimo_base_url=os.environ.get('MIMO_BASE_URL', ''),
        mimo_api_key=os.environ.get('MIMO_API_KEY', ''),
        mimo_model=os.environ.get('MIMO_MODEL', ''),
        sites_seed_path=Path(os.environ.get('SITES_SEED_PATH', str(DEFAULT_SITES_SEED))),
        auto_create_tables=os.environ.get('AUTO_CREATE_TABLES', '').lower() == 'true',
        oss_key_id=os.environ.get('OSS_ACCESS_KEY_ID', ''),
        oss_key_secret=os.environ.get('OSS_ACCESS_KEY_SECRET', ''),
        oss_endpoint=os.environ.get('OSS_ENDPOINT', ''),
        oss_bucket=os.environ.get('OSS_BUCKET', ''),
    )


def absolute_asset_url(base_url: str, relative_url: str) -> str:
    return base_url.rstrip('/') + '/' + relative_url.lstrip('/')
