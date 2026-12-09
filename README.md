# CraveLedger: Food Delivery Sales, Banking & Financial Reconciliation Analytics (Pure SQL)

## Project Overview
An end-to-end **SQL-only data analytics project** analyzing **60,000+ food delivery transactions** and **22,000 customer support tickets** across **Sales, Finance, and Banking/Payments** domains. Unlike standard sales-only analyses, this project audits payment gateway MDR costs, bank-level transaction failure rates, T+N settlement delays, and working capital locked in on-hold and chargeback disputes.

## Repository Structure
* **`01_schema_and_cleaning.sql`** — DDL schema design, data standardization (`STR_TO_DATE`, `COALESCE`), and deduplication of 360 duplicate records using `ROW_NUMBER()`.
* **`02_banking_enrichment.sql`** — Payment Gateway MDR rate card and bank settlement ledger modeling (`Settled`, `On-Hold`, `Chargeback`, `Reversed`).
* **`03_sales_finance_banking_kpi.sql`** — 12 business KPIs solved using multi-level CTEs, Window Functions (`DENSE_RANK`, `LAG`, `SUM() OVER`), and cross-table `LEFT JOIN` audits.
* **`04_views_and_procedures.sql`** — Automated daily reconciliation Views (`vw_daily_finance_reconciliation`, `vw_bank_risk_scorecard`) and a parameterized Stored Procedure (`sp_get_bank_audit_report`).

## Key Business Findings
* **Order-to-Bank Executive P&L Waterfall:** Out of **₹2,18,14,988** in gross billed value across 60,000 clean orders, **₹1,83,76,107.42** settled cleanly in bank accounts after accounting for ₹16.93L in discounts, ₹2.47L in failed payments, ₹5.17L in customer refunds, ₹3.50L in gateway MDR fees + GST, and ₹6.41L locked in bank holds/chargebacks.
* **Coupon Margin Erosion:** Orders with promo codes (`26,225` orders) maintained the exact same average basket size (`1.88` items) as non-coupon orders (`1.89` items), reducing average net bill value from **₹367.10 to ₹296.82** without increasing cart size.
* **Payment Gateway & Bank Performance:** **Cash on Delivery** incurred the highest effective processing cost (**5.29%**, ₹1.59L), whereas **UPI** processed **₹95.21L** at **0% MDR**. **Axis Bank** recorded the highest payment failure rate (**1.29%**, ₹42,070 lost sales), while **Pay Later** showed the highest chargeback rate (**1.27%** on HDFC & Axis Bank).
* **Working Capital & Refund Exposure:** **₹6.52L** across 1,967 delivered orders remained stuck in `On-Hold` (1,457 orders) and `Chargeback` (510 orders), while unresolved `refund_not_received` (580 tickets) and `amount_deducted_order_failed` (374 tickets) complaints accounted for **₹17.77L** in financial exposure.

## How to Run
1. Download the EatSure Food Delivery dataset (`eatsure_order_transactions.csv` & `eatsure_complaints_feedback.csv`) from Kaggle.
2. Run scripts `01` through `04` sequentially in **MySQL 8.0+**.
3. Execute `CALL sp_get_bank_audit_report('HDFC Bank');` to generate an instant bank-level reconciliation audit.
