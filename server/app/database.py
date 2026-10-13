"""SQLAlchemy engine / session / ORM models mirroring server/db/schema.sql."""

from datetime import date, datetime
from typing import Generator, Optional

from sqlalchemy import (DECIMAL, BigInteger, CHAR, Date, DateTime, ForeignKey,
                        Integer, String, Text, UniqueConstraint, create_engine)
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column, sessionmaker

from config import Settings

# SQLite does not alias BIGINT primary keys to rowid (no autoincrement);
# use plain INTEGER there. MySQL keeps BIGINT.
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


class UserFavorite(Base):
    """用户收藏的遗址（云端，按账号隔离，多设备同步）。"""
    __tablename__ = 'user_favorites'
    __table_args__ = (UniqueConstraint('user_id', 'site_id'),)

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(BigInteger, index=True)
    site_id: Mapped[int] = mapped_column(Integer)
    created_at: Mapped[Optional[datetime]] = mapped_column(DateTime, default=datetime.now)


class UserTag(Base):
    """用户自定义标签（云端）。"""
    __tablename__ = 'user_tags'
    __table_args__ = (UniqueConstraint('user_id', 'name'),)

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(BigInteger, index=True)
    name: Mapped[str] = mapped_column(String(32))
    created_at: Mapped[Optional[datetime]] = mapped_column(DateTime, default=datetime.now)


class UserSiteTag(Base):
    """用户标签与遗址的绑定关系（云端）。"""
    __tablename__ = 'user_site_tags'
    __table_args__ = (UniqueConstraint('user_id', 'tag_id', 'site_id'),)

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(BigInteger, index=True)
    tag_id: Mapped[int] = mapped_column(BigInteger)
    site_id: Mapped[int] = mapped_column(Integer)


class UserChatMessage(Base):
    """用户与 AI 遗址助手的对话历史（云端）。"""
    __tablename__ = 'user_chat_messages'

    id: Mapped[int] = mapped_column(PK, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(BigInteger, index=True)
    role: Mapped[str] = mapped_column(String(16))
    content: Mapped[str] = mapped_column(Text)
    created_at: Mapped[Optional[datetime]] = mapped_column(DateTime, default=datetime.now)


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
    return sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)


def get_db(factory: sessionmaker) -> Generator:
    db = factory()
    try:
        yield db
    finally:
        db.close()
