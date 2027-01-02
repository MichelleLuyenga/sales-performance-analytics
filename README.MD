# Sales Performance Analytics — Olist Brazilian E-Commerce (PostgreSQL)

Pure-SQL analytics project on the real **Olist Brazilian E-Commerce Public Dataset**
(~96K delivered orders, ~93K unique customers, Sep 2016 – Oct 2018) loaded into PostgreSQL.

**Stack:** PostgreSQL · SQL (CTEs, window functions, `FILTER`, `generate_series`, RFM, cohort retention)

## Dataset
**Olist Brazilian E-Commerce Public Dataset** (Kaggle, CC BY-NC-SA 4.0)
- ~100k orders from 2016–2018 across 9 relational CSV files.
- Source: https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce

## Dashboard

![Olist Sales Analytics Dashboard](dashboard/dashboard_preview.png)

📄 [Open PDF version](dashboard/Olist_Sales_Analytics.pdf) ·
📊 [Download Power BI file (.pbix)](dashboard/Olist_Sales_Analytics.pbix)

## Business Questions Answered

1. Monthly GMV, order volume, AOV, and MoM growth (seasonality / Black Friday)
2. Order status distribution and fulfillment funnel
3. Category revenue concentration (Pareto / 80-20)
4. Top-20 products by revenue and their review scores
5. RFM customer segmentation on persistent `customer_unique_id`
6. Cohort retention and repeat-purchase rate
7. Delivery performance: on-time rate, avg delivery days, days vs estimate
8. Delivery lateness vs review score (satisfaction impact)
9. Seller scorecard: revenue, review score, on-time rate
10. Payment method mix and installment behavior

## Schema & Key Design Decisions

9 tables modeled from the Olist CSVs: `customers`, `orders`, `order_items`,
`order_payments`, `order_reviews`, `products`, `sellers`,
`product_category_name_translation`, `geolocation` (optional).

Design rules enforced in queries:
- **`customer_unique_id` is the customer key**, not `customer_id`. In Olist,
  `customer_id` is per-order; grouping by it makes every customer look like a
  one-time buyer. (Caught and fixed in `kpi_summary.sql`.)
- **Revenue is delivered-only**: `order_status = 'delivered'` AND
  `order_delivered_customer_date IS NOT NULL` (excludes 8 delivered orders
  missing a delivery timestamp).
- **Reviews aggregated per `order_id`** (`AVG(review_score)`) before joining to
  items/sellers, because `review_id` is not unique (789 duplicates) and a single
  order's review applies to all its items.
- **NULL product categories** → `COALESCE(..., 'unknown')` (610 products).
- **Data-relative anchors**: recency uses `MAX(order_purchase_timestamp)` in the
  data, not `CURRENT_DATE`.

## Data Quality Checks (`sql/03_data_quality_checks.sql`)

18 assertions run after load. **12 PASS/FAIL checks returned 0 violations.**
6 non-zero results are documented known Olist quirks:

| Check | Count | Handling |
|---|---:|---|
| `product_missing_category` | 610 | `COALESCE` to `'unknown'` |
| `delivered_but_no_delivery_date` | 8 | Excluded via `order_delivered_customer_date IS NOT NULL` |
| `review_id_not_unique` | 789 | Aggregate reviews by `order_id` |
| `customers_duplicate_unique_id` | 2,997 | Repeat customers, not a bug (delivered repeat rate 3.00%) |
| `orders_without_items` | 775 | 100% non-delivered (603 unavailable, 164 canceled, 5 created, 2 invoiced, 1 shipped); **0 delivered** |
| `orders_without_payment` | 1 | Known 2016 order `bfbd0f9bdef84302105ad712db648a6c` |

All referential-integrity, sign, range, and chronology checks returned 0.

## Key Insights (from exported results)

- **Scale & monetization:** **96,470 delivered orders**, **$15,418,394.83 GMV**
  ($13,220,248.93 product + $2,198,145.90 freight), **$159.83 AOV**, across
  **93,358 unique customers** (Sep 2016 – Oct 2018).
- **Seasonality:** **November 2017** was the peak month — **$1,153,229.37 GMV**,
  **7,288 orders**, **+53.54% MoM GMV growth** (Black Friday).
- **Customer retention is structurally low:** only **2,801 of 93,358 customers
  repeat (3.00%)** — 97% are one-time buyers. Retention/win-back is the largest
  untapped revenue lever.
- **Fulfillment performance:** **91.89% on-time** (88,644 / 96,470), average
  delivery **12.56 days**, and orders arrive **11.18 days earlier than the
  estimated date on average** (estimates are conservative).
- **Late delivery destroys review scores:**
  - On time / early (88,163 orders): avg score **4.29**, only **9.19%** leave ≤2★
  - 1–3 days late (2,636): avg **3.77**, **19.08%** ≤2★
  - 4–7 days late (1,773): avg **2.32**, **61.25%** ≤2★
  - 8+ days late (3,252): avg **1.73**, **78.32%** ≤2★
  A 4-day delay crosses the breaking point: review score falls from 4.29 to 2.32
  and low-review rate jumps from 9% to 61%.
- **Category Pareto:** see `results/03_category_pareto.csv` for full ranking and
  cumulative share curve; the long tail (fashion_sport, la_cuisine,
  arts_and_craftmanship, …) contributes <0.05% each.
- **Payment mix & seller scorecard:** see `results/10_payment_mix.csv` and
  `results/09_seller_scorecard.csv`.

## Assumptions & Limitations

- Revenue defined as `price + freight_value` on delivered orders only.
- RFM recency is measured relative to the dataset’s last order date, not today.
- 8 delivered orders missing delivery timestamps and 8 non-reviewed delivered
  orders are excluded from delivery/review analyses (differences are <0.01%).
- Geolocation table is optional and excluded from committed data due to size
  (~1M rows).
- Dataset is historical (2016–2018); seasonality and payment behavior reflect
  that period.

## How to Run

```bash
# 1. Create schema
psql "$DATABASE_URL" -f sql/01_create_tables.sql
# 2. Load CSVs from ./data/ (run from repo root)
psql "$DATABASE_URL" -f sql/02_load_data.sql
# 3. Run data quality checks
psql "$DATABASE_URL" -f sql/03_data_quality_checks.sql
# 4. Run analytical queries one block at a time (or via Neon SQL Editor)
#    and export results to results/
# 5. Executive KPI summary
psql "$DATABASE_URL" -f sql/05_kpi_summary.sql
