"""Seed the store with categories, 24 Indian grocery items and an admin user.

Runs automatically on startup when the DB is empty (SEED_ON_STARTUP=true), or manually:
    python -m app.seed_data          # seed if empty
    python -m app.seed_data --reset  # DROP all collections, recreate indexes and seed
"""
import argparse
import asyncio

from motor.motor_asyncio import AsyncIOMotorDatabase

from app.config import settings
from app.database import CATEGORIES as CATEGORIES_COLL, USERS, close_client, get_database, init_db, insert
from app.models import Category, Product, User, UserRole
from app.services import slugify


def img(photo_id: str) -> str:
    return f"https://images.unsplash.com/{photo_id}?w=400&q=80&auto=format&fit=crop"


# Order matters: ids 1..6 (banners in product_router point at 1 and 5).
CATEGORIES = [
    ("Fruits & Vegetables", img("photo-1610832958506-aa56368176cf")),
    ("Dairy, Bread & Eggs", img("photo-1628088062854-d1870b4553da")),
    ("Atta, Rice & Dal", img("photo-1586201375761-83865001e31c")),
    ("Beverages", img("photo-1544145945-f90425340c7e")),
    ("Snacks & Munchies", img("photo-1566478989037-eec170784d0b")),
    ("Personal Care", img("photo-1556228578-8c89e6adf883")),
]

# (category_index, name, unit, price, mrp, stock, image, description, highlights)
PRODUCTS = [
    # Fruits & Vegetables
    (0, "Banana (Robusta)", "6 pcs", 42, 52, 80, img("photo-1571771894821-ce9b6c11b08e"),
     "Naturally ripened Robusta bananas, rich in potassium and perfect for breakfast.",
     ["Naturally ripened", "Rich in potassium", "Great for smoothies"]),
    (0, "Fresh Tomato (Hybrid)", "500 g", 24, 32, 120, img("photo-1592924357228-91a4daadcfea"),
     "Firm, juicy hybrid tomatoes for curries, salads and chutneys.",
     ["Farm fresh", "Ideal for gravies", "Sorted & cleaned"]),
    (0, "Onion", "1 kg", 38, 49, 150, img("photo-1618512496248-a07fe83aa8cb"),
     "Everyday red onions with a sharp flavour, a staple of every Indian kitchen.",
     ["Kitchen staple", "Long shelf life"]),
    (0, "Potato", "1 kg", 32, 40, 8, img("photo-1518977676601-b53f82aba655"),
     "Starchy potatoes great for aloo sabzi, parathas and fries.",
     ["Versatile", "Fresh harvest"]),
    (0, "Shimla Apple", "4 pcs (~500 g)", 119, 149, 45, img("photo-1560806887-1e4cd0b6cbd6"),
     "Crisp and sweet apples from the hills of Himachal Pradesh.",
     ["Crunchy & sweet", "Hand picked"]),
    # Dairy, Bread & Eggs
    (1, "Toned Milk", "500 ml", 28, 28, 200, img("photo-1563636619-e9143da7973b"),
     "Pasteurised toned milk with 3% fat, ideal for tea, coffee and daily use.",
     ["Pasteurised", "3% fat", "Rich in calcium"]),
    (1, "Fresh Malai Paneer", "200 g", 89, 99, 6, img("photo-1631452180519-c014fe946bc7"),
     "Soft, fresh malai paneer for paneer tikka, bhurji and butter masala.",
     ["High protein", "Soft texture", "Keep refrigerated"]),
    (1, "Brown Bread", "400 g", 45, 50, 60, img("photo-1509440159596-0249088772ff"),
     "Freshly baked whole wheat brown bread, high in fibre.",
     ["Whole wheat", "No maida", "Baked daily"]),
    (1, "Farm Fresh Eggs", "6 pcs", 54, 60, 90, img("photo-1582722872445-44dc5f7e3c8f"),
     "Clean, farm-fresh white eggs packed with protein.",
     ["Protein rich", "Quality checked"]),
    (1, "Salted Butter", "100 g", 58, 62, 70, img("photo-1589985270826-4b7bb135bc9d"),
     "Creamy salted table butter, perfect on toast and parathas.",
     ["Made from fresh cream", "Rich taste"]),
    (1, "Fresh Dahi (Curd)", "400 g", 35, 40, 9, img("photo-1488477181946-6428a0291777"),
     "Thick and creamy curd set from toned milk.",
     ["Probiotic", "Thick & creamy"]),
    # Atta, Rice & Dal
    (2, "Whole Wheat Atta", "5 kg", 249, 310, 40, img("photo-1574323347407-f5e1ad6d020b"),
     "100% whole wheat chakki atta for soft, fluffy rotis.",
     ["Chakki fresh", "100% whole wheat", "High fibre"]),
    (2, "Basmati Rice", "1 kg", 129, 165, 55, img("photo-1586201375761-83865001e31c"),
     "Long grain aged basmati rice with a rich aroma, great for biryani and pulao.",
     ["Aged", "Extra long grain", "Aromatic"]),
    (2, "Toor Dal", "1 kg", 165, 199, 35, img("photo-1612257999756-61d09e5df9f3"),
     "Unpolished arhar / toor dal, the base of everyday dal tadka and sambar.",
     ["Unpolished", "Protein rich"]),
    # Beverages
    (3, "Masala Chai Tea", "250 g", 135, 160, 50, img("photo-1556679343-c7306c1976bc"),
     "Strong CTC tea blended with cardamom and ginger notes.",
     ["Strong & aromatic", "Assam CTC"]),
    (3, "Instant Coffee", "50 g", 165, 185, 4, img("photo-1559056199-641a0ac8b55e"),
     "Rich instant coffee granules for a quick cup any time.",
     ["100% coffee", "Rich aroma"]),
    (3, "Cola Soft Drink", "750 ml", 40, 45, 100, img("photo-1554866585-cd94860890b7"),
     "Chilled fizzy cola, best served cold.",
     ["Serve chilled"]),
    (3, "Mango Fruit Drink", "1 L", 75, 90, 65, img("photo-1600271886742-f049cd451bba"),
     "Thick mango drink made from Alphonso and Totapuri mango pulp.",
     ["Made with real mango"]),
    # Snacks & Munchies
    (4, "Classic Salted Chips", "52 g", 20, 20, 150, img("photo-1566478989037-eec170784d0b"),
     "Crispy potato chips with just the right amount of salt.",
     ["Crispy", "Party favourite"]),
    (4, "Aloo Bhujia Namkeen", "400 g", 99, 115, 75, img("photo-1599490659213-e2b9527bd087"),
     "Spicy, crunchy aloo bhujia made with besan and potato.",
     ["Crunchy", "Tea-time snack"]),
    (4, "Butter Cookies", "200 g", 55, 65, 7, img("photo-1558961363-fa8fdf82db35"),
     "Melt-in-the-mouth butter cookies, perfect with chai.",
     ["Made with butter", "Crispy & light"]),
    # Personal Care
    (5, "Neem Face Wash", "100 ml", 149, 180, 40, img("photo-1556228578-8c89e6adf883"),
     "Purifying neem and turmeric face wash for clear, fresh skin.",
     ["Neem & turmeric", "Soap free"]),
    (5, "Herbal Toothpaste", "150 g", 92, 105, 85, img("photo-1606103920295-9a091573f160"),
     "Herbal toothpaste with clove and neem for strong teeth and fresh breath.",
     ["Clove & neem", "Fluoride"]),
    (5, "Sandal Bathing Soap", "4 x 100 g", 165, 199, 55, img("photo-1600857544200-b2f666a9a2ec"),
     "Fragrant sandalwood bathing soap pack for soft, nourished skin.",
     ["Sandalwood fragrance", "Value pack"]),
]


