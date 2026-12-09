USE craveledger_db;

-- ==========================================================
-- STEP 4.1: Payment Gateway MDR Rate Card (Finance Master Table)
-- ==========================================================
DROP TABLE IF EXISTS payment_gateway_rates;
CREATE TABLE payment_gateway_rates (
    payment_method VARCHAR(50) PRIMARY KEY,
    mdr_fee_pct DECIMAL(5,2) NOT NULL,
    fixed_fee_inr DECIMAL(6,2) NOT NULL,
    settlement_cycle_days INT NOT NULL,
    risk_category VARCHAR(20) NOT NULL
);

INSERT INTO payment_gateway_rates VALUES
('UPI', 0.00, 0.00, 1, 'Low'),
('Credit/Debit Card', 1.85, 2.00, 2, 'Medium'),
('Net Banking', 1.50, 3.00, 2, 'Medium'),
('EatSure Wallet', 0.50, 0.00, 1, 'Low'),
('Pay Later', 2.20, 5.00, 3, 'High'),
('Cash on Delivery', 0.00, 15.00, 4, 'High');


-- ==========================================================
-- STEP 4.2: Bank Settlements & Reconciliation Ledger
-- ==========================================================
DROP TABLE IF EXISTS bank_settlements;
CREATE TABLE bank_settlements (
    settlement_id VARCHAR(35) PRIMARY KEY,
    transaction_id VARCHAR(30) NOT NULL,
    order_id VARCHAR(30) UNIQUE NOT NULL,
    issuing_bank VARCHAR(30) NOT NULL,
    payment_method VARCHAR(50) NOT NULL,
    gross_collected_inr DECIMAL(10,2) NOT NULL,
    gateway_fee_inr DECIMAL(10,2) NOT NULL,
    gst_on_fee_inr DECIMAL(10,2) NOT NULL,
    net_settled_inr DECIMAL(10,2) NOT NULL,
    settlement_status VARCHAR(25) NOT NULL,
    expected_settlement_date DATE NULL,
    actual_settlement_date DATE NULL,
    FOREIGN KEY (order_id) REFERENCES orders(order_id),
    FOREIGN KEY (payment_method) REFERENCES payment_gateway_rates(payment_method),
    INDEX idx_bank (issuing_bank),
    INDEX idx_settle_status (settlement_status)
);

-- Populate Banking Ledger from Clean Orders + Rate Card
INSERT INTO bank_settlements
SELECT
    CONCAT('STL_', o.transaction_id) AS settlement_id,
    o.transaction_id,
    o.order_id,
    CASE 
        WHEN o.payment_method = 'Cash on Delivery' THEN 'Cash_Logistics'
        WHEN o.payment_method = 'EatSure Wallet' THEN 'EatSure_Internal'
        WHEN MOD(CRC32(o.transaction_id), 5) = 0 THEN 'HDFC Bank'
        WHEN MOD(CRC32(o.transaction_id), 5) = 1 THEN 'ICICI Bank'
        WHEN MOD(CRC32(o.transaction_id), 5) = 2 THEN 'SBI'
        WHEN MOD(CRC32(o.transaction_id), 5) = 3 THEN 'Axis Bank'
        ELSE 'Kotak Mahindra'
    END AS issuing_bank,
    o.payment_method,
    CASE WHEN o.payment_status = 'Failed' THEN 0.00 ELSE o.total_inr END AS gross_collected_inr,
    CASE 
        WHEN o.payment_status = 'Failed' THEN 0.00
        ELSE ROUND((o.total_inr * (r.mdr_fee_pct / 100)) + r.fixed_fee_inr, 2)
    END AS gateway_fee_inr,
    CASE 
        WHEN o.payment_status = 'Failed' THEN 0.00
        ELSE ROUND(((o.total_inr * (r.mdr_fee_pct / 100)) + r.fixed_fee_inr) * 0.18, 2)
    END AS gst_on_fee_inr,
    CASE 
        WHEN o.payment_status = 'Failed' THEN 0.00
        WHEN o.payment_status = 'Refunded' THEN 0.00
        ELSE ROUND(o.total_inr - (((o.total_inr * (r.mdr_fee_pct / 100)) + r.fixed_fee_inr) * 1.18), 2)
    END AS net_settled_inr,
    CASE 
        WHEN o.payment_status = 'Failed' THEN 'Not Applicable'
        WHEN o.payment_status = 'Refunded' THEN 'Reversed'
        WHEN o.delivery_status = 'Delivered' AND MOD(CRC32(o.order_id), 40) = 0 THEN 'On-Hold'
        WHEN o.delivery_status = 'Delivered' AND MOD(CRC32(o.order_id), 95) = 0 THEN 'Chargeback'
        ELSE 'Settled'
    END AS settlement_status,
    CASE 
        WHEN o.payment_status = 'Failed' THEN NULL
        ELSE DATE_ADD(DATE(o.order_datetime), INTERVAL r.settlement_cycle_days DAY)
    END AS expected_settlement_date,
    CASE 
        WHEN o.payment_status IN ('Failed', 'Refunded') THEN NULL
        WHEN o.delivery_status = 'Delivered' AND MOD(CRC32(o.order_id), 40) = 0 THEN NULL
        WHEN o.delivery_status = 'Delivered' AND MOD(CRC32(o.order_id), 95) = 0 THEN NULL
        WHEN MOD(CRC32(o.customer_id), 7) = 0 THEN DATE_ADD(DATE(o.order_datetime), INTERVAL (r.settlement_cycle_days + 2) DAY)
        ELSE DATE_ADD(DATE(o.order_datetime), INTERVAL r.settlement_cycle_days DAY)
    END AS actual_settlement_date
FROM orders o
JOIN payment_gateway_rates r 
    ON o.payment_method = r.payment_method;

-- ==========================================================
-- STEP 4.3: Verify Banking Ledger
-- ==========================================================
SELECT 
    settlement_status, 
    COUNT(*) AS txn_count, 
    SUM(gross_collected_inr) AS total_gross_inr,
    SUM(net_settled_inr) AS total_net_settled_inr
FROM bank_settlements
GROUP BY settlement_status;