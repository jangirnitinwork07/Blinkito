"""MongoDB Atlas connection (motor), integer-id counters, indexes and the FastAPI DB dependency.

Documents keep integer ids (stored as Mongo `_id`) so the API and the Flutter app see exactly
the same `id` values as before. New ids come from an atomic `counters` collection.
"""
import logging
from datetime import timezone
from typing import Any, Optional, TypeVar

from motor.motor_asyncio import AsyncIOMotorClient, AsyncIOMotorDatabase
from pymongo import ASCENDING, DESCENDING, IndexModel, ReturnDocument

from app.config import settings

log = logging.getLogger("blinkito.db")

_client: Optional[AsyncIOMotorClient] = None

# Collection names
USERS = "users"
ADDRESSES = "addresses"
CATEGORIES = "categories"
PRODUCTS = "products"
ORDERS = "orders"
COUNTERS = "counters"
ORDER_ITEMS_SEQ = "order_items"  # counter only; items are embedded in orders


def get_client() -> AsyncIOMotorClient:
    global _client
    if _client is None:
        _client = AsyncIOMotorClient(
            settings.MONGODB_URI,
            tz_aware=True,  # always return timezone-aware UTC datetimes (Flutter countdown)
            tzinfo=timezone.utc,
            serverSelectionTimeoutMS=10_000,
            appname="blinkito-api",
        )
    return _client


def get_database() -> AsyncIOMotorDatabase:
    return get_client()[settings.DB_NAME]


async def get_db() -> AsyncIOMotorDatabase:
    """FastAPI dependency. Motor pools connections itself, so this is just a handle."""
    return get_database()


def close_client() -> None:
    global _client
    if _client is not None:
        _client.close()
        _client = None


# ------------------------------------------------------------------ ids
async def next_id(db: AsyncIOMotorDatabase, name: str, count: int = 1) -> int:
    """Reserve `count` sequential integer ids for `name`; returns the first one."""
    doc = await db[COUNTERS].find_one_and_update(
        {"_id": name},
        {"$inc": {"seq": count}},
        upsert=True,
        return_document=ReturnDocument.AFTER,
    )
    return int(doc["seq"]) - count + 1


# ------------------------------------------------------------------ document helpers
T = TypeVar("T")


def from_mongo(model: type[T], doc: Optional[dict[str, Any]]) -> Optional[T]:
    if doc is None:
        return None
    data = dict(doc)
    data["id"] = data.pop("_id")
    return model.model_validate(data)  # type: ignore[attr-defined]


def to_mongo(obj: Any) -> dict[str, Any]:
    data = obj.model_dump()
    data["_id"] = data.pop("id")
    return data


async def get_by_id(db: AsyncIOMotorDatabase, model: type[T], doc_id: int) -> Optional[T]:
    return from_mongo(model, await db[model.__collection__].find_one({"_id": doc_id}))  # type: ignore[attr-defined]


async def find_all(db: AsyncIOMotorDatabase, model: type[T], cursor) -> list[T]:
    return [from_mongo(model, d) async for d in cursor]  # type: ignore[misc]


async def insert(db: AsyncIOMotorDatabase, obj: Any) -> Any:
    """Assigns a new integer id (if missing) and inserts the document."""
    if not getattr(obj, "id", 0):
        obj.id = await next_id(db, obj.__collection__)
    await db[obj.__collection__].insert_one(to_mongo(obj))
    return obj


async def save(db: AsyncIOMotorDatabase, obj: Any) -> Any:
    """Writes the whole document back (the equivalent of a SQLAlchemy commit for that row)."""
    if hasattr(obj, "touch"):
        obj.touch()
    data = to_mongo(obj)
    await db[obj.__collection__].replace_one({"_id": data["_id"]}, data, upsert=True)
    return obj


# ------------------------------------------------------------------ setup
async def init_db(drop: bool = False) -> None:
    db = get_database()
    if drop:
        for name in (USERS, ADDRESSES, CATEGORIES, PRODUCTS, ORDERS, COUNTERS):
            await db.drop_collection(name)

    await db[USERS].create_indexes([IndexModel([("phone", ASCENDING)], unique=True)])
    await db[ADDRESSES].create_indexes(
        [IndexModel([("user_id", ASCENDING), ("is_default", DESCENDING), ("created_at", DESCENDING)])]
    )
    await db[CATEGORIES].create_indexes(
        [
            IndexModel([("slug", ASCENDING)], unique=True),
            IndexModel([("name", ASCENDING)], unique=True),
            IndexModel([("sort_order", ASCENDING), ("name", ASCENDING)]),
        ]
    )
    await db[PRODUCTS].create_indexes(
        [
            IndexModel([("category_id", ASCENDING), ("name", ASCENDING)]),
            IndexModel([("is_available", ASCENDING), ("stock", ASCENDING)]),
            IndexModel([("name", ASCENDING)]),
        ]
    )
    await db[ORDERS].create_indexes(
        [
            IndexModel([("order_number", ASCENDING)], unique=True),
            IndexModel([("user_id", ASCENDING), ("created_at", DESCENDING)]),
            IndexModel([("status", ASCENDING), ("created_at", DESCENDING)]),
            IndexModel([("created_at", DESCENDING)]),
            IndexModel([("razorpay_order_id", ASCENDING)]),
            IndexModel([("items.product_id", ASCENDING)]),
        ]
    )


async def ping() -> None:
    await get_client().admin.command("ping")
