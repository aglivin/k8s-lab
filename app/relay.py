import json
import logging
import os
import signal
import threading

import psycopg
from confluent_kafka import Producer

from app.db import create_pool

TOPIC = "shop.orders.v1"
BATCH_SIZE = 200
log = logging.getLogger("relay")


def create_producer(bootstrap_servers, message_timeout_ms=5000):
    return Producer(
        {
            "bootstrap.servers": bootstrap_servers,
            "acks": "all",
            "message.timeout.ms": message_timeout_ms,
            "partitioner": "murmur2_random",
        }
    )


def send_batch(pool, producer):
    with pool.connection() as conn:
        rows = conn.execute(
            """
            SELECT id, customer_id, payload
            FROM outbox
            WHERE sent_at IS NULL
            ORDER BY id
            LIMIT %s
            FOR UPDATE SKIP LOCKED
            """,
            [BATCH_SIZE],
        ).fetchall()
        if not rows:
            return 0
        delivered = deliver(producer, rows)
        conn.execute("UPDATE outbox SET sent_at = now() WHERE id = ANY(%s)", [delivered])
    if len(delivered) < len(rows):
        log.warning("Kafka did not accept %s events, they stay in outbox", len(rows) - len(delivered))
    return len(delivered)


def deliver(producer, rows):
    delivered = []
    for row in rows:

        def on_delivery(error, message, row_id=row["id"]):
            if error is None:
                delivered.append(row_id)

        producer.produce(TOPIC, key=str(row["customer_id"]), value=json.dumps(row["payload"]), on_delivery=on_delivery)
    if producer.flush(15):
        producer.purge()
        producer.flush(5)
    return delivered


def main():
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s")
    stop = threading.Event()
    signal.signal(signal.SIGTERM, lambda *_: stop.set())
    signal.signal(signal.SIGINT, lambda *_: stop.set())
    producer = create_producer(os.environ["KAFKA_BOOTSTRAP_SERVERS"])
    log.info("relay started, Kafka %s", os.environ["KAFKA_BOOTSTRAP_SERVERS"])
    with create_pool(os.environ.get("DATABASE_URL", ""), max_size=1) as pool:
        while not stop.is_set():
            try:
                sent = send_batch(pool, producer)
            except psycopg.Error as error:
                log.warning("database error: %s", error)
                stop.wait(2)
                continue
            if sent:
                log.info("sent %s events", sent)
            else:
                stop.wait(0.5)


if __name__ == "__main__":
    main()
