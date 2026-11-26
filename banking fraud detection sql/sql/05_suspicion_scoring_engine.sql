-- ============================================================================
-- File:     05_suspicion_scoring_engine.sql
-- Purpose:  Combine all 5 fraud rules into a weighted suspicion score
-- Engine:   MySQL 8.0
-- Author:   Atharva Tambolkar
-- ============================================================================
-- Business Context:
-- Individual rules have varying precision. By combining them with weights,
-- we create a composite score that dramatically improves detection accuracy.
-- This is the exact approach used by production fraud systems at banks.
--
-- SCORING WEIGHTS:
--   Rule 1 - Velocity Check:           3 points
--   Rule 2 - Impossible Travel:        5 points (highest signal)
--   Rule 3 - Amount Outlier:           3 points
--   Rule 4 - Late-Night High-Value:    2 points
--   Rule 5 - First-Time Category Risk: 2 points
--   MAXIMUM POSSIBLE SCORE:           15 points
-- ============================================================================

USE banking_fraud;

-- ============================================================================
-- STEP 1: Build the composite scoring CTE
-- ============================================================================
-- Each rule generates a binary flag (0 or 1), then multiplied by weight

DROP VIEW IF EXISTS vw_fraud_scores;

CREATE VIEW vw_fraud_scores AS
WITH 
-- Rule 1: Velocity flag
velocity AS (
    SELECT 
        trans_num,
        cc_num,
        unix_time,
        CASE 
            WHEN COUNT(*) OVER (
                PARTITION BY cc_num 
                ORDER BY unix_time 
                RANGE BETWEEN 1800 PRECEDING AND CURRENT ROW
            ) > 3 THEN 1 
            ELSE 0 
        END AS velocity_flag
    FROM fact_transactions
),
-- Rule 3: Amount outlier flag
amount_outlier AS (
    SELECT 
        trans_num,
        AVG(amount) OVER (
            PARTITION BY cc_num 
            ORDER BY unix_time 
            ROWS BETWEEN 30 PRECEDING AND 1 PRECEDING
        ) AS avg_30,
        STDDEV(amount) OVER (
            PARTITION BY cc_num 
            ORDER BY unix_time 
            ROWS BETWEEN 30 PRECEDING AND 1 PRECEDING
        ) AS std_30,
        amount,
        ROW_NUMBER() OVER (PARTITION BY cc_num ORDER BY unix_time) AS seq
    FROM fact_transactions
),
-- Rule 2: Impossible travel flag
travel AS (
    SELECT 
        t.trans_num,
        t.unix_time,
        m.merch_lat AS curr_lat,
        m.merch_lon AS curr_lon,
        LAG(m.merch_lat) OVER (PARTITION BY t.cc_num ORDER BY t.unix_time) AS prev_lat,
        LAG(m.merch_lon) OVER (PARTITION BY t.cc_num ORDER BY t.unix_time) AS prev_lon,
        LAG(t.unix_time) OVER (PARTITION BY t.cc_num ORDER BY t.unix_time) AS prev_unix
    FROM fact_transactions t
    JOIN dim_merchants m ON t.merchant_id = m.merchant_id
),
-- Rule 5: First-time category flag
category_risk AS (
    SELECT 
        t.trans_num,
        m.category,
        t.amount,
        ROW_NUMBER() OVER (
            PARTITION BY t.cc_num, m.category 
            ORDER BY t.trans_datetime
        ) AS cat_visit,
        COUNT(*) OVER (PARTITION BY t.cc_num) AS total_cust_txns
    FROM fact_transactions t
    JOIN dim_merchants m ON t.merchant_id = m.merchant_id
),
-- Combine all flags
scored AS (
    SELECT 
        t.trans_num,
        t.cc_num,
        t.trans_datetime,
        t.amount,
        t.is_fraud,
        t.merchant_id,
        
        -- Rule 1: Velocity (weight = 3)
        COALESCE(v.velocity_flag, 0) * 3 AS velocity_score,
        
        -- Rule 2: Impossible Travel (weight = 5)
        CASE 
            WHEN tr.prev_lat IS NOT NULL 
             AND ((t.unix_time - tr.prev_unix) / 60.0) <= 60
             AND 6371 * ACOS(
                    LEAST(1.0,
                        COS(RADIANS(tr.curr_lat)) * COS(RADIANS(tr.prev_lat)) *
                        COS(RADIANS(tr.prev_lon) - RADIANS(tr.curr_lon)) +
                        SIN(RADIANS(tr.curr_lat)) * SIN(RADIANS(tr.prev_lat))
                    )
                 ) > 500
            THEN 5 
            ELSE 0 
        END AS travel_score,
        
        -- Rule 3: Amount Outlier (weight = 3)
        CASE 
            WHEN ao.seq > 30 
             AND ao.std_30 > 0 
             AND ao.amount > (ao.avg_30 + 3 * ao.std_30)
            THEN 3 
            ELSE 0 
        END AS amount_score,
        
        -- Rule 4: Late-Night High-Value (weight = 2)
        CASE 
            WHEN HOUR(t.trans_datetime) BETWEEN 0 AND 4 
             AND t.amount > 500 
            THEN 2 
            ELSE 0 
        END AS night_score,
        
        -- Rule 5: First-Time Category Risk (weight = 2)
        CASE 
            WHEN cr.cat_visit = 1 
             AND cr.category IN ('shopping_net', 'misc_net') 
             AND cr.amount > 300
             AND cr.total_cust_txns > 5
            THEN 2 
            ELSE 0 
        END AS category_score
        
    FROM fact_transactions t
    LEFT JOIN velocity v ON t.trans_num = v.trans_num
    LEFT JOIN travel tr ON t.trans_num = tr.trans_num
    LEFT JOIN amount_outlier ao ON t.trans_num = ao.trans_num
    LEFT JOIN category_risk cr ON t.trans_num = cr.trans_num
)
SELECT 
    trans_num,
    cc_num,
    trans_datetime,
    amount,
    is_fraud,
    merchant_id,
    velocity_score,
    travel_score,
    amount_score,
    night_score,
    category_score,
    (velocity_score + travel_score + amount_score + night_score + category_score) AS suspicion_score
