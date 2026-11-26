-- ============================================================================
-- File:     04_fraud_pattern_detection.sql
-- Purpose:  5 sophisticated fraud detection rules using advanced SQL
-- Engine:   MySQL 8.0
-- Author:   Atharva Tambolkar
-- ============================================================================
-- Business Context:
-- These 5 rules form the analytical backbone of our fraud scoring engine.
-- Each rule targets a specific behavioral anomaly that distinguishes
-- fraudulent transactions from legitimate ones.
-- ============================================================================

USE banking_fraud;

-- ============================================================================
-- RULE 1: VELOCITY CHECK — High-Frequency Transactions
-- ============================================================================
-- Logic: Flag customers with >3 transactions within a 30-minute window.
-- Rationale: Fraudsters rapidly drain accounts or test stolen cards with
-- multiple small purchases before the victim notices.
-- SQL Technique: COUNT() OVER() with RANGE window frame on unix_time
-- ============================================================================

SELECT 'RULE 1: VELOCITY CHECK' AS rule_name;

-- Create the velocity-flagged dataset
WITH velocity_flags AS (
    SELECT 
        t.trans_num,
        t.cc_num,
        t.trans_datetime,
        t.amount,
        t.is_fraud,
        t.unix_time,
        COUNT(*) OVER (
            PARTITION BY t.cc_num 
            ORDER BY t.unix_time 
            RANGE BETWEEN 1800 PRECEDING AND CURRENT ROW
        ) AS txn_count_30min
    FROM fact_transactions t
)
SELECT 
    txn_count_30min AS transactions_in_30min,
    COUNT(*) AS total_flagged,
    SUM(is_fraud) AS actual_frauds,
    ROUND(SUM(is_fraud) * 100.0 / COUNT(*), 2) AS precision_pct,
    ROUND(SUM(is_fraud) * 100.0 / (SELECT SUM(is_fraud) FROM fact_transactions), 2) AS recall_pct
FROM velocity_flags
WHERE txn_count_30min > 3
GROUP BY txn_count_30min
ORDER BY txn_count_30min;

-- Rule 1 overall detection metrics
WITH velocity_flags AS (
    SELECT 
        trans_num, cc_num, trans_datetime, amount, is_fraud,
        COUNT(*) OVER (
            PARTITION BY cc_num 
            ORDER BY unix_time 
            RANGE BETWEEN 1800 PRECEDING AND CURRENT ROW
        ) AS txn_count_30min
    FROM fact_transactions
)
SELECT 
    'VELOCITY (>3 in 30min)' AS rule_name,
    SUM(CASE WHEN txn_count_30min > 3 THEN 1 ELSE 0 END) AS total_flagged,
    SUM(CASE WHEN txn_count_30min > 3 AND is_fraud = 1 THEN 1 ELSE 0 END) AS true_positives,
    SUM(CASE WHEN txn_count_30min > 3 AND is_fraud = 0 THEN 1 ELSE 0 END) AS false_positives,
    ROUND(
        SUM(CASE WHEN txn_count_30min > 3 AND is_fraud = 1 THEN 1 ELSE 0 END) * 100.0 / 
        NULLIF(SUM(CASE WHEN txn_count_30min > 3 THEN 1 ELSE 0 END), 0), 2
    ) AS precision_pct
FROM velocity_flags;


-- ============================================================================
-- RULE 2: IMPOSSIBLE TRAVEL — Geographic Anomaly Detection
-- ============================================================================
-- Logic: If two consecutive transactions by the same customer occur
-- >500 km apart within 60 minutes, the card is likely compromised.
-- SQL Technique: LAG() + Haversine formula in pure SQL
-- ============================================================================

SELECT 'RULE 2: IMPOSSIBLE TRAVEL' AS rule_name;

