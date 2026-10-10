"""Router factory: builds all API routers bound to settings + session factory.

Routers are created via factories so tests can assemble the app against an
in-memory SQLite database with custom settings.
"""

import re
from datetime import datetime, timedelta

from fastapi import APIRouter, Depends, Header, HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session, sessionmaker

from config import Settings, absolute_asset_url
from database import Announcement, AssetManifest, User, UserMembership, VipPlan, get_db
from recommend_service import RecommendService, RecommendUnavailable
from schemas import (AnnouncementOut, AssetLatestOut, LoginIn, MembershipOut,
                     PurchaseIn, RecommendIn, RecommendItem, RecommendOut,
                     RegisterIn, TokenOut, UploadSignIn, UploadSignOut,
                     UserOut, VipPlanOut)
from security import create_token, hash_password, parse_token, verify_password

_OBJECT_KEY_RE = re.compile(r'^app/[A-Za-z0-9][A-Za-z0-9_\-./]*$')


def _require_user_factory(settings: Settings, factory: sessionmaker):
    """Return a FastAPI dependency that resolves the Bearer token to a User."""

    def require_user(authorization: str = Header(default='')) -> User:
        if not authorization.startswith('Bearer '):
            raise HTTPException(status_code=401, detail='missing bearer token')
        try:
            payload = parse_token(settings.jwt_secret, authorization[7:])
            user_id = int(payload['sub'])
        except Exception:
            raise HTTPException(status_code=401, detail='invalid or expired token')
        db: Session = next(get_db(factory))
        try:
            user = db.get(User, user_id)
        finally:
            db.close()
        if user is None:
            raise HTTPException(status_code=401, detail='user not found')
        return user

    return require_user


def _db_dependency(factory: sessionmaker):
    def dependency() -> Session:
        db = next(get_db(factory))
        try:
            return db
        except Exception:
            db.close()
            raise

    return dependency


def build_auth_router(settings: Settings, factory: sessionmaker) -> APIRouter:
    router = APIRouter(prefix='/auth', tags=['auth'])
    require_user = _require_user_factory(settings, factory)
    get_db_dep = _db_dependency(factory)

    @router.post('/register', response_model=UserOut, status_code=201)
    def register(body: RegisterIn, db: Session = Depends(get_db_dep)):
        exists = db.execute(select(User).where(User.username == body.username)).scalar_one_or_none()
        if exists is not None:
            raise HTTPException(status_code=409, detail='username already taken')
        user = User(username=body.username, password_hash=hash_password(body.password))
        db.add(user)
        db.commit()
        return user

    @router.post('/login', response_model=TokenOut)
    def login(body: LoginIn, db: Session = Depends(get_db_dep)):
        user = db.execute(select(User).where(User.username == body.username)).scalar_one_or_none()
        if user is None or not verify_password(body.password, user.password_hash):
            raise HTTPException(status_code=401, detail='wrong username or password')
        token, expires_at = create_token(settings.jwt_secret, settings.jwt_expire_days,
                                         user.id, user.username)
        return TokenOut(token=token, expires_at=expires_at)

    @router.get('/me', response_model=UserOut)
    def me(user: User = Depends(require_user)):
        return user

    return router


def build_announcements_router(factory: sessionmaker) -> APIRouter:
    router = APIRouter(prefix='/announcements', tags=['announcements'])
    get_db_dep = _db_dependency(factory)

    @router.get('', response_model=list)
    def list_announcements(db: Session = Depends(get_db_dep)):
        rows = db.execute(
            select(Announcement)
            .where(Announcement.status == 1)
            .order_by(Announcement.publish_at.desc())
        ).scalars().all()
        return [AnnouncementOut(id=r.id, title=r.title, content=r.content,
                                publish_at=r.publish_at) for r in rows]

    return router


