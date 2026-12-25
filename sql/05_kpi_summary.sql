-- ============================================================
-- OLIST — EXECUTIVE KPI SUMMARY
-- ============================================================
-- One row. Delivered-only revenue (realized).
-- Run this in Neon and export results/kpi_summary.csv.
-- ============================================================

WITH delivered_orders AS (
    SELECT order_id,
           customer_id,
           order_purchase_timestamp,
           order_delivered_customer_date,
           order_estimated_delivery_date
    FROM orders
    WHERE order_status = 'delivered'
      AND order_delivered_customer_date IS NOT NULL
),
revenue AS (
    SELECT
        COUNT(DISTINCT o.order_id)                           AS delivered_orders,
        SUM(oi.price)                                        AS product_revenue,
        SUM(oi.freight_value)                                AS freight_revenue,
        SUM(oi.price + oi.freight_value)                     AS gmv
    FROM delivered_orders o
    JOIN order_items oi ON oi.order_id = o.order_id
),
customers AS (
    SELECT
        COUNT(DISTINCT c.customer_unique_id)                 AS unique_customers,
        COUNT(DISTINCT CASE
            WHEN co.order_count >= 2 THEN c.customer_unique_id
        END)                                                  AS repeat_customers
    FROM customers c
    JOIN (
        SELECT o.customer_id, COUNT(DISTINCT o.order_id) AS order_count
        FROM orders o
        WHERE o.order_status = 'delivered'
        GROUP BY o.customer_id
    ) co ON co.customer_id = c.customer_id
    JOIN orders o ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
),
reviews AS (
    SELECT ROUND(AVG(review_score), 2) AS avg_review_score,
           COUNT(*) AS review_count
    FROM order_reviews
),
delivery AS (
    SELECT
        ROUND(AVG(EXTRACT(EPOCH FROM (order_delivered_customer_date
                                      - order_purchase_timestamp)) / 86400.0), 2)
                                                             AS avg_delivery_days,
        ROUND(
            100.0 * COUNT(*) FILTER (
                WHERE order_delivered_customer_date <= order_estimated_delivery_date
            ) / NULLIF(COUNT(*), 0),
            2
        )                                                     AS on_time_rate_pct
    FROM delivered_orders
),
window_bounds AS (
    SELECT MIN(order_purchase_timestamp) AS first_order_ts,
           MAX(order_purchase_timestamp) AS last_order_ts
    FROM orders
)
SELECT
    r.delivered_orders,
    ROUND(r.product_revenue, 2)                               AS product_revenue,
    ROUND(r.freight_revenue, 2)                               AS freight_revenue,
    ROUND(r.gmv, 2)                                           AS gmv,
    ROUND(r.gmv / NULLIF(r.delivered_orders, 0), 2)           AS aov,
    c.unique_customers,
    c.repeat_customers,
    ROUND(
        100.0 * c.repeat_customers / NULLIF(c.unique_customers, 0),
        2
    )                                                         AS repeat_rate_pct,
    rv.avg_review_score,
    rv.review_count,
    d.avg_delivery_days,
    d.on_time_rate_pct,
    wb.first_order_ts,
    wb.last_order_ts
FROM revenue r
CROSS JOIN customers c
CROSS JOIN reviews rv
CROSS JOIN delivery d
CROSS JOIN window_bounds wb;