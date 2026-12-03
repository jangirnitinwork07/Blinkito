"""Business logic shared by routers: loaders, pricing, coupons, order lifecycle, live updates."""
import asyncio
import logging
import re
import secrets
from datetime import datetime, timezone
from typing import Iterable, Optional

from fastapi import HTTPException, status
from motor.motor_asyncio import AsyncIOMotorDatabase
from pymongo import UpdateOne

from app.config import settings
from app.database import CATEGORIES, ORDERS, PRODUCTS, USERS, find_all, from_mongo, get_database, save
from app.models import (
    STATUS_FLOW,
    Category,
    Order,
    OrderStatus,
    PaymentMethod,
    PaymentStatus,
    Product,
    User,
)
from app.notifications import STATUS_MESSAGES, fire_and_forget, notify_order_status
from app.realtime import manager
from app.schemas import (
    BillSummary,
    CartItemIn,
    CouponOut,
    OrderOut,
    QuoteLine,
    QuoteProblem,
    QuoteResponse,
)

log = logging.getLogger("blinkito")

# Orders whose status changed in apply_status() and still owe the customer a push.
# publish_order() (always called after the order is saved) sends it, so a failed save never pushes.
_pending_push: dict[int, str] = {}

# ------------------------------------------------------------------ Coupons
COUPONS: dict[str, dict] = {
    "BLINKITO50": {
        "description": "Flat ₹50 off on orders above ₹149",
        "flat": 50.0,
        "min_order": 149.0,
    },
}


def list_coupons() -> list[CouponOut]:
    return [
        CouponOut(code=c, description=v["description"], flat_discount=v["flat"], min_order=v["min_order"])
        for c, v in COUPONS.items()
    ]


def _money(x: float) -> float:
    return round(x + 1e-9, 2)


def slugify(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")


def contains_regex(term: str) -> dict:
    """Case-insensitive 'contains' match (the old SQL ILIKE '%term%')."""
    return {"$regex": re.escape(term), "$options": "i"}


# ------------------------------------------------------------------ Loaders
async def attach_categories(db: AsyncIOMotorDatabase, products: Iterable[Product]) -> None:
    products = list(products)
    ids = list({p.category_id for p in products})
    if not ids:
        return
    cats = {c.id: c for c in await find_all(db, Category, db[CATEGORIES].find({"_id": {"$in": ids}}))}
    for p in products:
        p.category = cats.get(p.category_id)


async def attach_users(db: AsyncIOMotorDatabase, orders: Iterable[Order]) -> None:
    orders = list(orders)
    ids = list({o.user_id for o in orders})
    if not ids:
        return
    users = {u.id: u for u in await find_all(db, User, db[USERS].find({"_id": {"$in": ids}}))}
    for o in orders:
        o.user = users.get(o.user_id)


async def load_products(db: AsyncIOMotorDatabase, cursor) -> list[Product]:
    products = await find_all(db, Product, cursor)
    await attach_categories(db, products)
    return products


async def load_product(db: AsyncIOMotorDatabase, product_id: int) -> Optional[Product]:
    product = from_mongo(Product, await db[PRODUCTS].find_one({"_id": product_id}))
    if product:
        await attach_categories(db, [product])
    return product


async def load_orders(db: AsyncIOMotorDatabase, cursor) -> list[Order]:
    orders = await find_all(db, Order, cursor)
    await attach_users(db, orders)
    return orders


async def load_order(db: AsyncIOMotorDatabase, order_id: int) -> Optional[Order]:
    order = from_mongo(Order, await db[ORDERS].find_one({"_id": order_id}))
    if order:
        await attach_users(db, [order])
    return order


async def products_by_id(db: AsyncIOMotorDatabase, ids: Iterable[int]) -> dict[int, Product]:
    ids = list(set(ids))
    if not ids:
        return {}
    products = await load_products(db, db[PRODUCTS].find({"_id": {"$in": ids}}))
    return {p.id: p for p in products}


# ------------------------------------------------------------------ Pricing
async def compute_quote(
    db: AsyncIOMotorDatabase, items: list[CartItemIn], coupon_code: Optional[str] = None
) -> tuple[QuoteResponse, dict[int, Product]]:
    """Server-side source of truth for every price shown in the cart and charged at checkout."""
    quantities: dict[int, int] = {}
    for item in items:
        quantities[item.product_id] = quantities.get(item.product_id, 0) + item.quantity

    products = await products_by_id(db, quantities)

    lines: list[QuoteLine] = []
    problems: list[QuoteProblem] = []
    for pid, qty in quantities.items():
        p = products.get(pid)
        if p is None:
            problems.append(QuoteProblem(product_id=pid, reason="Product no longer exists"))
            continue
        if not p.is_available or p.stock <= 0:
            problems.append(QuoteProblem(product_id=pid, name=p.name, reason="Out of stock"))
            continue
        if p.stock < qty:
            problems.append(
                QuoteProblem(
                    product_id=pid, name=p.name, reason=f"Only {p.stock} left in stock",
                    available_stock=p.stock,
                )
            )
            continue
        lines.append(
            QuoteLine(
                product_id=p.id, name=p.name, unit=p.unit, image_url=p.image_url,
                price=p.price, mrp=p.mrp, quantity=qty, line_total=_money(p.price * qty),
            )
        )

    item_total = _money(sum(line.line_total for line in lines))
    mrp_total = _money(sum(line.mrp * line.quantity for line in lines))
    threshold = settings.FREE_DELIVERY_THRESHOLD
    delivery_fee = 0.0 if (item_total == 0 or item_total >= threshold) else settings.DELIVERY_FEE
    handling = settings.HANDLING_CHARGE if item_total > 0 else 0.0

    discount = 0.0
    applied = False
    message = None
    code = coupon_code.strip().upper() if coupon_code else None
    if code:
        coupon = COUPONS.get(code)
        if coupon is None:
            message = "Invalid coupon code"
        elif item_total < coupon["min_order"]:
            message = f"Add items worth ₹{coupon['min_order'] - item_total:.0f} more to use {code}"
        else:
            discount = min(coupon["flat"], item_total)
            applied = True
            message = f"₹{discount:.0f} saved with {code}"

    grand_total = _money(max(0.0, item_total + delivery_fee + handling - discount))
    bill = BillSummary(
        item_total=item_total,
        mrp_total=mrp_total,
        savings=_money(mrp_total - item_total),
        delivery_fee=delivery_fee,
        handling_charge=handling,
        discount=_money(discount),
        coupon_code=code if applied else None,
        coupon_applied=applied,
        coupon_message=message,
        free_delivery_threshold=threshold,
        amount_for_free_delivery=_money(max(0.0, threshold - item_total)) if item_total else threshold,
        grand_total=grand_total,
    )
    return QuoteResponse(lines=lines, bill=bill, problems=problems), products


# ------------------------------------------------------------------ Orders
def generate_order_number() -> str:
    return f"BLK{datetime.now(timezone.utc):%y%m%d}{secrets.randbelow(900000) + 100000}"


def order_out(order: Order) -> OrderOut:
    return OrderOut.model_validate(order)


async def _adjust_stock(db: AsyncIOMotorDatabase, order: Order, sign: int) -> None:
    """Atomically move stock for every item of the order (sign=-1 reserve, +1 restore)."""
    ops = []
    now = datetime.now(timezone.utc)
    for item in order.items:
        if not item.product_id:
            continue
        if sign < 0:  # never go below zero
            ops.append(UpdateOne(
                {"_id": item.product_id},
                [{"$set": {"stock": {"$max": [0, {"$subtract": ["$stock", item.quantity]}]},
                           "updated_at": now}}],
            ))
        else:
            ops.append(UpdateOne(
                {"_id": item.product_id},
                {"$inc": {"stock": item.quantity}, "$set": {"updated_at": now}},
            ))
    if ops:
        await db[PRODUCTS].bulk_write(ops, ordered=False)


async def confirm_order(db: AsyncIOMotorDatabase, order: Order) -> None:
    """Move an order into 'Order Placed': reserve stock and start the 10-minute clock.
    Caller saves the order."""
    await _adjust_stock(db, order, -1)
    order.status = OrderStatus.PLACED.value
    order.placed_at = datetime.now(timezone.utc)


async def restore_stock(db: AsyncIOMotorDatabase, order: Order) -> None:
    await _adjust_stock(db, order, +1)


async def apply_status(db: AsyncIOMotorDatabase, order: Order, new_status: str) -> None:
    """Validate and apply a status change. Caller saves the order."""
    current = order.status
    if current == new_status:
        return
    if current in (OrderStatus.DELIVERED.value, OrderStatus.CANCELLED.value):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, f"Order is already {current}")
    if current == OrderStatus.PAYMENT_PENDING.value and new_status != OrderStatus.CANCELLED.value:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Order is awaiting online payment")

    if new_status == OrderStatus.CANCELLED.value:
        if order.placed_at is not None:  # stock was reserved
            await restore_stock(db, order)
    elif new_status == OrderStatus.DELIVERED.value:
        order.delivered_at = datetime.now(timezone.utc)
        if order.payment_method == PaymentMethod.COD.value:
            order.payment_status = PaymentStatus.PAID.value  # cash collected

    order.status = new_status
    # Push for real progress; skip cancelling an online order that was never paid/placed.
    if new_status in STATUS_MESSAGES and order.placed_at is not None:
        _pending_push[order.id] = new_status


