"""API tests running against an in-memory SQLite database (no MySQL needed).

Covers: auth happy path + failures, announcements filtering, VIP purchase
flow, asset manifest URL composition, and the Mimo-unconfigured 503 degrade
path required by the release plan.
"""

import sys
from datetime import datetime
from pathlib import Path

import pytest

APP_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(APP_DIR))

from fastapi.testclient import TestClient  # noqa: E402

from config import Settings  # noqa: E402
from database import Announcement, AssetManifest, VipPlan  # noqa: E402
from main import create_app  # noqa: E402
from recommend_service import RecommendService, SiteCorpus  # noqa: E402

SITES_SEED = APP_DIR.parents[1] / 'entry' / 'src' / 'main' / 'resources' / 'rawfile' / 'sites_seed.json'


def make_settings(**overrides) -> Settings:
    values = dict(
        database_url='sqlite+pysqlite:///:memory:',
        jwt_secret='test-secret',
        jwt_expire_days=1,
        assets_base_url='http://test.local/',
        mimo_base_url='',
        mimo_api_key='',
        mimo_model='',
        sites_seed_path=SITES_SEED,
        knowledge_base_url='',  # 测试环境不拉取云端知识库，直接用随包种子
        auto_create_tables=True,
        oss_key_id='',
        oss_key_secret='',
        oss_endpoint='',
        oss_bucket='',
        code_dev_mode=True,
        smtp_host='',
        smtp_port=465,
        smtp_user='',
        smtp_pass='',
        smtp_use_ssl=True,
    )
    values.update(overrides)
    return Settings(**values)


@pytest.fixture
def client():
    app = create_app(make_settings())
    factory = app.state.session_factory
    db = factory()
    db.add(Announcement(title='上线公告', content='欢迎', status=1,
                        publish_at=datetime(2026, 10, 1, 9, 0, 0)))
    db.add(Announcement(title='已下架公告', content='隐藏', status=0,
                        publish_at=datetime(2026, 10, 2, 9, 0, 0)))
    db.add(VipPlan(name='体验会员', price=6.0, duration_days=30, benefits='[]'))
    db.add(AssetManifest(version=3, glb_url='assets/v3/yellow_river_v3.glb',
                         geojson_url='assets/v3/yellow_river.geojson',
                         md5='a' * 32, size_bytes=163812))
    db.commit()
    db.close()
    with TestClient(app) as c:
        yield c


def register_and_login(c, username='alice', password='secret123'):
    r = c.post('/auth/register', json={'username': username, 'password': password})
    assert r.status_code == 201
    r = c.post('/auth/login', json={'username': username, 'password': password})
    assert r.status_code == 200
    return r.json()['token']


def test_health(client):
    r = client.get('/health')
    assert r.status_code == 200
    assert r.json()['status'] == 'ok'
    assert r.json()['recommend_available'] is False


def test_register_login_me(client):
    token = register_and_login(client)
    r = client.get('/auth/me', headers={'Authorization': f'Bearer {token}'})
    assert r.status_code == 200
    assert r.json()['username'] == 'alice'


def test_register_duplicate(client):
    register_and_login(client)
    r = client.post('/auth/register', json={'username': 'alice', 'password': 'secret123'})
    assert r.status_code == 409


def test_login_wrong_password(client):
    register_and_login(client)
    r = client.post('/auth/login', json={'username': 'alice', 'password': 'wrong!!!'})
    assert r.status_code == 401


def test_me_without_token(client):
    assert client.get('/auth/me').status_code == 401


def test_announcements_only_published(client):
    r = client.get('/announcements')
    assert r.status_code == 200
    items = r.json()
    assert len(items) == 1
    assert items[0]['title'] == '上线公告'


def test_vip_flow(client):
    r = client.get('/vip/plans')
    assert r.status_code == 200
    plans = r.json()
    assert len(plans) == 1 and plans[0]['name'] == '体验会员'

    # purchase requires auth
    assert client.post('/vip/purchase', json={'plan_id': plans[0]['id']}).status_code == 401

    token = register_and_login(client)
    r = client.post('/vip/purchase', json={'plan_id': plans[0]['id']},
                    headers={'Authorization': f'Bearer {token}'})
    assert r.status_code == 200
    body = r.json()
    assert body['plan_name'] == '体验会员' and body['active'] is True

    r = client.get('/vip/me', headers={'Authorization': f'Bearer {token}'})
    assert r.status_code == 200 and r.json()['active'] is True


def test_vip_purchase_unknown_plan(client):
    token = register_and_login(client)
    r = client.post('/vip/purchase', json={'plan_id': 999},
                    headers={'Authorization': f'Bearer {token}'})
    assert r.status_code == 404


def test_assets_latest(client):
    r = client.get('/assets/latest')
    assert r.status_code == 200
    body = r.json()
    assert body['version'] == 3
    assert body['glb_url'] == 'http://test.local/assets/v3/yellow_river_v3.glb'
    assert body['geojson_url'] == 'http://test.local/assets/v3/yellow_river.geojson'
    assert len(body['md5']) == 32


def test_assets_latest_empty():
    app = create_app(make_settings())
    with TestClient(app) as c:
        assert c.get('/assets/latest').status_code == 404


def test_recommend_503_when_mimo_unconfigured(client):
    r = client.post('/recommend', json={'liked_site_ids': [1, 2], 'top_n': 3})
    assert r.status_code == 503