WITH consecutive_txns AS (
    SELECT 
        t.trans_num,
        t.cc_num,
        t.trans_datetime,
        t.amount,
        t.is_fraud,
        t.unix_time,
        m.merch_lat AS curr_lat,
        m.merch_lon AS curr_lon,
        LAG(m.merch_lat) OVER (PARTITION BY t.cc_num ORDER BY t.trans_datetime) AS prev_lat,
        LAG(m.merch_lon) OVER (PARTITION BY t.cc_num ORDER BY t.trans_datetime) AS prev_lon,
        LAG(t.unix_time) OVER (PARTITION BY t.cc_num ORDER BY t.trans_datetime) AS prev_unix_time
    FROM fact_transactions t
    JOIN dim_merchants m ON t.merchant_id = m.merchant_id
),
distance_calc AS (
    SELECT 
        trans_num,
        cc_num,
        trans_datetime,
        amount,
        is_fraud,
        -- Time gap in minutes
        ROUND((unix_time - prev_unix_time) / 60.0, 1) AS minutes_gap,
        -- Haversine distance in km
        CASE 
            WHEN prev_lat IS NOT NULL AND prev_lon IS NOT NULL THEN
                ROUND(
                    6371 * ACOS(
                        LEAST(1.0,  -- Prevent ACOS domain errors
                            COS(RADIANS(curr_lat)) * COS(RADIANS(prev_lat)) *
                            COS(RADIANS(prev_lon) - RADIANS(curr_lon)) +
                            SIN(RADIANS(curr_lat)) * SIN(RADIANS(prev_lat))
                        )
                    ), 2
                )
            ELSE NULL 
        END AS distance_km
    FROM consecutive_txns
    WHERE prev_lat IS NOT NULL
)
-- Flag impossible travel: >500km in <60 minutes
SELECT 
    'IMPOSSIBLE TRAVEL' AS rule_name,
    COUNT(*) AS total_flagged,
    SUM(is_fraud) AS true_positives,
    SUM(CASE WHEN is_fraud = 0 THEN 1 ELSE 0 END) AS false_positives,
    ROUND(SUM(is_fraud) * 100.0 / NULLIF(COUNT(*), 0), 2) AS precision_pct,
    ROUND(AVG(distance_km), 1) AS avg_distance_km,
    ROUND(AVG(minutes_gap), 1) AS avg_minutes_gap
FROM distance_calc
WHERE distance_km > 500 AND minutes_gap <= 60;


-- ============================================================================
-- RULE 3: AMOUNT OUTLIER — Sudden Spending Spike
-- ============================================================================
-- Logic: Flag transactions >3 standard deviations above the customer's
-- rolling 30-transaction average. Indicates potential unauthorized use.
-- SQL Technique: AVG() and STDDEV() with rolling window frames
-- ============================================================================

SELECT 'RULE 3: AMOUNT OUTLIER' AS rule_name;

WITH amount_stats AS (
    SELECT 
        trans_num,
        cc_num,
        trans_datetime,
        amount,
        is_fraud,
        AVG(amount) OVER (
            PARTITION BY cc_num 
            ORDER BY unix_time 
            ROWS BETWEEN 30 PRECEDING AND 1 PRECEDING
        ) AS avg_30_txn,
        STDDEV(amount) OVER (
            PARTITION BY cc_num 
            ORDER BY unix_time 
            ROWS BETWEEN 30 PRECEDING AND 1 PRECEDING
        ) AS std_30_txn,
        ROW_NUMBER() OVER (PARTITION BY cc_num ORDER BY unix_time) AS txn_seq
    FROM fact_transactions
)
SELECT 
    'AMOUNT OUTLIER (>3σ)' AS rule_name,
    COUNT(*) AS total_flagged,
    SUM(is_fraud) AS true_positives,
    SUM(CASE WHEN is_fraud = 0 THEN 1 ELSE 0 END) AS false_positives,
    ROUND(SUM(is_fraud) * 100.0 / NULLIF(COUNT(*), 0), 2) AS precision_pct,
    ROUND(AVG(amount), 2) AS avg_flagged_amount,
    ROUND(AVG(amount / NULLIF(avg_30_txn, 0)), 1) AS avg_amount_ratio
FROM amount_stats
WHERE txn_seq > 30  -- Need enough history for baseline
  AND avg_30_txn IS NOT NULL
  AND std_30_txn > 0
  AND amount > (avg_30_txn + 3 * std_30_txn);


-- ============================================================================
-- RULE 4: LATE-NIGHT HIGH-VALUE Transactions
-- ============================================================================
-- Logic: Transactions between midnight-5am with amount > $500.
-- Most legitimate high-value purchases happen during business hours.
-- SQL Technique: HOUR() extraction + conditional filtering
-- ============================================================================

