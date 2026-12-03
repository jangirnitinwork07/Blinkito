"""/orders: bill quote, place order, my orders, reorder, cancel, live tracking socket."""
from fastapi import APIRouter, Depends, HTTPException, Query, WebSocket, WebSocketDisconnect, status
from motor.motor_asyncio import AsyncIOMotorDatabase
from pymongo import DESCENDING

from app.auth import get_current_user, user_from_token
from app.database import ADDRESSES, ORDERS, ORDER_ITEMS_SEQ, from_mongo, get_by_id, get_database, get_db, insert, next_id, save
from app.models import (
    Address,
    Order,
    OrderItem,
    OrderStatus,
    PaymentMethod,
    PaymentStatus,
    User,
    UserRole,
)
from app.schemas import (
    OrderCreate,
    OrderOut,
    ProductOut,
    QuoteRequest,
    QuoteResponse,
    ReorderItem,
    ReorderResponse,
)
from app.services import (
    apply_status,
    compute_quote,
    confirm_order,
    generate_order_number,
    load_order,
    load_orders,
    order_out,
    products_by_id,
    publish_order,
    schedule_auto_progress,
)

router = APIRouter(prefix="/orders", tags=["Orders"])


async def get_order_for_user(db: AsyncIOMotorDatabase, order_id: int, user: User) -> Order:
    order = await load_order(db, order_id)
    if not order or (order.user_id != user.id and user.role != UserRole.ADMIN.value):
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Order not found")
    return order


@router.post("/quote", response_model=QuoteResponse)
async def quote(body: QuoteRequest, db: AsyncIOMotorDatabase = Depends(get_db)):
    """Bill summary for the cart screen (item total, delivery, handling, coupon, grand total).
    No login needed, so the cart works before sign-in."""
    result, _ = await compute_quote(db, body.items, body.coupon_code)
    return result


@router.post("", response_model=OrderOut, status_code=status.HTTP_201_CREATED)
async def place_order(
    body: OrderCreate, user: User = Depends(get_current_user), db: AsyncIOMotorDatabase = Depends(get_db)
):
    """COD orders are confirmed immediately. RAZORPAY orders start as 'Payment Pending'
    and are confirmed by /payment/verify."""
    result, _ = await compute_quote(db, body.items, body.coupon_code)
    if result.problems:
        raise HTTPException(
            status.HTTP_409_CONFLICT,
            detail={
                "message": "Some items in your cart are unavailable",
                "problems": [p.model_dump() for p in result.problems],
            },
        )
    if body.coupon_code and not result.bill.coupon_applied:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, result.bill.coupon_message or "Invalid coupon")

    # Resolve the delivery address -> snapshot stored on the order
    if body.address_id:
        address = await get_by_id(db, Address, body.address_id)
        if not address or address.user_id != user.id:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "Address not found")
        address_snapshot = address.snapshot()
    elif body.address:
        address_snapshot = body.address.model_dump()
    else:
        address = from_mongo(
            Address,
            await db[ADDRESSES].find_one(
                {"user_id": user.id, "is_default": True}, sort=[("created_at", DESCENDING)]
            ),
        )
        if not address:
            raise HTTPException(status.HTTP_400_BAD_REQUEST, "Please add a delivery address")
        address_snapshot = address.snapshot()

    bill = result.bill
    first_item_id = await next_id(db, ORDER_ITEMS_SEQ, count=len(result.lines))
    order = Order(
        order_number=generate_order_number(),
        user_id=user.id,
        status=OrderStatus.PAYMENT_PENDING.value,
        payment_method=body.payment_method,
        payment_status=PaymentStatus.PENDING.value,
        item_total=bill.item_total,
        delivery_fee=bill.delivery_fee,
        handling_charge=bill.handling_charge,
        discount=bill.discount,
        coupon_code=bill.coupon_code,
        grand_total=bill.grand_total,
        delivery_address=address_snapshot,
        items=[
            OrderItem(
                id=first_item_id + i,
                product_id=line.product_id, name=line.name, unit=line.unit,
                image_url=line.image_url, price=line.price, mrp=line.mrp, quantity=line.quantity,
            )
            for i, line in enumerate(result.lines)
        ],
    )
    order.user = user

    if body.payment_method == PaymentMethod.COD.value:
        await confirm_order(db, order)
    await insert(db, order)

    if order.status == OrderStatus.PLACED.value:
        await publish_order(order, event="order_created")
        schedule_auto_progress(order.id)
    return order_out(order)


