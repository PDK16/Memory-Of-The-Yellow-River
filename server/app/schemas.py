"""Pydantic request / response schemas."""

from datetime import datetime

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
    created_at: datetime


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


class ErrorOut(BaseModel):
    detail: str
