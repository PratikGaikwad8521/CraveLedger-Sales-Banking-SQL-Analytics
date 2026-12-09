USE craveledger_db;

-- ============================================================================
-- DOMAIN 1: SALES & REVENUE ANALYTICS
-- ============================================================================

-- Q1. Gross Merchandise Value (GMV) vs. Net Realized Revenue & Discount Burn
SELECT 
    COUNT(order_id) AS total_orders,
    SUM(subtotal_inr) AS gross_food_sales_inr,
    SUM(discount_inr) AS total_discounts_given_inr,
    ROUND((SUM(discount_inr) / SUM(subtotal_inr)) * 100, 2) AS discount_burn_pct,
    SUM(CASE WHEN delivery_status IN ('Delivered', 'Delivered Late') THEN total_inr ELSE 0 END) AS net_realized_revenue_inr,
    SUM(CASE WHEN delivery_status IN ('Cancelled', 'Order Failed') THEN total_inr ELSE 0 END) AS cancelled_failed_revenue_inr
FROM orders;


-- Q2. Month-over-Month (MoM) Revenue Growth & Running Total (Window Functions: LAG & SUM OVER)
WITH monthly_sales AS (
    SELECT 
        DATE_FORMAT(order_datetime, '%Y-%m') AS order_month,
        COUNT(order_id) AS delivered_orders,
        SUM(total_inr) AS monthly_revenue_inr
    FROM orders
    WHERE delivery_status IN ('Delivered', 'Delivered Late')
    GROUP BY DATE_FORMAT(order_datetime, '%Y-%m')
)
SELECT 
    order_month,
    delivered_orders,
    monthly_revenue_inr,
    SUM(monthly_revenue_inr) OVER (ORDER BY order_month) AS cumulative_revenue_inr,
    LAG(monthly_revenue_inr) OVER (ORDER BY order_month) AS prev_month_revenue_inr,
    ROUND(
        ((monthly_revenue_inr - LAG(monthly_revenue_inr) OVER (ORDER BY order_month)) / 
         LAG(monthly_revenue_inr) OVER (ORDER BY order_month)) * 100, 2
    ) AS mom_growth_pct
FROM monthly_sales
ORDER BY order_month;


-- Q3. Top 2 Revenue-Generating Brands Per City (Window Function: DENSE_RANK)
WITH city_brand_sales AS (
    SELECT 
        city,
        restaurant_brand,
        COUNT(order_id) AS total_orders,
        SUM(total_inr) AS brand_revenue_inr,
        DENSE_RANK() OVER (PARTITION BY city ORDER BY SUM(total_inr) DESC) AS brand_rank
    FROM orders
    WHERE delivery_status IN ('Delivered', 'Delivered Late')
      AND city <> 'Unknown'
    GROUP BY city, restaurant_brand
)
SELECT 
    city,
    brand_rank,
    restaurant_brand,
    total_orders,
    brand_revenue_inr
FROM city_brand_sales
WHERE brand_rank <= 2
ORDER BY city, brand_rank;


-- Q4. Coupon Effectiveness: Do Coupons Increase Basket Size or Only Erode Margin?
SELECT 
    CASE WHEN coupon_code IS NOT NULL THEN 'Coupon Applied' ELSE 'No Coupon' END AS promo_segment,
    COUNT(order_id) AS total_orders,
    ROUND(AVG(item_count), 2) AS avg_items_per_order,
    ROUND(AVG(subtotal_inr), 2) AS avg_subtotal_inr,
    ROUND(AVG(discount_inr), 2) AS avg_discount_inr,
    ROUND(AVG(total_inr), 2) AS avg_net_bill_inr
FROM orders
WHERE delivery_status IN ('Delivered', 'Delivered Late')
GROUP BY promo_segment;


-- ============================================================================
-- DOMAIN 2: BANKING & PAYMENT GATEWAY ANALYTICS
-- ============================================================================

-- Q5. Issuing Bank Performance: Payment Failure Rate & Lost Sales Revenue
SELECT 
    b.issuing_bank,
    COUNT(o.order_id) AS total_attempts,
    SUM(CASE WHEN o.payment_status = 'Success' THEN 1 ELSE 0 END) AS successful_txns,
    SUM(CASE WHEN o.payment_status = 'Failed' THEN 1 ELSE 0 END) AS failed_txns,
    ROUND((SUM(CASE WHEN o.payment_status = 'Failed' THEN 1 ELSE 0 END) / COUNT(o.order_id)) * 100, 2) AS failure_rate_pct,
    SUM(CASE WHEN o.payment_status = 'Failed' THEN o.total_inr ELSE 0 END) AS lost_sales_due_to_bank_failure_inr
FROM orders o
JOIN bank_settlements b ON o.order_id = b.order_id
WHERE b.issuing_bank NOT IN ('Cash_Logistics', 'EatSure_Internal')
GROUP BY b.issuing_bank
ORDER BY failure_rate_pct DESC;


-- Q6. Payment Mode Mix & Ticket Size Segmentation (CASE WHEN + GROUP BY)
SELECT 
    CASE 
        WHEN total_inr < 250 THEN '1. Low Ticket (< ₹250)'
        WHEN total_inr BETWEEN 250 AND 500 THEN '2. Mid Ticket (₹250 - ₹500)'
        ELSE '3. High Ticket (> ₹500)'
    END AS ticket_bucket,
    payment_method,
    COUNT(order_id) AS order_count,
    ROUND(AVG(total_inr), 2) AS avg_order_value_inr
