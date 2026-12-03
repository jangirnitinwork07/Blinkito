"""/admin: dashboard stats, product & category CRUD, order management, live order socket.
Every HTTP route requires a JWT whose user has role=admin."""
import re
from datetime import datetime, time, timezone
from typing import Optional

from fastapi import (
    APIRouter,
    Depends,
    HTTPException,
    Query,
    Response,
    WebSocket,
    WebSocketDisconnect,
    status,
)
from motor.motor_asyncio import AsyncIOMotorDatabase
from pymongo import ASCENDING, DESCENDING

from app.auth import require_admin, user_from_token
from app.config import settings
from app.database import CATEGORIES, ORDERS, PRODUCTS, find_all, get_by_id, get_database, get_db, insert, save
from app.models import Category, OrderStatus, Product, UserRole
from app.realtime import manager
from app.routers.product_router import CATEGORY_ORDER, categories_out, product_counts
from app.schemas import (
    CategoryCreate,
    CategoryOut,
    CategoryUpdate,
    DashboardStats,
    OrderOut,
    OrderStatusUpdate,
    ProductCreate,
    ProductOut,
    ProductUpdate,
    StockUpdate,
)
from app.services import (
    apply_status,
    attach_categories,
    contains_regex,
    load_order,
    load_orders,
    load_product,
    load_products,
    order_out,
    publish_order,
    slugify,
)

router = APIRouter(prefix="/admin", tags=["Admin"])
admin_only = [Depends(require_admin)]

# Orders that count as real sales (not unpaid, not cancelled)
CONFIRMED = [
    OrderStatus.PLACED.value,
    OrderStatus.PACKING.value,
    OrderStatus.OUT_FOR_DELIVERY.value,
    OrderStatus.DELIVERED.value,
]

NEWEST_FIRST = [("created_at", DESCENDING), ("_id", DESCENDING)]


async def _revenue_and_count(db: AsyncIOMotorDatabase, match: dict) -> tuple[float, int]:
    rows = await db[ORDERS].aggregate(
        [{"$match": match}, {"$group": {"_id": None, "revenue": {"$sum": "$grand_total"}, "count": {"$sum": 1}}}]
    ).to_list(length=1)
    if not rows:
        return 0.0, 0
    return float(rows[0]["revenue"] or 0), int(rows[0]["count"])


# ------------------------------------------------------------------ Dashboard
@router.get("/stats", response_model=DashboardStats, dependencies=admin_only)
async def dashboard_stats(db: AsyncIOMotorDatabase = Depends(get_db)):
    revenue, total_orders = await _revenue_and_count(db, {"status": {"$in": CONFIRMED}})

    start_of_day = datetime.combine(datetime.now(timezone.utc).date(), time.min, tzinfo=timezone.utc)
    todays_revenue, todays_orders = await _revenue_and_count(
        db, {"status": {"$in": CONFIRMED}, "created_at": {"$gte": start_of_day}}
    )

    status_rows = db[ORDERS].aggregate([{"$group": {"_id": "$status", "count": {"$sum": 1}}}])
    by_status = {s: 0 for s in CONFIRMED + [OrderStatus.CANCELLED.value]}
    async for row in status_rows:
        if row["_id"] != OrderStatus.PAYMENT_PENDING.value:
            by_status[row["_id"]] = row["count"]

    active_products = await db[PRODUCTS].count_documents({"is_available": True})

    low_stock = await load_products(
        db,
        db[PRODUCTS]
        .find({"is_available": True, "stock": {"$lte": settings.LOW_STOCK_THRESHOLD}})
        .sort([("stock", ASCENDING), ("_id", ASCENDING)]),
    )

    recent = await load_orders(
        db,
        db[ORDERS].find({"status": {"$ne": OrderStatus.PAYMENT_PENDING.value}}).sort(NEWEST_FIRST).limit(8),
    )

    return DashboardStats(
        total_revenue=round(float(revenue), 2),
        total_orders=total_orders,
        active_products=active_products,
        low_stock_count=len(low_stock),
        todays_orders=todays_orders,
        todays_revenue=round(float(todays_revenue), 2),
        pending_orders=sum(by_status.get(s, 0) for s in CONFIRMED[:3]),
        orders_by_status=by_status,
        low_stock_products=[ProductOut.model_validate(p) for p in low_stock],
        recent_orders=[order_out(o) for o in recent],
    )


