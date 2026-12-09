USE craveledger_db;

-- ==========================================================
-- STEP 3.1: Clean Production Table for Orders
-- ==========================================================
DROP TABLE IF EXISTS orders;
CREATE TABLE orders (
    transaction_id VARCHAR(30) PRIMARY KEY,
    order_id VARCHAR(30) UNIQUE NOT NULL,
    order_datetime DATETIME NOT NULL,
    customer_id VARCHAR(30) NOT NULL,
    customer_signup_date DATE NULL,
    city VARCHAR(50) DEFAULT 'Unknown',
    restaurant_brand VARCHAR(50) NOT NULL,
    cuisine_type VARCHAR(50) DEFAULT 'Other',
    items VARCHAR(255),
    item_count INT,
    subtotal_inr DECIMAL(10,2),
    coupon_code VARCHAR(30) NULL,
    discount_inr DECIMAL(10,2),
    delivery_fee_inr DECIMAL(10,2),
    taxes_inr DECIMAL(10,2),
    total_inr DECIMAL(10,2),
    payment_method VARCHAR(50),
    payment_status VARCHAR(30),
    order_source VARCHAR(30),
    device_os VARCHAR(30),
    app_version VARCHAR(30),
    distance_km DECIMAL(6,2) NULL,
    promised_delivery_mins INT,
    actual_delivery_mins DECIMAL(6,2) NULL,
    delay_mins DECIMAL(6,2) NULL,
    delivery_status VARCHAR(30),
    cancellation_reason VARCHAR(100) NULL,
    refund_amount_inr DECIMAL(10,2),
    is_repeat_customer TINYINT(1),
    food_rating DECIMAL(3,1) NULL,
    delivery_rating DECIMAL(3,1) NULL,
    INDEX idx_order_date (order_datetime),
    INDEX idx_customer (customer_id),
    INDEX idx_payment (payment_method, payment_status)
);

-- Deduplicate & Clean Data Insert into `orders`
INSERT INTO orders
WITH ranked_orders AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
    FROM raw_orders
)
SELECT
    TRIM(transaction_id),
    TRIM(order_id),
    STR_TO_DATE(TRIM(order_datetime), '%Y-%m-%d %H:%i:%s'),
    TRIM(customer_id),
    STR_TO_DATE(NULLIF(TRIM(customer_signup_date), ''), '%Y-%m-%d'),
    COALESCE(NULLIF(TRIM(city), ''), 'Unknown'),
    TRIM(restaurant_brand),
    COALESCE(NULLIF(TRIM(cuisine_type), ''), 'Other'),
    TRIM(items),
    item_count,
    subtotal_inr,
    NULLIF(TRIM(coupon_code), ''),
    discount_inr,
    delivery_fee_inr,
    taxes_inr,
    total_inr,
    TRIM(payment_method),
    TRIM(payment_status),
    TRIM(order_source),
    COALESCE(NULLIF(TRIM(device_os), ''), 'Unknown'),
    NULLIF(TRIM(app_version), ''),
    CAST(NULLIF(TRIM(distance_km), '') AS DECIMAL(6,2)),
    promised_delivery_mins,
    CAST(NULLIF(TRIM(actual_delivery_mins), '') AS DECIMAL(6,2)),
    CAST(NULLIF(TRIM(delay_mins), '') AS DECIMAL(6,2)),
    TRIM(delivery_status),
    NULLIF(TRIM(cancellation_reason), ''),
    refund_amount_inr,
    CASE WHEN TRIM(is_repeat_customer) = 'True' THEN 1 ELSE 0 END,
    CAST(NULLIF(TRIM(food_rating), '') AS DECIMAL(3,1)),
    CAST(NULLIF(TRIM(TRAILING '\r' FROM TRIM(delivery_rating)), '') AS DECIMAL(3,1))
FROM ranked_orders
WHERE rn = 1;


-- ==========================================================
-- STEP 3.2: Clean Production Table for Complaints
-- ==========================================================
DROP TABLE IF EXISTS complaints;
CREATE TABLE complaints (
    complaint_id VARCHAR(30) PRIMARY KEY,
    complaint_timestamp DATETIME NOT NULL,
    customer_id VARCHAR(30) NULL,
    order_id VARCHAR(30) NULL,
    brand VARCHAR(50) NULL,
    city VARCHAR(50) DEFAULT 'Unknown',
    language VARCHAR(30),
    script VARCHAR(30),
    channel VARCHAR(50),
    complaint_text TEXT,
    category VARCHAR(50),
    sub_category VARCHAR(60),
    order_value_inr DECIMAL(10,2) NULL,
    payment_method VARCHAR(50) NULL,
    device_os VARCHAR(30) NULL,
    app_version VARCHAR(30) NULL,
    priority VARCHAR(20),
    sentiment VARCHAR(20),
    first_response_time_mins DECIMAL(8,2) NULL,
    resolution_status VARCHAR(30),
    agent_id VARCHAR(30) NULL,
    reopened TINYINT(1),
    csat_rating DECIMAL(3,1) NULL,
    INDEX idx_comp_order (order_id),
    INDEX idx_comp_category (category, resolution_status)
);

-- Deduplicate & Clean Data Insert into `complaints`
INSERT INTO complaints
WITH ranked_complaints AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY complaint_id ORDER BY complaint_timestamp) AS rn
    FROM raw_complaints
)
SELECT
    TRIM(complaint_id),
    STR_TO_DATE(TRIM(complaint_timestamp), '%Y-%m-%d %H:%i:%s'),
    NULLIF(TRIM(customer_id), ''),
    NULLIF(TRIM(order_id), ''),
    NULLIF(TRIM(brand), ''),
    COALESCE(NULLIF(TRIM(city), ''), 'Unknown'),
    TRIM(language),
    TRIM(script),
    NULLIF(TRIM(channel), ''),
    TRIM(complaint_text),
    TRIM(category),
    TRIM(sub_category),
    CAST(NULLIF(TRIM(order_value_inr), '') AS DECIMAL(10,2)),
    NULLIF(TRIM(payment_method), ''),
    NULLIF(TRIM(device_os), ''),
    NULLIF(TRIM(app_version), ''),
    NULLIF(TRIM(priority), ''),
    NULLIF(TRIM(sentiment), ''),
    CAST(NULLIF(TRIM(first_response_time_mins), '') AS DECIMAL(8,2)),
    COALESCE(NULLIF(TRIM(resolution_status), ''), 'Open'),
    NULLIF(TRIM(agent_id), ''),
    CASE WHEN TRIM(reopened) = 'True' THEN 1 ELSE 0 END,
    CAST(NULLIF(TRIM(TRAILING '\r' FROM TRIM(csat_rating)), '') AS DECIMAL(3,1))
FROM ranked_complaints
WHERE rn = 1;

-- ==========================================================
-- STEP 3.3: Verify Clean Tables
-- ==========================================================
SELECT 'orders_clean' AS table_name, COUNT(*) AS clean_rows FROM orders
UNION ALL
SELECT 'complaints_clean', COUNT(*) FROM complaints;