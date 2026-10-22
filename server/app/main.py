"""黄河记忆业务服务器入口。

启动方式：
    cd server/app
    pip install -r requirements.txt
    copy .env.example .env    # 按需修改
    uvicorn main:app --host 0.0.0.0 --port 8000 --reload

App 端通过局域网访问 http://<本机IP>:8000/ 下的各端点。
"""

import logging
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from ai_chat_service import AiChatService
from config import LOCAL_STATIC_DIR, Settings, load_settings
from database import User, create_session_factory
from recommend_service import RecommendService, load_site_corpus
from routers import (build_ai_router, build_announcements_router,
                     build_assets_router, build_auth_router,
                     build_recommend_router, build_site_videos_router,
                     build_sync_router, build_vip_router)
from security import SENTINEL_HASH, hash_password

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger('hhjy.main')

DEMO_PASSWORD = 'huanghe2026'


def fix_demo_user_password(factory) -> None:
    """Rewrite the seed sentinel hash into a real bcrypt hash (idempotent)."""
    from sqlalchemy import select, update
    db = factory()
    try:
        rows = db.execute(select(User).where(User.password_hash == SENTINEL_HASH)).scalars().all()
        for user in rows:
            db.execute(update(User).where(User.id == user.id)
                       .values(password_hash=hash_password(DEMO_PASSWORD)))
        if rows:
            db.commit()
            logger.info('demo user password hash initialized (%d row)', len(rows))
    except Exception as exc:
        logger.warning('fix_demo_user_password skipped: %s', exc)
    finally:
        db.close()


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings or load_settings()

    @asynccontextmanager
    async def lifespan(app: FastAPI):
        fix_demo_user_password(app.state.session_factory)
        yield

    app = FastAPI(title='黄河记忆业务服务器', version='1.0.0', lifespan=lifespan)

    app.add_middleware(
        CORSMiddleware,
        allow_origins=['*'],
        allow_methods=['*'],
        allow_headers=['*'],
    )

    factory = create_session_factory(settings)
    app.state.settings = settings
    app.state.session_factory = factory

    # RAG 知识库：云端 OSS 优先 -> 本地缓存 -> 随包种子 三级回退，
    # 任意设备部署的服务端均拉取同一份云端遗址资料
    corpus = load_site_corpus(
        settings.knowledge_base_url,
        Path(__file__).resolve().parent / 'knowledge_cache.json',
        settings.sites_seed_path)
    recommend_service = RecommendService(corpus, settings.mimo_base_url,
                                         settings.mimo_api_key, settings.mimo_model)
    ai_chat_service = AiChatService(corpus, settings.mimo_base_url,
                                    settings.mimo_api_key, settings.mimo_model)

    app.include_router(build_auth_router(settings, factory))
    app.include_router(build_announcements_router(factory))
    app.include_router(build_site_videos_router(factory))
    app.include_router(build_vip_router(settings, factory))
    app.include_router(build_assets_router(settings, factory))
    app.include_router(build_recommend_router(recommend_service))
    app.include_router(build_ai_router(ai_chat_service))
    app.include_router(build_sync_router(settings, factory))

    if LOCAL_STATIC_DIR.is_dir():
        app.mount('/assets', StaticFiles(directory=str(LOCAL_STATIC_DIR)), name='assets')

    @app.get('/health')
    def health():
        return {'status': 'ok',
                'recommend_available': recommend_service.available}

    return app


app = create_app()
