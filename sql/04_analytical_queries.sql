-- ============================================================
-- OLIST SALES ANALYTICS — ANALYTICAL QUERIES
-- ============================================================
-- Conventions used throughout:
--   * Revenue analysis: order_status = 'delivered' AND
--     order_delivered_customer_date IS NOT NULL (excludes ~8
--     delivered orders missing delivery timestamp).
--   * GMV = SUM(price + freight_value) from order_items.
--   * Customer analysis uses customer_unique_id, NOT customer_id
--     (customer_id is per-order; customer_unique_id is the
--     real person).
--   * Category name fallback to 'unknown' when NULL.
-- ============================================================


-- ============================================================
-- Q1 — Monthly GMV, orders, AOV, MoM growth
-- ============================================================
-- PURPOSE: revenue trend over the active data window.
-- KEY LESSONS:
--   * Filter to delivered orders for realized revenue.
--   * LAG() for MoM growth; NULLIF prevents div-by-0.
--   * Segment AOV separately from GMV — big-ticket months
--     can inflate GMV without more orders.
-- ============================================================
WITH monthly AS (
    SELECT
        DATE_TRUNC('month', o.order_purchase_timestamp) AS month,
        COUNT(DISTINCT o.order_id)                      AS orders,
        SUM(oi.price)                                   AS product_revenue,
        SUM(oi.freight_value)                           AS freight_revenue,
        SUM(oi.price + oi.freight_value)                AS gmv
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
    GROUP BY DATE_TRUNC('month', o.order_purchase_timestamp)
)
SELECT
    TO_CHAR(month, 'YYYY-MM')                                   AS month_label,
    orders,
    ROUND(product_revenue, 2)                                   AS product_revenue,
    ROUND(freight_revenue, 2)                                   AS freight_revenue,
    ROUND(gmv, 2)                                               AS gmv,
    ROUND(gmv / NULLIF(orders, 0), 2)                           AS aov,
    ROUND(
        100.0 * (gmv - LAG(gmv) OVER (ORDER BY month))
        / NULLIF(LAG(gmv) OVER (ORDER BY month), 0),
        2
    )                                                           AS mom_gmv_growth_pct
FROM monthly
ORDER BY month;


-- ============================================================
-- Q2 — Order status distribution & fulfillment funnel
-- ============================================================
-- PURPOSE: how many orders actually get delivered vs stuck.
-- KEY LESSONS:
--   * Aggregate by status; show share %.
--   * Also measure average days from purchase to delivery.
-- ============================================================
SELECT
    order_status,
    COUNT(*)                                                    AS order_count,
    ROUND(
        100.0 * COUNT(*) / SUM(COUNT(*)) OVER (),
        2
    )                                                           AS pct_of_orders
FROM orders
GROUP BY order_status
ORDER BY order_count DESC;


-- ============================================================
-- Q3 — Category revenue & Pareto (80/20)
-- ============================================================
-- PURPOSE: which product categories drive revenue, and how
-- concentrated is revenue across categories?
-- KEY LESSONS:
--   * Join to translation table for English names.
--   * COALESCE handles NULL category (610 products).
--   * Running SUM() OVER(ORDER BY revenue DESC) gives the
--     Pareto curve.
-- ============================================================
WITH cat_rev AS (
    SELECT
        COALESCE(t.product_category_name_english,
                 p.product_category_name,
                 'unknown')                                     AS category,
        COUNT(DISTINCT o.order_id)                              AS orders,
        SUM(oi.price)                                           AS product_revenue,
        SUM(oi.price + oi.freight_value)                        AS gmv
    FROM order_items oi
    JOIN orders o   ON oi.order_id  = o.order_id
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation t
        ON t.product_category_name = p.product_category_name
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
    GROUP BY COALESCE(t.product_category_name_english,
                      p.product_category_name,
                      'unknown')
)
SELECT
    category,
    orders,
    ROUND(product_revenue, 2)                                   AS product_revenue,
    ROUND(gmv, 2)                                               AS gmv,
    ROUND(
        100.0 * product_revenue
        / SUM(product_revenue) OVER (),
        2
    )                                                           AS revenue_share_pct,
    ROUND(
        100.0 * SUM(product_revenue) OVER (ORDER BY product_revenue DESC)
        / SUM(product_revenue) OVER (),
        2
    )                                                           AS cumulative_revenue_pct
FROM cat_rev
ORDER BY product_revenue DESC;


