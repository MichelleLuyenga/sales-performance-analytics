DROP TABLE IF EXISTS order_items CASCADE;
DROP TABLE IF EXISTS orders CASCADE;
DROP TABLE IF EXISTS sales_targets CASCADE;
DROP TABLE IF EXISTS customers CASCADE;
DROP TABLE IF EXISTS products CASCADE;
DROP TABLE IF EXISTS sales_reps CASCADE;

CREATE TABLE sales_reps (
    rep_id SERIAL PRIMARY KEY,
    rep_name VARCHAR(100) NOT NULL,
    region VARCHAR(50) NOT NULL CHECK (region IN ('North','South','East','West')),
    team VARCHAR(50) NOT NULL,
    hire_date DATE NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Active' CHECK (status IN ('Active','Inactive'))
);

CREATE TABLE sales_targets (
    rep_id INT NOT NULL REFERENCES sales_reps(rep_id),
    target_month DATE NOT NULL,
    target_revenue DECIMAL(12,2) NOT NULL CHECK (target_revenue > 0),
    PRIMARY KEY (rep_id, target_month)
);

CREATE TABLE customers (
    customer_id SERIAL PRIMARY KEY,
    customer_name VARCHAR(150) NOT NULL,
    segment VARCHAR(30) NOT NULL CHECK (segment IN ('SMB','Mid-Market','Enterprise')),
    region VARCHAR(50) NOT NULL CHECK (region IN ('North','South','East','West')),
    signup_date DATE NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Active' CHECK (status IN ('Active','Churned'))
);

CREATE TABLE products (
    product_id SERIAL PRIMARY KEY,
    product_name VARCHAR(150) NOT NULL,
    category VARCHAR(80) NOT NULL,
    unit_cost DECIMAL(10,2) NOT NULL CHECK (unit_cost > 0),
    list_price DECIMAL(10,2) NOT NULL CHECK (list_price >= unit_cost)
);

CREATE TABLE orders (
    order_id SERIAL PRIMARY KEY,
    customer_id INT NOT NULL REFERENCES customers(customer_id),
    rep_id INT NOT NULL REFERENCES sales_reps(rep_id),
    order_date DATE NOT NULL,
    order_status VARCHAR(20) NOT NULL CHECK (order_status IN ('completed','cancelled','returned')),
    channel VARCHAR(30) NOT NULL CHECK (channel IN ('Direct','Partner','Online'))
);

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
CREATE INDEX idx_order_items_product ON order_items(product_id);