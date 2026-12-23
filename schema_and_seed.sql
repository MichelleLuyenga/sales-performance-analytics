-- ============================================================
-- SALES PERFORMANCE & QUOTA ATTAINMENT ANALYTICS — SCHEMA & SEED
-- ============================================================
-- Simulates a B2B sales org: 12 reps across 4 regions, 60 customers,
-- 25 products, 12 months of targets (2025), and ~538 orders.
--
-- Business rules:
--   * Revenue counts only order_status = 'completed'
--   * net_sales = quantity * unit_price * (1 - discount_pct)
--   * margin    = net_sales - quantity * unit_cost
--   * Discounts constrained to 0%–40%
-- ============================================================

DROP TABLE IF EXISTS order_items CASCADE;
DROP TABLE IF EXISTS orders CASCADE;
DROP TABLE IF EXISTS sales_targets CASCADE;
DROP TABLE IF EXISTS customers CASCADE;
DROP TABLE IF EXISTS products CASCADE;
DROP TABLE IF EXISTS sales_reps CASCADE;

-- 1. Sales Reps
CREATE TABLE sales_reps (
    rep_id SERIAL PRIMARY KEY,
    rep_name VARCHAR(100) NOT NULL,
    region VARCHAR(50) NOT NULL CHECK (region IN ('North','South','East','West')),
    team VARCHAR(50) NOT NULL,
    hire_date DATE NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Active' CHECK (status IN ('Active','Inactive'))
);

-- 2. Monthly Quota / Targets
CREATE TABLE sales_targets (
    rep_id INT NOT NULL REFERENCES sales_reps(rep_id) ON DELETE CASCADE,
    target_month DATE NOT NULL,
    target_revenue DECIMAL(12,2) NOT NULL CHECK (target_revenue > 0),
    PRIMARY KEY (rep_id, target_month)
);

-- 3. Customers
CREATE TABLE customers (
    customer_id SERIAL PRIMARY KEY,
    customer_name VARCHAR(150) NOT NULL,
    segment VARCHAR(30) NOT NULL CHECK (segment IN ('SMB','Mid-Market','Enterprise')),
    region VARCHAR(50) NOT NULL CHECK (region IN ('North','South','East','West')),
    signup_date DATE NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Active' CHECK (status IN ('Active','Churned'))
);

-- 4. Products
CREATE TABLE products (
    product_id SERIAL PRIMARY KEY,
    product_name VARCHAR(150) NOT NULL,
    category VARCHAR(80) NOT NULL,
    unit_cost DECIMAL(10,2) NOT NULL CHECK (unit_cost > 0),
    list_price DECIMAL(10,2) NOT NULL CHECK (list_price >= unit_cost)
);

-- 5. Orders (header)
CREATE TABLE orders (
    order_id SERIAL PRIMARY KEY,
    customer_id INT NOT NULL REFERENCES customers(customer_id),
    rep_id INT NOT NULL REFERENCES sales_reps(rep_id),
    order_date DATE NOT NULL,
    order_status VARCHAR(20) NOT NULL CHECK (order_status IN ('completed','cancelled','returned')),
    channel VARCHAR(30) NOT NULL CHECK (channel IN ('Direct','Partner','Online'))
);

-- 6. Order Items (line items)
CREATE TABLE order_items (
    order_id INT NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    product_id INT NOT NULL REFERENCES products(product_id),
    quantity INT NOT NULL CHECK (quantity > 0),
    unit_price DECIMAL(10,2) NOT NULL CHECK (unit_price > 0),
    discount_pct DECIMAL(4,3) NOT NULL DEFAULT 0 CHECK (discount_pct BETWEEN 0 AND 0.40),
    PRIMARY KEY (order_id, product_id)
);

CREATE INDEX idx_orders_date ON orders(order_date);
CREATE INDEX idx_orders_rep ON orders(rep_id);
CREATE INDEX idx_orders_customer ON orders(customer_id);
CREATE INDEX idx_orders_status ON orders(order_status);
CREATE INDEX idx_order_items_product ON order_items(product_id);