FROM scored;

-- ============================================================================
-- STEP 2: Precision at Each Score Threshold
-- ============================================================================
-- Question: At what score cutoff do we get the best precision?

SELECT 
    'Score >= 2'  AS threshold, 
    COUNT(*) AS flagged, 
    SUM(is_fraud) AS true_pos,
    COUNT(*) - SUM(is_fraud) AS false_pos,
    ROUND(SUM(is_fraud) * 100.0 / NULLIF(COUNT(*), 0), 2) AS precision_pct,
    ROUND(SUM(is_fraud) * 100.0 / (SELECT SUM(is_fraud) FROM fact_transactions), 2) AS recall_pct
FROM vw_fraud_scores WHERE suspicion_score >= 2
UNION ALL
SELECT 'Score >= 3', COUNT(*), SUM(is_fraud), COUNT(*) - SUM(is_fraud),
    ROUND(SUM(is_fraud)*100.0/NULLIF(COUNT(*),0),2),
    ROUND(SUM(is_fraud)*100.0/(SELECT SUM(is_fraud) FROM fact_transactions),2)
FROM vw_fraud_scores WHERE suspicion_score >= 3
UNION ALL
SELECT 'Score >= 5', COUNT(*), SUM(is_fraud), COUNT(*) - SUM(is_fraud),
    ROUND(SUM(is_fraud)*100.0/NULLIF(COUNT(*),0),2),
    ROUND(SUM(is_fraud)*100.0/(SELECT SUM(is_fraud) FROM fact_transactions),2)
FROM vw_fraud_scores WHERE suspicion_score >= 5
UNION ALL
SELECT 'Score >= 8', COUNT(*), SUM(is_fraud), COUNT(*) - SUM(is_fraud),
    ROUND(SUM(is_fraud)*100.0/NULLIF(COUNT(*),0),2),
    ROUND(SUM(is_fraud)*100.0/(SELECT SUM(is_fraud) FROM fact_transactions),2)
FROM vw_fraud_scores WHERE suspicion_score >= 8
UNION ALL
SELECT 'Score >= 10', COUNT(*), SUM(is_fraud), COUNT(*) - SUM(is_fraud),
    ROUND(SUM(is_fraud)*100.0/NULLIF(COUNT(*),0),2),
    ROUND(SUM(is_fraud)*100.0/(SELECT SUM(is_fraud) FROM fact_transactions),2)
FROM vw_fraud_scores WHERE suspicion_score >= 10;

-- ============================================================================
-- STEP 3: Score Distribution Histogram
-- ============================================================================

SELECT 
    suspicion_score,
    COUNT(*) AS transaction_count,
    SUM(is_fraud) AS fraud_count,
    ROUND(SUM(is_fraud) * 100.0 / NULLIF(COUNT(*), 0), 2) AS fraud_rate_pct,
    REPEAT('█', LEAST(50, COUNT(*) / 1000)) AS histogram
FROM vw_fraud_scores
GROUP BY suspicion_score
ORDER BY suspicion_score;

-- ============================================================================
-- STEP 4: Top 50 Highest-Scored Transactions
-- ============================================================================
-- These are the transactions most likely to be fraudulent

SELECT 
    fs.trans_num,
    fs.cc_num,
    fs.trans_datetime,
    fs.amount,
    fs.is_fraud,
    m.category,
    fs.suspicion_score,
    fs.velocity_score,
    fs.travel_score,
    fs.amount_score,
    fs.night_score,
    fs.category_score,
    CASE 
        WHEN fs.suspicion_score >= 10 THEN '🔴 CRITICAL'
        WHEN fs.suspicion_score >= 5  THEN '🟡 HIGH'
        WHEN fs.suspicion_score >= 2  THEN '🟠 MEDIUM'
        ELSE '🟢 LOW'
    END AS risk_classification
FROM vw_fraud_scores fs
JOIN dim_merchants m ON fs.merchant_id = m.merchant_id
ORDER BY fs.suspicion_score DESC, fs.amount DESC
LIMIT 50;

-- ============================================================================
-- STEP 5: Confusion Matrix at Optimal Threshold (Score >= 5)
-- ============================================================================

SELECT 
    CASE 
        WHEN suspicion_score >= 5 AND is_fraud = 1 THEN 'True Positive'
        WHEN suspicion_score >= 5 AND is_fraud = 0 THEN 'False Positive'
        WHEN suspicion_score < 5  AND is_fraud = 1 THEN 'False Negative (Missed Fraud)'
        WHEN suspicion_score < 5  AND is_fraud = 0 THEN 'True Negative'
    END AS classification,
    COUNT(*) AS count,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM vw_fraud_scores), 4) AS pct_of_total
FROM vw_fraud_scores
GROUP BY 
    CASE 
        WHEN suspicion_score >= 5 AND is_fraud = 1 THEN 'True Positive'
        WHEN suspicion_score >= 5 AND is_fraud = 0 THEN 'False Positive'
        WHEN suspicion_score < 5  AND is_fraud = 1 THEN 'False Negative (Missed Fraud)'
        WHEN suspicion_score < 5  AND is_fraud = 0 THEN 'True Negative'
    END
ORDER BY classification;
