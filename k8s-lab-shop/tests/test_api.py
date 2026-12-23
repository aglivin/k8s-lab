import pytest
from fastapi.testclient import TestClient

from app.main import create_app


@pytest.fixture(scope="module")
def client(database_url, pool):
    with TestClient(create_app(database_url)) as client:
        yield client


def order_body(quantity=1, product_id=1):
    return {"customer_id": 1, "items": [{"product_id": product_id, "quantity": quantity}]}


def test_health_endpoints_and_pod_name(client):
    assert client.get("/healthz").status_code == 200
    assert client.get("/readyz").status_code == 200
    response = client.get("/whoami")
    assert response.json()["pod"] == response.headers["X-Pod"]


def test_order_lifecycle(client):
    first = client.post("/orders", json=order_body(), headers={"Idempotency-Key": "abc"})
    again = client.post("/orders", json=order_body(), headers={"Idempotency-Key": "abc"})

    assert (first.status_code, again.status_code) == (201, 200)
    assert first.json() == again.json()
    order_id = first.json()["id"]
    assert client.post(f"/orders/{order_id}/pay").json()["status"] == "paid"
    assert client.get(f"/orders/{order_id}").json()["status"] == "paid"
    assert len(client.get("/products").json()) == 20


@pytest.mark.parametrize(
    ("body", "status"),
    [
        (order_body(quantity=0), 422),
        (order_body(quantity=101), 422),
        ({"customer_id": 1, "items": []}, 422),
        (order_body(product_id=10**30), 422),
        (order_body(product_id=999999), 404),
    ],
)
def test_bad_input(client, body, status):
    assert client.post("/orders", json=body).status_code == status


def test_missing_order_and_short_stock(client, pool):
    assert client.get("/orders/999999").status_code == 404
    assert client.post("/orders/999999/pay").status_code == 404
    with pool.connection() as conn:
        conn.execute("UPDATE products SET stock = 0 WHERE id = 1")
    assert client.post("/orders", json=order_body()).status_code == 409


def test_page_escapes_database_values(client, pool):
    with pool.connection() as conn:
        conn.execute("UPDATE products SET name = '<script>x</script>' WHERE id = 20")
    try:
        page = client.get("/").text
    finally:
        with pool.connection() as conn:
            conn.execute("UPDATE products SET name = 'Hazelnut Spread' WHERE id = 20")

    assert "<script>x</script>" not in page
    assert "&lt;script&gt;x&lt;/script&gt;" in page