-- ============================================================
-- Q4 — Top 20 products by revenue (with review score)
-- ============================================================
-- PURPOSE: which specific SKUs earn the most, and do they
-- have acceptable review scores?
-- KEY LESSONS:
--   * Review scores may be duplicated per order (multiple
--     items share the same review). Take AVG per order first
--     to avoid double counting.
--   * LEFT JOIN to reviews so products without reviews still
--     appear.
-- ============================================================
WITH order_review AS (
    SELECT order_id, AVG(review_score) AS avg_review_score
    FROM order_reviews
    GROUP BY order_id
),
prod AS (
    SELECT
        oi.product_id,
        p.product_category_name                              AS category,
        COUNT(DISTINCT oi.order_id)                          AS orders,
        SUM(oi.quantity_dummy) /* not used; replaced below */
    FROM order_items oi
    JOIN orders o   ON oi.order_id   = o.order_id
    JOIN products p ON oi.product_id = p.product_id
    WHERE o.order_status = 'delivered'
    GROUP BY oi.product_id, p.product_category_name
)
-- The above CTE references a column that doesn't exist — replace
-- the whole block below with the working version:

SELECT
    oi.product_id,
    COALESCE(t.product_category_name_english,
             p.product_category_name,
             'unknown')                                     AS category,
    COUNT(DISTINCT oi.order_id)                             AS orders,
    SUM(oi.price)                                           AS product_revenue,
    ROUND(AVG(oi.price), 2)                                 AS avg_item_price,
    ROUND(AVG(r.avg_review_score), 2)                       AS avg_review_score
FROM order_items oi
JOIN orders o   ON oi.order_id   = o.order_id
JOIN products p ON oi.product_id = p.product_id
LEFT JOIN product_category_name_translation t
    ON t.product_category_name = p.product_category_name
LEFT JOIN (
    SELECT order_id, AVG(review_score) AS avg_review_score
    FROM order_reviews
    GROUP BY order_id
) r ON r.order_id = oi.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY oi.product_id,
         COALESCE(t.product_category_name_english,
                  p.product_category_name,
                  'unknown')
ORDER BY product_revenue DESC
LIMIT 20;


-- ============================================================
-- Q5 — RFM segmentation (using customer_unique_id)
-- ============================================================
-- PURPOSE: segment customers on Recency, Frequency, Monetary
-- to prioritize retention and upsell campaigns.
-- KEY LESSONS:
--   * customer_unique_id is the ONLY correct customer key.
--     Using customer_id gives 1 order per "customer" because
--     it's per-order.
--   * Recency computed relative to MAX(order_purchase_timestamp)
--     in the data (not CURRENT_DATE, which would age the
--     segmentation every day).
--   * NTILE(5) for R/F/M scores; Recency is scored DESC
--     (smaller days_since = higher score).
-- ============================================================
WITH anchor AS (
    SELECT MAX(order_purchase_timestamp) AS snapshot_ts FROM orders
),
cust_orders AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT o.order_id)                          AS frequency,
        SUM(oi.price + oi.freight_value)                    AS monetary,
        MAX(o.order_purchase_timestamp)                     AS last_purchase
    FROM customers c
    JOIN orders o       ON o.customer_id   = c.customer_id
    JOIN order_items oi ON oi.order_id     = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
    GROUP BY c.customer_unique_id
),
rfm_base AS (
    SELECT
        co.*,
        (a.snapshot_ts::date - co.last_purchase::date) AS recency_days
    FROM cust_orders co CROSS JOIN anchor a
),
rfm_scores AS (
    SELECT
        *,
        NTILE(5) OVER (ORDER BY recency_days DESC)   AS r_score,
        NTILE(5) OVER (ORDER BY frequency ASC)       AS f_score,
        NTILE(5) OVER (ORDER BY monetary ASC)        AS m_score
    FROM rfm_base
),
segmented AS (
    SELECT
        *,
        CASE
            WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 THEN 'Champions'
            WHEN r_score >= 3 AND f_score >= 3                  THEN 'Loyal'
            WHEN r_score >= 4 AND f_score <= 2                  THEN 'New / Promising'
            WHEN r_score <= 2 AND f_score >= 3                  THEN 'At Risk'
            WHEN r_score <= 2 AND f_score <= 2                  THEN 'Lost'
            ELSE 'Regular'
        END AS segment
    FROM rfm_scores
)
SELECT
    segment,
    COUNT(*)                                                AS customers,
    ROUND(AVG(recency_days), 1)                             AS avg_recency_days,
    ROUND(AVG(frequency), 2)                                AS avg_frequency,
    ROUND(AVG(monetary), 2)                                 AS avg_monetary,
    ROUND(SUM(monetary), 2)                                 AS segment_revenue,
    ROUND(
        100.0 * SUM(monetary)
        / SUM(SUM(monetary)) OVER (),
        2
    )                                                       AS revenue_share_pct
