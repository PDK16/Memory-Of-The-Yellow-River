"""Router factory: builds all API routers bound to settings + session factory.

Routers are created via factories so tests can assemble the app against an
in-memory SQLite database with custom settings.
"""

import json
import random
import re
from datetime import datetime, timedelta

from fastapi import APIRouter, Depends, Header, HTTPException
from sqlalchemy import delete, select
from sqlalchemy.orm import Session, sessionmaker

from ai_chat_service import AiChatService, AiChatUnavailable
from config import Settings, absolute_asset_url
from database import (Announcement, AssetManifest, EmailCode, SiteVideo, User,
                      UserChatMessage, UserFavorite, UserMembership,
                      UserNotificationDelete, UserSiteTag, UserTag, UserTheme,
                      VipPlan, get_db)
from mailer import send_code_email, smtp_configured
from recommend_service import RecommendService, RecommendUnavailable
from schemas import (AiChatIn, AiChatOut, AnnouncementOut, AssetLatestOut,
                     ChatHistoryIn, ChatHistoryMessage, EmailBindIn,
                     EmailLoginIn, EmailRegisterIn, EmailSendIn,
                     EmailSendOut, GENDERS, GuideModerationIn,
                     GuideModerationOut, LoginIn, MembershipOut,
                     PasswordChangeIn, PasswordResetIn, PasswordVerifyIn,
                     ProfileUpdate, PurchaseIn, RecommendIn, RecommendItem,
                     RecommendOut, RegisterIn, SiteVideoOut, SyncFavoritesIn,
                     SyncNotificationDeletesIn, SyncThemesIn, TokenOut,
                     UploadSignIn, UploadSignOut, UserOut, UsernameChangeIn,
                     VipPlanOut)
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
    # 生成器依赖：FastAPI 在响应结束后会继续迭代执行 finally，
    # 确保 session 关闭、连接归还连接池（否则连接泄漏耗尽 QueuePool）。
    def dependency():
        db = factory()
        try:
            yield db
        finally:
            db.close()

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
        user = db.execute(
            select(User).where(User.username == body.username)
        ).scalar_one_or_none()
        if user is None and '@' in body.username:
            # 支持使用绑定邮箱 + 密码登录
            user = db.execute(
                select(User).where(User.email == body.username)
            ).scalar_one_or_none()
        if user is None or not verify_password(body.password, user.password_hash):
            raise HTTPException(status_code=401, detail='wrong username or password')
        token, expires_at = create_token(settings.jwt_secret, settings.jwt_expire_days,
                                         user.id, user.username)
        return TokenOut(token=token, expires_at=expires_at)

    @router.get('/me', response_model=UserOut)
    def me(user: User = Depends(require_user)):
        return user

    @router.put('/profile', response_model=UserOut)
    def update_profile(body: ProfileUpdate,
                       user: User = Depends(require_user),
                       db: Session = Depends(get_db_dep)):
        target = db.get(User, user.id)
        if target is None:
            raise HTTPException(status_code=401, detail='user not found')
        if body.nickname is not None:
            target.nickname = body.nickname.strip() or None
        if body.avatar_url is not None:
            target.avatar_url = body.avatar_url.strip() or None
        if body.gender is not None:
            if body.gender not in GENDERS:
                raise HTTPException(status_code=400, detail='invalid gender')
            target.gender = body.gender
        if body.birthday is not None:
            target.birthday = body.birthday
        db.commit()
        db.refresh(target)
        return target

    def _consume_email_code(db: Session, email: str, code: str) -> bool:
        row = db.execute(
            select(EmailCode)
            .where(EmailCode.email == email, EmailCode.code == code,
                   EmailCode.used == 0, EmailCode.expire_at > datetime.now())
            .order_by(EmailCode.id.desc())
        ).scalars().first()
        if row is None:
            return False
        row.used = 1
        db.commit()
        return True

    @router.post('/email/send', response_model=EmailSendOut)
    def email_send(body: EmailSendIn, db: Session = Depends(get_db_dep)):
        recent = db.execute(
            select(EmailCode).where(EmailCode.email == body.email)
            .order_by(EmailCode.created_at.desc())
        ).scalars().first()
        if recent is not None and datetime.now() - recent.created_at < timedelta(seconds=60):
            raise HTTPException(status_code=429, detail='发送过于频繁，请稍后再试')
        code = f'{random.randint(0, 999999):06d}'
        db.add(EmailCode(email=body.email, code=code,
                         expire_at=datetime.now() + timedelta(minutes=5)))
        db.commit()
        # 已配置 SMTP（如 QQ 邮箱）时真实发送验证码邮件
        if smtp_configured(settings):
            try:
                send_code_email(settings, body.email, code)
            except Exception:
                raise HTTPException(status_code=500, detail='邮件发送失败，请稍后重试')
        return EmailSendOut(sent=True,
                            dev_code=code if settings.code_dev_mode else None)

    @router.post('/email/login', response_model=TokenOut)
    def email_login(body: EmailLoginIn, db: Session = Depends(get_db_dep)):
        if not _consume_email_code(db, body.email, body.code):
            raise HTTPException(status_code=401, detail='验证码错误或已过期')
        user = db.execute(
            select(User).where(User.email == body.email)
        ).scalar_one_or_none()
        if user is None:
            raise HTTPException(status_code=404, detail='该邮箱未绑定账号')
        token, expires_at = create_token(settings.jwt_secret,
                                         settings.jwt_expire_days,
                                         user.id, user.username)
        return TokenOut(token=token, expires_at=expires_at)

    @router.post('/email/bind', response_model=UserOut)
    def email_bind(body: EmailBindIn, user: User = Depends(require_user),
                   db: Session = Depends(get_db_dep)):
        if not _consume_email_code(db, body.email, body.code):
            raise HTTPException(status_code=401, detail='验证码错误或已过期')
        other = db.execute(
            select(User).where(User.email == body.email)
        ).scalar_one_or_none()
        if other is not None and other.id != user.id:
            raise HTTPException(status_code=409, detail='该邮箱已被其他账号绑定')
        target = db.get(User, user.id)
        if target is None:
            raise HTTPException(status_code=401, detail='user not found')
        target.email = body.email
        db.commit()
        db.refresh(target)
        return target

    @router.put('/username', response_model=UserOut)
    def update_username(body: UsernameChangeIn,
                        user: User = Depends(require_user),
                        db: Session = Depends(get_db_dep)):
        target = db.get(User, user.id)
        if target is None:
            raise HTTPException(status_code=401, detail='user not found')
        new_name = body.username.strip()
        if new_name == target.username:
            return target
        exists = db.execute(
            select(User).where(User.username == new_name)
        ).scalar_one_or_none()
        if exists is not None:
            raise HTTPException(status_code=409, detail='该用户名已被使用')
        target.username = new_name
        db.commit()
        db.refresh(target)
        return target

    @router.post('/password/verify')
    def password_verify(body: PasswordVerifyIn, user: User = Depends(require_user)):
        if not verify_password(body.old_password, user.password_hash):
            raise HTTPException(status_code=401, detail='原密码错误')
        return {'ok': True}

    @router.post('/password/change', response_model=UserOut)
    def password_change(body: PasswordChangeIn,
                        user: User = Depends(require_user),
                        db: Session = Depends(get_db_dep)):
        if not verify_password(body.old_password, user.password_hash):
            raise HTTPException(status_code=401, detail='原密码错误')
        target = db.get(User, user.id)
        if target is None:
            raise HTTPException(status_code=401, detail='user not found')
        target.password_hash = hash_password(body.new_password)
        db.commit()
        db.refresh(target)
        return target

    @router.post('/password/reset')
    def password_reset(body: PasswordResetIn, db: Session = Depends(get_db_dep)):
        if not _consume_email_code(db, body.email, body.code):
            raise HTTPException(status_code=401, detail='验证码错误或已过期')
        user = db.execute(
            select(User).where(User.email == body.email)
        ).scalar_one_or_none()
        if user is None:
            raise HTTPException(status_code=404, detail='该邮箱未绑定账号')
        user.password_hash = hash_password(body.new_password)
        db.commit()
        return {'ok': True}

    @router.post('/email/register', response_model=UserOut, status_code=201)
    def email_register(body: EmailRegisterIn, db: Session = Depends(get_db_dep)):
        if not _consume_email_code(db, body.email, body.code):
            raise HTTPException(status_code=401, detail='验证码错误或已过期')
        exists = db.execute(
            select(User).where(User.email == body.email)
        ).scalar_one_or_none()
        if exists is not None:
            raise HTTPException(status_code=409, detail='该邮箱已注册')
        # 用户名取邮箱本地部分，清理非法字符；冲突时追加随机数字
        local = re.sub(r'[^A-Za-z0-9_]', '', body.email.split('@')[0])[:20]
        if len(local) < 2:
            local = f'u{local}' if local else 'user'
        username = local
        while db.execute(
                select(User).where(User.username == username)
        ).scalar_one_or_none() is not None:
            username = f'{local}{random.randint(1000, 9999)}'
        user = User(username=username, password_hash=hash_password(body.password),
                    email=body.email, nickname=local)
        db.add(user)
        db.commit()
        db.refresh(user)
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


