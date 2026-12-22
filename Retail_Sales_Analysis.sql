/*
PROJECT: Retail Sales and Inventory Analysis
DATABASE: PostgreSQL

SOURCE FILES:
  products.xlsx  -> product
  stores.xlsx    -> store
  sales.csv      -> sales
  inventory.xlsx -> inventory
  */
  --1. CREATE TABLE
  CREATE TABLE IF NOT EXISTS product (
    product_id       INTEGER PRIMARY KEY,
    product_name     VARCHAR(2000),
    product_category VARCHAR(500),
    product_cost     NUMERIC(12, 2),
    product_price    NUMERIC(12, 2)
);

CREATE TABLE IF NOT EXISTS store (
    store_id        INTEGER PRIMARY KEY,
    store_name      VARCHAR(100),
    store_city      VARCHAR(60),
    store_location  VARCHAR(60),
    store_open_date DATE
);

CREATE TABLE IF NOT EXISTS sales (
    sale_id    BIGINT PRIMARY KEY,
    sale_date  DATE NOT NULL,
    store_id   INTEGER NOT NULL,
    product_id INTEGER NOT NULL,
    units      INTEGER NOT NULL CHECK (units >= 0),
    CONSTRAINT fk_sales_store
        FOREIGN KEY (store_id) REFERENCES store(store_id),
    CONSTRAINT fk_sales_product
        FOREIGN KEY (product_id) REFERENCES product(product_id)
);

CREATE TABLE IF NOT EXISTS inventory (
    store_id INTEGER NOT NULL,
    product_id INTEGER NOT NULL,
    stock_on_hand INTEGER NOT NULL CHECK (stock_on_hand >= 0),

    CONSTRAINT pk_inventory
        PRIMARY KEY (store_id, product_id),

    CONSTRAINT fk_inventory_store
        FOREIGN KEY (store_id)
        REFERENCES store(store_id),

    CONSTRAINT fk_inventory_product
        FOREIGN KEY (product_id)
        REFERENCES product(product_id)
);
SELECT*FROM product;
SELECT * FROM store;
SELECT * FROM sales;
SELECT * FROM inventory;

SELECT 'product' AS table_name, COUNT(*) AS total_records
FROM product
UNION ALL
SELECT 'store', COUNT(*) FROM store
UNION ALL
SELECT 'sales', COUNT(*) FROM sales
UNION ALL
SELECT 'inventory', COUNT(*) FROM inventory;

-- =========================================================
-- 2. QUESTION 1A: WHICH PRODUCT CATEGORIES DRIVE THE
--    BIGGEST PROFITS?
-- =========================================================
-- Unit profit = selling price - product cost.
-- Total gross profit = unit profit * units sold.
SELECT
    p.product_category,
    SUM((p.product_price - p.product_cost) * s.units)
        AS total_profit
FROM product AS p
JOIN sales AS s
    ON p.product_id = s.product_id
GROUP BY p.product_category
ORDER BY total_profit DESC;


-- =========================================================
-- 3. QUESTION 1B: DOES PROFITABILITY DIFFER BY STORE
--    LOCATION?
-- =========================================================

SELECT
    st.store_id,
    st.store_name,
    st.store_city,
    st.store_location,
    p.product_category,
    SUM((p.product_price - p.product_cost) * s.units)
        AS total_profit
FROM product AS p
JOIN sales AS s
    ON p.product_id = s.product_id
JOIN store AS st
    ON s.store_id = st.store_id
GROUP BY
    st.store_id,
    st.store_name,
    st.store_city,
    st.store_location,
    p.product_category
ORDER BY
    st.store_id,
    total_profit DESC;


-- =========================================================
-- 4. QUESTION 2: HOW MUCH MONEY IS TIED UP IN INVENTORY?
-- =========================================================
-- Cost value estimates the amount invested in the stock.
-- Retail value estimates the potential selling value of the stock.

SELECT
    st.store_id,
    st.store_name,
    SUM(p.product_cost * i.stock_on_hand) AS inventory_cost_value,
    SUM(p.product_price * i.stock_on_hand) AS inventory_retail_value,
    SUM(i.stock_on_hand) AS total_units_in_stock
FROM inventory AS i
JOIN product AS p
    ON i.product_id = p.product_id
JOIN store AS st
    ON i.store_id = st.store_id
GROUP BY st.store_id, st.store_name
ORDER BY inventory_cost_value DESC;


-- =========================================================
-- 5. QUESTION 2B: HOW LONG WILL CURRENT INVENTORY LAST?
-- =========================================================
-- First calculate units sold per store, product and date.
-- Then calculate average units sold per selling day.
-- The result is an estimate, not a guaranteed stockout date.

CREATE OR REPLACE VIEW daily_sales AS
SELECT
    store_id,
    product_id,
    sale_date,
    SUM(units) AS units_sold_per_day
FROM sales
GROUP BY store_id, product_id, sale_date;

CREATE OR REPLACE VIEW average_sales AS
SELECT
    store_id,
    product_id,
    AVG(units_sold_per_day::NUMERIC) AS avg_daily_sales
FROM daily_sales
GROUP BY store_id, product_id;

SELECT
    i.store_id,
    st.store_name,
    i.product_id,
    p.product_name,
    i.stock_on_hand,
    ROUND(a.avg_daily_sales, 2) AS avg_daily_sales,
    CASE
        WHEN a.avg_daily_sales IS NULL OR a.avg_daily_sales = 0
            THEN NULL
        ELSE ROUND(i.stock_on_hand / a.avg_daily_sales, 2)
    END AS estimated_days_of_stock
FROM inventory AS i
JOIN store AS st
    ON i.store_id = st.store_id
JOIN product AS p
    ON i.product_id = p.product_id
LEFT JOIN average_sales AS a
    ON i.store_id = a.store_id
   AND i.product_id = a.product_id
ORDER BY estimated_days_of_stock ASC NULLS LAST;


-- =========================================================
-- 6. QUESTION 3: ARE STORES POTENTIALLY EXPOSED TO LOST
--    SALES BECAUSE PRODUCTS ARE OUT OF STOCK?
-- =========================================================
-- This identifies products with zero stock and historical demand.
-- Estimated daily demand is a proxy for potential exposure.
-- It does NOT prove that sales were actually lost or establish
-- how many days the item has been out of stock.

WITH out_of_stock AS (
    SELECT
        i.store_id,
        i.product_id,
        i.stock_on_hand
    FROM inventory AS i
    WHERE i.stock_on_hand = 0
),
store_product_daily_sales AS (
    SELECT
        store_id,
        product_id,
        sale_date,
        SUM(units) AS units_sold
    FROM sales
    GROUP BY store_id, product_id, sale_date
),
store_product_average_sales AS (
    SELECT
        store_id,
        product_id,
        AVG(units_sold::NUMERIC) AS avg_daily_sales
    FROM store_product_daily_sales
    GROUP BY store_id, product_id
)
SELECT
    o.store_id,
    st.store_name,
    o.product_id,
    p.product_name,
    o.stock_on_hand,
    ROUND(a.avg_daily_sales, 2) AS average_units_per_selling_day,
    ROUND(a.avg_daily_sales, 2) AS potential_daily_demand_exposure
FROM out_of_stock AS o
JOIN store_product_average_sales AS a
    ON o.store_id = a.store_id
   AND o.product_id = a.product_id
JOIN store AS st
    ON o.store_id = st.store_id
JOIN product AS p
    ON o.product_id = p.product_id
ORDER BY potential_daily_demand_exposure DESC;


