"""Pydantic request / response schemas."""

from datetime import date, datetime
from typing import Optional

from pydantic import BaseModel, Field


class RegisterIn(BaseModel):
    username: str = Field(min_length=2, max_length=32)
    password: str = Field(min_length=6, max_length=72)


class LoginIn(BaseModel):
    username: str
    password: str


class UserOut(BaseModel):
    id: int
    username: str
    nickname: Optional[str] = None
    avatar_url: Optional[str] = None
    gender: Optional[str] = None
    birthday: Optional[date] = None
    email: Optional[str] = None
    created_at: datetime


GENDERS = ('男', '女', '保密')

EMAIL_RE = r'^[^@\s]+@[^@\s]+\.[^@\s]+$'


class ProfileUpdate(BaseModel):
    nickname: Optional[str] = Field(default=None, max_length=32)
    avatar_url: Optional[str] = Field(default=None, max_length=512)
    gender: Optional[str] = Field(default=None, max_length=8)
    birthday: Optional[date] = None


class UsernameChangeIn(BaseModel):
    username: str = Field(min_length=2, max_length=32)


class EmailSendIn(BaseModel):
    email: str = Field(pattern=EMAIL_RE, max_length=128)


class EmailSendOut(BaseModel):
    sent: bool
    # 未接入真实邮件服务商时（CODE_DEV_MODE=true）回传验证码，便于联调演示
    dev_code: Optional[str] = None


class EmailLoginIn(BaseModel):
    email: str = Field(pattern=EMAIL_RE, max_length=128)
    code: str = Field(min_length=4, max_length=8)


class EmailBindIn(BaseModel):
    email: str = Field(pattern=EMAIL_RE, max_length=128)
    code: str = Field(min_length=4, max_length=8)


class PasswordVerifyIn(BaseModel):
    old_password: str = Field(min_length=1, max_length=72)


class PasswordChangeIn(BaseModel):
    old_password: str = Field(min_length=1, max_length=72)
    new_password: str = Field(min_length=6, max_length=72)


class PasswordResetIn(BaseModel):
    email: str = Field(pattern=EMAIL_RE, max_length=128)
    code: str = Field(min_length=4, max_length=8)
    new_password: str = Field(min_length=6, max_length=72)


class EmailRegisterIn(BaseModel):
    email: str = Field(pattern=EMAIL_RE, max_length=128)
    code: str = Field(min_length=4, max_length=8)
    password: str = Field(min_length=6, max_length=72)


class AiChatMessage(BaseModel):
    role: str = Field(pattern='^(user|assistant)$')
    content: str = Field(min_length=1, max_length=2000)


class AiChatIn(BaseModel):
    messages: list[AiChatMessage] = Field(min_length=1, max_length=20)


class AiChatOut(BaseModel):
    reply: str
    engine: str


class TokenOut(BaseModel):
    token: str
    expires_at: datetime


class AnnouncementOut(BaseModel):
    id: int
    title: str
    content: str
    publish_at: datetime


class VipPlanOut(BaseModel):
    id: int
    name: str
    price: float
    duration_days: int
    benefits: str


class PurchaseIn(BaseModel):
    plan_id: int


class MembershipOut(BaseModel):
    plan_name: str
    start_at: datetime
    expire_at: datetime
    active: bool


class AssetLatestOut(BaseModel):
    version: int
    glb_url: str
    geojson_url: str
    md5: str
    size_bytes: int
    updated_at: datetime


class UploadSignIn(BaseModel):
    object_key: str = Field(min_length=5, max_length=200)
    content_type: str = Field(default='image/jpeg', max_length=100)


class UploadSignOut(BaseModel):
    put_url: str
    public_url: str


class RecommendIn(BaseModel):
    liked_site_ids: list = Field(default_factory=list)
    top_n: int = Field(default=5, ge=1, le=10)


class RecommendItem(BaseModel):
    site_id: int
    name: str
    era: str
    reason: str


class RecommendOut(BaseModel):
    engine: str
    items: list


# ===== 云端同步（收藏 / 标签 / AI 对话历史）=====

class SyncFavoriteIn(BaseModel):
    site_id: int = Field(ge=1, le=999)
    created_at: Optional[datetime] = None


class SyncBindingIn(BaseModel):
    tag: str = Field(min_length=1, max_length=32)
    site_id: int = Field(ge=1, le=999)


class SyncSnapshotIn(BaseModel):
    favorites: list[SyncFavoriteIn] = Field(default_factory=list, max_length=200)
    tags: list[str] = Field(default_factory=list, max_length=100)
    bindings: list[SyncBindingIn] = Field(default_factory=list, max_length=1000)


class ChatHistoryMessage(BaseModel):
    role: str = Field(pattern='^(user|assistant)$')
    content: str = Field(min_length=1, max_length=4000)


class ChatHistoryIn(BaseModel):
    messages: list[ChatHistoryMessage] = Field(default_factory=list, max_length=200)


class ErrorOut(BaseModel):
    detail: str
