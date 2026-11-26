-- ============================================================================
-- File:     03_exploratory_analysis.sql
-- Purpose:  Profile fraud patterns across 10 business dimensions
-- Engine:   MySQL 8.0
-- Author:   Atharva Tambolkar
-- ============================================================================
-- Business Context:
-- Before building detection rules, we must understand WHERE, WHEN, and HOW
-- fraud occurs. These 10 queries build the analytical foundation.
-- ============================================================================

USE banking_fraud;

-- ============================================================================
-- Q1: Overall Fraud Rate vs Industry Benchmark
-- ============================================================================
-- Industry benchmark: Card fraud = 0.1% to 0.5% of transactions
-- Question: Where does our bank stand relative to the industry?

SELECT 
    COUNT(*) AS total_transactions,
    SUM(is_fraud) AS fraud_transactions,
    ROUND(SUM(is_fraud) * 100.0 / COUNT(*), 4) AS fraud_rate_pct,
    ROUND(SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END), 2) AS total_fraud_amount,
    ROUND(SUM(amount), 2) AS total_legitimate_amount,
    '0.10% - 0.50%' AS industry_benchmark
FROM fact_transactions;

-- ============================================================================
-- Q2: Fraud Rate by Merchant Category
-- ============================================================================
-- Question: Which merchant categories are the riskiest for fraud?

SELECT 
    m.category,
    COUNT(*) AS total_txns,
    SUM(t.is_fraud) AS fraud_txns,
    ROUND(SUM(t.is_fraud) * 100.0 / COUNT(*), 3) AS fraud_rate_pct,
    ROUND(AVG(CASE WHEN t.is_fraud = 1 THEN t.amount END), 2) AS avg_fraud_amount,
    ROUND(SUM(CASE WHEN t.is_fraud = 1 THEN t.amount ELSE 0 END), 2) AS total_fraud_amount,
    RANK() OVER (ORDER BY SUM(t.is_fraud) * 100.0 / COUNT(*) DESC) AS risk_rank
FROM fact_transactions t
JOIN dim_merchants m ON t.merchant_id = m.merchant_id
GROUP BY m.category
ORDER BY fraud_rate_pct DESC;

-- ============================================================================
-- Q3: Fraud by Hour of Day
-- ============================================================================
-- Question: What hours see the most fraud? Is there a late-night spike?

SELECT 
    HOUR(trans_datetime) AS txn_hour,
    COUNT(*) AS total_txns,
    SUM(is_fraud) AS fraud_txns,
    ROUND(SUM(is_fraud) * 100.0 / COUNT(*), 3) AS fraud_rate_pct,
    ROUND(AVG(CASE WHEN is_fraud = 1 THEN amount END), 2) AS avg_fraud_amt,
    REPEAT('█', CAST(SUM(is_fraud) * 50.0 / (SELECT MAX(cnt) FROM (SELECT SUM(is_fraud) AS cnt FROM fact_transactions GROUP BY HOUR(trans_datetime)) sub) AS UNSIGNED)) AS bar_chart
FROM fact_transactions
GROUP BY HOUR(trans_datetime)
ORDER BY txn_hour;

-- ============================================================================
-- Q4: Fraud by Day of Week
-- ============================================================================
-- Question: Are certain days riskier than others?

SELECT 
    d.day_name,
    d.day_of_week,
    COUNT(*) AS total_txns,
    SUM(t.is_fraud) AS fraud_txns,
    ROUND(SUM(t.is_fraud) * 100.0 / COUNT(*), 3) AS fraud_rate_pct,
    ROUND(SUM(CASE WHEN t.is_fraud = 1 THEN t.amount ELSE 0 END), 2) AS fraud_amount
FROM fact_transactions t
JOIN dim_date d ON t.date_key = d.date_key
GROUP BY d.day_name, d.day_of_week
ORDER BY d.day_of_week;

-- ============================================================================
-- Q5: Average Transaction Amount — Fraud vs Legitimate (+ by Category)
-- ============================================================================
-- Question: How much larger are fraudulent transactions on average?

-- Overall comparison
SELECT 
    CASE WHEN is_fraud = 1 THEN 'Fraudulent' ELSE 'Legitimate' END AS txn_type,
    COUNT(*) AS count,
    ROUND(AVG(amount), 2) AS avg_amount,
    ROUND(MEDIAN(amount) OVER(), 2) AS approx_median,
    ROUND(MIN(amount), 2) AS min_amount,
    ROUND(MAX(amount), 2) AS max_amount
FROM fact_transactions
GROUP BY is_fraud;

-- By category
SELECT 
    m.category,
    ROUND(AVG(CASE WHEN t.is_fraud = 0 THEN t.amount END), 2) AS avg_legit_amt,
    ROUND(AVG(CASE WHEN t.is_fraud = 1 THEN t.amount END), 2) AS avg_fraud_amt,
    ROUND(
        AVG(CASE WHEN t.is_fraud = 1 THEN t.amount END) / 
        NULLIF(AVG(CASE WHEN t.is_fraud = 0 THEN t.amount END), 0), 
    1) AS fraud_multiplier
