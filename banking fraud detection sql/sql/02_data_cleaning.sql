-- ============================================================================
-- File:     02_data_cleaning.sql
-- Purpose:  Comprehensive data quality audit and validation
-- Engine:   MySQL 8.0
-- Author:   Atharva Tambolkar
-- ============================================================================
-- Business Context:
-- Before running any analysis, we must validate data integrity. Poor data
-- quality leads to false conclusions. This script produces a full "Data
-- Quality Report Card" that documents every check performed.
-- ============================================================================

USE banking_fraud;

-- ============================================================================
-- CHECK 1: NULL Audit — Count NULLs across all critical columns
-- ============================================================================
-- Business Question: Is our data complete? Any missing fields?

SELECT 'NULL Audit' AS check_name;

SELECT 
    SUM(CASE WHEN trans_num IS NULL THEN 1 ELSE 0 END)          AS null_trans_num,
    SUM(CASE WHEN trans_datetime IS NULL THEN 1 ELSE 0 END)     AS null_datetime,
    SUM(CASE WHEN cc_num IS NULL THEN 1 ELSE 0 END)             AS null_cc_num,
    SUM(CASE WHEN merchant_id IS NULL THEN 1 ELSE 0 END)        AS null_merchant,
    SUM(CASE WHEN amount IS NULL THEN 1 ELSE 0 END)             AS null_amount,
    SUM(CASE WHEN is_fraud IS NULL THEN 1 ELSE 0 END)           AS null_is_fraud,
    SUM(CASE WHEN unix_time IS NULL THEN 1 ELSE 0 END)          AS null_unix_time,
    SUM(CASE WHEN date_key IS NULL THEN 1 ELSE 0 END)           AS null_date_key
FROM fact_transactions;

-- ============================================================================
-- CHECK 2: Duplicate Primary Key Check
-- ============================================================================
-- Business Question: Do we have any duplicate transaction IDs?

SELECT 'Duplicate PK Check' AS check_name;

SELECT 
    trans_num, 
    COUNT(*) AS duplicate_count
FROM fact_transactions
GROUP BY trans_num
HAVING COUNT(*) > 1
LIMIT 20;

-- ============================================================================
-- CHECK 3: Orphaned Foreign Keys
-- ============================================================================
-- Business Question: Any transactions referencing non-existent customers/merchants?

SELECT 'Orphaned FK — Customers' AS check_name;

SELECT COUNT(*) AS orphaned_customer_refs
FROM fact_transactions t
LEFT JOIN dim_customers c ON t.cc_num = c.cc_num
WHERE c.cc_num IS NULL;

SELECT 'Orphaned FK — Merchants' AS check_name;

SELECT COUNT(*) AS orphaned_merchant_refs
FROM fact_transactions t
LEFT JOIN dim_merchants m ON t.merchant_id = m.merchant_id
WHERE m.merchant_id IS NULL;

SELECT 'Orphaned FK — Dates' AS check_name;

SELECT COUNT(*) AS orphaned_date_refs
FROM fact_transactions t
LEFT JOIN dim_date d ON t.date_key = d.date_key
WHERE d.date_key IS NULL;

-- ============================================================================
-- CHECK 4: Data Type & Range Validation
-- ============================================================================
-- Business Question: Are amounts positive? Are dates within expected range?

SELECT 'Amount Validation' AS check_name;

SELECT 
    COUNT(*) AS total_transactions,
    SUM(CASE WHEN amount <= 0 THEN 1 ELSE 0 END)   AS zero_or_negative_amount,
    SUM(CASE WHEN amount > 25000 THEN 1 ELSE 0 END) AS unusually_high_amount,
    MIN(amount) AS min_amount,
    MAX(amount) AS max_amount,
    ROUND(AVG(amount), 2) AS avg_amount,
    ROUND(STDDEV(amount), 2) AS stddev_amount
FROM fact_transactions;

SELECT 'Date Range Validation' AS check_name;

SELECT 
    MIN(trans_datetime) AS earliest_transaction,
    MAX(trans_datetime) AS latest_transaction,
    DATEDIFF(MAX(trans_datetime), MIN(trans_datetime)) AS days_span
FROM fact_transactions;

