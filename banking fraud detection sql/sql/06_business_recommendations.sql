-- ============================================================================
-- File:     06_business_recommendations.sql
-- Purpose:  Translate fraud analysis into actionable business strategy & KPIs
-- Engine:   MySQL 8.0
-- Author:   Atharva Tambolkar
-- ============================================================================
-- Business Context:
-- Analysis is only valuable if it drives decisions. This script quantifies
-- the business impact and produces specific, implementable recommendations.
-- ============================================================================

USE banking_fraud;

-- ============================================================================
-- 1. DOLLAR VALUE OF FRAUD PREVENTED AT EACH SCORE THRESHOLD
-- ============================================================================
-- Question: How much money do we save at each detection threshold?

SELECT 
    threshold,
    flagged_txns,
    fraud_caught,
    fraud_missed,
    ROUND(fraud_amount_caught, 2) AS fraud_amount_saved,
    ROUND(fraud_amount_missed, 2) AS fraud_amount_missed,
    ROUND(fraud_amount_caught * 100.0 / 
        NULLIF(fraud_amount_caught + fraud_amount_missed, 0), 1) AS pct_fraud_dollars_saved,
    ROUND(precision_pct, 2) AS precision_pct
FROM (
    SELECT 
        'Score >= 2' AS threshold,
        SUM(CASE WHEN suspicion_score >= 2 THEN 1 ELSE 0 END) AS flagged_txns,
        SUM(CASE WHEN suspicion_score >= 2 AND is_fraud = 1 THEN 1 ELSE 0 END) AS fraud_caught,
        SUM(CASE WHEN suspicion_score < 2  AND is_fraud = 1 THEN 1 ELSE 0 END) AS fraud_missed,
        SUM(CASE WHEN suspicion_score >= 2 AND is_fraud = 1 THEN amount ELSE 0 END) AS fraud_amount_caught,
        SUM(CASE WHEN suspicion_score < 2  AND is_fraud = 1 THEN amount ELSE 0 END) AS fraud_amount_missed,
        SUM(CASE WHEN suspicion_score >= 2 AND is_fraud = 1 THEN 1 ELSE 0 END) * 100.0 /
        NULLIF(SUM(CASE WHEN suspicion_score >= 2 THEN 1 ELSE 0 END), 0) AS precision_pct
    FROM vw_fraud_scores
) t

UNION ALL

SELECT threshold, flagged_txns, fraud_caught, fraud_missed,
    ROUND(fraud_amount_caught, 2), ROUND(fraud_amount_missed, 2),
    ROUND(fraud_amount_caught * 100.0 / NULLIF(fraud_amount_caught + fraud_amount_missed, 0), 1),
    ROUND(precision_pct, 2)
FROM (
    SELECT 
        'Score >= 5' AS threshold,
        SUM(CASE WHEN suspicion_score >= 5 THEN 1 ELSE 0 END) AS flagged_txns,
        SUM(CASE WHEN suspicion_score >= 5 AND is_fraud = 1 THEN 1 ELSE 0 END) AS fraud_caught,
        SUM(CASE WHEN suspicion_score < 5  AND is_fraud = 1 THEN 1 ELSE 0 END) AS fraud_missed,
        SUM(CASE WHEN suspicion_score >= 5 AND is_fraud = 1 THEN amount ELSE 0 END) AS fraud_amount_caught,
        SUM(CASE WHEN suspicion_score < 5  AND is_fraud = 1 THEN amount ELSE 0 END) AS fraud_amount_missed,
        SUM(CASE WHEN suspicion_score >= 5 AND is_fraud = 1 THEN 1 ELSE 0 END) * 100.0 /
        NULLIF(SUM(CASE WHEN suspicion_score >= 5 THEN 1 ELSE 0 END), 0) AS precision_pct
    FROM vw_fraud_scores
) t

UNION ALL

SELECT threshold, flagged_txns, fraud_caught, fraud_missed,
    ROUND(fraud_amount_caught, 2), ROUND(fraud_amount_missed, 2),
    ROUND(fraud_amount_caught * 100.0 / NULLIF(fraud_amount_caught + fraud_amount_missed, 0), 1),
    ROUND(precision_pct, 2)
