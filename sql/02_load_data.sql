-- ============================================================
-- OLIST SALES ANALYTICS — DATA LOAD
-- ============================================================
-- Run via psql, NOT Neon's SQL Editor:
--   psql "$DATABASE_URL" -f sql/02_load_data.sql
--
-- Paths assume the CSVs live in ./data/ relative to where you
-- invoke psql. If you run from a different directory, adjust
-- the relative path or pass an absolute path.
--
-- geolocation is OPTIONAL (1M rows, ~60MB). Comment it out if
-- you don't plan to map analysis — the rest of the project
-- works without it.
-- ============================================================

\copy customers            FROM 'data/olist_customers_dataset.csv'          DELIMITER ',' CSV HEADER
\copy orders               FROM 'data/olist_orders_dataset.csv'             DELIMITER ',' CSV HEADER
\copy order_items          FROM 'data/olist_order_items_dataset.csv'        DELIMITER ',' CSV HEADER
\copy order_payments       FROM 'data/olist_order_payments_dataset.csv'     DELIMITER ',' CSV HEADER
\copy order_reviews        FROM 'data/olist_order_reviews_dataset.csv'      DELIMITER ',' CSV HEADER
\copy products             FROM 'data/olist_products_dataset.csv'           DELIMITER ',' CSV HEADER
\copy sellers              FROM 'data/olist_sellers_dataset.csv'            DELIMITER ',' CSV HEADER
\copy product_category_name_translation
    FROM 'data/product_category_name_translation.csv'                       DELIMITER ',' CSV HEADER

-- Optional — uncomment if you want geolocation (slow upload)
-- \copy geolocation FROM 'data/olist_geolocation_dataset.csv' DELIMITER ',' CSV HEADER

-- Verify row counts
SELECT 'customers'       AS table_name, COUNT(*) AS rows FROM customers
UNION ALL SELECT 'orders',        COUNT(*) FROM orders
UNION ALL SELECT 'order_items',   COUNT(*) FROM order_items
UNION ALL SELECT 'order_payments',COUNT(*) FROM order_payments
UNION ALL SELECT 'order_reviews', COUNT(*) FROM order_reviews
UNION ALL SELECT 'products',      COUNT(*) FROM products
UNION ALL SELECT 'sellers',       COUNT(*) FROM sellers
UNION ALL SELECT 'category_translation', COUNT(*) FROM product_category_name_translation;