FROM fact_transactions t
JOIN dim_merchants m ON t.merchant_id = m.merchant_id
GROUP BY m.category
ORDER BY fraud_multiplier DESC;

-- ============================================================================
-- Q6: Top 10 States by Fraud Volume and Fraud Rate
-- ============================================================================
-- Question: Which states have the worst fraud problem?

SELECT 
    c.state,
    COUNT(*) AS total_txns,
    SUM(t.is_fraud) AS fraud_txns,
    ROUND(SUM(t.is_fraud) * 100.0 / COUNT(*), 3) AS fraud_rate_pct,
    ROUND(SUM(CASE WHEN t.is_fraud = 1 THEN t.amount ELSE 0 END), 2) AS total_fraud_amount,
    DENSE_RANK() OVER (ORDER BY SUM(t.is_fraud) DESC) AS volume_rank,
    DENSE_RANK() OVER (ORDER BY SUM(t.is_fraud) * 100.0 / COUNT(*) DESC) AS rate_rank
FROM fact_transactions t
JOIN dim_customers c ON t.cc_num = c.cc_num
GROUP BY c.state
ORDER BY fraud_txns DESC
LIMIT 10;

-- ============================================================================
-- Q7: Fraud Rate by Customer Age Group
-- ============================================================================
-- Question: Are certain age groups more vulnerable to fraud?

SELECT 
    CASE 
        WHEN TIMESTAMPDIFF(YEAR, c.dob, t.trans_datetime) BETWEEN 18 AND 25 THEN '18-25'
        WHEN TIMESTAMPDIFF(YEAR, c.dob, t.trans_datetime) BETWEEN 26 AND 35 THEN '26-35'
        WHEN TIMESTAMPDIFF(YEAR, c.dob, t.trans_datetime) BETWEEN 36 AND 45 THEN '36-45'
        WHEN TIMESTAMPDIFF(YEAR, c.dob, t.trans_datetime) BETWEEN 46 AND 55 THEN '46-55'
        WHEN TIMESTAMPDIFF(YEAR, c.dob, t.trans_datetime) BETWEEN 56 AND 65 THEN '56-65'
        ELSE '65+'
    END AS age_group,
    COUNT(*) AS total_txns,
    SUM(t.is_fraud) AS fraud_txns,
    ROUND(SUM(t.is_fraud) * 100.0 / COUNT(*), 3) AS fraud_rate_pct,
    ROUND(AVG(CASE WHEN t.is_fraud = 1 THEN t.amount END), 2) AS avg_fraud_amount
FROM fact_transactions t
JOIN dim_customers c ON t.cc_num = c.cc_num
GROUP BY age_group
ORDER BY fraud_rate_pct DESC;

-- ============================================================================
-- Q8: Fraud Rate by Gender
-- ============================================================================
-- Question: Is there a gender disparity in fraud targeting?

SELECT 
    c.gender,
    COUNT(DISTINCT c.cc_num) AS unique_customers,
    COUNT(*) AS total_txns,
    SUM(t.is_fraud) AS fraud_txns,
    ROUND(SUM(t.is_fraud) * 100.0 / COUNT(*), 3) AS fraud_rate_pct,
    ROUND(SUM(CASE WHEN t.is_fraud = 1 THEN t.amount ELSE 0 END), 2) AS total_fraud_amount
FROM fact_transactions t
JOIN dim_customers c ON t.cc_num = c.cc_num
GROUP BY c.gender;

-- ============================================================================
-- Q9: Top 20 Merchants by Fraud Count
-- ============================================================================
-- Question: Are specific merchants disproportionately targeted?

SELECT 
    m.merchant_name,
    m.category,
    COUNT(*) AS total_txns,
    SUM(t.is_fraud) AS fraud_txns,
    ROUND(SUM(t.is_fraud) * 100.0 / COUNT(*), 2) AS fraud_rate_pct,
    ROUND(SUM(CASE WHEN t.is_fraud = 1 THEN t.amount ELSE 0 END), 2) AS total_fraud_amount
FROM fact_transactions t
JOIN dim_merchants m ON t.merchant_id = m.merchant_id
GROUP BY m.merchant_name, m.category
HAVING SUM(t.is_fraud) > 0
ORDER BY fraud_txns DESC
LIMIT 20;

-- ============================================================================
-- Q10: Monthly Fraud Trend Over Time
-- ============================================================================
-- Question: Is fraud increasing, decreasing, or seasonal?

SELECT 
    DATE_FORMAT(trans_datetime, '%Y-%m') AS month,
    COUNT(*) AS total_txns,
    SUM(is_fraud) AS fraud_txns,
    ROUND(SUM(is_fraud) * 100.0 / COUNT(*), 3) AS fraud_rate_pct,
    ROUND(SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END), 2) AS fraud_amount,
    SUM(is_fraud) - LAG(SUM(is_fraud)) OVER (ORDER BY DATE_FORMAT(trans_datetime, '%Y-%m')) AS mom_change
FROM fact_transactions
GROUP BY DATE_FORMAT(trans_datetime, '%Y-%m')
ORDER BY month;
