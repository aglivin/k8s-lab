import os
import time
from pathlib import Path

import psycopg

MIGRATIONS = Path(__file__).resolve().parent.parent / "migrations"


def connect(database_url, wait_seconds=60):
    deadline = time.monotonic() + wait_seconds
    while True:
        try:
            return psycopg.connect(database_url, autocommit=True, connect_timeout=3)
        except psycopg.OperationalError:
            if time.monotonic() > deadline:
                raise
            time.sleep(1)


def migrate(database_url):
    with connect(database_url) as conn:
        conn.execute("SELECT pg_advisory_lock(1)")
        conn.execute(
            "CREATE TABLE IF NOT EXISTS schema_migrations "
            "(name text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now())"
        )
        for path in sorted(MIGRATIONS.glob("*.sql")):
            if conn.execute("SELECT 1 FROM schema_migrations WHERE name = %s", [path.name]).fetchone():
                print(f"skip {path.name}")
                continue
            with conn.transaction():
                conn.execute(path.read_text())
                conn.execute("INSERT INTO schema_migrations (name) VALUES (%s)", [path.name])
            print(f"applied {path.name}")


if __name__ == "__main__":
    migrate(os.environ.get("DATABASE_URL", ""))
