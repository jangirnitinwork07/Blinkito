"""Public catalogue: /categories, /products (search + filters), /banners, /coupons."""
from typing import Literal, Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status
from motor.motor_asyncio import AsyncIOMotorDatabase
from pymongo import ASCENDING

from app.database import CATEGORIES, PRODUCTS, find_all, from_mongo, get_db
from app.models import Category, Product
from app.schemas import BannerOut, CategoryOut, CouponOut, ProductOut, ProductPage
from app.services import contains_regex, list_coupons, load_product

router = APIRouter(tags=["Catalogue"])

BANNERS = [
    BannerOut(
        id=1, title="Fresh fruits & veggies", subtitle="Farm-fresh, delivered in 10 minutes",
        cta="Shop now", bg_color="#EDE9FE", category_id=1,
        image_url="https://images.unsplash.com/photo-1610832958506-aa56368176cf?w=800",
    ),
    BannerOut(
        id=2, title="Flat ₹50 OFF", subtitle="Use code BLINKITO50 on orders above ₹149",
        cta="Grab deal", bg_color="#DDD6FE",
        image_url="https://images.unsplash.com/photo-1542838132-92c53300491e?w=800",
    ),
    BannerOut(
        id=3, title="Snack o'clock", subtitle="Chips, namkeen & biscuits from ₹10",
        cta="Explore", bg_color="#F3E8FF", category_id=5,
        image_url="https://images.unsplash.com/photo-1599490659213-e2b9527bd087?w=800",
    ),
]

CATEGORY_ORDER = [("sort_order", ASCENDING), ("name", ASCENDING)]


async def active_categories(db: AsyncIOMotorDatabase) -> list[Category]:
    """Active categories in display order (sort_order, name)."""
    return await find_all(db, Category, db[CATEGORIES].find({"is_active": True}).sort(CATEGORY_ORDER))


async def product_counts(db: AsyncIOMotorDatabase, only_available: bool) -> dict[int, int]:
    match = {"is_available": True} if only_available else {}
    rows = db[PRODUCTS].aggregate([{"$match": match}, {"$group": {"_id": "$category_id", "cnt": {"$sum": 1}}}])
    return {r["_id"]: r["cnt"] async for r in rows}


def categories_out(categories: list[Category], counts: dict[int, int]) -> list[CategoryOut]:
    out = []
    for category in categories:
        item = CategoryOut.model_validate(category)
        item.product_count = counts.get(category.id, 0)
        out.append(item)
    return out


async def query_active_products(
    db: AsyncIOMotorDatabase,
    *,
    filters: Optional[list[dict]] = None,
    search: Optional[str] = None,
    sort: str = "relevance",
    skip: int = 0,
    limit: int = 50,
    with_total: bool = True,
) -> tuple[list[Product], int]:
    """Available products in active categories, with the same search/sort rules as before."""
    cats = await active_categories(db)
    cat_by_id = {c.id: c for c in cats}
    cat_order = [c.id for c in cats]  # index in this list == category display rank

    clauses: list[dict] = [{"is_available": True}, {"category_id": {"$in": cat_order}}]
    clauses += filters or []
    if search and search.strip():
        term = search.strip()
        rx = contains_regex(term)
        matching_cats = [c.id for c in cats if term.lower() in c.name.lower()]
        clauses.append({"$or": [{"name": rx}, {"description": rx}, {"category_id": {"$in": matching_cats}}]})
    match = {"$and": clauses}

    if sort == "price_asc":
        sort_stage = {"price": 1, "_id": 1}
    elif sort == "price_desc":
        sort_stage = {"price": -1, "_id": 1}
    elif sort == "discount":
        sort_stage = {"_discount": -1, "_id": 1}
    elif sort == "newest":
        sort_stage = {"created_at": -1, "_id": -1}
    else:  # relevance: in-stock first, then category order, then name
        sort_stage = {"_has_stock": -1, "_cat_rank": 1, "name": 1, "_id": 1}

    pipeline = [
        {"$match": match},
        {"$addFields": {
            "_has_stock": {"$cond": [{"$gt": ["$stock", 0]}, 1, 0]},
            "_cat_rank": {"$indexOfArray": [cat_order, "$category_id"]},
            "_discount": {"$cond": [
                {"$gt": ["$mrp", 0]},
                {"$divide": [{"$subtract": ["$mrp", "$price"]}, "$mrp"]},
                0,
            ]},
        }},
        {"$sort": sort_stage},
        {"$facet": {
            "items": [{"$skip": skip}, {"$limit": limit}, {"$project": {"_has_stock": 0, "_cat_rank": 0, "_discount": 0}}],
            "total": [{"$count": "n"}] if with_total else [{"$limit": 0}],
        }},
    ]
    result = await db[PRODUCTS].aggregate(pipeline).to_list(length=1)
    facet = result[0] if result else {"items": [], "total": []}
    products = [from_mongo(Product, d) for d in facet["items"]]
    for p in products:
        p.category = cat_by_id.get(p.category_id)
    total = facet["total"][0]["n"] if facet["total"] else 0
    return products, total


@router.get("/categories", response_model=list[CategoryOut])
async def list_categories(db: AsyncIOMotorDatabase = Depends(get_db)):
    return categories_out(await active_categories(db), await product_counts(db, only_available=True))


@router.get("/products", response_model=ProductPage)
async def list_products(
    search: Optional[str] = Query(default=None, max_length=100),
    category_id: Optional[int] = None,
    in_stock_only: bool = False,
    sort: Literal["relevance", "price_asc", "price_desc", "discount", "newest"] = "relevance",
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    db: AsyncIOMotorDatabase = Depends(get_db),
):
    filters: list[dict] = []
    if category_id:
        filters.append({"category_id": category_id})
    if in_stock_only:
        filters.append({"stock": {"$gt": 0}})
    items, total = await query_active_products(
        db, filters=filters, search=search, sort=sort, skip=skip, limit=limit
    )
    return ProductPage(
        items=[ProductOut.model_validate(p) for p in items], total=total, skip=skip, limit=limit
    )


@router.get("/products/{product_id}", response_model=ProductOut)
async def get_product(product_id: int, db: AsyncIOMotorDatabase = Depends(get_db)):
    product = await load_product(db, product_id)
    if not product or not product.is_available:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Product not found")
    return product


@router.get("/products/{product_id}/similar", response_model=list[ProductOut])
async def similar_products(
    product_id: int, limit: int = Query(default=10, ge=1, le=20), db: AsyncIOMotorDatabase = Depends(get_db)
):
    product = from_mongo(Product, await db[PRODUCTS].find_one({"_id": product_id}))
    if not product:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Product not found")
    items, _ = await query_active_products(
        db,
        filters=[{"category_id": product.category_id}, {"_id": {"$ne": product.id}}],
        limit=limit,
        with_total=False,
    )
    return items


@router.get("/banners", response_model=list[BannerOut])
async def banners():
    return BANNERS


@router.get("/coupons", response_model=list[CouponOut])
async def coupons():
    return list_coupons()