def build_site_videos_router(factory: sessionmaker) -> APIRouter:
    """遗迹官方导览视频：GET /sites/videos（免鉴权，App 攻略 Tab 拉取后置顶展示）。"""
    router = APIRouter(prefix='/sites', tags=['sites'])
    get_db_dep = _db_dependency(factory)

    @router.get('/videos', response_model=list)
    def list_site_videos(db: Session = Depends(get_db_dep)):
        rows = db.execute(select(SiteVideo).order_by(SiteVideo.sort)).scalars().all()
        return [SiteVideoOut(site_id=r.site_id, name=r.name, title=r.title,
                             description=r.description,
                             video_url=r.video_url) for r in rows]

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


def build_ai_router(service: AiChatService) -> APIRouter:
    router = APIRouter(prefix='/ai', tags=['ai'])

    @router.post('/chat', response_model=AiChatOut)
    def chat(body: AiChatIn):
        history = [{'role': m.role, 'content': m.content} for m in body.messages]
        try:
            reply = service.chat(history)
        except AiChatUnavailable as exc:
            raise HTTPException(status_code=503, detail=str(exc))
        return AiChatOut(reply=reply, engine='mimo-rag')

    @router.post('/moderate', response_model=GuideModerationOut)
    def moderate(body: GuideModerationIn):
        """攻略发布前 AI 审核：不合规/失实返回 passed=False 及原因，服务不可用返回 503。"""
        try:
            result = service.moderate(body.title, body.content)
        except AiChatUnavailable as exc:
            raise HTTPException(status_code=503, detail=str(exc))
        return GuideModerationOut(
            passed=result['passed'],
            reason=result['reason'],
            engine='mimo',
        )

    return router


