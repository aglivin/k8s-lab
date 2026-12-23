from html import escape

TEMPLATE = """<!doctype html>
<html lang="en">
<meta charset="utf-8">
<title>Shop</title>
<style>
body {{ font-family: system-ui; max-width: 40rem; margin: 2rem auto; }}
td, th {{ padding: .25rem .75rem; text-align: left; }}
#pod {{ font-size: 1.25rem; font-weight: bold; }}
</style>
<h1>Coffee shop</h1>
<p>This page was served by pod <span id="pod">{pod}</span></p>
<table>
<tr><th>Product</th><th>Category</th><th>Price</th><th>Stock</th><th></th></tr>
{rows}
</table>
<p id="result"></p>
<script>
async function order(productId) {{
  const response = await fetch("/orders", {{
    method: "POST",
    headers: {{"Content-Type": "application/json", "Idempotency-Key": crypto.randomUUID()}},
    body: JSON.stringify({{
      customer_id: 1 + Math.floor(Math.random() * 1000),
      items: [{{product_id: productId, quantity: 1}}]
    }})
  }});
  const body = await response.json();
  const text = response.ok ? "Order " + body.id + " created" : "Error: " + body.detail;
  document.getElementById("result").textContent = text + " by pod " + response.headers.get("X-Pod");
}}
</script>
</html>
"""

ROW = """<tr><td>{name}</td><td>{category}</td><td>{price:.2f}</td><td>{stock}</td>
<td><button onclick="order({id})">Order</button></td></tr>"""


def render(pod, products):
    rows = "\n".join(
        ROW.format(
            id=int(product["id"]),
            name=escape(product["name"]),
            category=escape(product["category"]),
            price=product["price_cents"] / 100,
            stock=int(product["stock"]),
        )
        for product in products
    )
    return TEMPLATE.format(pod=escape(pod), rows=rows)
