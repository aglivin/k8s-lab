import re
import uuid
from concurrent.futures import ThreadPoolExecutor

import pytest

from app import orders


def place(pool, items, key=None, customer_id=1):
    with pool.connection() as conn:
        return orders.create_order(conn, customer_id, items, key)


def pay(pool, order_id):
    with pool.connection() as conn:
        return orders.pay_order(conn, order_id)


def test_order_reduces_stock_and_writes_outbox(pool, query):
    order, created = place(pool, [(1, 2), (2, 1), (1, 1)])

    assert created
    assert order["status"] == "created"
    assert order["total_cents"] == 3 * 1890 + 990
    assert [(i["product_id"], i["quantity"]) for i in order["items"]] == [(1, 3), (2, 1)]
    assert query("SELECT stock FROM products WHERE id IN (1, 2) ORDER BY id") == [
        {"stock": 997},
        {"stock": 999},
    ]
    assert query("SELECT event_type, sent_at FROM outbox") == [{"event_type": "order_created", "sent_at": None}]


def test_short_stock_changes_nothing(pool, query):
    with pytest.raises(orders.OutOfStock):
        place(pool, [(1, 1), (2, 1001)])

    assert query("SELECT count(*) FROM orders") == [{"count": 0}]
    assert query("SELECT count(*) FROM outbox") == [{"count": 0}]
    assert query("SELECT stock FROM products WHERE id = 1") == [{"stock": 1000}]


@pytest.mark.parametrize(("customer_id", "product_id"), [(999999, 1), (1, 999999)])
def test_unknown_customer_or_product(pool, customer_id, product_id):
    with pytest.raises(orders.NotFound):
        place(pool, [(product_id, 1)], customer_id=customer_id)


def test_concurrent_orders_never_oversell(pool, query):
    with pool.connection() as conn:
        conn.execute("UPDATE products SET stock = 10 WHERE id IN (1, 2)")

    def attempt(number):
        items = [(1, 1), (2, 1)] if number % 2 else [(2, 1), (1, 1)]
        try:
            place(pool, items)
            return True
        except orders.OutOfStock:
            return False

    with ThreadPoolExecutor(max_workers=10) as executor:
        results = list(executor.map(attempt, range(40)))

    assert sum(results) == 10
    assert query("SELECT stock FROM products WHERE id IN (1, 2)") == [{"stock": 0}, {"stock": 0}]


def test_idempotency_key_under_concurrency(pool, query):
    key = str(uuid.uuid4())

    with ThreadPoolExecutor(max_workers=10) as executor:
        results = list(executor.map(lambda _: place(pool, [(1, 1)], key), range(20)))

    assert len({order["id"] for order, _ in results}) == 1
    assert sum(created for _, created in results) == 1
    assert query("SELECT stock FROM products WHERE id = 1") == [{"stock": 999}]
    assert query("SELECT count(*) FROM outbox") == [{"count": 1}]


def test_pay_twice_gives_one_event(pool, query):
    order, _ = place(pool, [(1, 1)])

    with ThreadPoolExecutor(max_workers=10) as executor:
        results = list(executor.map(lambda _: pay(pool, order["id"]), range(10)))

    assert {result["status"] for result in results} == {"paid"}
    assert query("SELECT count(*) FROM outbox WHERE event_type = 'order_paid'") == [{"count": 1}]


def test_pay_unknown_order(pool):
    with pytest.raises(orders.NotFound):
        pay(pool, 999999)


def test_event_matches_contract(pool, query):
    order, _ = place(pool, [(1, 2)], customer_id=5)
    pay(pool, order["id"])

    created, paid = [row["payload"] for row in query("SELECT payload FROM outbox ORDER BY id")]

    assert set(created) == {
        "event_id",
        "event_type",
        "occurred_at",
        "order_id",
        "customer_id",
        "country",
        "status",
        "total_cents",
        "items",
    }
    uuid.UUID(created["event_id"])
    assert created["event_id"] != paid["event_id"]
    assert re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z", created["occurred_at"])
    assert (created["event_type"], created["status"]) == ("order_created", "created")
    assert (paid["event_type"], paid["status"]) == ("order_paid", "paid")
    assert (created["order_id"], created["customer_id"], created["country"]) == (order["id"], 5, "DE")
    assert created["total_cents"] == 3780
    assert created["items"] == [
        {
            "product_id": 1,
            "product_name": "Espresso Beans 1kg",
            "category": "coffee",
            "quantity": 2,
            "unit_price_cents": 1890,
        }
    ]
    assert paid["items"] == created["items"]
