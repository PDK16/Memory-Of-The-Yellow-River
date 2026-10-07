"""SQLAlchemy engine / session / ORM models mirroring server/db/schema.sql."""

from datetime import datetime
from typing import Generator

from sqlalchemy import (DECIMAL, BigInteger, CHAR, DateTime, ForeignKey,
                        Integer, String, Text, create_engine)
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