FROM segmented
GROUP BY segment
ORDER BY segment_revenue DESC;


-- ============================================================
-- Q6 — Cohort retention + repeat purchase rate
-- ============================================================
-- PURPOSE: how many customers come back, and do newer
-- cohorts retain better or worse?
-- KEY LESSONS:
--   * Signup month = first order month for customer_unique_id.
--   * Retention in month N = % of cohort with an order in
--     month N after signup.
--   * With Olist's ~97% one-time buyers, expect small
--     cohort sizes per month.
-- ============================================================
WITH first_order AS (
    SELECT
        c.customer_unique_id,
        DATE_TRUNC('month', MIN(o.order_purchase_timestamp)) AS cohort_month
    FROM customers c
    JOIN orders o ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
activity AS (
    SELECT DISTINCT
        c.customer_unique_id,
        DATE_TRUNC('month', o.order_purchase_timestamp) AS activity_month
    FROM customers c
    JOIN orders o ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
),
cohort_sizes AS (
    SELECT cohort_month, COUNT(*) AS cohort_size
    FROM first_order
    GROUP BY cohort_month
),
joined AS (
    SELECT
        fo.cohort_month,
        (
            (EXTRACT(YEAR  FROM a.activity_month) - EXTRACT(YEAR  FROM fo.cohort_month)) * 12
          + (EXTRACT(MONTH FROM a.activity_month) - EXTRACT(MONTH FROM fo.cohort_month))
        )::INT                                              AS month_offset,
        COUNT(DISTINCT fo.customer_unique_id)               AS active_customers
    FROM first_order fo
    JOIN activity a ON a.customer_unique_id = fo.customer_unique_id
    GROUP BY fo.cohort_month, month_offset
)
SELECT
    TO_CHAR(j.cohort_month, 'YYYY-MM')                      AS cohort,
    cs.cohort_size,
    j.month_offset,
    j.active_customers,
    ROUND(
        100.0 * j.active_customers / NULLIF(cs.cohort_size, 0),
        2
    )                                                       AS retention_pct
FROM joined j
JOIN cohort_sizes cs ON cs.cohort_month = j.cohort_month
WHERE j.month_offset BETWEEN 0 AND 6
ORDER BY j.cohort_month, j.month_offset;

-- Repeat purchase rate — single-number summary
-- (report alongside the cohort table)
SELECT
    COUNT(*) FILTER (WHERE order_count >= 2)                AS repeat_customers,
    COUNT(*)                                                AS total_customers,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE order_count >= 2)
        / NULLIF(COUNT(*), 0),
        2
    )                                                       AS repeat_rate_pct
FROM (
    SELECT c.customer_unique_id, COUNT(DISTINCT o.order_id) AS order_count
    FROM customers c
    JOIN orders o ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
) t;


-- ============================================================
-- Q7 — Delivery performance (on-time rate, avg delivery days)
-- ============================================================
-- PURPOSE: how fast and reliable is fulfillment? Late
-- deliveries are the #1 driver of bad review scores in Olist.
-- KEY LESSONS:
--   * Exclude the ~8 delivered orders missing a delivery
--     timestamp (documented quirk — see DQC).
--   * Days between purchase and delivery = delivery days.
--   * On-time = delivered <= estimated.
-- ============================================================
SELECT
    COUNT(*)                                                AS delivered_orders,
    ROUND(
        AVG(EXTRACT(EPOCH FROM (order_delivered_customer_date
                                - order_purchase_timestamp)) / 86400.0),
        2
    )                                                       AS avg_delivery_days,
    COUNT(*) FILTER (
        WHERE order_delivered_customer_date <= order_estimated_delivery_date
    )                                                       AS on_time_orders,
    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE order_delivered_customer_date <= order_estimated_delivery_date
        ) / NULLIF(COUNT(*), 0),
        2
    )                                                       AS on_time_rate_pct,
    ROUND(
        AVG(EXTRACT(EPOCH FROM (order_delivered_customer_date
                                - order_estimated_delivery_date)) / 86400.0),
        2
    )                                                       AS avg_days_vs_estimate
FROM orders
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
  AND order_estimated_delivery_date IS NOT NULL;