# ------------------------------------------------------------------ Products
async def _get_product(db: AsyncIOMotorDatabase, product_id: int) -> Product:
    product = await load_product(db, product_id)
    if not product:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Product not found")
    return product


async def _ensure_category(db: AsyncIOMotorDatabase, category_id: int) -> None:
    if not await db[CATEGORIES].find_one({"_id": category_id}, {"_id": 1}):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Category does not exist")


@router.get("/products", response_model=list[ProductOut], dependencies=admin_only)
async def admin_list_products(
    search: Optional[str] = None,
    category_id: Optional[int] = None,
    low_stock_only: bool = False,
    db: AsyncIOMotorDatabase = Depends(get_db),
):
    """All products, including unavailable ones."""
    query: dict = {}
    if search:
        query["name"] = contains_regex(search.strip())
    if category_id:
        query["category_id"] = category_id
    if low_stock_only:
        query["stock"] = {"$lte": settings.LOW_STOCK_THRESHOLD}
    cursor = db[PRODUCTS].find(query).sort([("category_id", ASCENDING), ("name", ASCENDING), ("_id", ASCENDING)])
    return await load_products(db, cursor)


@router.post("/products", response_model=ProductOut, status_code=201, dependencies=admin_only)
async def create_product(body: ProductCreate, db: AsyncIOMotorDatabase = Depends(get_db)):
    await _ensure_category(db, body.category_id)
    product = Product(**body.model_dump())
    await insert(db, product)
    await attach_categories(db, [product])
    return product


@router.put("/products/{product_id}", response_model=ProductOut, dependencies=admin_only)
async def update_product(product_id: int, body: ProductUpdate, db: AsyncIOMotorDatabase = Depends(get_db)):
    product = await _get_product(db, product_id)
    data = body.model_dump(exclude_unset=True)
    if "category_id" in data:
        await _ensure_category(db, data["category_id"])
    new_price = data.get("price", product.price)
    new_mrp = data.get("mrp", product.mrp)
    if new_mrp < new_price:
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_ENTITY, "MRP cannot be lower than the selling price")
    for key, value in data.items():
        setattr(product, key, value)
    await save(db, product)
    await attach_categories(db, [product])
    return product


@router.patch("/products/{product_id}/toggle", response_model=ProductOut, dependencies=admin_only)
async def toggle_product(product_id: int, db: AsyncIOMotorDatabase = Depends(get_db)):
    product = await _get_product(db, product_id)
    product.is_available = not product.is_available
    await save(db, product)
    return product


@router.patch("/products/{product_id}/stock", response_model=ProductOut, dependencies=admin_only)
async def update_stock(product_id: int, body: StockUpdate, db: AsyncIOMotorDatabase = Depends(get_db)):
    product = await _get_product(db, product_id)
    product.stock = body.stock
    await save(db, product)
    return product


@router.delete("/products/{product_id}", status_code=204, dependencies=admin_only)
async def delete_product(product_id: int, db: AsyncIOMotorDatabase = Depends(get_db)):
    product = await _get_product(db, product_id)
    await db[PRODUCTS].delete_one({"_id": product.id})
    # Past orders keep their item snapshot; unlink the product (old ON DELETE SET NULL).
    await db[ORDERS].update_many(
        {"items.product_id": product.id},
        {"$set": {"items.$[el].product_id": None}},
        array_filters=[{"el.product_id": product.id}],
    )
    return Response(status_code=204)


# ------------------------------------------------------------------ Categories
@router.get("/categories", response_model=list[CategoryOut], dependencies=admin_only)
async def admin_list_categories(db: AsyncIOMotorDatabase = Depends(get_db)):
    categories = await find_all(db, Category, db[CATEGORIES].find({}).sort(CATEGORY_ORDER))
    return categories_out(categories, await product_counts(db, only_available=False))


