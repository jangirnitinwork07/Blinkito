"""Pydantic request / response models."""
import re
from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

PHONE_RE = re.compile(r"^[6-9]\d{9}$")


def normalize_phone(value: str) -> str:
    digits = re.sub(r"\D", "", value or "")
    if len(digits) > 10 and digits.startswith("91"):
        digits = digits[-10:]
    if not PHONE_RE.match(digits):
        raise ValueError("Enter a valid 10-digit Indian mobile number")
    return digits


class ORMModel(BaseModel):
    model_config = ConfigDict(from_attributes=True)


# ---------------------------------------------------------------- Auth / User
class LoginRequest(BaseModel):
    phone: str

    @field_validator("phone")
    @classmethod
    def check_phone(cls, v: str) -> str:
        return normalize_phone(v)


class LoginResponse(BaseModel):
    message: str
    phone: str
    dev_otp: Optional[str] = None  # only returned while DEBUG=true


class VerifyOTPRequest(BaseModel):
    phone: str
    otp: str = Field(min_length=4, max_length=8)
    name: Optional[str] = Field(default=None, max_length=100)

    @field_validator("phone")
    @classmethod
    def check_phone(cls, v: str) -> str:
        return normalize_phone(v)


class UserOut(ORMModel):
    id: int
    phone: str
    name: Optional[str] = None
    email: Optional[str] = None
    role: str
    created_at: datetime


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserOut
    is_new_user: bool = False


class UserUpdate(BaseModel):
    name: Optional[str] = Field(default=None, max_length=100)
    email: Optional[str] = Field(default=None, max_length=150)


class FCMTokenIn(BaseModel):
    token: str = Field(min_length=10, max_length=4096)
    platform: Optional[str] = Field(default=None, max_length=20)  # android / ios / web


class FCMTokenOut(BaseModel):
    message: str
    push_enabled: bool


# ---------------------------------------------------------------- Addresses
class AddressBase(BaseModel):
    label: str = Field(default="Home", max_length=30)
    receiver_name: Optional[str] = Field(default=None, max_length=100)
    receiver_phone: Optional[str] = None
    line1: str = Field(min_length=2, max_length=255)
    line2: Optional[str] = Field(default=None, max_length=255)
    landmark: Optional[str] = Field(default=None, max_length=150)
    city: str = Field(min_length=2, max_length=80)
    pincode: str = Field(pattern=r"^\d{6}$")


class AddressCreate(AddressBase):
    is_default: bool = False


class AddressUpdate(BaseModel):
    label: Optional[str] = None
    receiver_name: Optional[str] = None
    receiver_phone: Optional[str] = None
    line1: Optional[str] = None
    line2: Optional[str] = None
    landmark: Optional[str] = None
    city: Optional[str] = None
    pincode: Optional[str] = Field(default=None, pattern=r"^\d{6}$")
    is_default: Optional[bool] = None


class AddressOut(AddressBase, ORMModel):
    id: int
    is_default: bool


# ---------------------------------------------------------------- Categories
class CategoryCreate(BaseModel):
    name: str = Field(min_length=2, max_length=80)
    image_url: Optional[str] = None
    sort_order: int = 0
    is_active: bool = True


class CategoryUpdate(BaseModel):
    name: Optional[str] = Field(default=None, min_length=2, max_length=80)
    image_url: Optional[str] = None
    sort_order: Optional[int] = None
    is_active: Optional[bool] = None


class CategoryOut(ORMModel):
    id: int
    name: str
    slug: str
    image_url: Optional[str] = None
    sort_order: int
    is_active: bool
    product_count: Optional[int] = None


# ---------------------------------------------------------------- Products
class ProductBase(BaseModel):
    name: str = Field(min_length=2, max_length=150)
    description: Optional[str] = None
    highlights: list[str] = Field(default_factory=list)
    category_id: int
    price: float = Field(gt=0)
    mrp: float = Field(gt=0)
    unit: str = Field(min_length=1, max_length=40)
    stock: int = Field(ge=0, default=0)
    image_url: Optional[str] = None
    is_available: bool = True
    eta_minutes: int = Field(default=10, ge=1, le=120)


class ProductCreate(ProductBase):
    @model_validator(mode="after")
    def check_mrp(self):
        if self.mrp < self.price:
            raise ValueError("MRP cannot be lower than the selling price")
        return self


class ProductUpdate(BaseModel):
    name: Optional[str] = Field(default=None, min_length=2, max_length=150)
    description: Optional[str] = None
    highlights: Optional[list[str]] = None
    category_id: Optional[int] = None
    price: Optional[float] = Field(default=None, gt=0)
    mrp: Optional[float] = Field(default=None, gt=0)
    unit: Optional[str] = None
    stock: Optional[int] = Field(default=None, ge=0)
    image_url: Optional[str] = None
    is_available: Optional[bool] = None
    eta_minutes: Optional[int] = Field(default=None, ge=1, le=120)


