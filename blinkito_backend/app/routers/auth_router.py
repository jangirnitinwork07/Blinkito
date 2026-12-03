"""/auth: phone + dummy OTP login, profile and saved addresses."""
from fastapi import APIRouter, Depends, HTTPException, Response, status
from motor.motor_asyncio import AsyncIOMotorDatabase
from pymongo import DESCENDING
from pymongo.errors import DuplicateKeyError

from app.auth import create_access_token, get_current_user, role_for_phone, send_otp, verify_otp
from app.config import settings
from app.database import ADDRESSES, USERS, find_all, from_mongo, get_by_id, get_db, insert, save
from app.models import Address, User, UserRole, utcnow
from app.notifications import push_enabled
from app.schemas import (
    AddressCreate,
    AddressOut,
    AddressUpdate,
    FCMTokenIn,
    FCMTokenOut,
    LoginRequest,
    LoginResponse,
    TokenResponse,
    UserOut,
    UserUpdate,
    VerifyOTPRequest,
)

router = APIRouter(prefix="/auth", tags=["Auth & Profile"])


@router.post("/login", response_model=LoginResponse)
async def login(body: LoginRequest):
    """Step 1: request an OTP for a phone number (dummy OTP in dev)."""
    otp = send_otp(body.phone)
    return LoginResponse(
        message="OTP sent successfully",
        phone=body.phone,
        dev_otp=otp if settings.DEBUG else None,
    )


@router.post("/verify-otp", response_model=TokenResponse)
async def verify(body: VerifyOTPRequest, db: AsyncIOMotorDatabase = Depends(get_db)):
    """Step 2: verify the OTP, create the user on first login, return a JWT."""
    if not verify_otp(body.phone, body.otp):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Incorrect OTP")

    user = from_mongo(User, await db[USERS].find_one({"phone": body.phone}))
    is_new = user is None
    if is_new:
        user = User(phone=body.phone, name=body.name, role=role_for_phone(body.phone))
        try:
            await insert(db, user)
        except DuplicateKeyError:  # two verify calls raced; use the user the other one created
            user = from_mongo(User, await db[USERS].find_one({"phone": body.phone}))
            is_new = False
    else:
        if not user.is_active:
            raise HTTPException(status.HTTP_403_FORBIDDEN, "Account disabled")
        if body.name and not user.name:
            user.name = body.name
        # Promote phones listed in ADMIN_PHONES
        if role_for_phone(user.phone) == UserRole.ADMIN.value:
            user.role = UserRole.ADMIN.value
        await save(db, user)
    return TokenResponse(
        access_token=create_access_token(user),
        user=UserOut.model_validate(user),
        is_new_user=is_new,
    )


@router.get("/me", response_model=UserOut)
async def me(user: User = Depends(get_current_user)):
    return user


@router.put("/me", response_model=UserOut)
async def update_me(
    body: UserUpdate, user: User = Depends(get_current_user), db: AsyncIOMotorDatabase = Depends(get_db)
):
    for key, value in body.model_dump(exclude_unset=True).items():
        setattr(user, key, value)
    await save(db, user)
    return user


@router.post("/fcm-token", response_model=FCMTokenOut)
async def save_fcm_token(
    body: FCMTokenIn, user: User = Depends(get_current_user), db: AsyncIOMotorDatabase = Depends(get_db)
):
    """Register this device for order push notifications (called on login / app open / token refresh)."""
    token = body.token.strip()
    # A device token belongs to one account: detach it from anyone else who logged in on this device.
    await db[USERS].update_many(
        {"fcm_token": token, "_id": {"$ne": user.id}},
        {"$unset": {"fcm_token": "", "fcm_platform": ""}},
    )
    await db[USERS].update_one(
        {"_id": user.id},
        {"$set": {"fcm_token": token, "fcm_platform": (body.platform or "").lower() or None, "fcm_updated_at": utcnow()}},
    )
    return FCMTokenOut(message="FCM token saved", push_enabled=push_enabled())


@router.delete("/fcm-token", status_code=status.HTTP_204_NO_CONTENT)
async def delete_fcm_token(user: User = Depends(get_current_user), db: AsyncIOMotorDatabase = Depends(get_db)):
    """Stop pushes to this account (call before logout)."""
    await db[USERS].update_one({"_id": user.id}, {"$unset": {"fcm_token": "", "fcm_platform": ""}})
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# ------------------------------------------------------------------ Addresses
async def _get_own_address(db: AsyncIOMotorDatabase, user: User, address_id: int) -> Address:
    address = await get_by_id(db, Address, address_id)
    if not address or address.user_id != user.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Address not found")
    return address


async def _clear_default(db: AsyncIOMotorDatabase, user_id: int) -> None:
    await db[ADDRESSES].update_many({"user_id": user_id}, {"$set": {"is_default": False}})


@router.get("/addresses", response_model=list[AddressOut])
async def list_addresses(user: User = Depends(get_current_user), db: AsyncIOMotorDatabase = Depends(get_db)):
    cursor = db[ADDRESSES].find({"user_id": user.id}).sort(
        [("is_default", DESCENDING), ("created_at", DESCENDING), ("_id", DESCENDING)]
    )
    return await find_all(db, Address, cursor)


@router.post("/addresses", response_model=AddressOut, status_code=status.HTTP_201_CREATED)
async def add_address(
    body: AddressCreate, user: User = Depends(get_current_user), db: AsyncIOMotorDatabase = Depends(get_db)
):
    has_any = await db[ADDRESSES].find_one({"user_id": user.id}, {"_id": 1}) is not None
    make_default = body.is_default or not has_any  # first address is the default
    if make_default:
        await _clear_default(db, user.id)
    address = Address(user_id=user.id, **body.model_dump(exclude={"is_default"}), is_default=make_default)
    await insert(db, address)
    return address


@router.put("/addresses/{address_id}", response_model=AddressOut)
async def edit_address(
    address_id: int,
    body: AddressUpdate,
    user: User = Depends(get_current_user),
    db: AsyncIOMotorDatabase = Depends(get_db),
):
    address = await _get_own_address(db, user, address_id)
    data = body.model_dump(exclude_unset=True)
    if data.pop("is_default", None):
        await _clear_default(db, user.id)
        address.is_default = True
    for key, value in data.items():
        setattr(address, key, value)
    await save(db, address)
    return address


@router.patch("/addresses/{address_id}/default", response_model=AddressOut)
async def set_default_address(
    address_id: int, user: User = Depends(get_current_user), db: AsyncIOMotorDatabase = Depends(get_db)
):
    address = await _get_own_address(db, user, address_id)
    await _clear_default(db, user.id)
    address.is_default = True
    await save(db, address)
    return address


@router.delete("/addresses/{address_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_address(
    address_id: int, user: User = Depends(get_current_user), db: AsyncIOMotorDatabase = Depends(get_db)
):
    address = await _get_own_address(db, user, address_id)
    await db[ADDRESSES].delete_one({"_id": address.id})
    if address.is_default:  # promote the most recent remaining address
        nxt = await db[ADDRESSES].find_one(
            {"user_id": user.id}, sort=[("created_at", DESCENDING), ("_id", DESCENDING)]
        )
        if nxt:
            await db[ADDRESSES].update_one({"_id": nxt["_id"]}, {"$set": {"is_default": True}})
    return Response(status_code=status.HTTP_204_NO_CONTENT)
