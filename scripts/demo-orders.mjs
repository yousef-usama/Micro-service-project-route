// Places demo orders through the gateway and prints the totals the dashboard should show.
//   BASE_URL=http://localhost:8080 node scripts/demo-orders.mjs [customers] [customers who order]
import { randomUUID } from 'node:crypto';

const BASE = process.env.BASE_URL || 'http://localhost:8080';
const customers = Number(process.argv[2] || 10);
const buyers = Math.min(Number(process.argv[3] || 7), customers);

async function api(path, { token, method = 'GET', body, headers = {} } = {}) {
  for (let attempt = 1; ; attempt++) {
    const res = await fetch(`${BASE}/api${path}`, {
      method,
      headers: { 'content-type': 'application/json', ...(token && { authorization: `Bearer ${token}` }), ...headers },
      body: body && JSON.stringify(body),
      signal: AbortSignal.timeout(20_000),
    });
    if (res.status === 429 && attempt < 5) { // the gateway's rate limit
      await new Promise((r) => setTimeout(r, 15_000));
      continue;
    }
    const data = await res.json();
    if (!res.ok) throw new Error(`${method} ${path}: ${res.status} ${data.error}`);
    return data;
  }
}

const list = await api('/products');
const products = Array.isArray(list) ? list : list.products;
if (buyers > 0 && products.length === 0) throw new Error('the shop has no products to order');
const left = new Map(products.map((p) => [p.id, p.stock]));
let ordered = 0;
let orders = 0;
let cancelled = 0;
let cents = 0;

for (let c = 0; c < customers; c++) {
  const { token } = await api('/users/register', {
    method: 'POST',
    body: { name: 'Demo Customer', email: `demo-${randomUUID()}@example.com`, password: randomUUID() },
  });
  if (c >= buyers) continue;
  const before = orders;
  for (let n = 0; n <= c % 3; n++) {
    const product = products[(c + n) % products.length];
    const quantity = Math.min(1 + (c % 4), left.get(product.id));
    if (quantity < 1) continue;
    const order = await api('/orders', {
      token, method: 'POST', headers: { 'idempotency-key': randomUUID() },
      body: { items: [{ productId: product.id, quantity }] },
    });
    orders += 1;
    if (orders % 6 === 0) {
      await api(`/orders/${order.id}/cancel`, { token, method: 'POST' });
      cancelled += 1;
    } else {
      cents += order.totalCents;
      left.set(product.id, left.get(product.id) - quantity);
    }
  }
  if (orders > before) ordered += 1;
}
console.log(`added: ${customers} customers, ${ordered} of them ordered, ${orders} orders, ${cancelled} cancelled, $${(cents / 100).toFixed(2)} revenue`);
