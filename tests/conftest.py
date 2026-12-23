import subprocess
import time
import uuid

import psycopg
import pytest

from app.db import create_pool
from app.migrate import migrate

IMAGE = "postgres:18.7"


def docker(*args):
    return subprocess.run(["docker", *args], check=True, capture_output=True, text=True).stdout.strip()


@pytest.fixture(scope="session")
def database_url():
    name = f"shop-test-{uuid.uuid4().hex[:8]}"
    docker("run", "-d", "--name", name, "-e", "POSTGRES_PASSWORD=test", "-p", "127.0.0.1::5432", IMAGE)
    try:
        port = docker("port", name, "5432/tcp").rsplit(":", 1)[1]
        url = f"host=127.0.0.1 port={port} user=postgres password=test dbname=postgres"
        wait_for(url)
        yield url
    finally:
        docker("rm", "-f", "-v", name)


def wait_for(url):
    deadline = time.monotonic() + 30
    while True:
        try:
            psycopg.connect(url, connect_timeout=1).close()
            return
        except psycopg.OperationalError:
            if time.monotonic() > deadline:
                raise
            time.sleep(0.2)


@pytest.fixture(scope="session")
def pool(database_url):
    migrate(database_url)
    with create_pool(database_url, max_size=10) as pool:
        yield pool


@pytest.fixture(autouse=True)
def clean_orders(pool):
    with pool.connection() as conn:
        conn.execute("TRUNCATE outbox, order_items, orders")
        conn.execute("UPDATE products SET stock = 1000")


@pytest.fixture
def query(pool):
    def run(sql, *params):
        with pool.connection() as conn:
            return conn.execute(sql, params).fetchall()

    return run
