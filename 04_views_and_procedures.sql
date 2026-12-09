USE craveledger_db;

-- ==========================================================
-- 1. VIEW: Daily Finance & Settlement Reconciliation Summary
-- ==========================================================
CREATE OR REPLACE VIEW vw_daily_finance_reconciliation AS
SELECT 
    DATE(o.order_datetime) AS order_date,
    COUNT(o.order_id) AS total_orders,
    SUM(o.total_inr) AS gross_billed_inr,
    SUM(o.refund_amount_inr) AS customer_refunds_inr,
    SUM(b.gateway_fee_inr + b.gst_on_fee_inr) AS gateway_fees_inr,
    SUM(CASE WHEN b.settlement_status = 'Settled' THEN b.net_settled_inr ELSE 0 END) AS net_settled_cash_inr,
    SUM(CASE WHEN b.settlement_status IN ('On-Hold', 'Chargeback') THEN b.net_settled_inr ELSE 0 END) AS locked_disputed_cash_inr
FROM orders o
JOIN bank_settlements b ON o.order_id = b.order_id
GROUP BY DATE(o.order_datetime);


-- ==========================================================
-- 2. VIEW: Bank & Payment Gateway Risk Scorecard
-- ==========================================================
CREATE OR REPLACE VIEW vw_bank_risk_scorecard AS
SELECT 
    b.issuing_bank,
    b.payment_method,
    COUNT(o.order_id) AS total_txns,
    ROUND((SUM(CASE WHEN o.payment_status = 'Failed' THEN 1 ELSE 0 END) / COUNT(o.order_id)) * 100, 2) AS failure_rate_pct,
    ROUND((SUM(CASE WHEN b.settlement_status = 'Chargeback' THEN 1 ELSE 0 END) / COUNT(o.order_id)) * 100, 2) AS chargeback_rate_pct,
    SUM(b.gateway_fee_inr + b.gst_on_fee_inr) AS total_mdr_cost_inr,
    SUM(CASE WHEN b.settlement_status = 'On-Hold' THEN b.gross_collected_inr ELSE 0 END) AS amount_on_hold_inr
FROM orders o
JOIN bank_settlements b ON o.order_id = b.order_id
GROUP BY b.issuing_bank, b.payment_method;


-- ==========================================================
-- 3. STORED PROCEDURE: Bank-Specific Audit Report
-- ==========================================================
DROP PROCEDURE IF EXISTS sp_get_bank_audit_report;

DELIMITER //
CREATE PROCEDURE sp_get_bank_audit_report(IN target_bank VARCHAR(30))
BEGIN
    SELECT 
        issuing_bank,
        payment_method,
        COUNT(*) AS total_transactions,
        SUM(gross_collected_inr) AS gross_volume_inr,
        SUM(gateway_fee_inr + gst_on_fee_inr) AS total_fees_paid_inr,
        SUM(CASE WHEN settlement_status = 'Settled' THEN net_settled_inr ELSE 0 END) AS settled_inr,
        SUM(CASE WHEN settlement_status = 'On-Hold' THEN gross_collected_inr ELSE 0 END) AS on_hold_inr,
        SUM(CASE WHEN settlement_status = 'Chargeback' THEN gross_collected_inr ELSE 0 END) AS chargeback_inr
    FROM bank_settlements
    WHERE issuing_bank = target_bank
    GROUP BY issuing_bank, payment_method
    ORDER BY gross_volume_inr DESC;
END //
DELIMITER ;


-- ==========================================================
-- 4. TEST VIEWS & STORED PROCEDURE
-- ==========================================================
SELECT * FROM vw_daily_finance_reconciliation LIMIT 10;
SELECT * FROM vw_bank_risk_scorecard ORDER BY failure_rate_pct DESC LIMIT 10;
CALL sp_get_bank_audit_report('HDFC Bank');