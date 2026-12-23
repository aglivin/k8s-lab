import uuid
from collections import Counter
from datetime import UTC

from psycopg.types.json import Jsonb


class NotFound(Exception):
    pass


class OutOfStock(Exception):
    pass


def create_order(conn, customer_id, items, idempotency_key):
    if not conn.execute("SELECT 1 FROM customers WHERE id = %s", [customer_id]).fetchone():
        raise NotFound(f"customer {customer_id} does not exist")

    new_order = conn.execute(
        """
        INSERT INTO orders (customer_id, total_cents, idempotency_key)
        VALUES (%s, 0, %s)
        ON CONFLICT (idempotency_key) DO NOTHING
        RETURNING id, created_at
        """,
        [customer_id, idempotency_key],
    ).fetchone()
    if new_order is None:
        existing = conn.execute("SELECT id FROM orders WHERE idempotency_key = %s", [idempotency_key]).fetchone()
        return get_order(conn, existing["id"]), False

    quantities = Counter()
    for product_id, quantity in items:
        quantities[product_id] += quantity

    products = conn.execute(
        "SELECT id, price_cents, stock FROM products WHERE id = ANY(%s) ORDER BY id FOR UPDATE",
        [list(quantities)],
    ).fetchall()
    if len(products) != len(quantities):
        raise NotFound("unknown product")

    total_cents = 0
    for product in products:
        quantity = quantities[product["id"]]
        if product["stock"] < quantity:
            raise OutOfStock(f"product {product['id']} has only {product['stock']} left")
        conn.execute("UPDATE products SET stock = stock - %s WHERE id = %s", [quantity, product["id"]])
        conn.execute(
            "INSERT INTO order_items (order_id, product_id, quantity, unit_price_cents) VALUES (%s, %s, %s, %s)",
            [new_order["id"], product["id"], quantity, product["price_cents"]],
        )
        total_cents += quantity * product["price_cents"]

    conn.execute("UPDATE orders SET total_cents = %s WHERE id = %s", [total_cents, new_order["id"]])
    order = get_order(conn, new_order["id"])
    add_event(conn, "order_created", order, new_order["created_at"])
    return order, True


def pay_order(conn, order_id):
    paid = conn.execute(
        "UPDATE orders SET status = 'paid', paid_at = now() WHERE id = %s AND status = 'created' RETURNING paid_at",
        [order_id],
    ).fetchone()
    order = get_order(conn, order_id)
    if paid:
        add_event(conn, "order_paid", order, paid["paid_at"])
    return order


def get_order(conn, order_id):
    order = conn.execute(
        """
        SELECT o.id, o.customer_id, c.country, o.status, o.total_cents
        FROM orders o
        JOIN customers c ON c.id = o.customer_id
        WHERE o.id = %s
        """,
        [order_id],
    ).fetchone()
    if order is None:
        raise NotFound(f"order {order_id} does not exist")
    order["items"] = conn.execute(
        """
        SELECT i.product_id, p.name AS product_name, p.category, i.quantity, i.unit_price_cents
        FROM order_items i
        JOIN products p ON p.id = i.product_id
        WHERE i.order_id = %s
        ORDER BY i.product_id
        """,
        [order_id],
    ).fetchall()
    return order


def add_event(conn, event_type, order, occurred_at):
    event_id = uuid.uuid4()
    payload = {
        "event_id": str(event_id),
        "event_type": event_type,
        "occurred_at": occurred_at.astimezone(UTC).isoformat(timespec="milliseconds").replace("+00:00", "Z"),
        "order_id": order["id"],
        "customer_id": order["customer_id"],
        "country": order["country"],
        "status": order["status"],
        "total_cents": order["total_cents"],
        "items": order["items"],
    }
    conn.execute(
        "INSERT INTO outbox (event_id, event_type, order_id, customer_id, payload) VALUES (%s, %s, %s, %s, %s)",
        [event_id, event_type, order["id"], order["customer_id"], Jsonb(payload)],
    )