SELECT 'RULE 4: LATE-NIGHT HIGH-VALUE' AS rule_name;

-- Detection results
SELECT 
    'LATE NIGHT + HIGH VALUE' AS rule_name,
    COUNT(*) AS total_flagged,
    SUM(is_fraud) AS true_positives,
    SUM(CASE WHEN is_fraud = 0 THEN 1 ELSE 0 END) AS false_positives,
    ROUND(SUM(is_fraud) * 100.0 / NULLIF(COUNT(*), 0), 2) AS precision_pct,
    ROUND(AVG(amount), 2) AS avg_flagged_amount
FROM fact_transactions
WHERE HOUR(trans_datetime) BETWEEN 0 AND 4
  AND amount > 500;

-- Breakdown by category during late-night high-value
SELECT 
    m.category,
    COUNT(*) AS flagged_count,
    SUM(t.is_fraud) AS fraud_count,
    ROUND(SUM(t.is_fraud) * 100.0 / NULLIF(COUNT(*), 0), 2) AS fraud_rate_pct,
    ROUND(AVG(t.amount), 2) AS avg_amount
FROM fact_transactions t
JOIN dim_merchants m ON t.merchant_id = m.merchant_id
WHERE HOUR(t.trans_datetime) BETWEEN 0 AND 4
  AND t.amount > 500
GROUP BY m.category
ORDER BY fraud_count DESC;


-- ============================================================================
-- RULE 5: FIRST-TIME HIGH-RISK CATEGORY Purchase
-- ============================================================================
-- Logic: A customer's first-ever transaction in a high-risk online category
-- (shopping_net, misc_net) above $300 is suspicious — especially if it's
-- suddenly a high-value online purchase from a card normally used at grocery.
-- SQL Technique: ROW_NUMBER() partitioned by customer + category
-- ============================================================================

SELECT 'RULE 5: FIRST-TIME HIGH-RISK CATEGORY' AS rule_name;

WITH category_history AS (
    SELECT 
        t.trans_num,
        t.cc_num,
        t.trans_datetime,
        t.amount,
        t.is_fraud,
        m.category,
        ROW_NUMBER() OVER (
            PARTITION BY t.cc_num, m.category 
            ORDER BY t.trans_datetime
        ) AS category_visit_num,
        COUNT(*) OVER (PARTITION BY t.cc_num) AS total_customer_txns
    FROM fact_transactions t
    JOIN dim_merchants m ON t.merchant_id = m.merchant_id
)
SELECT 
    'FIRST-TIME HIGH-RISK CATEGORY' AS rule_name,
    COUNT(*) AS total_flagged,
    SUM(is_fraud) AS true_positives,
    SUM(CASE WHEN is_fraud = 0 THEN 1 ELSE 0 END) AS false_positives,
    ROUND(SUM(is_fraud) * 100.0 / NULLIF(COUNT(*), 0), 2) AS precision_pct
FROM category_history
WHERE category_visit_num = 1
  AND category IN ('shopping_net', 'misc_net')
  AND amount > 300
  AND total_customer_txns > 5;  -- Only flag established customers, not brand new

-- ============================================================================
-- SUMMARY: All 5 Rules Side-by-Side
-- ============================================================================

SELECT '============================================' AS separator;
SELECT '    RULE DETECTION SUMMARY' AS separator;
SELECT '============================================' AS separator;

-- This will be populated with actual numbers after running each rule above
-- Placeholder structure for the combined view:
SELECT 
    'Rule 1: Velocity'              AS rule_name, 'COUNT(*) OVER RANGE' AS sql_technique, 3 AS weight
UNION ALL
SELECT 'Rule 2: Impossible Travel', 'LAG() + Haversine', 5
UNION ALL
SELECT 'Rule 3: Amount Outlier',    'AVG/STDDEV OVER ROWS', 3
UNION ALL
SELECT 'Rule 4: Late-Night',        'HOUR() + WHERE', 2
UNION ALL
SELECT 'Rule 5: Category Risk',     'ROW_NUMBER() PARTITION', 2;