def test_corpus_ids_match_seed_order():
    corpus = SiteCorpus(SITES_SEED)
    assert len(corpus.sites) == 35
    assert corpus.by_id[1]['name']  # seed order -> id 1
    assert corpus.by_id[35]['name']


def test_recommend_parses_llm_output():
    corpus = SiteCorpus(SITES_SEED)
    service = RecommendService(corpus, 'http://mimo.local/v1', 'k', 'm')
    content = '```json\n{"items":[{"site_id":3,"reason":"同为仰韶文化聚落"},{"site_id":1,"reason":"x"},{"site_id":999,"reason":"y"}]}\n```'
    items = service._parse_items(content, liked_ids=[1], top_n=3)
    ids = [i['site_id'] for i in items]
    assert 3 in ids and 1 not in ids and 999 not in ids
    assert all(i['name'] for i in items)


def auth_headers(c):
    token = register_and_login(c)
    return {'Authorization': f'Bearer {token}'}


def test_sync_favorites_lww(client):
    headers = auth_headers(client)
    t1, t2, t3 = 1760000000000, 1760000001000, 1760000002000
    body = {
        'favorites': [
            {'site_id': 1, 'created_at_ms': t1, 'updated_at_ms': t1,
             'deleted': False, 'tags': ['已去过']},
            {'site_id': 2, 'created_at_ms': t2, 'updated_at_ms': t2,
             'deleted': False, 'tags': []},
        ],
        'loose_tags': [{'name': '待实地探访', 'updated_at_ms': t2,
                        'deleted': False}],
    }
    assert client.put('/sync/favorites', json=body, headers=headers).status_code == 200
    data = client.get('/sync/favorites', headers=headers).json()
    assert len(data['favorites']) == 2
    fav1 = next(f for f in data['favorites'] if f['site_id'] == 1)
    assert fav1['tags'] == ['已去过'] and fav1['updated_at_ms'] == t1
    assert fav1['deleted'] is False
    assert data['loose_tags'][0]['name'] == '待实地探访'

    # 过期时间戳的推送被忽略（LWW：旧不覆盖新）
    stale = {'favorites': [{'site_id': 1, 'updated_at_ms': t1 - 1000,
                            'deleted': True, 'tags': []}],
             'loose_tags': []}
    client.put('/sync/favorites', json=stale, headers=headers)
    data = client.get('/sync/favorites', headers=headers).json()
    fav1 = next(f for f in data['favorites'] if f['site_id'] == 1)
    assert fav1['deleted'] is False

    # 更新的删除墓碑生效
    tomb = {'favorites': [{'site_id': 1, 'updated_at_ms': t3,
                           'deleted': True, 'tags': []}],
            'loose_tags': []}
    client.put('/sync/favorites', json=tomb, headers=headers)
    data = client.get('/sync/favorites', headers=headers).json()
    fav1 = next(f for f in data['favorites'] if f['site_id'] == 1)
    assert fav1['deleted'] is True and fav1['tags'] == []


def test_sync_themes_lww(client):
    headers = auth_headers(client)
    t1, t2 = 1760000000000, 1760000001000
    body = {'themes': [{'client_id': 'theme-abc', 'name': '仰韶之旅',
                        'description': 'd', 'sites': [2, 1, 2],
                        'updated_at_ms': t1, 'deleted': False}]}
    assert client.put('/sync/themes', json=body, headers=headers).status_code == 200
    data = client.get('/sync/themes', headers=headers).json()
    assert len(data['themes']) == 1
    assert data['themes'][0]['sites'] == [1, 2]  # 去重 + 排序
    assert data['themes'][0]['name'] == '仰韶之旅'

    # 旧时间戳忽略
    stale = {'themes': [{'client_id': 'theme-abc', 'name': '旧名',
                         'description': '', 'sites': [],
                         'updated_at_ms': t1 - 1000, 'deleted': True}]}
    client.put('/sync/themes', json=stale, headers=headers)
    data = client.get('/sync/themes', headers=headers).json()
    assert data['themes'][0]['name'] == '仰韶之旅'
    assert data['themes'][0]['deleted'] is False

    # 新时间戳覆盖
    fresh = {'themes': [{'client_id': 'theme-abc', 'name': '新名',
                         'description': '', 'sites': [3],
                         'updated_at_ms': t2, 'deleted': False}]}
    client.put('/sync/themes', json=fresh, headers=headers)
    data = client.get('/sync/themes', headers=headers).json()
    assert data['themes'][0]['name'] == '新名'
    assert data['themes'][0]['sites'] == [3]


def test_sync_notification_deletes(client):
    headers = auth_headers(client)
    t1, t2 = 1760000000000, 1760000001000
    body = {'deleted': [{'announcement_id': 1, 'updated_at_ms': t1}]}
    assert client.put('/sync/notifications', json=body,
                      headers=headers).status_code == 200
    data = client.get('/sync/notifications', headers=headers).json()
    assert data['deleted'] == [{'announcement_id': 1, 'updated_at_ms': t1}]

    # 追加第二条
    body2 = {'deleted': [{'announcement_id': 2, 'updated_at_ms': t2}]}
    client.put('/sync/notifications', json=body2, headers=headers)
    data = client.get('/sync/notifications', headers=headers).json()
    assert len(data['deleted']) == 2


def test_sync_requires_auth(client):
    assert client.get('/sync/favorites').status_code == 401
    assert client.put('/sync/favorites', json={}).status_code == 401
    assert client.get('/sync/themes').status_code == 401
    assert client.get('/sync/notifications').status_code == 401
