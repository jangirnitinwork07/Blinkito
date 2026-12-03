"""Blinkito API entry point.

Run (from the blinkito_backend folder):
    uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
Docs: http://localhost:8000/docs
Database: MongoDB Atlas via motor (MONGODB_URI / DB_NAME in .env).
"""
import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.config import settings
from app.database import close_client, get_database, init_db, ping
from app.notifications import init_firebase
from app.routers import admin_router, auth_router, order_router, payment_router, product_router
from app.seed_data import seed_database

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
log = logging.getLogger("blinkito")


@asynccontextmanager
async def lifespan(_app: FastAPI):
    await ping()
    log.info("Connected to MongoDB database '%s'", settings.DB_NAME)
    await init_db()
    if settings.SEED_ON_STARTUP:
        if await seed_database(get_database()):
            log.info("Database seeded with demo catalogue")
    init_firebase()  # logs a warning (no crash) when credentials are missing
    if not settings.razorpay_enabled:
        log.warning("RAZORPAY keys not set: online payments run in simulation mode only")
    if settings.JWT_SECRET.startswith("change-this"):
        log.warning("JWT_SECRET is the default value. Set a strong secret in .env before deploying")
    yield
    close_client()


app = FastAPI(
    title=settings.APP_NAME,
    version="1.0.0",
    description="Quick-commerce backend for Blinkito: catalogue, cart pricing, orders, Razorpay, admin.",
    lifespan=lifespan,
)

origins = settings.cors_origin_list
app.add_middleware(
    CORSMiddleware,
    allow_origins=origins,
    # Browsers reject credentials with "*"; we use Bearer tokens, so no cookies needed.
    allow_credentials=origins != ["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth_router.router)
app.include_router(product_router.router)
app.include_router(order_router.router)
app.include_router(payment_router.router)
app.include_router(admin_router.router)


@app.get("/", tags=["Health"])
async def root():
    return {"app": settings.APP_NAME, "status": "ok", "docs": "/docs"}


@app.get("/health", tags=["Health"])
async def health():
    from app.notifications import push_enabled

    return {"status": "ok", "razorpay_enabled": settings.razorpay_enabled, "push_enabled": push_enabled()}


@app.get("/health/db", tags=["Health"])
async def health_db():
    """Readiness probe: confirms MongoDB Atlas is reachable."""
    try:
        await ping()
        return {"status": "ok", "database": settings.DB_NAME}
    except Exception as exc:  # pragma: no cover
        from fastapi.responses import JSONResponse

        return JSONResponse(status_code=503, content={"status": "error", "detail": str(exc)})