def build_sync_router(settings: Settings, factory: sessionmaker) -> APIRouter:
    """收藏 / 标签 / 图谱主题 / 通知删除状态 / AI 对话历史的云端同步。

    除对话历史为整体覆盖外，其余均为记录级 LWW（updated_at_ms 新者胜，
    相等时云端胜），删除以墓碑记录（deleted=1）表示，保证离线删除也能同步。
    """
    router = APIRouter(prefix='/sync', tags=['sync'])
    require_user = _require_user_factory(settings, factory)
    get_db_dep = _db_dependency(factory)

    def _ensure_tag(db: Session, user_id: int, name: str,
                    updated_at_ms: int) -> UserTag:
        tag = db.execute(
            select(UserTag).where(UserTag.user_id == user_id, UserTag.name == name)
        ).scalars().first()
        if tag is None:
            tag = UserTag(user_id=user_id, name=name, updated_at_ms=updated_at_ms)
            db.add(tag)
            db.flush()
        return tag

    @router.get('/favorites')
    def get_favorites(user: User = Depends(require_user),
                      db: Session = Depends(get_db_dep)):
        favs = db.execute(
            select(UserFavorite).where(UserFavorite.user_id == user.id)
        ).scalars().all()
        tag_rows = db.execute(
            select(UserTag).where(UserTag.user_id == user.id)
        ).scalars().all()
        tag_name_by_id = {t.id: t.name for t in tag_rows}
        binding_rows = db.execute(
            select(UserSiteTag).where(UserSiteTag.user_id == user.id)
        ).scalars().all()
        tags_by_site: dict = {}
        bound_tag_ids = set()
        for b in binding_rows:
            name = tag_name_by_id.get(b.tag_id)
            if name is None:
                continue
            tags_by_site.setdefault(b.site_id, []).append(name)
            bound_tag_ids.add(b.tag_id)
        favorite_records = []
        for f in sorted(favs, key=lambda r: r.site_id):
            favorite_records.append({
                'site_id': f.site_id,
                'created_at_ms': int(f.created_at.timestamp() * 1000)
                if f.created_at else None,
                'updated_at_ms': f.updated_at_ms or 0,
                'deleted': bool(f.deleted),
                'tags': sorted(set(tags_by_site.get(f.site_id, []))),
            })
        loose_tags = []
        for t in tag_rows:
            if t.id not in bound_tag_ids:
                loose_tags.append({
                    'name': t.name,
                    'updated_at_ms': t.updated_at_ms or 0,
                    'deleted': bool(t.deleted),
                })
        return {'favorites': favorite_records, 'loose_tags': loose_tags}

    @router.put('/favorites')
    def put_favorites(body: SyncFavoritesIn, user: User = Depends(require_user),
                      db: Session = Depends(get_db_dep)):
        try:
            for rec in body.favorites:
                existing = db.execute(
                    select(UserFavorite).where(UserFavorite.user_id == user.id,
                                               UserFavorite.site_id == rec.site_id)
                ).scalars().first()
                if existing is not None and (existing.updated_at_ms or 0) >= rec.updated_at_ms:
                    continue
                created = datetime.now()
                if rec.created_at_ms:
                    try:
                        created = datetime.fromtimestamp(rec.created_at_ms / 1000)
                    except (OSError, OverflowError, ValueError):
                        created = datetime.now()
                if existing is None:
                    existing = UserFavorite(user_id=user.id, site_id=rec.site_id,
                                            created_at=created,
                                            updated_at_ms=rec.updated_at_ms,
                                            deleted=1 if rec.deleted else 0)
                    db.add(existing)
                else:
                    existing.created_at = created
                    existing.updated_at_ms = rec.updated_at_ms
                    existing.deleted = 1 if rec.deleted else 0
                db.execute(delete(UserSiteTag).where(UserSiteTag.user_id == user.id,
                                                     UserSiteTag.site_id == rec.site_id))
                if not rec.deleted:
                    seen_names = set()
                    for name in rec.tags:
                        name = name.strip()
                        if not (1 <= len(name) <= 32) or name in seen_names:
                            continue
                        seen_names.add(name)
                        tag = _ensure_tag(db, user.id, name, rec.updated_at_ms)
                        db.add(UserSiteTag(user_id=user.id, tag_id=tag.id,
                                           site_id=rec.site_id))
            for rec in body.loose_tags:
                name = rec.name.strip()
                if not (1 <= len(name) <= 32):
                    continue
                existing = db.execute(
                    select(UserTag).where(UserTag.user_id == user.id,
                                          UserTag.name == name)
                ).scalars().first()
                if existing is not None and (existing.updated_at_ms or 0) >= rec.updated_at_ms:
                    continue
                if existing is None:
                    existing = UserTag(user_id=user.id, name=name,
                                       updated_at_ms=rec.updated_at_ms,
                                       deleted=1 if rec.deleted else 0)
                    db.add(existing)
                else:
                    existing.updated_at_ms = rec.updated_at_ms
                    existing.deleted = 1 if rec.deleted else 0
            db.commit()
        except Exception:
            db.rollback()
            raise
        return {'ok': True}

    @router.get('/themes')
    def get_themes(user: User = Depends(require_user),
                   db: Session = Depends(get_db_dep)):
        rows = db.execute(
            select(UserTheme).where(UserTheme.user_id == user.id)
        ).scalars().all()
        themes = []
        for r in sorted(rows, key=lambda x: x.client_id):
            try:
                sites = json.loads(r.sites or '[]')
            except Exception:
                sites = []
            themes.append({
                'client_id': r.client_id,
                'name': r.name,
                'description': r.description or '',
                'sites': sites,
                'updated_at_ms': r.updated_at_ms or 0,
                'deleted': bool(r.deleted),
            })
        return {'themes': themes}

    @router.put('/themes')
    def put_themes(body: SyncThemesIn, user: User = Depends(require_user),
                   db: Session = Depends(get_db_dep)):
        try:
            for rec in body.themes:
                existing = db.execute(
                    select(UserTheme).where(UserTheme.user_id == user.id,
                                            UserTheme.client_id == rec.client_id)
                ).scalars().first()
                if existing is not None and (existing.updated_at_ms or 0) >= rec.updated_at_ms:
                    continue
                if existing is None:
                    existing = UserTheme(user_id=user.id, client_id=rec.client_id,
                                         name=rec.name, description=rec.description,
                                         sites=json.dumps(sorted(set(rec.sites))),
                                         updated_at_ms=rec.updated_at_ms,
                                         deleted=1 if rec.deleted else 0)
                    db.add(existing)
                else:
                    existing.name = rec.name
                    existing.description = rec.description
                    existing.sites = json.dumps(sorted(set(rec.sites)))
                    existing.updated_at_ms = rec.updated_at_ms
                    existing.deleted = 1 if rec.deleted else 0
            db.commit()
        except Exception:
            db.rollback()
            raise
        return {'ok': True}

    @router.get('/notifications')
    def get_notification_deletes(user: User = Depends(require_user),
                                 db: Session = Depends(get_db_dep)):
        rows = db.execute(
            select(UserNotificationDelete)
            .where(UserNotificationDelete.user_id == user.id)
        ).scalars().all()
        return {'deleted': [
            {'announcement_id': r.announcement_id,
             'updated_at_ms': r.updated_at_ms or 0}
            for r in rows
        ]}

    @router.put('/notifications')
    def put_notification_deletes(body: SyncNotificationDeletesIn,
                                 user: User = Depends(require_user),
                                 db: Session = Depends(get_db_dep)):
        try:
            for rec in body.deleted:
                existing = db.execute(
                    select(UserNotificationDelete).where(
                        UserNotificationDelete.user_id == user.id,
                        UserNotificationDelete.announcement_id == rec.announcement_id)
                ).scalars().first()
                if existing is not None and (existing.updated_at_ms or 0) >= rec.updated_at_ms:
                    continue
                if existing is None:
                    db.add(UserNotificationDelete(user_id=user.id,
                                                  announcement_id=rec.announcement_id,
                                                  updated_at_ms=rec.updated_at_ms))
                else:
                    existing.updated_at_ms = rec.updated_at_ms
            db.commit()
        except Exception:
            db.rollback()
            raise
        return {'ok': True}

    @router.get('/chat')
    def get_chat(user: User = Depends(require_user),
                 db: Session = Depends(get_db_dep)):
        rows = db.execute(
            select(UserChatMessage).where(UserChatMessage.user_id == user.id)
            .order_by(UserChatMessage.id)
        ).scalars().all()
        return {'messages': [{'role': r.role, 'content': r.content} for r in rows]}

    @router.put('/chat')
    def put_chat(body: ChatHistoryIn, user: User = Depends(require_user),
                 db: Session = Depends(get_db_dep)):
        try:
            db.execute(delete(UserChatMessage).where(UserChatMessage.user_id == user.id))
            for m in body.messages:
                db.add(UserChatMessage(user_id=user.id, role=m.role, content=m.content))
            db.commit()
        except Exception:
            db.rollback()
            raise
        return {'ok': True}

    return router