class ProductOut(ProductBase, ORMModel):
    id: int
    category_name: Optional[str] = None
    discount_percent: int = 0
    in_stock: bool = True
    created_at: datetime
    updated_at: datetime


class ProductPage(BaseModel):
    items: list[ProductOut]
    total: int
    skip: int
    limit: int


class BannerOut(BaseModel):
    id: int
    title: str
    subtitle: str
    cta: str
    image_url: Optional[str] = None
    bg_color: str  # hex, light purple / pastel
    category_id: Optional[int] = None


# ---------------------------------------------------------------- Cart / Bill
class CartItemIn(BaseModel):
    product_id: int
    quantity: int = Field(ge=1, le=50)


class QuoteRequest(BaseModel):
    items: list[CartItemIn] = Field(min_length=1)
    coupon_code: Optional[str] = None


class QuoteLine(BaseModel):
    product_id: int
    name: str
    unit: str
    image_url: Optional[str] = None
    price: float
    mrp: float
    quantity: int
    line_total: float


class QuoteProblem(BaseModel):
    product_id: int
    name: Optional[str] = None
    reason: str
    available_stock: int = 0


class BillSummary(BaseModel):
    item_total: float
    mrp_total: float
    savings: float
    delivery_fee: float
    handling_charge: float
    discount: float
    coupon_code: Optional[str] = None
    coupon_applied: bool = False
    coupon_message: Optional[str] = None
    free_delivery_threshold: float
    amount_for_free_delivery: float
    grand_total: float


class QuoteResponse(BaseModel):
    lines: list[QuoteLine]
    bill: BillSummary
    problems: list[QuoteProblem] = Field(default_factory=list)


class CouponOut(BaseModel):
    code: str
    description: str
    flat_discount: float
    min_order: float


# ---------------------------------------------------------------- Orders
class OrderCreate(BaseModel):
    items: list[CartItemIn] = Field(min_length=1)
    coupon_code: Optional[str] = None
    payment_method: Literal["COD", "RAZORPAY"] = "COD"
    address_id: Optional[int] = None
    address: Optional[AddressBase] = None  # inline address if not saved


class OrderItemOut(ORMModel):
    id: int
    product_id: Optional[int] = None
    name: str
    unit: str
    image_url: Optional[str] = None
    price: float
    mrp: float
    quantity: int
    line_total: float


class OrderOut(ORMModel):
    id: int
    order_number: str
    status: str
    payment_method: str
    payment_status: str
    razorpay_order_id: Optional[str] = None
    item_total: float
    delivery_fee: float
    handling_charge: float
    discount: float
    coupon_code: Optional[str] = None
    grand_total: float
    delivery_address: dict
    customer_name: Optional[str] = None
    customer_phone: Optional[str] = None
    item_count: int
    items: list[OrderItemOut]
    created_at: datetime
    updated_at: datetime
    placed_at: Optional[datetime] = None
    delivered_at: Optional[datetime] = None
    estimated_delivery_at: Optional[datetime] = None


OrderStatusLiteral = Literal["Order Placed", "Packing", "Out for Delivery", "Delivered", "Cancelled"]


class OrderStatusUpdate(BaseModel):
    status: OrderStatusLiteral


class ReorderItem(BaseModel):
    product: Optional[ProductOut] = None
    product_id: Optional[int] = None
    name: str
    quantity: int
    available: bool
    message: Optional[str] = None


class ReorderResponse(BaseModel):
    items: list[ReorderItem]
    all_available: bool


# ---------------------------------------------------------------- Payment
class PaymentConfigOut(BaseModel):
    razorpay_enabled: bool
    key_id: Optional[str] = None
    simulation_enabled: bool


class PaymentCreateRequest(BaseModel):
    order_id: int


class PaymentCreateResponse(BaseModel):
    order_id: int
    order_number: str
    razorpay_order_id: str
    key_id: Optional[str] = None
    amount: int  # paise
    currency: str = "INR"
    name: str = "Blinkito"
    description: str
    prefill: dict
    simulated: bool = False


class PaymentVerifyRequest(BaseModel):
    order_id: int
    razorpay_order_id: str
    razorpay_payment_id: str
    razorpay_signature: str


class PaymentSimulateRequest(BaseModel):
    order_id: int
    success: bool = True


class PaymentResult(BaseModel):
    success: bool
    message: str
    order: OrderOut


# ---------------------------------------------------------------- Admin
class DashboardStats(BaseModel):
    total_revenue: float
    total_orders: int
    active_products: int
    low_stock_count: int
    todays_orders: int
    todays_revenue: float
    pending_orders: int
    orders_by_status: dict[str, int]
    low_stock_products: list[ProductOut]
    recent_orders: list[OrderOut]


class StockUpdate(BaseModel):
    stock: int = Field(ge=0)