FROM orders
WHERE payment_status = 'Success'
GROUP BY ticket_bucket, payment_method
ORDER BY ticket_bucket, order_count DESC;


-- Q7. Bank Chargeback & Dispute Risk Audit
SELECT 
    b.issuing_bank,
    b.payment_method,
    COUNT(b.settlement_id) AS total_txns,
    SUM(CASE WHEN b.settlement_status = 'Chargeback' THEN 1 ELSE 0 END) AS chargeback_count,
    SUM(CASE WHEN b.settlement_status = 'Chargeback' THEN b.gross_collected_inr ELSE 0 END) AS disputed_amount_inr,
    ROUND((SUM(CASE WHEN b.settlement_status = 'Chargeback' THEN 1 ELSE 0 END) / COUNT(b.settlement_id)) * 100, 2) AS chargeback_rate_pct
FROM bank_settlements b
GROUP BY b.issuing_bank, b.payment_method
HAVING chargeback_count > 0
ORDER BY disputed_amount_inr DESC;


-- ============================================================================
-- DOMAIN 3: FINANCE, RECONCILIATION & LEAKAGE AUDIT
-- ============================================================================

-- Q8. Payment Gateway MDR Fee & GST Expense Breakdown by Payment Method
SELECT 
    payment_method,
    COUNT(settlement_id) AS processed_txns,
    SUM(gross_collected_inr) AS gross_volume_inr,
    SUM(gateway_fee_inr) AS base_mdr_fee_inr,
    SUM(gst_on_fee_inr) AS gst_on_mdr_inr,
    SUM(gateway_fee_inr + gst_on_fee_inr) AS total_gateway_cost_inr,
    ROUND((SUM(gateway_fee_inr + gst_on_fee_inr) / NULLIF(SUM(gross_collected_inr), 0)) * 100, 2) AS effective_cost_pct
FROM bank_settlements
WHERE settlement_status <> 'Not Applicable'
GROUP BY payment_method
ORDER BY total_gateway_cost_inr DESC;


-- Q9. Revenue Leakage Audit: Delivered Orders Stuck in 'On-Hold' or 'Chargeback'
SELECT 
    b.settlement_status,
    b.issuing_bank,
    COUNT(o.order_id) AS stuck_orders,
    SUM(o.total_inr) AS locked_working_capital_inr,
    MIN(DATE(o.order_datetime)) AS oldest_stuck_order_date
FROM orders o
JOIN bank_settlements b ON o.order_id = b.order_id
WHERE o.delivery_status IN ('Delivered', 'Delivered Late')
  AND b.settlement_status IN ('On-Hold', 'Chargeback')
GROUP BY b.settlement_status, b.issuing_bank
ORDER BY locked_working_capital_inr DESC;


-- Q10. T+N Settlement Delay & Cash Flow Lag Analysis (DATEDIFF)
SELECT 
    payment_method,
    COUNT(settlement_id) AS settled_orders,
    ROUND(AVG(DATEDIFF(actual_settlement_date, expected_settlement_date)), 2) AS avg_delay_beyond_sla_days,
    SUM(CASE WHEN actual_settlement_date > expected_settlement_date THEN 1 ELSE 0 END) AS delayed_settlements_count,
    SUM(CASE WHEN actual_settlement_date > expected_settlement_date THEN net_settled_inr ELSE 0 END) AS delayed_cashflow_inr
FROM bank_settlements
WHERE settlement_status = 'Settled'
GROUP BY payment_method
ORDER BY delayed_cashflow_inr DESC;


-- Q11. Cross-Table Financial Complaint & Refund Exposure Analysis (LEFT JOIN)
SELECT 
    c.category AS complaint_category,
    c.sub_category,
    COUNT(c.complaint_id) AS total_complaints,
    SUM(CASE WHEN c.resolution_status IN ('Open', 'In Progress', 'Escalated') THEN 1 ELSE 0 END) AS unresolved_tickets,
    SUM(COALESCE(o.total_inr, c.order_value_inr, 0)) AS financial_exposure_inr
FROM complaints c
LEFT JOIN orders o ON c.order_id = o.order_id
WHERE c.category IN ('Payment', 'Refund')
GROUP BY c.category, c.sub_category
ORDER BY financial_exposure_inr DESC;


-- Q12. Complete Order-to-Bank Waterfall Summary (Executive Financial P&L)
SELECT 
    COUNT(o.order_id) AS total_orders,
    SUM(o.subtotal_inr + o.delivery_fee_inr + o.taxes_inr) AS gross_billed_value_inr,
    SUM(o.discount_inr) AS less_discounts_inr,
    SUM(CASE WHEN o.payment_status = 'Failed' THEN o.total_inr ELSE 0 END) AS less_failed_payments_inr,
    SUM(o.refund_amount_inr) AS less_customer_refunds_inr,
    SUM(b.gateway_fee_inr + b.gst_on_fee_inr) AS less_gateway_fees_and_gst_inr,
    SUM(CASE WHEN b.settlement_status IN ('On-Hold', 'Chargeback') THEN b.net_settled_inr ELSE 0 END) AS less_held_disputed_funds_inr,
    SUM(CASE WHEN b.settlement_status = 'Settled' THEN b.net_settled_inr ELSE 0 END) AS final_bank_realized_cash_inr
FROM orders o
JOIN bank_settlements b ON o.order_id = b.order_id;