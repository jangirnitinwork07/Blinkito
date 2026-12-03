"""/payment: Razorpay Test Mode order creation + signature verification,
plus a simulation endpoint for Flutter Web / local demos without keys.

Flow:
  1. App places order with payment_method=RAZORPAY      -> POST /orders  (status 'Payment Pending')
  2. App asks for a Razorpay order                      -> POST /payment/create-order
  3. App opens Razorpay checkout with key_id + razorpay_order_id
  4. App sends the 3 values Razorpay returns            -> POST /payment/verify
     Server checks HMAC-SHA256(order_id|payment_id, secret) == signature, then confirms the order.
"""
import hashlib
import hmac
import logging
import secrets

import httpx
from fastapi import APIRouter, Depends, HTTPException, status
from motor.motor_asyncio import AsyncIOMotorDatabase

from app.auth import get_current_user
from app.config import settings
from app.database import get_db, save
from app.models import Order, OrderStatus, PaymentMethod, PaymentStatus, User
from app.routers.order_router import get_order_for_user
from app.schemas import (
    PaymentConfigOut,
    PaymentCreateRequest,
    PaymentCreateResponse,
    PaymentResult,
    PaymentSimulateRequest,
    PaymentVerifyRequest,
)
from app.services import confirm_order, order_out, publish_order, schedule_auto_progress

router = APIRouter(prefix="/payment", tags=["Payment (Razorpay)"])
log = logging.getLogger("blinkito.payment")

RAZORPAY_ORDERS_URL = "https://api.razorpay.com/v1/orders"


def verify_razorpay_signature(razorpay_order_id: str, razorpay_payment_id: str, signature: str) -> bool:
    message = f"{razorpay_order_id}|{razorpay_payment_id}".encode()
    expected = hmac.new(settings.RAZORPAY_SECRET.encode(), message, hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected, signature)


async def create_razorpay_order(amount_paise: int, receipt: str, notes: dict) -> dict:
    """Calls the Razorpay Orders API (same call the official SDK makes)."""
    payload = {"amount": amount_paise, "currency": "INR", "receipt": receipt, "notes": notes}
    try:
        async with httpx.AsyncClient(timeout=15) as client:
            resp = await client.post(
                RAZORPAY_ORDERS_URL,
                json=payload,
                auth=(settings.RAZORPAY_KEY_ID, settings.RAZORPAY_SECRET),
            )
    except httpx.HTTPError as exc:
        log.exception("Razorpay unreachable")
        raise HTTPException(status.HTTP_502_BAD_GATEWAY, f"Could not reach Razorpay: {exc}") from exc
    if resp.status_code >= 400:
        log.error("Razorpay error %s: %s", resp.status_code, resp.text)
        detail = resp.json().get("error", {}).get("description", "Razorpay error") if resp.content else "Razorpay error"
        raise HTTPException(status.HTTP_502_BAD_GATEWAY, detail)
    return resp.json()


async def _payable_order(db: AsyncIOMotorDatabase, order_id: int, user: User) -> Order:
    order = await get_order_for_user(db, order_id, user)
    if order.payment_method != PaymentMethod.RAZORPAY.value:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "This order is Cash on Delivery")
    if order.status == OrderStatus.CANCELLED.value:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Order was cancelled")
    return order


async def _mark_paid(db: AsyncIOMotorDatabase, order: Order, payment_id: str) -> None:
    order.payment_status = PaymentStatus.PAID.value
    order.razorpay_payment_id = payment_id
    if order.status == OrderStatus.PAYMENT_PENDING.value:
        await confirm_order(db, order)
    await save(db, order)
    await publish_order(order, event="order_created")
    schedule_auto_progress(order.id)


@router.get("/config", response_model=PaymentConfigOut)
async def payment_config():
    """Tells the app whether real Razorpay keys are configured (public key only)."""
    return PaymentConfigOut(
        razorpay_enabled=settings.razorpay_enabled,
        key_id=settings.RAZORPAY_KEY_ID or None,
        simulation_enabled=settings.PAYMENT_SIMULATION_ENABLED,
    )


@router.post("/create-order", response_model=PaymentCreateResponse)
async def create_order(
    body: PaymentCreateRequest, user: User = Depends(get_current_user), db: AsyncIOMotorDatabase = Depends(get_db)
):
    order = await _payable_order(db, body.order_id, user)
    if order.payment_status == PaymentStatus.PAID.value:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Order is already paid")

    amount_paise = int(round(order.grand_total * 100))
    simulated = False
    if order.razorpay_order_id:  # re-opening checkout for the same order: reuse it
        rzp_order_id = order.razorpay_order_id
        simulated = rzp_order_id.startswith("order_sim_")
    elif settings.razorpay_enabled:
        rzp = await create_razorpay_order(
            amount_paise, receipt=order.order_number,
            notes={"order_id": str(order.id), "customer_phone": user.phone},
        )
        rzp_order_id = rzp["id"]
    elif settings.PAYMENT_SIMULATION_ENABLED:
        rzp_order_id = f"order_sim_{secrets.token_hex(7)}"
        simulated = True
    else:
        raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE, "Online payments are not configured")

    order.razorpay_order_id = rzp_order_id
    await save(db, order)

    return PaymentCreateResponse(
        order_id=order.id,
        order_number=order.order_number,
        razorpay_order_id=rzp_order_id,
        key_id=settings.RAZORPAY_KEY_ID or None,
        amount=amount_paise,
        description=f"Order {order.order_number}",
        prefill={"contact": f"+91{user.phone}", "name": user.name or "", "email": user.email or ""},
        simulated=simulated,
    )


@router.post("/verify", response_model=PaymentResult)
async def verify_payment(
    body: PaymentVerifyRequest, user: User = Depends(get_current_user), db: AsyncIOMotorDatabase = Depends(get_db)
):
    order = await _payable_order(db, body.order_id, user)
    if order.payment_status == PaymentStatus.PAID.value:
        return PaymentResult(success=True, message="Payment already verified", order=order_out(order))
    if order.razorpay_order_id != body.razorpay_order_id:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Razorpay order does not match this order")
    if not settings.razorpay_enabled:
        raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE, "Razorpay keys are not configured")

    if not verify_razorpay_signature(body.razorpay_order_id, body.razorpay_payment_id, body.razorpay_signature):
        order.payment_status = PaymentStatus.FAILED.value
        await save(db, order)
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Payment signature verification failed")

    await _mark_paid(db, order, body.razorpay_payment_id)
    return PaymentResult(success=True, message="Payment successful", order=order_out(order))


@router.post("/simulate", response_model=PaymentResult)
async def simulate_payment(
    body: PaymentSimulateRequest, user: User = Depends(get_current_user), db: AsyncIOMotorDatabase = Depends(get_db)
):
    """Fallback for Flutter Web / demos: marks the order paid (or failed) without Razorpay.
    Disabled when PAYMENT_SIMULATION_ENABLED=false."""
    if not settings.PAYMENT_SIMULATION_ENABLED:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Payment simulation is disabled")
    order = await _payable_order(db, body.order_id, user)
    if order.payment_status == PaymentStatus.PAID.value:
        return PaymentResult(success=True, message="Payment already completed", order=order_out(order))

    if not body.success:
        order.payment_status = PaymentStatus.FAILED.value
        await save(db, order)
        return PaymentResult(success=False, message="Payment failed (simulated)", order=order_out(order))

    await _mark_paid(db, order, f"pay_sim_{secrets.token_hex(7)}")
    return PaymentResult(success=True, message="Payment successful (simulated)", order=order_out(order))
