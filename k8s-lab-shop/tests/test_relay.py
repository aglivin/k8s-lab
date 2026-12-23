import json

from app import orders
from app.relay import create_producer, send_batch


class FakeProducer:
    def __init__(self):
        self.messages = []
        self.callbacks = []

    def produce(self, topic, key, value, on_delivery):
        self.messages.append((topic, key, json.loads(value)))
        self.callbacks.append(on_delivery)

    def flush(self, timeout):
        for callback in self.callbacks:
            callback(None, None)
        self.callbacks.clear()
        return 0


def place(pool, customer_id):
    with pool.connection() as conn:
        return orders.create_order(conn, customer_id, [(1, 1)], None)


def test_sends_keyed_by_customer_and_marks_sent(pool, query):
    place(pool, 7)
    place(pool, 8)
    producer = FakeProducer()

    assert send_batch(pool, producer) == 2
    assert [(topic, key) for topic, key, _ in producer.messages] == [
        ("shop.orders.v1", "7"),
        ("shop.orders.v1", "8"),
    ]
    assert query("SELECT count(*) FROM outbox WHERE sent_at IS NULL") == [{"count": 0}]
    assert send_batch(pool, producer) == 0


def test_broker_down_keeps_rows_unsent(pool, query):
    place(pool, 7)
    producer = create_producer("127.0.0.1:1", message_timeout_ms=1000)

    assert send_batch(pool, producer) == 0
    assert query("SELECT count(*) FROM outbox WHERE sent_at IS NULL") == [{"count": 1}]

    assert send_batch(pool, FakeProducer()) == 1


def test_two_relays_never_take_the_same_row(pool):
    place(pool, 7)
    place(pool, 8)
    with pool.connection() as first:
        first.execute("SELECT id FROM outbox ORDER BY id LIMIT 1 FOR UPDATE")
        producer = FakeProducer()

        assert send_batch(pool, producer) == 1
        assert [key for _, key, _ in producer.messages] == ["8"]
