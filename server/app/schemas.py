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


class GuideModerationIn(BaseModel):
    title: str = Field(min_length=1, max_length=100)
    content: str = Field(default='', max_length=5000)


class GuideModerationOut(BaseModel):
    passed: bool
    reason: str
    engine: str


class TokenOut(BaseModel):
    token: str
    expires_at: datetime


class AnnouncementOut(BaseModel):
    id: int
    title: str
    content: str
    publish_at: datetime


class SiteVideoOut(BaseModel):
    """遗迹官方导览视频（攻略 Tab 置顶官方内容）。"""
    site_id: int
    name: str
    title: str
    description: str
    video_url: str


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


# ===== 云端同步（记录级 LWW，时间戳为 epoch 毫秒）=====

class SyncFavoriteRecord(BaseModel):
    """收藏记录：site_id 为跨设备主键，deleted=True 表示删除墓碑，tags 为内嵌标签名。"""
    site_id: int = Field(ge=1, le=999)
    created_at_ms: Optional[int] = None
    updated_at_ms: int = Field(ge=0)
    deleted: bool = False
    tags: list[str] = Field(default_factory=list, max_length=100)


class SyncLooseTagRecord(BaseModel):
    """未绑定任何收藏的独立标签记录（重命名/删除也走 LWW）。"""
    name: str = Field(min_length=1, max_length=32)
    updated_at_ms: int = Field(ge=0)
    deleted: bool = False


class SyncFavoritesIn(BaseModel):
    favorites: list[SyncFavoriteRecord] = Field(default_factory=list, max_length=500)
    loose_tags: list[SyncLooseTagRecord] = Field(default_factory=list, max_length=200)


class SyncThemeRecord(BaseModel):
    """图谱主题记录：client_id 为跨设备主键，sites 为内嵌遗址 id 列表。"""
    client_id: str = Field(min_length=4, max_length=64)
    name: str = Field(min_length=1, max_length=64)
    description: str = Field(default='', max_length=2000)
    sites: list[int] = Field(default_factory=list, max_length=500)
    updated_at_ms: int = Field(ge=0)
    deleted: bool = False


class SyncThemesIn(BaseModel):
    themes: list[SyncThemeRecord] = Field(default_factory=list, max_length=200)


class SyncNotificationDeleteIn(BaseModel):
    announcement_id: int = Field(ge=1)
    updated_at_ms: int = Field(ge=0)


class SyncNotificationDeletesIn(BaseModel):
    deleted: list[SyncNotificationDeleteIn] = Field(default_factory=list, max_length=500)


class ChatHistoryMessage(BaseModel):
    role: str = Field(pattern='^(user|assistant)$')
    content: str = Field(min_length=1, max_length=4000)


class ChatHistoryIn(BaseModel):
    messages: list[ChatHistoryMessage] = Field(default_factory=list, max_length=200)


class ErrorOut(BaseModel):
    detail: str