FROM (
    SELECT 
        'Score >= 8' AS threshold,
        SUM(CASE WHEN suspicion_score >= 8 THEN 1 ELSE 0 END) AS flagged_txns,
        SUM(CASE WHEN suspicion_score >= 8 AND is_fraud = 1 THEN 1 ELSE 0 END) AS fraud_caught,
        SUM(CASE WHEN suspicion_score < 8  AND is_fraud = 1 THEN 1 ELSE 0 END) AS fraud_missed,
        SUM(CASE WHEN suspicion_score >= 8 AND is_fraud = 1 THEN amount ELSE 0 END) AS fraud_amount_caught,
        SUM(CASE WHEN suspicion_score < 8  AND is_fraud = 1 THEN amount ELSE 0 END) AS fraud_amount_missed,
        SUM(CASE WHEN suspicion_score >= 8 AND is_fraud = 1 THEN 1 ELSE 0 END) * 100.0 /
        NULLIF(SUM(CASE WHEN suspicion_score >= 8 THEN 1 ELSE 0 END), 0) AS precision_pct
    FROM vw_fraud_scores
) t;

-- ============================================================================
-- 2. TOP 5 HIGHEST-RISK MERCHANT CATEGORIES
-- ============================================================================
-- Recommendation: Prioritize enhanced monitoring for these categories

SELECT 
    m.category,
    COUNT(*) AS total_txns,
    SUM(t.is_fraud) AS fraud_count,
    ROUND(SUM(t.is_fraud) * 100.0 / COUNT(*), 3) AS fraud_rate_pct,
    ROUND(SUM(CASE WHEN t.is_fraud = 1 THEN t.amount ELSE 0 END), 2) AS fraud_amount,
    CASE 
        WHEN SUM(t.is_fraud) * 100.0 / COUNT(*) > 1.0 THEN 'MANDATORY 2FA + real-time alerts'
        WHEN SUM(t.is_fraud) * 100.0 / COUNT(*) > 0.5 THEN 'Enhanced velocity monitoring'
        ELSE 'Standard monitoring'
    END AS recommended_action
FROM fact_transactions t
JOIN dim_merchants m ON t.merchant_id = m.merchant_id
GROUP BY m.category
ORDER BY fraud_rate_pct DESC
LIMIT 5;

-- ============================================================================
-- 3. TOP 5 HIGHEST-RISK TIME WINDOWS
-- ============================================================================
-- Recommendation: Deploy additional fraud analysts during these windows

SELECT 
    CONCAT(DAYNAME(trans_datetime), ' ', 
           LPAD(HOUR(trans_datetime), 2, '0'), ':00-', 
           LPAD(HOUR(trans_datetime) + 1, 2, '0'), ':00') AS time_window,
    COUNT(*) AS total_txns,
    SUM(is_fraud) AS fraud_count,
    ROUND(SUM(is_fraud) * 100.0 / COUNT(*), 3) AS fraud_rate_pct,
    ROUND(SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END), 2) AS fraud_amount
FROM fact_transactions
JOIN dim_date d ON fact_transactions.date_key = d.date_key
GROUP BY DAYNAME(trans_datetime), HOUR(trans_datetime), d.day_of_week
ORDER BY fraud_rate_pct DESC
LIMIT 5;

-- ============================================================================
-- 4. CUSTOMER RISK PROFILES
-- ============================================================================
-- Question: Which demographic combinations are most vulnerable?

SELECT 
    CASE 
        WHEN TIMESTAMPDIFF(YEAR, c.dob, CURDATE()) BETWEEN 18 AND 35 THEN 'Young (18-35)'
        WHEN TIMESTAMPDIFF(YEAR, c.dob, CURDATE()) BETWEEN 36 AND 55 THEN 'Middle (36-55)'
        ELSE 'Senior (56+)'
    END AS age_group,
    c.gender,
    COUNT(*) AS total_txns,
    SUM(t.is_fraud) AS fraud_count,
    ROUND(SUM(t.is_fraud) * 100.0 / COUNT(*), 3) AS fraud_rate_pct,
    ROUND(AVG(CASE WHEN t.is_fraud = 1 THEN t.amount END), 2) AS avg_fraud_amount