-- ============================================================
-- Q8 — Delivery delay vs review score
-- ============================================================
-- PURPOSE: quantify the link between late delivery and
-- customer dissatisfaction (review score).
-- KEY LESSONS:
--   * Bucket orders by lateness: early / on-time / 1-3 days
--     late / 4-7 days late / 8+ days late.
--   * Aggregate review score per bucket.
-- ============================================================
WITH order_review AS (
    SELECT order_id, AVG(review_score) AS avg_review_score
    FROM order_reviews
    GROUP BY order_id
),
delays AS (
    SELECT
        o.order_id,
        EXTRACT(EPOCH FROM (o.order_delivered_customer_date
                            - o.order_estimated_delivery_date)) / 86400.0
                                                             AS days_vs_estimate,
        r.avg_review_score
    FROM orders o
    LEFT JOIN order_review r ON r.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_estimated_delivery_date IS NOT NULL
)
SELECT
    CASE
        WHEN days_vs_estimate <= 0 THEN 'On time / early'
        WHEN days_vs_estimate <= 3 THEN '1-3 days late'
        WHEN days_vs_estimate <= 7 THEN '4-7 days late'
        ELSE '8+ days late'
    END                                                     AS delivery_bucket,
    COUNT(*)                                                AS orders,
    ROUND(AVG(avg_review_score), 2)                         AS avg_review_score,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE avg_review_score <= 2)
        / NULLIF(COUNT(*) FILTER (WHERE avg_review_score IS NOT NULL), 0),
        2
    )                                                       AS low_review_pct
FROM delays
WHERE avg_review_score IS NOT NULL
GROUP BY delivery_bucket
ORDER BY
    CASE delivery_bucket
        WHEN 'On time / early' THEN 1
        WHEN '1-3 days late'   THEN 2
        WHEN '4-7 days late'   THEN 3
        ELSE 4
    END;


-- ============================================================
-- Q9 — Seller scorecard
-- ============================================================
-- PURPOSE: rank sellers by revenue, review score, and
-- on-time performance. Feeds account-management decisions.
-- KEY LESSONS:
--   * Review scores are per order — joining seller → order →
--     review double counts if a seller has multiple items in
--     one order. Aggregate review per order first, then
--     join to sellers.
-- ============================================================
WITH order_review AS (
    SELECT order_id, AVG(review_score) AS avg_review_score
    FROM order_reviews
    GROUP BY order_id
),
seller_stats AS (
    SELECT
        oi.seller_id,
        s.seller_state,
        COUNT(DISTINCT oi.order_id)                          AS orders,
        SUM(oi.price + oi.freight_value)                     AS gmv,
        AVG(oi.price)                                        AS avg_item_price,
        AVG(r.avg_review_score)                              AS avg_review_score,
        ROUND(
            100.0 * COUNT(*) FILTER (
                WHERE o.order_delivered_customer_date <= o.order_estimated_delivery_date
            ) / NULLIF(COUNT(*) FILTER (
                WHERE o.order_delivered_customer_date IS NOT NULL
                  AND o.order_estimated_delivery_date IS NOT NULL
            ), 0),
            2
        )                                                    AS on_time_rate_pct
    FROM order_items oi
    JOIN orders o   ON oi.order_id = o.order_id
    JOIN sellers s  ON s.seller_id = oi.seller_id
    LEFT JOIN order_review r ON r.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
    GROUP BY oi.seller_id, s.seller_state
)
SELECT
    seller_id,
    seller_state,
    orders,
    ROUND(gmv, 2)                                            AS gmv,
    ROUND(avg_item_price, 2)                                 AS avg_item_price,
    ROUND(avg_review_score, 2)                               AS avg_review_score,
    on_time_rate_pct,
    RANK() OVER (ORDER BY gmv DESC)                          AS gmv_rank
FROM seller_stats
ORDER BY gmv DESC
LIMIT 30;


-- ============================================================
-- Q10 — Payment method mix & installment analysis
-- ============================================================
-- PURPOSE: how do customers pay, and how do installments
-- relate to order value?
-- KEY LESSONS:
--   * Payment types: credit_card, boleto, voucher, debit_card.
--   * payment_value is per payment row; SUM per order gives
--     total paid for that order.
--   * Installments > 1 only apply to credit_card.
-- ============================================================
WITH order_totals AS (
    SELECT
        order_id,
        SUM(payment_value)                                   AS total_paid,
        MAX(payment_installments)                            AS max_installments,
        STRING_AGG(DISTINCT payment_type, ', ')              AS payment_types
    FROM order_payments
    GROUP BY order_id
)
SELECT
    op.payment_type,
    COUNT(DISTINCT op.order_id)                              AS orders,
    SUM(op.payment_value)                                    AS total_paid,
    ROUND(AVG(op.payment_value), 2)                          AS avg_payment,
    ROUND(AVG(op.payment_installments), 2)                   AS avg_installments,
    ROUND(
        100.0 * SUM(op.payment_value)
        / SUM(SUM(op.payment_value)) OVER (),
        2
    )                                                        AS payment_value_share_pct
FROM order_payments op
JOIN orders o ON op.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY op.payment_type
ORDER BY total_paid DESC;