-- ============================================================================
-- CHECK 5: Fraud Distribution Summary
-- ============================================================================
-- Business Question: What is our fraud rate? How does it compare to industry?
-- Industry benchmark: 0.1% - 0.5% of transactions are fraudulent

SELECT 'Fraud Distribution' AS check_name;

SELECT 
    is_fraud,
    CASE WHEN is_fraud = 1 THEN 'Fraudulent' ELSE 'Legitimate' END AS label,
    COUNT(*) AS transaction_count,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM fact_transactions), 4) AS percentage,
    ROUND(SUM(amount), 2) AS total_amount,
    ROUND(AVG(amount), 2) AS avg_amount
FROM fact_transactions
GROUP BY is_fraud;

-- ============================================================================
-- CHECK 6: Gender Distribution
-- ============================================================================

SELECT 'Gender Distribution' AS check_name;

SELECT 
    c.gender,
    COUNT(DISTINCT c.cc_num) AS customer_count,
    COUNT(t.trans_num) AS transaction_count,
    SUM(t.is_fraud) AS fraud_count
FROM dim_customers c
JOIN fact_transactions t ON c.cc_num = t.cc_num
GROUP BY c.gender;

-- ============================================================================
-- CHECK 7: Merchant Category Completeness
-- ============================================================================
-- Verify all 14 expected categories are present

SELECT 'Category Completeness' AS check_name;

SELECT 
    category,
    COUNT(*) AS merchant_count,
    (SELECT COUNT(*) FROM fact_transactions t WHERE t.merchant_id = m.merchant_id) AS approx_txn_count
FROM dim_merchants m
GROUP BY category
ORDER BY merchant_count DESC;

-- ============================================================================
-- CHECK 8: State Validation
-- ============================================================================
-- Verify all state codes are valid 2-letter US state abbreviations

SELECT 'State Validation' AS check_name;

SELECT 
    c.state,
    COUNT(*) AS customer_count
FROM dim_customers c
WHERE LENGTH(c.state) != 2 
   OR c.state REGEXP '[^A-Z]'
GROUP BY c.state;

-- ============================================================================
-- CHECK 9: Transaction Amount Statistics by Fraud Status
-- ============================================================================

SELECT 'Amount Statistics' AS check_name;

SELECT 
    CASE WHEN is_fraud = 1 THEN 'Fraud' ELSE 'Legitimate' END AS txn_type,
    COUNT(*) AS count,
    ROUND(MIN(amount), 2) AS min_amt,
    ROUND(MAX(amount), 2) AS max_amt,
    ROUND(AVG(amount), 2) AS avg_amt,
    ROUND(STDDEV(amount), 2) AS stddev_amt,
    ROUND(SUM(amount), 2) AS total_amt
FROM fact_transactions
GROUP BY is_fraud;

-- ============================================================================
-- FINAL: Data Quality Report Card
-- ============================================================================
-- A single summary view of all checks

SELECT '============================================' AS report;
SELECT '    DATA QUALITY REPORT CARD' AS report;
SELECT '============================================' AS report;

SELECT 'Total Records' AS metric, COUNT(*) AS value FROM fact_transactions
UNION ALL
SELECT 'Unique Customers', COUNT(DISTINCT cc_num) FROM fact_transactions
UNION ALL
SELECT 'Unique Merchants', COUNT(DISTINCT merchant_id) FROM fact_transactions
UNION ALL
SELECT 'Fraud Transactions', SUM(is_fraud) FROM fact_transactions
UNION ALL
SELECT 'Fraud Rate %', ROUND(SUM(is_fraud) * 100.0 / COUNT(*), 4) FROM fact_transactions
UNION ALL
SELECT 'NULL Primary Keys', SUM(CASE WHEN trans_num IS NULL THEN 1 ELSE 0 END) FROM fact_transactions
UNION ALL
SELECT 'Negative Amounts', SUM(CASE WHEN amount <= 0 THEN 1 ELSE 0 END) FROM fact_transactions
UNION ALL
SELECT 'Date Range (days)', DATEDIFF(MAX(trans_datetime), MIN(trans_datetime)) FROM fact_transactions
UNION ALL
SELECT 'Merchant Categories', COUNT(DISTINCT category) FROM dim_merchants
UNION ALL
SELECT 'US States Represented', COUNT(DISTINCT state) FROM dim_customers;
