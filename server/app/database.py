
from datetime import date, datetime
from typing import Generator, Optional

from sqlalchemy import (DECIMAL, BigInteger, CHAR, Date, DateTime, ForeignKey,
                        Integer, String, Text, UniqueConstraint, create_engine)
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column, sessionmaker

from config import Settings

PK = BigInteger().with_variant(Integer, 'sqlite')


class Base(DeclarativeBase):
    pass


class User(Base):
    __tablename__ = 'users'

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    username: Mapped[str] = mapped_column(String(32), unique=True)
    password_hash: Mapped[str] = mapped_column(String(100))
    nickname: Mapped[Optional[str]] = mapped_column(String(32), default=None)
    avatar_url: Mapped[Optional[str]] = mapped_column(String(512), default=None)
    gender: Mapped[Optional[str]] = mapped_column(String(8), default=None)
    birthday: Mapped[Optional[date]] = mapped_column(Date, default=None)
    email: Mapped[Optional[str]] = mapped_column(String(128), default=None)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=datetime.now)


class EmailCode(Base):
    __tablename__ = 'email_codes'

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    email: Mapped[str] = mapped_column(String(128), index=True)
    code: Mapped[str] = mapped_column(String(8))
    expire_at: Mapped[datetime] = mapped_column(DateTime)
    used: Mapped[int] = mapped_column(Integer, default=0)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=datetime.now)


class Announcement(Base):
    __tablename__ = 'announcements'

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    title: Mapped[str] = mapped_column(String(128))
    content: Mapped[str] = mapped_column(Text)
    publish_at: Mapped[datetime] = mapped_column(DateTime, default=datetime.now)
    status: Mapped[int] = mapped_column(Integer, default=1)


class VipPlan(Base):
    __tablename__ = 'vip_plans'

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    name: Mapped[str] = mapped_column(String(64), unique=True)
    price: Mapped[float] = mapped_column(DECIMAL(10, 2))
    duration_days: Mapped[int] = mapped_column(Integer)
    benefits: Mapped[str] = mapped_column(Text)


class UserMembership(Base):
    __tablename__ = 'user_membership'

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(ForeignKey('users.id'))
    plan_id: Mapped[int] = mapped_column(ForeignKey('vip_plans.id'))
    start_at: Mapped[datetime] = mapped_column(DateTime, default=datetime.now)
    expire_at: Mapped[datetime] = mapped_column(DateTime)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=datetime.now)


class AssetManifest(Base):
    __tablename__ = 'asset_manifest'

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    version: Mapped[int] = mapped_column(Integer, unique=True)
    glb_url: Mapped[str] = mapped_column(String(512))
    geojson_url: Mapped[str] = mapped_column(String(512))
    md5: Mapped[str] = mapped_column(CHAR(32))
    size_bytes: Mapped[int] = mapped_column(BigInteger)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=datetime.now)


class SiteVideo(Base):
    __tablename__ = 'site_videos'

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    site_id: Mapped[int] = mapped_column(Integer, unique=True)
    name: Mapped[str] = mapped_column(String(64))
    title: Mapped[str] = mapped_column(String(128))
    description: Mapped[str] = mapped_column(Text)
    video_url: Mapped[str] = mapped_column(String(512))
    size_bytes: Mapped[int] = mapped_column(BigInteger, default=0)
    sort: Mapped[int] = mapped_column(Integer, default=0)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=datetime.now)


class UserFavorite(Base):
    __tablename__ = 'user_favorites'
    __table_args__ = (UniqueConstraint('user_id', 'site_id'),)

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(BigInteger, index=True)
    site_id: Mapped[int] = mapped_column(Integer)
    created_at: Mapped[Optional[datetime]] = mapped_column(DateTime, default=datetime.now)
    updated_at_ms: Mapped[int] = mapped_column(BigInteger, default=0)
    deleted: Mapped[int] = mapped_column(Integer, default=0)


class UserTag(Base):
    __tablename__ = 'user_tags'
    __table_args__ = (UniqueConstraint('user_id', 'name'),)

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(BigInteger, index=True)
    name: Mapped[str] = mapped_column(String(32))
    created_at: Mapped[Optional[datetime]] = mapped_column(DateTime, default=datetime.now)
    updated_at_ms: Mapped[int] = mapped_column(BigInteger, default=0)
    deleted: Mapped[int] = mapped_column(Integer, default=0)


class UserSiteTag(Base):
    __tablename__ = 'user_site_tags'
    __table_args__ = (UniqueConstraint('user_id', 'tag_id', 'site_id'),)

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(BigInteger, index=True)
    tag_id: Mapped[int] = mapped_column(BigInteger)
    site_id: Mapped[int] = mapped_column(Integer)


class UserChatMessage(Base):
    __tablename__ = 'user_chat_messages'

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(BigInteger, index=True)
    role: Mapped[str] = mapped_column(String(16))
    content: Mapped[str] = mapped_column(Text)
    created_at: Mapped[Optional[datetime]] = mapped_column(DateTime, default=datetime.now)


class UserTheme(Base):
    __tablename__ = 'user_themes'
    __table_args__ = (UniqueConstraint('user_id', 'client_id'),)

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(BigInteger, index=True)
    client_id: Mapped[str] = mapped_column(String(64))
    name: Mapped[str] = mapped_column(String(64))
    description: Mapped[str] = mapped_column(Text, default='')
    sites: Mapped[str] = mapped_column(Text, default='[]')
    updated_at_ms: Mapped[int] = mapped_column(BigInteger, default=0)
    deleted: Mapped[int] = mapped_column(Integer, default=0)


class UserNotificationDelete(Base):
    __tablename__ = 'user_notification_deletes'
    __table_args__ = (UniqueConstraint('user_id', 'announcement_id'),)

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(BigInteger, index=True)
    announcement_id: Mapped[int] = mapped_column(Integer)
    updated_at_ms: Mapped[int] = mapped_column(BigInteger, default=0)


_SCHEMA_UPGRADE_STATEMENTS = [
    'ALTER TABLE user_favorites ADD COLUMN updated_at_ms BIGINT NOT NULL DEFAULT 0',
    'ALTER TABLE user_favorites ADD COLUMN deleted TINYINT NOT NULL DEFAULT 0',
    'ALTER TABLE user_tags ADD COLUMN updated_at_ms BIGINT NOT NULL DEFAULT 0',
    'ALTER TABLE user_tags ADD COLUMN deleted TINYINT NOT NULL DEFAULT 0',
]


def ensure_schema_upgrades(engine) -> None:
    from sqlalchemy import text

    with engine.connect() as conn:
        for stmt in _SCHEMA_UPGRADE_STATEMENTS:
            try:
                conn.execute(text(stmt))
                conn.commit()
            except Exception:
                conn.rollback()


def create_session_factory(settings: Settings) -> sessionmaker:
    kwargs = {}
    if settings.database_url.startswith('sqlite'):
        kwargs['connect_args'] = {'check_same_thread': False}
        if ':memory:' in settings.database_url or 'mode=memory' in settings.database_url:
            from sqlalchemy.pool import StaticPool
            kwargs['poolclass'] = StaticPool
    engine = create_engine(settings.database_url, pool_pre_ping=True, **kwargs)
    if settings.auto_create_tables:
        Base.metadata.create_all(engine)
        ensure_schema_upgrades(engine)
    return sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)


def get_db(factory: sessionmaker) -> Generator:
    db = factory()
    try:
        yield db
    finally:
        db.close()
