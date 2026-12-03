"""MongoDB documents as pydantic models: User, Address, Category, Product, Order (+ embedded OrderItem).

Every model keeps the attribute names and computed properties the old SQLAlchemy models had,
so the response schemas (from_attributes=True) produce byte-for-byte the same JSON.
`category` on Product and `user` on Order are filled in by loaders and never stored.
"""
import enum
from datetime import datetime, timedelta, timezone
from typing import Any, ClassVar, Optional

from pydantic import BaseModel, ConfigDict, Field

from app.config import settings
from app.database import ADDRESSES, CATEGORIES, ORDERS, PRODUCTS, USERS


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


class UserRole(str, enum.Enum):
    CUSTOMER = "customer"
    ADMIN = "admin"


class OrderStatus(str, enum.Enum):
    PAYMENT_PENDING = "Payment Pending"
    PLACED = "Order Placed"
    PACKING = "Packing"
    OUT_FOR_DELIVERY = "Out for Delivery"
    DELIVERED = "Delivered"
    CANCELLED = "Cancelled"


# The four statuses an admin moves an order through, in order.
STATUS_FLOW = [
    OrderStatus.PLACED.value,
    OrderStatus.PACKING.value,
    OrderStatus.OUT_FOR_DELIVERY.value,
    OrderStatus.DELIVERED.value,
]


class PaymentMethod(str, enum.Enum):
    COD = "COD"
    RAZORPAY = "RAZORPAY"


class PaymentStatus(str, enum.Enum):
    PENDING = "pending"
    PAID = "paid"
    FAILED = "failed"


class MongoModel(BaseModel):
    model_config = ConfigDict(extra="ignore", arbitrary_types_allowed=True)
    __collection__: ClassVar[str] = ""

    id: int = 0


class User(MongoModel):
    __collection__: ClassVar[str] = USERS

    phone: str
    name: Optional[str] = None
    email: Optional[str] = None
    role: str = UserRole.CUSTOMER.value
    is_active: bool = True
    created_at: datetime = Field(default_factory=utcnow)
    # Push notifications (latest device that registered)
    fcm_token: Optional[str] = None
    fcm_platform: Optional[str] = None
    fcm_updated_at: Optional[datetime] = None


class Address(MongoModel):
    __collection__: ClassVar[str] = ADDRESSES

    user_id: int
    label: str = "Home"  # Home / Work / Other
    receiver_name: Optional[str] = None
    receiver_phone: Optional[str] = None
    line1: str  # house / flat / floor
    line2: Optional[str] = None  # area / street
    landmark: Optional[str] = None
    city: str
    pincode: str
    is_default: bool = False
    created_at: datetime = Field(default_factory=utcnow)

    def snapshot(self) -> dict:
        return {
            "label": self.label,
            "receiver_name": self.receiver_name,
            "receiver_phone": self.receiver_phone,
            "line1": self.line1,
            "line2": self.line2,
            "landmark": self.landmark,
            "city": self.city,
            "pincode": self.pincode,
        }


class Category(MongoModel):
    __collection__: ClassVar[str] = CATEGORIES

    name: str
    slug: str
    image_url: Optional[str] = None
    sort_order: int = 0
    is_active: bool = True
    created_at: datetime = Field(default_factory=utcnow)


class Product(MongoModel):
    __collection__: ClassVar[str] = PRODUCTS

    name: str
    description: Optional[str] = None
    highlights: list[str] = Field(default_factory=list)
    category_id: int
    price: float  # selling price
    mrp: float
    unit: str  # "500 g", "1 L", "6 pcs"
    stock: int = 0
    image_url: Optional[str] = None
    is_available: bool = True
    eta_minutes: int = 10
    created_at: datetime = Field(default_factory=utcnow)
    updated_at: datetime = Field(default_factory=utcnow)

    # Loaded, never stored
    category: Optional[Category] = Field(default=None, exclude=True)

    def touch(self) -> None:
        self.updated_at = utcnow()

    @property
    def category_name(self) -> Optional[str]:
        return self.category.name if self.category else None

    @property
    def discount_percent(self) -> int:
        if not self.mrp or self.mrp <= self.price:
            return 0
        return int(round((self.mrp - self.price) * 100 / self.mrp))

    @property
    def in_stock(self) -> bool:
        return self.is_available and self.stock > 0


class OrderItem(BaseModel):
    """Embedded in Order.items. Snapshot of the product at order time."""

    model_config = ConfigDict(extra="ignore")

    id: int
    product_id: Optional[int] = None  # set to None when the product is deleted
    name: str
    unit: str
    image_url: Optional[str] = None
    price: float
    mrp: float
    quantity: int

    @property
    def line_total(self) -> float:
        return round(self.price * self.quantity, 2)


class Order(MongoModel):
    __collection__: ClassVar[str] = ORDERS

    order_number: str
    user_id: int
    status: str = OrderStatus.PLACED.value

    payment_method: str = PaymentMethod.COD.value
    payment_status: str = PaymentStatus.PENDING.value
    razorpay_order_id: Optional[str] = None
    razorpay_payment_id: Optional[str] = None

    item_total: float = 0
    delivery_fee: float = 0
    handling_charge: float = 0
    discount: float = 0
    coupon_code: Optional[str] = None
    grand_total: float = 0

    delivery_address: dict[str, Any] = Field(default_factory=dict)  # snapshot
    items: list[OrderItem] = Field(default_factory=list)

    created_at: datetime = Field(default_factory=utcnow)
    updated_at: datetime = Field(default_factory=utcnow)
    placed_at: Optional[datetime] = None  # confirmed time
    delivered_at: Optional[datetime] = None

    # Loaded, never stored
    user: Optional[User] = Field(default=None, exclude=True)

    def touch(self) -> None:
        self.updated_at = utcnow()

    @property
    def customer_name(self) -> Optional[str]:
        return self.user.name if self.user else None

    @property
    def customer_phone(self) -> Optional[str]:
        return self.user.phone if self.user else None

    @property
    def item_count(self) -> int:
        return sum(i.quantity for i in self.items)

    @property
    def estimated_delivery_at(self) -> Optional[datetime]:
        if not self.placed_at:
            return None
        return self.placed_at + timedelta(minutes=settings.DELIVERY_ETA_MINUTES)