-- ============================================================
-- SEED: 12 Sales Reps (3 per region)
-- ============================================================

INSERT INTO sales_reps (rep_name, region, team, hire_date, status) VALUES
('Alice Chen',     'North', 'Enterprise', '2022-03-14', 'Active'),
('Marcus Reid',    'North', 'SMB',        '2023-01-09', 'Active'),
('Priya Nair',     'North', 'Mid-Market', '2022-11-21', 'Active'),
('Daniel Okafor',  'South', 'Enterprise', '2021-07-05', 'Active'),
('Sofia Alvarez',  'South', 'SMB',        '2023-06-12', 'Active'),
('Ethan Brooks',   'South', 'Mid-Market', '2022-09-01', 'Active'),
('Hannah Kim',     'East',  'Enterprise', '2022-05-16', 'Active'),
('Lucas Meyer',    'East',  'SMB',        '2023-03-27', 'Active'),
('Grace Liu',      'East',  'Mid-Market', '2021-10-11', 'Active'),
('Omar Haddad',    'West',  'Enterprise', '2022-08-08', 'Active'),
('Chloe Martin',   'West',  'SMB',        '2023-09-18', 'Active'),
('Jack Turner',    'West',  'Mid-Market', '2022-02-28', 'Active');

-- ============================================================
-- SEED: Monthly Quota Targets for 2025
-- Flat $16,500/month per rep = $198,000 annual quota
-- ============================================================

INSERT INTO sales_targets (rep_id, target_month, target_revenue)
SELECT
    r.rep_id,
    (DATE '2025-01-01' + (m * INTERVAL '1 month'))::date,
    16500.00
FROM sales_reps r
CROSS JOIN generate_series(0, 11) AS m;

-- ============================================================
-- SEED: 60 Customers (15 per region, balanced segments)
-- ============================================================

INSERT INTO customers (customer_name, segment, region, signup_date, status)
SELECT
    v.customer_name,
    v.segment,
    v.region,
    DATE '2024-01-01' + (row_number() OVER () * 4)::int,
    'Active'