async def seed_database(db: AsyncIOMotorDatabase) -> bool:
    """Seeds only when there are no categories yet. Returns True if it seeded."""
    # Make sure configured admin phones exist with the admin role.
    for phone in settings.admin_phone_list:
        existing = await db[USERS].find_one({"phone": phone})
        if existing is None:
            await insert(db, User(phone=phone, name="Blinkito Admin", role=UserRole.ADMIN.value))
        elif existing.get("role") != UserRole.ADMIN.value:
            await db[USERS].update_one({"_id": existing["_id"]}, {"$set": {"role": UserRole.ADMIN.value}})

    if await db[CATEGORIES_COLL].count_documents({}, limit=1) > 0:
        return False

    categories = []
    for i, (name, image) in enumerate(CATEGORIES):
        c = Category(name=name, slug=slugify(name), image_url=image, sort_order=i)
        await insert(db, c)  # ids 1..6 on a fresh database
        categories.append(c)

    for cat_idx, name, unit, price, mrp, stock, image, desc, highlights in PRODUCTS:
        await insert(
            db,
            Product(
                name=name, unit=unit, price=float(price), mrp=float(mrp), stock=stock,
                image_url=image, description=desc, highlights=highlights,
                category_id=categories[cat_idx].id, eta_minutes=settings.DELIVERY_ETA_MINUTES,
            ),
        )
    return True


async def _main(reset: bool) -> None:
    await init_db(drop=reset)
    seeded = await seed_database(get_database())
    print(
        f"Seeded {len(CATEGORIES)} categories and {len(PRODUCTS)} products."
        if seeded else "Database already has data, skipped seeding (use --reset to start fresh)."
    )
    print(f"Admin login phone(s): {', '.join(settings.admin_phone_list)}  |  OTP: {settings.DUMMY_OTP}")
    close_client()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Seed the Blinkito database")
    parser.add_argument("--reset", action="store_true", help="Drop all collections first")
    asyncio.run(_main(parser.parse_args().reset))