@router.get("/my", response_model=list[OrderOut])
async def my_orders(
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=20, ge=1, le=100),
    include_unpaid: bool = False,
    user: User = Depends(get_current_user),
    db: AsyncIOMotorDatabase = Depends(get_db),
):
    query: dict = {"user_id": user.id}
    if not include_unpaid:
        query["status"] = {"$ne": OrderStatus.PAYMENT_PENDING.value}
    cursor = db[ORDERS].find(query).sort([("created_at", DESCENDING), ("_id", DESCENDING)]).skip(skip).limit(limit)
    return [order_out(o) for o in await load_orders(db, cursor)]


@router.get("/{order_id}", response_model=OrderOut)
async def get_order(
    order_id: int, user: User = Depends(get_current_user), db: AsyncIOMotorDatabase = Depends(get_db)
):
    return order_out(await get_order_for_user(db, order_id, user))


@router.post("/{order_id}/cancel", response_model=OrderOut)
async def cancel_order(
    order_id: int, user: User = Depends(get_current_user), db: AsyncIOMotorDatabase = Depends(get_db)
):
    order = await get_order_for_user(db, order_id, user)
    if order.status not in (OrderStatus.PAYMENT_PENDING.value, OrderStatus.PLACED.value):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Order can no longer be cancelled")
    if order.payment_status == PaymentStatus.PAID.value and order.payment_method == PaymentMethod.RAZORPAY.value:
        # Refunds need a Razorpay refund call; keep it explicit rather than silent.
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Paid orders must be cancelled by support")
    await apply_status(db, order, OrderStatus.CANCELLED.value)
    await save(db, order)
    await publish_order(order)
    return order_out(order)


@router.post("/{order_id}/reorder", response_model=ReorderResponse)
async def reorder(
    order_id: int, user: User = Depends(get_current_user), db: AsyncIOMotorDatabase = Depends(get_db)
):
    """Returns the old order's items with current price/stock so the app can refill the cart."""
    order = await get_order_for_user(db, order_id, user)
    products = await products_by_id(db, [i.product_id for i in order.items if i.product_id])

    items: list[ReorderItem] = []
    for item in order.items:
        p = products.get(item.product_id) if item.product_id else None
        if p is None or not p.is_available:
            items.append(ReorderItem(product_id=item.product_id, name=item.name, quantity=item.quantity,
                                     available=False, message="No longer available"))
            continue
        qty = min(item.quantity, p.stock)
        items.append(
            ReorderItem(
                product=ProductOut.model_validate(p), product_id=p.id, name=p.name,
                quantity=qty if qty > 0 else item.quantity,
                available=qty > 0,
                message=None if qty == item.quantity else ("Out of stock" if qty == 0 else f"Only {qty} left"),
            )
        )
    return ReorderResponse(items=items, all_available=all(i.available and i.message is None for i in items))


@router.websocket("/{order_id}/ws")
async def track_order(websocket: WebSocket, order_id: int, token: str = Query(...)):
    """Live order status. Connect with ws://HOST/orders/{id}/ws?token=JWT.
    Sends the current order immediately, then every status change."""
    from app.realtime import manager

    await websocket.accept()
    db = get_database()
    try:
        user = await user_from_token(token, db)
        order = await get_order_for_user(db, order_id, user)
    except HTTPException as exc:
        await websocket.close(code=4401 if exc.status_code == 401 else 4404, reason=str(exc.detail))
        return
    snapshot = order_out(order).model_dump(mode="json")

    manager.add_order_watcher(order_id, websocket)
    try:
        await websocket.send_json({"event": "order_snapshot", "data": snapshot})
        while True:  # keep the socket open; client may send "ping"
            message = await websocket.receive_text()
            if message == "ping":
                await websocket.send_json({"event": "pong"})
    except WebSocketDisconnect:
        pass
    finally:
        manager.remove_order_watcher(order_id, websocket)