FROM (VALUES
    -- North
    ('Northwind Traders','Enterprise','North'),
    ('Blue Harbor Foods','Mid-Market','North'),
    ('Summit Logistics','SMB','North'),
    ('Pinecrest Clinics','Enterprise','North'),
    ('Great Lakes Retail','Mid-Market','North'),
    ('Aurora Manufacturing','SMB','North'),
    ('Maple Leaf Cafe','SMB','North'),
    ('Northern Lights Media','Mid-Market','North'),
    ('Ironclad Security','Enterprise','North'),
    ('Cedar Valley Farms','SMB','North'),
    ('Red River Outfitters','Mid-Market','North'),
    ('Lakeshore Dental','SMB','North'),
    ('Polaris Consulting','Enterprise','North'),
    ('Stonebridge Legal','Mid-Market','North'),
    ('Wintergreen Hotels','Enterprise','North'),
    -- South
    ('Gulf Coast Supply','Enterprise','South'),
    ('Magnolia Health','Mid-Market','South'),
    ('Lone Star Auto','SMB','South'),
    ('Savannah Textiles','Mid-Market','South'),
    ('Rio Grande Foods','SMB','South'),
    ('Sunbelt Construction','Enterprise','South'),
    ('Bayou Tech','Mid-Market','South'),
    ('Palmetto Insurance','Enterprise','South'),
    ('Delta Freight','SMB','South'),
    ('Cottonwood Schools','Mid-Market','South'),
    ('Everglade Tours','SMB','South'),
    ('Heartland Bank','Enterprise','South'),
    ('Peach State Print','SMB','South'),
    ('Tidewater Marine','Mid-Market','South'),
    ('Alamo Solar','Enterprise','South'),
    -- East
    ('Atlantic Fresh','Enterprise','East'),
    ('Empire State Realty','Enterprise','East'),
    ('Boston Harbor Labs','Mid-Market','East'),
    ('Liberty Pharmacies','Mid-Market','East'),
    ('Hudson Valley Brew','SMB','East'),
    ('Keystone Manufacturing','Enterprise','East'),
    ('Metro Transit Co','Enterprise','East'),
    ('Chestnut Hill Edu','Mid-Market','East'),
    ('Cape Cod Hospitality','SMB','East'),
    ('Delaware Valley Med','Mid-Market','East'),
    ('Manhattan Legal','Enterprise','East'),
    ('Princeton Research','Mid-Market','East'),
    ('Queensway Retail','SMB','East'),
    ('Baltimore Steel','Enterprise','East'),
    ('Vermont Organics','SMB','East'),
    -- West
    ('Pacific Crest Foods','Enterprise','West'),
    ('Sierra Nevada Outdoor','Mid-Market','West'),
    ('Golden Gate Finance','Enterprise','West'),
    ('Cascade Mountain Gear','SMB','West'),
    ('Mojave Solar','Mid-Market','West'),
    ('Redwood Media','SMB','West'),
    ('Seattle Sound Tech','Enterprise','West'),
    ('Portland Craft Brew','SMB','West'),
    ('Denver Aerospace','Enterprise','West'),
    ('Phoenix Logistics','Mid-Market','West'),
    ('Las Vegas Events','SMB','West'),
    ('Anchorage Seafood','Mid-Market','West'),
    ('Honolulu Resorts','Enterprise','West'),
    ('Santa Fe Galleries','SMB','West'),
    ('Tacoma Hardware','SMB','West')
) AS v(customer_name, segment, region);

-- ============================================================
-- SEED: 25 Products across 5 categories
-- ============================================================

INSERT INTO products (product_name, category, unit_cost, list_price) VALUES
('Edge Router X1',                 'Hardware',    780.00, 1200.00),
('POS Terminal Pro',               'Hardware',    520.00,  850.00),
('Barcode Scanner 2D',             'Hardware',    110.00,  220.00),
('Thermal Receipt Printer',        'Hardware',    160.00,  310.00),
('Cash Drawer Heavy-Duty',         'Hardware',     95.00,  180.00),

('Analytics Dashboard License',    'Software',    180.00,  990.00),
('Inventory Sync Module',          'Software',     90.00,  450.00),
('Payment Gateway Connector',      'Software',    140.00,  600.00),
('Loyalty Program Add-on',         'Software',     70.00,  350.00),
('Fraud Shield AI',                'Software',    320.00, 1500.00),

('Onboarding & Setup',             'Services',    950.00, 1800.00),
('Custom API Integration',         'Services',   1300.00, 2400.00),
('Staff Training Workshop',        'Services',    380.00,  750.00),
('Quarterly Business Review',      'Services',    300.00,  600.00),
('Data Migration Service',         'Services',    650.00, 1250.00),

('USB-C Hub',                      'Accessories',  18.00,   45.00),
('Receipt Paper Roll (50pk)',      'Accessories',  28.00,   65.00),
('Tablet Stand',                   'Accessories',  35.00,   85.00),
('Ethernet Cable 3m',              'Accessories',   6.00,   18.00),
('Power Backup UPS',               'Accessories',  85.00,  160.00),

('Standard Support Plan (Annual)', 'Support',     280.00,  720.00),
('Priority 24/7 Support (Annual)', 'Support',     560.00, 1440.00),
('On-Site Hardware Repair',        'Support',     150.00,  320.00),
('Extended Warranty (2yr)',        'Support',     110.00,  280.00),
('Dedicated Account Manager',      'Support',     900.00, 2100.00);

