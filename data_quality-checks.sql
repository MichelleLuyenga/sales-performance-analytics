-- ============================================================
-- DATA QUALITY CHECKS — SALES PERFORMANCE ANALYTICS
-- ============================================================
-- Every row should return 0 violations before analysis.
-- ============================================================

SELECT 'orphan_orders_customer' AS check_name, COUNT(*) AS violations
FROM orders o
LEFT JOIN customers c ON o.customer_id = c.customer_id
WHERE c.customer_id IS NULL

UNION ALL
SELECT 'orphan_orders_rep', COUNT(*)
FROM orders o
LEFT JOIN sales_reps r ON o.rep_id = r.rep_id
WHERE r.rep_id IS NULL

UNION ALL
SELECT 'orphan_order_items_order', COUNT(*)
FROM order_items oi
LEFT JOIN orders o ON oi.order_id = o.order_id
WHERE o.order_id IS NULL

UNION ALL
SELECT 'orphan_order_items_product', COUNT(*)
FROM order_items oi
LEFT JOIN products p ON oi.product_id = p.product_id
WHERE p.product_id IS NULL

UNION ALL
SELECT 'orders_without_items', COUNT(*)
FROM orders o
LEFT JOIN order_items oi ON o.order_id = oi.order_id
WHERE oi.order_id IS NULL

UNION ALL
SELECT 'invalid_discount_pct', COUNT(*)
FROM order_items
WHERE discount_pct < 0 OR discount_pct > 0.40

UNION ALL
SELECT 'non_positive_quantity', COUNT(*)
FROM order_items
WHERE quantity <= 0

UNION ALL
SELECT 'non_positive_unit_price', COUNT(*)
FROM order_items
WHERE unit_price <= 0

UNION ALL
SELECT 'price_below_cost', COUNT(*)
FROM products
WHERE list_price < unit_cost

UNION ALL
SELECT 'order_before_customer_signup', COUNT(*)
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
WHERE o.order_date < c.signup_date

UNION ALL
SELECT 'non_positive_target', COUNT(*)
FROM sales_targets
WHERE target_revenue <= 0

UNION ALL
SELECT 'missing_monthly_target', COUNT(*)
FROM sales_reps r
CROSS JOIN generate_series(0, 11) AS m
LEFT JOIN sales_targets t
    ON t.rep_id = r.rep_id
   AND t.target_month = (DATE '2025-01-01' + (m * INTERVAL '1 month'))::date
WHERE t.rep_id IS NULL;