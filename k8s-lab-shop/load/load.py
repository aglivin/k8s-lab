import argparse
import asyncio
import random
import time
import uuid
from collections import Counter

import httpx


class Stats:
    def __init__(self):
        self.pods = Counter()
        self.errors = Counter()
        self.latencies = []
        self.created = 0
        self.paid = 0

    async def post(self, client, path, **kwargs):
        start = time.perf_counter()
        try:
            response = await client.post(path, **kwargs)
        except httpx.HTTPError as error:
            self.errors[type(error).__name__] += 1
            return None
        self.latencies.append((time.perf_counter() - start) * 1000)
        self.pods[response.headers.get("X-Pod", "no pod")] += 1
        if response.is_error:
            self.errors[f"HTTP {response.status_code}"] += 1
            return None
        return response.json()


async def buy(client, stats):
    body = {
        "customer_id": random.randint(1, 1000),
        "items": [
            {"product_id": product_id, "quantity": random.randint(1, 3)}
            for product_id in random.sample(range(1, 21), random.randint(1, 3))
        ],
    }
    order = await stats.post(client, "/orders", json=body, headers={"Idempotency-Key": str(uuid.uuid4())})
    if order is None:
        return
    stats.created += 1
    if random.random() < 0.8 and await stats.post(client, f"/orders/{order['id']}/pay"):
        stats.paid += 1


async def run(args):
    stats = Stats()
    async with httpx.AsyncClient(base_url=args.url, headers={"Host": args.host}, timeout=15) as client:
        tasks = []
        start = time.monotonic()
        for number in range(int(args.seconds * args.rate)):
            await asyncio.sleep(max(0, start + number / args.rate - time.monotonic()))
            tasks.append(asyncio.create_task(buy(client, stats)))
        await asyncio.gather(*tasks)
    report(stats, time.monotonic() - start)
    return 1 if stats.errors else 0


def report(stats, elapsed):
    latencies = sorted(stats.latencies) or [0]
    print(f"\n{elapsed:.0f} s: {stats.created} orders created, {stats.paid} paid")
    print("requests per pod:")
    for pod, count in sorted(stats.pods.items()):
        print(f"  {pod:32} {count}")
    print(f"latency p50 {latencies[len(latencies) // 2]:.0f} ms, p95 {latencies[int(len(latencies) * 0.95)]:.0f} ms")
    print(f"errors: {sum(stats.errors.values())} {dict(stats.errors) if stats.errors else ''}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--seconds", type=float, default=45)
    parser.add_argument("--rate", type=float, default=40, help="new orders per second")
    parser.add_argument("--url", default="http://127.0.0.1:8080")
    parser.add_argument("--host", default="shop.localhost")
    raise SystemExit(asyncio.run(run(parser.parse_args())))
