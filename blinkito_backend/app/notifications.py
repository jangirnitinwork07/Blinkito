"""Firebase Cloud Messaging (FCM) push notifications.

Credentials are looked up in this order:
  1. FIREBASE_CREDENTIALS_JSON - the whole service-account JSON as one env var (Cloud Run / Secret Manager)
  2. FIREBASE_CREDENTIALS_FILE - path to a service-account file (default: blinkito_backend/firebase-adminsdk.json)
If neither is available, pushes are skipped with a single warning; the API keeps working.
"""
import asyncio
import json
import logging
from pathlib import Path
from typing import Optional

from app.config import BASE_DIR, settings

log = logging.getLogger("blinkito.push")

_app = None  # firebase_admin.App once initialised
_init_attempted = False
_background_tasks: set[asyncio.Task] = set()

# Customer-facing copy for each status that triggers a push.
STATUS_MESSAGES: dict[str, tuple[str, str]] = {
    "Packing": ("Your order is being packed 📦", "Order #{num} is being packed and will leave shortly."),
    "Out for Delivery": ("Out for delivery 🛵", "Order #{num} is on its way. Keep your phone handy!"),
    "Delivered": ("Order delivered ✅", "Order #{num} has been delivered. Enjoy, and thanks for shopping with Blinkito!"),
    "Cancelled": ("Order cancelled", "Order #{num} has been cancelled. Any prepaid amount will be refunded."),
}


def _load_credentials():
    from firebase_admin import credentials

    raw = (settings.FIREBASE_CREDENTIALS_JSON or "").strip()
    if raw:
        try:
            return credentials.Certificate(json.loads(raw)), "FIREBASE_CREDENTIALS_JSON"
        except (ValueError, KeyError) as exc:
            log.error("FIREBASE_CREDENTIALS_JSON is not a valid service-account JSON: %s", exc)
            return None, None

    path = Path(settings.FIREBASE_CREDENTIALS_FILE or "firebase-adminsdk.json")
    if not path.is_absolute():
        path = BASE_DIR / path
    if path.is_file():
        try:
            return credentials.Certificate(str(path)), path.name
        except (ValueError, OSError) as exc:
            log.error("Could not read Firebase credentials file %s: %s", path, exc)
    return None, None


def init_firebase() -> bool:
    """Initialise firebase_admin once. Safe to call many times; never raises."""
    global _app, _init_attempted
    if _app is not None:
        return True
    if _init_attempted:
        return False
    _init_attempted = True
    try:
        import firebase_admin
    except ImportError:
        log.warning("firebase-admin is not installed: push notifications disabled")
        return False

    cred, source = _load_credentials()
    if cred is None:
        log.warning(
            "No Firebase credentials (set FIREBASE_CREDENTIALS_JSON or add firebase-adminsdk.json): "
            "push notifications disabled"
        )
        return False
    try:
        try:
            _app = firebase_admin.get_app()
        except ValueError:
            _app = firebase_admin.initialize_app(cred)
        log.info("Firebase Admin initialised from %s: push notifications enabled", source)
        return True
    except Exception:
        log.exception("Firebase Admin initialisation failed: push notifications disabled")
        return False


def push_enabled() -> bool:
    return init_firebase()


def _build_message(token: str, title: str, body: str, data: dict[str, str]):
    from firebase_admin import messaging

    link = None
    order_id = data.get("order_id")
    if settings.FRONTEND_BASE_URL and order_id:
        link = f"{settings.FRONTEND_BASE_URL.rstrip('/')}/order/{order_id}"

    return messaging.Message(
        token=token,
        notification=messaging.Notification(title=title, body=body),
        data=data,
        android=messaging.AndroidConfig(
            priority="high",
            notification=messaging.AndroidNotification(color="#7C3AED", sound="default", tag=f"order_{order_id}"),
        ),
        apns=messaging.APNSConfig(payload=messaging.APNSPayload(aps=messaging.Aps(sound="default"))),
        webpush=messaging.WebpushConfig(
            notification=messaging.WebpushNotification(icon="/icons/Icon-192.png", tag=f"order_{order_id}"),
            fcm_options=messaging.WebpushFCMOptions(link=link) if link and link.startswith("https://") else None,
        ),
    )


async def send_to_token(token: str, title: str, body: str, data: Optional[dict] = None) -> Optional[str]:
    """Send one push. Returns 'ok', 'invalid' (token should be removed) or None (skipped / failed)."""
    if not token or not init_firebase():
        return None
    from firebase_admin import exceptions, messaging

    payload = {k: str(v) for k, v in (data or {}).items() if v is not None}
    try:
        await asyncio.to_thread(messaging.send, _build_message(token, title, body, payload), app=_app)
        return "ok"
    except (messaging.UnregisteredError, messaging.SenderIdMismatchError):
        return "invalid"
    except exceptions.InvalidArgumentError as exc:
        log.warning("FCM rejected token: %s", exc)
        return "invalid"
    except Exception:
        log.exception("FCM send failed")
        return None


async def notify_user(user_id: int, title: str, body: str, data: Optional[dict] = None) -> None:
    """Look up the user's FCM token and push to it; drops tokens FCM reports as dead."""
    if not init_firebase():
        return
    from app.database import USERS, get_database

    db = get_database()
    doc = await db[USERS].find_one({"_id": user_id}, {"fcm_token": 1})
    token = (doc or {}).get("fcm_token")
    if not token:
        return
    result = await send_to_token(token, title, body, data)
    if result == "invalid":
        await db[USERS].update_one({"_id": user_id, "fcm_token": token}, {"$unset": {"fcm_token": "", "fcm_platform": ""}})
        log.info("Removed stale FCM token for user %s", user_id)


async def notify_order_status(user_id: int, order_id: int, order_number: str, status: str) -> None:
    copy = STATUS_MESSAGES.get(status)
    if copy is None:
        return
    title, body = copy
    await notify_user(
        user_id,
        title,
        body.format(num=order_number),
        {"type": "order_status", "order_id": order_id, "order_number": order_number, "status": status},
    )


def fire_and_forget(coro) -> None:
    """Run a push in the background so API responses never wait on FCM."""
    async def _runner():
        try:
            await coro
        except Exception:
            log.exception("Background push failed")

    task = asyncio.create_task(_runner())
    _background_tasks.add(task)
    task.add_done_callback(_background_tasks.discard)
