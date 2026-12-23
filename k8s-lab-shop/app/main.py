import os
import socket
from contextlib import asynccontextmanager
from typing import Annotated

import psycopg
from fastapi import FastAPI, Header, Request, Response
from fastapi.responses import HTMLResponse, JSONResponse
from pydantic import BaseModel, Field

from app import orders, page
from app.db import create_pool

POD = socket.gethostname()
Id = Annotated[int, Field(ge=1, le=2_000_000_000)]


class Item(BaseModel):
    product_id: Id
    quantity: Annotated[int, Field(ge=1, le=100)]


class NewOrder(BaseModel):
    customer_id: Id
    items: Annotated[list[Item], Field(min_length=1, max_length=50)]


def create_app(database_url=None):
    if database_url is None:
        database_url = os.environ.get("DATABASE_URL", "")

    @asynccontextmanager
    async def lifespan(app):
        with create_pool(database_url, max_size=int(os.environ.get("POOL_SIZE", "5"))) as pool:
            app.state.pool = pool
            yield

    app = FastAPI(title="shop", lifespan=lifespan)

    def db():
        return app.state.pool.connection()

    def all_products():
        with db() as conn:
            return conn.execute("SELECT id, name, category, price_cents, stock FROM products ORDER BY id").fetchall()

    @app.middleware("http")
    async def add_pod_header(request: Request, call_next):
        response = await call_next(request)
        response.headers["X-Pod"] = POD
        return response

    @app.exception_handler(orders.NotFound)
    def not_found(request, error):
        return JSONResponse({"detail": str(error)}, status_code=404)

    @app.exception_handler(orders.OutOfStock)
    def out_of_stock(request, error):
        return JSONResponse({"detail": str(error)}, status_code=409)

    @app.exception_handler(psycopg.OperationalError)
    def database_unavailable(request, error):
        return JSONResponse({"detail": "database unavailable"}, status_code=503)

    @app.get("/healthz")
    def healthz():
        return {"status": "ok"}

    @app.get("/readyz")
    def readyz():
        with app.state.pool.connection(timeout=2) as conn:
            conn.execute("SELECT 1")
        return {"status": "ready"}

    @app.get("/whoami")
    def whoami():
        return {"pod": POD}

    @app.get("/products")
    def products():
        return all_products()

    @app.get("/", response_class=HTMLResponse)
    def home():
        return page.render(POD, all_products())

    @app.post("/orders", status_code=201)
    def create_order(
        body: NewOrder,
        response: Response,
        idempotency_key: Annotated[str | None, Header(min_length=1, max_length=100)] = None,
    ):
        items = [(item.product_id, item.quantity) for item in body.items]
        with db() as conn:
            order, created = orders.create_order(conn, body.customer_id, items, idempotency_key)
        if not created:
            response.status_code = 200
        return order

    @app.get("/orders/{order_id}")
    def get_order(order_id: int):
        with db() as conn:
            return orders.get_order(conn, order_id)

    @app.post("/orders/{order_id}/pay")
    def pay_order(order_id: int):
        with db() as conn:
            return orders.pay_order(conn, order_id)

    return app