async def _check_category_name(db: AsyncIOMotorDatabase, name: str, exclude_id: Optional[int] = None) -> str:
    slug = slugify(name)
    query: dict = {"$or": [{"name": {"$regex": f"^{re.escape(name)}$", "$options": "i"}}, {"slug": slug}]}
    if exclude_id:
        query["_id"] = {"$ne": exclude_id}
    if await db[CATEGORIES].find_one(query, {"_id": 1}):
        raise HTTPException(status.HTTP_409_CONFLICT, "A category with this name already exists")
    return slug


@router.post("/categories", response_model=CategoryOut, status_code=201, dependencies=admin_only)
async def create_category(body: CategoryCreate, db: AsyncIOMotorDatabase = Depends(get_db)):
    slug = await _check_category_name(db, body.name)
    category = Category(**body.model_dump(), slug=slug)
    await insert(db, category)
    return category


@router.put("/categories/{category_id}", response_model=CategoryOut, dependencies=admin_only)
async def update_category(category_id: int, body: CategoryUpdate, db: AsyncIOMotorDatabase = Depends(get_db)):
    category = await get_by_id(db, Category, category_id)
    if not category:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Category not found")
    data = body.model_dump(exclude_unset=True)
    if data.get("name"):
        category.slug = await _check_category_name(db, data["name"], exclude_id=category_id)
    for key, value in data.items():
        setattr(category, key, value)
    await save(db, category)
    return category


@router.delete("/categories/{category_id}", status_code=204, dependencies=admin_only)
async def delete_category(category_id: int, db: AsyncIOMotorDatabase = Depends(get_db)):
    category = await get_by_id(db, Category, category_id)
    if not category:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Category not found")
    in_use = await db[PRODUCTS].count_documents({"category_id": category_id})
    if in_use:
        raise HTTPException(
            status.HTTP_400_BAD_REQUEST,
            f"Category has {in_use} products. Move or delete them first, or deactivate the category.",
        )
    await db[CATEGORIES].delete_one({"_id": category_id})
    return Response(status_code=204)


# ------------------------------------------------------------------ Orders
@router.get("/orders", response_model=list[OrderOut], dependencies=admin_only)
async def admin_list_orders(
    status_filter: Optional[str] = Query(default=None, alias="status"),
    search: Optional[str] = Query(default=None, description="Order number"),
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=200),
    db: AsyncIOMotorDatabase = Depends(get_db),
):
    clauses: list[dict] = [{"status": {"$ne": OrderStatus.PAYMENT_PENDING.value}}]
    if status_filter:
        clauses.append({"status": status_filter})
    if search:
        clauses.append({"order_number": contains_regex(search.strip())})
    cursor = db[ORDERS].find({"$and": clauses}).sort(NEWEST_FIRST).skip(skip).limit(limit)
    return [order_out(o) for o in await load_orders(db, cursor)]


@router.get("/orders/{order_id}", response_model=OrderOut, dependencies=admin_only)
async def admin_get_order(order_id: int, db: AsyncIOMotorDatabase = Depends(get_db)):
    order = await load_order(db, order_id)
    if not order:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Order not found")
    return order_out(order)


@router.patch("/orders/{order_id}/status", response_model=OrderOut, dependencies=admin_only)
async def update_order_status(order_id: int, body: OrderStatusUpdate, db: AsyncIOMotorDatabase = Depends(get_db)):
    order = await load_order(db, order_id)
    if not order:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Order not found")
    await apply_status(db, order, body.status)
    await save(db, order)
    await publish_order(order)
    return order_out(order)


# ------------------------------------------------------------------ Live socket
@router.websocket("/ws")
async def admin_socket(websocket: WebSocket, token: str = Query(...)):
    """Real-time order feed: ws://HOST/admin/ws?token=ADMIN_JWT
    Events: order_created, order_updated  (data = OrderOut JSON)."""
    await websocket.accept()
    try:
        user = await user_from_token(token, get_database())
    except HTTPException as exc:
        await websocket.close(code=4401, reason=str(exc.detail))
        return
    if user.role != UserRole.ADMIN.value:
        await websocket.close(code=4403, reason="Admin access required")
        return

    manager.add_admin(websocket)
    try:
        await websocket.send_json({"event": "connected", "data": {"admin": user.phone}})
        while True:
            message = await websocket.receive_text()
            if message == "ping":
                await websocket.send_json({"event": "pong"})
    except WebSocketDisconnect:
        pass
    finally:
        manager.remove_admin(websocket)
