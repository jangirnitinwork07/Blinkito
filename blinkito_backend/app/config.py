"""Central settings, loaded from environment variables / the .env file."""
from functools import lru_cache
from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict

BASE_DIR = Path(__file__).resolve().parent.parent  # .../blinkito_backend


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=BASE_DIR / ".env", env_file_encoding="utf-8", extra="ignore"
    )

    APP_NAME: str = "Blinkito API"
    DEBUG: bool = True

    # MongoDB Atlas connection string, e.g.
    # mongodb+srv://<user>:<password>@<cluster>.mongodb.net/?retryWrites=true&w=majority
    MONGODB_URI: str = "mongodb://localhost:27017"
    DB_NAME: str = "blinkito"

    # Auth
    JWT_SECRET: str = "change-this-secret-in-production"
    JWT_ALGORITHM: str = "HS256"
    JWT_EXPIRE_MINUTES: int = 60 * 24 * 7  # 7 days
    DUMMY_OTP: str = "123456"
    ADMIN_PHONES: str = "9999999999"  # comma separated

    # Razorpay (Test Mode keys start with rzp_test_)
    RAZORPAY_KEY_ID: str = ""
    RAZORPAY_SECRET: str = ""
    PAYMENT_SIMULATION_ENABLED: bool = True  # turn OFF in production

    # Firebase Cloud Messaging (push notifications)
    # Either paste the whole service-account JSON into FIREBASE_CREDENTIALS_JSON (Cloud Run),
    # or drop the file next to requirements.txt as firebase-adminsdk.json (local dev).
    FIREBASE_CREDENTIALS_JSON: str = ""
    FIREBASE_CREDENTIALS_FILE: str = "firebase-adminsdk.json"
    # Public URL of the Flutter web app, used so web notification clicks open /order/<id>
    FRONTEND_BASE_URL: str = ""

    # CORS ("*" or comma separated origins)
    CORS_ORIGINS: str = "*"

    # Store rules
    FREE_DELIVERY_THRESHOLD: float = 199.0
    DELIVERY_FEE: float = 25.0
    HANDLING_CHARGE: float = 4.0
    LOW_STOCK_THRESHOLD: int = 10
    DELIVERY_ETA_MINUTES: int = 10

    # Demo helpers
    SEED_ON_STARTUP: bool = True
    AUTO_PROGRESS_ORDERS: bool = False  # auto-move orders through statuses
    AUTO_PROGRESS_SECONDS: int = 180  # total time from Placed -> Delivered

    @property
    def admin_phone_list(self) -> list[str]:
        return [p.strip() for p in self.ADMIN_PHONES.split(",") if p.strip()]

    @property
    def razorpay_enabled(self) -> bool:
        return bool(self.RAZORPAY_KEY_ID and self.RAZORPAY_SECRET)

    @property
    def cors_origin_list(self) -> list[str]:
        if self.CORS_ORIGINS.strip() == "*":
            return ["*"]
        return [o.strip() for o in self.CORS_ORIGINS.split(",") if o.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()


settings = get_settings()
