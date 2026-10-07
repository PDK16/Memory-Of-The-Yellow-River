"""Password hashing (bcrypt) and JWT helpers."""

from datetime import datetime, timedelta, timezone

import bcrypt
import jwt

BCRYPT_MAX_PASSWORD = 72
SENTINEL_HASH = '$2b$12$REPLACE_VIA_SERVER_STARTUP_HASH'


def hash_password(plain: str) -> str:
    if not plain or len(plain.encode('utf-8')) > BCRYPT_MAX_PASSWORD:
        raise ValueError('password length must be 1-72 bytes')
    return bcrypt.hashpw(plain.encode('utf-8'), bcrypt.gensalt(rounds=12)).decode('ascii')


def verify_password(plain: str, hashed: str) -> bool:
    try:
        return bcrypt.checkpw(plain.encode('utf-8'), hashed.encode('ascii'))
    except ValueError:
        return False


def create_token(secret: str, expire_days: int, user_id: int, username: str) -> tuple:
    now = datetime.now(timezone.utc)
    payload = {
        'sub': str(user_id),
        'username': username,
        'iat': now,
        'exp': now + timedelta(days=expire_days),
    }
    token = jwt.encode(payload, secret, algorithm='HS256')
    return token, payload['exp']


def parse_token(secret: str, token: str) -> dict:
    """Return the payload or raise jwt.PyJWTError."""
    return jwt.decode(token, secret, algorithms=['HS256'])
