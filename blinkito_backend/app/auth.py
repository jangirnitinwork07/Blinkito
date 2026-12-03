"""JWT creation/validation, dummy OTP check and role-based dependencies."""
import hmac
from datetime import datetime, timedelta, timezone
from typing import Optional

import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from motor.motor_asyncio import AsyncIOMotorDatabase

from app.config import settings
from app.database import get_by_id, get_db
from app.models import User, UserRole

bearer_scheme = HTTPBearer(auto_error=False)


# ------------------------------------------------------------------ OTP
def send_otp(phone: str) -> str:
    """Pretend to send an SMS. Hook a real provider (MSG91, Twilio, Firebase) here."""
    return settings.DUMMY_OTP


def verify_otp(phone: str, otp: str) -> bool:
    return hmac.compare_digest(otp.strip(), settings.DUMMY_OTP)


def role_for_phone(phone: str) -> str:
    return UserRole.ADMIN.value if phone in settings.admin_phone_list else UserRole.CUSTOMER.value


# ------------------------------------------------------------------ JWT
def create_access_token(user: User) -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user.id),
        "phone": user.phone,
        "role": user.role,
        "iat": now,
        "exp": now + timedelta(minutes=settings.JWT_EXPIRE_MINUTES),
    }
    return jwt.encode(payload, settings.JWT_SECRET, algorithm=settings.JWT_ALGORITHM)


def decode_token(token: str) -> dict:
    try:
        return jwt.decode(token, settings.JWT_SECRET, algorithms=[settings.JWT_ALGORITHM])
    except jwt.ExpiredSignatureError:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Session expired, please log in again")
    except jwt.PyJWTError:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Invalid authentication token")


async def user_from_token(token: Optional[str], db: AsyncIOMotorDatabase) -> User:
    if not token:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Not authenticated")
    payload = decode_token(token)
    try:
        user_id = int(payload.get("sub"))
    except (TypeError, ValueError):
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Invalid authentication token")
    user = await get_by_id(db, User, user_id)
    if not user or not user.is_active:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "User not found or inactive")
    return user


# ------------------------------------------------------------------ Dependencies
async def get_current_user(
    credentials: Optional[HTTPAuthorizationCredentials] = Depends(bearer_scheme),
    db: AsyncIOMotorDatabase = Depends(get_db),
) -> User:
    token = credentials.credentials if credentials else None
    return await user_from_token(token, db)


async def get_optional_user(
    credentials: Optional[HTTPAuthorizationCredentials] = Depends(bearer_scheme),
    db: AsyncIOMotorDatabase = Depends(get_db),
) -> Optional[User]:
    if not credentials:
        return None
    try:
        return await user_from_token(credentials.credentials, db)
    except HTTPException:
        return None


async def require_admin(user: User = Depends(get_current_user)) -> User:
    if user.role != UserRole.ADMIN.value:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Admin access required")
    return user