def build_vip_router(settings: Settings, factory: sessionmaker) -> APIRouter:
    router = APIRouter(prefix='/vip', tags=['vip'])
    require_user = _require_user_factory(settings, factory)
    get_db_dep = _db_dependency(factory)

    @router.get('/plans', response_model=list)
    def plans(db: Session = Depends(get_db_dep)):
        rows = db.execute(select(VipPlan).order_by(VipPlan.price)).scalars().all()
        return [VipPlanOut(id=r.id, name=r.name, price=r.price,
                           duration_days=r.duration_days, benefits=r.benefits) for r in rows]

    @router.post('/purchase', response_model=MembershipOut)
    def purchase(body: PurchaseIn, user: User = Depends(require_user),
                 db: Session = Depends(get_db_dep)):
        plan = db.get(VipPlan, body.plan_id)
        if plan is None:
            raise HTTPException(status_code=404, detail='plan not found')
        start = datetime.now()
        expire = start + timedelta(days=plan.duration_days)
        membership = UserMembership(user_id=user.id, plan_id=plan.id,
                                    start_at=start, expire_at=expire)
        db.add(membership)
        db.commit()
        return MembershipOut(plan_name=plan.name, start_at=start,
                             expire_at=expire, active=True)

    @router.get('/me', response_model=MembershipOut)
    def my_membership(user: User = Depends(require_user),
                      db: Session = Depends(get_db_dep)):
        row = db.execute(
            select(UserMembership)
            .where(UserMembership.user_id == user.id)
            .order_by(UserMembership.expire_at.desc())
        ).scalars().first()
        if row is None:
            raise HTTPException(status_code=404, detail='no membership')
        plan = db.get(VipPlan, row.plan_id)
        return MembershipOut(plan_name=plan.name if plan else '',
                             start_at=row.start_at, expire_at=row.expire_at,
                             active=row.expire_at > datetime.now())

    return router


def build_assets_router(settings: Settings, factory: sessionmaker) -> APIRouter:
    router = APIRouter(prefix='/assets', tags=['assets'])
    get_db_dep = _db_dependency(factory)
    require_user = _require_user_factory(settings, factory)

    @router.get('/latest', response_model=AssetLatestOut)
    def latest(db: Session = Depends(get_db_dep)):
        row = db.execute(
            select(AssetManifest).order_by(AssetManifest.version.desc())
        ).scalars().first()
        if row is None:
            raise HTTPException(status_code=404, detail='no asset published')
        return AssetLatestOut(
            version=row.version,
            glb_url=absolute_asset_url(settings.assets_base_url, row.glb_url),
            geojson_url=absolute_asset_url(settings.assets_base_url, row.geojson_url),
            md5=row.md5,
            size_bytes=row.size_bytes,
            updated_at=row.updated_at,
        )

    @router.post('/upload-sign', response_model=UploadSignOut)
    def upload_sign(body: UploadSignIn, user: User = Depends(require_user)):
        """Issue a presigned OSS PUT URL so the app can upload without AK/SK."""
        key = body.object_key
        if not _OBJECT_KEY_RE.match(key) or '..' in key:
            raise HTTPException(status_code=400, detail='object_key must look like app/...')
        if not (settings.oss_key_id and settings.oss_key_secret
                and settings.oss_endpoint and settings.oss_bucket):
            raise HTTPException(status_code=503, detail='oss not configured')
        import oss2  # lazy import: server core must run without oss2 installed
        endpoint = settings.oss_endpoint
        if not endpoint.startswith('http'):
            endpoint = 'https://' + endpoint
        bucket = oss2.Bucket(oss2.Auth(settings.oss_key_id, settings.oss_key_secret),
                             endpoint, settings.oss_bucket)
        put_url = bucket.sign_url('PUT', key, 600,
                                  headers={'Content-Type': body.content_type},
                                  slash_safe=True)
        public_url = '%s/%s' % (
            'https://%s.%s' % (settings.oss_bucket, settings.oss_endpoint.rstrip('/')), key)
        return UploadSignOut(put_url=put_url, public_url=public_url)

    return router


def build_recommend_router(service: RecommendService) -> APIRouter:
    router = APIRouter(tags=['recommend'])

    @router.post('/recommend', response_model=RecommendOut)
    def recommend(body: RecommendIn):
        try:
            items = service.recommend(body.liked_site_ids, body.top_n)
        except RecommendUnavailable as exc:
            raise HTTPException(status_code=503, detail=str(exc))
        return RecommendOut(
            engine='mimo',
            items=[RecommendItem(**item) for item in items],
        )

    return router