-- ============================================================
-- SEED: Orders & Order Items
-- Rep order volumes vary so quota attainment produces a spread:
-- top reps >115%, mid reps 90–110%, underperformers <80%.
-- Q4 dates weighted higher to reflect seasonality.
-- ============================================================

SELECT setseed(0.42);

DO $$
DECLARE
    r RECORD;
    v_orders INT;
    v_order_id INT;
    v_cust_id INT;
    v_order_date DATE;
    v_status VARCHAR(20);
    v_channel VARCHAR(30);
    v_items INT;
    v_prod_id INT;
    v_qty INT;
    v_price NUMERIC(10,2);
    v_disc NUMERIC(4,3);
    v_r DOUBLE PRECISION;
    i INT;
    j INT;
BEGIN
    FOR r IN SELECT rep_id, region FROM sales_reps ORDER BY rep_id LOOP
        v_orders := CASE r.rep_id
            WHEN 1 THEN 58
            WHEN 2 THEN 55
            WHEN 3 THEN 54
            WHEN 4 THEN 50
            WHEN 5 THEN 48
            WHEN 6 THEN 46
            WHEN 7 THEN 44
            WHEN 8 THEN 42
            WHEN 9 THEN 38
            WHEN 10 THEN 34
            WHEN 11 THEN 30
            WHEN 12 THEN 26
            ELSE 40
        END;

        FOR i IN 1..v_orders LOOP
            -- Customer from the rep's region
            SELECT customer_id INTO v_cust_id
            FROM customers
            WHERE region = r.region
            ORDER BY random()
            LIMIT 1;

            -- Date biased toward later months (Q4 heavier)
            v_order_date := DATE '2025-01-01'
                            + floor(power(random(), 0.75) * 365)::int;

            -- Status: 88% completed, 7% cancelled, 5% returned
            v_r := random();
            IF v_r < 0.88 THEN
                v_status := 'completed';
            ELSIF v_r < 0.95 THEN
                v_status := 'cancelled';
            ELSE
                v_status := 'returned';
            END IF;

            -- Channel
            v_r := random();
            IF v_r < 0.55 THEN
                v_channel := 'Direct';
            ELSIF v_r < 0.85 THEN
                v_channel := 'Partner';
            ELSE
                v_channel := 'Online';
            END IF;

            INSERT INTO orders (customer_id, rep_id, order_date, order_status, channel)
            VALUES (v_cust_id, r.rep_id, v_order_date, v_status, v_channel)
            RETURNING order_id INTO v_order_id;

            -- 2–4 line items per order
            v_items := floor(random() * 3 + 2)::int;
            FOR j IN 1..v_items LOOP
                -- Distinct products within an order (step of 5 mod 25)
                v_prod_id := ((floor(random() * 25)::int + (j - 1) * 5) % 25) + 1;

                SELECT list_price INTO v_price
                FROM products WHERE product_id = v_prod_id;

                -- Quantity mostly 1–3, occasional bulk 4–7
                v_qty := floor(random() * 3 + 1)::int;
                IF random() < 0.15 THEN
                    v_qty := floor(random() * 4 + 4)::int;
                END IF;

                -- Discount tiers: 40% none, 35% 5–10%, 20% 11–20%, 5% 21–40%
                v_r := random();
                IF v_r < 0.40 THEN
                    v_disc := 0.000;
                ELSIF v_r < 0.75 THEN
                    v_disc := ROUND((0.050 + random() * 0.050)::numeric, 3);
                ELSIF v_r < 0.95 THEN
                    v_disc := ROUND((0.110 + random() * 0.090)::numeric, 3);
                ELSE
                    v_disc := ROUND((0.210 + random() * 0.190)::numeric, 3);
                END IF;

                INSERT INTO order_items (order_id, product_id, quantity, unit_price, discount_pct)
                VALUES (v_order_id, v_prod_id, v_qty, v_price, v_disc)
                ON CONFLICT (order_id, product_id) DO NOTHING;
            END LOOP;
        END LOOP;
    END LOOP;
END $$;