async def publish_order(order: Order, event: str = "order_updated") -> None:
    """Push the order to the admin dashboard and to the customer's tracking screen."""
    try:
        data = order_out(order).model_dump(mode="json")
        if order.status != OrderStatus.PAYMENT_PENDING.value:
            await manager.broadcast_admin(event, data)
        await manager.notify_order(order.id, event, data)
    finally:
        send_status_push(order)  # FCM push, even if a websocket broadcast failed


def send_status_push(order: Order) -> None:
    """Push 'Packing' / 'Out for Delivery' / 'Delivered' / 'Cancelled' to the customer (non-blocking)."""
    pending = _pending_push.pop(order.id, None)
    if pending is None or pending != order.status:
        return
    fire_and_forget(notify_order_status(order.user_id, order.id, order.order_number, order.status))


# ------------------------------------------------------------------ Demo auto-progress
_background_tasks: set[asyncio.Task] = set()


def schedule_auto_progress(order_id: int) -> None:
    if not settings.AUTO_PROGRESS_ORDERS:
        return
    task = asyncio.create_task(_auto_progress(order_id))
    _background_tasks.add(task)
    task.add_done_callback(_background_tasks.discard)


async def _auto_progress(order_id: int) -> None:
    step = max(5, settings.AUTO_PROGRESS_SECONDS // 3)
    for target in STATUS_FLOW[1:]:
        await asyncio.sleep(step)
        try:
            db = get_database()
            order = await load_order(db, order_id)
            if order is None or order.status in (
                OrderStatus.CANCELLED.value, OrderStatus.DELIVERED.value
            ):
                return
            if order.status in STATUS_FLOW and STATUS_FLOW.index(order.status) >= STATUS_FLOW.index(target):
                continue  # an admin already moved it further
            await apply_status(db, order, target)
            await save(db, order)
            await publish_order(order)
        except Exception:  # never crash the event loop over a demo helper
            log.exception("Auto-progress failed for order %s", order_id)
            return
