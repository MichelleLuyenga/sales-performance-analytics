-- ============================================================
-- DATA QUALITY CHECKS — OLIST
-- ============================================================
-- Run after 02_load_data.sql. Results on the loaded dataset:
--
-- INFO / KNOWN OLIST QUIRKS (non-zero expected — do not "fix"):
--   * product_missing_category       = 610  → COALESCE to 'unknown'
--   * delivered_but_no_delivery_date = 8    → exclude via
--                                             order_delivered_customer_date IS NOT NULL
--   * review_id_not_unique           = 789  → PK is (review_id, order_id);
--                                             aggregate reviews by order_id
--   * customers_duplicate_unique_id  = 2997 → repeat customers, not a bug
--                                             (delivered repeat rate: 2801/93358 = 3.0%)
--   * orders_without_items           = 775  → 100% non-delivered
--                                             (603 unavailable, 164 canceled, 5 created,
--                                              2 invoiced, 1 shipped); 0 delivered
--   * orders_without_payment         = 1    → known 2016 order
--                                             bfbd0f9bdef84302105ad712db648a6c
--
-- PASS/FAIL (must be 0):
--   orphan_*, duplicate_order_items_pk, non_positive_price,
--   negative_freight, review_score_out_of_range,
--   delivered_before_purchase, approved_before_purchase
-- ============================================================

SELECT 'orphan_orders_customer' AS check_name, COUNT(*) AS violations
FROM orders o LEFT JOIN customers c ON o.customer_id = c.customer_id
WHERE c.customer_id IS NULL

UNION ALL
SELECT 'orphan_items_order', COUNT(*)
FROM order_items oi LEFT JOIN orders o ON oi.order_id = o.order_id
WHERE o.order_id IS NULL

UNION ALL
SELECT 'orphan_items_product', COUNT(*)
FROM order_items oi LEFT JOIN products p ON oi.product_id = p.product_id
WHERE p.product_id IS NULL

UNION ALL
SELECT 'orphan_items_seller', COUNT(*)
FROM order_items oi LEFT JOIN sellers s ON oi.seller_id = s.seller_id
WHERE s.seller_id IS NULL

UNION ALL
SELECT 'orphan_payments_order', COUNT(*)
FROM order_payments op LEFT JOIN orders o ON op.order_id = o.order_id
WHERE o.order_id IS NULL

UNION ALL
SELECT 'orphan_reviews_order', COUNT(*)
FROM order_reviews r LEFT JOIN orders o ON r.order_id = o.order_id
WHERE o.order_id IS NULL

UNION ALL
SELECT 'duplicate_order_items_pk', COUNT(*)
FROM (SELECT order_id, order_item_id FROM order_items
      GROUP BY order_id, order_item_id HAVING COUNT(*) > 1) d

UNION ALL
SELECT 'non_positive_price', COUNT(*)
FROM order_items WHERE price <= 0

UNION ALL
SELECT 'negative_freight', COUNT(*)
FROM order_items WHERE freight_value < 0

UNION ALL
SELECT 'review_score_out_of_range', COUNT(*)
FROM order_reviews WHERE review_score < 1 OR review_score > 5

UNION ALL
SELECT 'delivered_but_no_delivery_date', COUNT(*)
FROM orders
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NULL

UNION ALL
SELECT 'delivered_before_purchase', COUNT(*)
FROM orders
WHERE order_delivered_customer_date IS NOT NULL
  AND order_delivered_customer_date < order_purchase_timestamp

UNION ALL
SELECT 'approved_before_purchase', COUNT(*)
FROM orders
WHERE order_approved_at IS NOT NULL
  AND order_approved_at < order_purchase_timestamp

UNION ALL
SELECT 'product_missing_category', COUNT(*)
FROM products WHERE product_category_name IS NULL

UNION ALL
SELECT 'orders_without_items', COUNT(*)
FROM orders o LEFT JOIN order_items oi ON o.order_id = oi.order_id
WHERE oi.order_id IS NULL

UNION ALL
SELECT 'orders_without_payment', COUNT(*)
FROM orders o LEFT JOIN order_payments op ON o.order_id = op.order_id
WHERE op.order_id IS NULL

UNION ALL
SELECT 'customers_duplicate_unique_id', COUNT(*)
FROM (SELECT customer_unique_id FROM customers
      GROUP BY customer_unique_id HAVING COUNT(*) > 1) d

UNION ALL
SELECT 'review_id_not_unique', COUNT(*)
FROM (SELECT review_id FROM order_reviews
      GROUP BY review_id HAVING COUNT(*) > 1) d;