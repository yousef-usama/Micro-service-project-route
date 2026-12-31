GRANT SELECT (id, user_id, status, total_cents, created_at) ON orders TO metrics;
GRANT SELECT (order_id, product_id, name, unit_price_cents, quantity) ON order_items TO metrics;