FROM fact_transactions t
JOIN dim_customers c ON t.cc_num = c.cc_num
GROUP BY age_group, c.gender
ORDER BY fraud_rate_pct DESC;

-- ============================================================================
-- 5. ESTIMATED ANNUAL SAVINGS FROM SCORING ENGINE
-- ============================================================================

SELECT 
    ROUND(SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END), 2) AS total_fraud_loss,
    ROUND(SUM(CASE WHEN suspicion_score >= 5 AND is_fraud = 1 THEN amount ELSE 0 END), 2) AS fraud_caught_at_threshold_5,
    ROUND(SUM(CASE WHEN suspicion_score >= 5 AND is_fraud = 1 THEN amount ELSE 0 END) * 100.0 /
        NULLIF(SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END), 0), 1) AS pct_fraud_prevented,
    ROUND(SUM(CASE WHEN suspicion_score >= 5 AND is_fraud = 0 THEN 1 ELSE 0 END) * 100.0 /
        NULLIF(SUM(CASE WHEN suspicion_score >= 5 THEN 1 ELSE 0 END), 0), 1) AS false_positive_rate,
    CONCAT('$', FORMAT(
        SUM(CASE WHEN suspicion_score >= 5 AND is_fraud = 1 THEN amount ELSE 0 END) * 
        (365.0 / DATEDIFF(MAX(trans_datetime), MIN(trans_datetime))), 2
    )) AS projected_annual_savings
FROM vw_fraud_scores;

-- ============================================================================
-- 6. EXECUTIVE KPI DASHBOARD — Single Query
-- ============================================================================
-- One query that returns every metric a fraud operations manager needs

SELECT 'Total Transactions Analyzed' AS kpi, FORMAT(COUNT(*), 0) AS value FROM fact_transactions
UNION ALL
SELECT 'Total Fraud Detected', FORMAT(SUM(is_fraud), 0) FROM fact_transactions
UNION ALL
SELECT 'Overall Fraud Rate', CONCAT(ROUND(SUM(is_fraud) * 100.0 / COUNT(*), 3), '%') FROM fact_transactions
UNION ALL
SELECT 'Total Fraud Loss ($)', CONCAT('$', FORMAT(SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END), 2)) FROM fact_transactions
UNION ALL
SELECT 'Avg Fraud Transaction ($)', CONCAT('$', FORMAT(AVG(CASE WHEN is_fraud = 1 THEN amount END), 2)) FROM fact_transactions
UNION ALL
SELECT 'Avg Legitimate Transaction ($)', CONCAT('$', FORMAT(AVG(CASE WHEN is_fraud = 0 THEN amount END), 2)) FROM fact_transactions
UNION ALL
SELECT 'Highest Risk Category', 
    (SELECT m.category FROM fact_transactions t JOIN dim_merchants m ON t.merchant_id = m.merchant_id 
     GROUP BY m.category ORDER BY SUM(t.is_fraud)*100.0/COUNT(*) DESC LIMIT 1)
UNION ALL
SELECT 'Peak Fraud Hour', CONCAT(
    (SELECT LPAD(HOUR(trans_datetime), 2, '0') FROM fact_transactions 
     GROUP BY HOUR(trans_datetime) ORDER BY SUM(is_fraud) DESC LIMIT 1), ':00')
UNION ALL
SELECT 'Scoring Engine Precision (≥5)', CONCAT(
    ROUND((SELECT SUM(CASE WHEN suspicion_score >= 5 AND is_fraud = 1 THEN 1 ELSE 0 END) * 100.0 /
     NULLIF(SUM(CASE WHEN suspicion_score >= 5 THEN 1 ELSE 0 END), 0) FROM vw_fraud_scores), 1), '%')
UNION ALL
SELECT 'Unique Customers Affected', FORMAT(
    (SELECT COUNT(DISTINCT cc_num) FROM fact_transactions WHERE is_fraud = 1), 0);
