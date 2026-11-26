-- ============================================================================
-- File:     01_data_loading.sql
-- Purpose:  Load raw CSV into staging, then populate star schema tables
-- Engine:   MySQL 8.0
-- Author:   Atharva Tambolkar
-- ============================================================================
-- PREREQUISITE: Run 00_schema_creation.sql first
-- Place fraudTrain.csv and fraudTest.csv in your MySQL secure_file_priv path
-- or use MySQL Workbench Import Wizard
-- ============================================================================

USE banking_fraud;

-- ============================================================================
-- STEP 1: Load CSV files into staging table
-- ============================================================================
-- Option A: LOAD DATA INFILE (fastest, requires secure_file_priv access)
-- Update the file path to match your system

LOAD DATA INFILE '/path/to/data/raw/fraudTrain.csv'
INTO TABLE stg_transactions
FIELDS TERMINATED BY ','
ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;

LOAD DATA INFILE '/path/to/data/raw/fraudTest.csv'
INTO TABLE stg_transactions
FIELDS TERMINATED BY ','
ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;

-- Option B: Use MySQL Workbench Table Data Import Wizard
-- Right-click stg_transactions > Table Data Import Wizard > select CSV

-- ============================================================================
-- STEP 2: Verify staging data loaded correctly
-- ============================================================================
SELECT 'Staging Row Count' AS metric, COUNT(*) AS value FROM stg_transactions;
SELECT * FROM stg_transactions LIMIT 5;

-- ============================================================================
-- STEP 3: Populate dim_customers
-- ============================================================================
-- Extract unique customers by credit card number
-- Takes the first occurrence of each cc_num for demographic data

INSERT INTO dim_customers (cc_num, first_name, last_name, gender, dob, job, street, city, state, zip, lat, lon, city_pop)
SELECT 
    CAST(s.cc_num AS UNSIGNED)          AS cc_num,
    s.first_name,
    s.last_name,
    LEFT(s.gender, 1)                   AS gender,
    STR_TO_DATE(s.dob, '%Y-%m-%d')      AS dob,
    s.job,
    s.street,
    s.city,
    s.state,
    CAST(s.zip AS UNSIGNED)             AS zip,
    CAST(s.lat AS DECIMAL(9,6))         AS lat,
    CAST(s.lon AS DECIMAL(9,6))         AS lon,
    CAST(s.city_pop AS UNSIGNED)        AS city_pop
FROM (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY cc_num ORDER BY trans_date_trans_time) AS rn
    FROM stg_transactions
) s
WHERE s.rn = 1;

-- Verify customer load
SELECT 'Customers Loaded' AS metric, COUNT(*) AS value FROM dim_customers;

-- ============================================================================
-- STEP 4: Populate dim_merchants
-- ============================================================================
-- Extract unique merchants with their category and location

INSERT INTO dim_merchants (merchant_name, category, merch_lat, merch_lon)
SELECT DISTINCT
    s.merchant                              AS merchant_name,
    s.category                              AS category,
    CAST(s.merch_lat AS DECIMAL(9,6))       AS merch_lat,
    CAST(s.merch_long AS DECIMAL(9,6))      AS merch_lon
FROM stg_transactions s
WHERE s.merchant IS NOT NULL
ON DUPLICATE KEY UPDATE category = VALUES(category);

-- Verify merchant load
SELECT 'Merchants Loaded' AS metric, COUNT(*) AS value FROM dim_merchants;
SELECT category, COUNT(*) AS merchant_count 
FROM dim_merchants 
GROUP BY category 
ORDER BY merchant_count DESC;

-- ============================================================================
-- STEP 5: Populate dim_date
-- ============================================================================
-- Generate a date spine covering the full dataset range (2019-01-01 to 2020-12-31)

INSERT IGNORE INTO dim_date (date_key, full_date, day_of_week, day_name, month_num, month_name, quarter, year, is_weekend)
SELECT DISTINCT
    CAST(DATE_FORMAT(d.full_date, '%Y%m%d') AS UNSIGNED) AS date_key,
    d.full_date,
    DAYOFWEEK(d.full_date)                               AS day_of_week,
    DAYNAME(d.full_date)                                 AS day_name,
    MONTH(d.full_date)                                   AS month_num,
    MONTHNAME(d.full_date)                               AS month_name,
    QUARTER(d.full_date)                                 AS quarter,
    YEAR(d.full_date)                                    AS year,
    CASE WHEN DAYOFWEEK(d.full_date) IN (1, 7) THEN 1 ELSE 0 END AS is_weekend
FROM (
    SELECT DISTINCT DATE(STR_TO_DATE(trans_date_trans_time, '%Y-%m-%d %H:%i:%s')) AS full_date
    FROM stg_transactions
) d;

-- Verify date dimension
SELECT 'Dates Loaded' AS metric, COUNT(*) AS value FROM dim_date;
SELECT MIN(full_date) AS earliest, MAX(full_date) AS latest FROM dim_date;

-- ============================================================================
-- STEP 6: Populate fact_transactions
-- ============================================================================
-- Join staging to dimension tables for foreign keys

INSERT INTO fact_transactions (trans_num, trans_datetime, cc_num, merchant_id, amount, is_fraud, unix_time, date_key)
SELECT 
    s.trans_num,
    STR_TO_DATE(s.trans_date_trans_time, '%Y-%m-%d %H:%i:%s')   AS trans_datetime,
    CAST(s.cc_num AS UNSIGNED)                                   AS cc_num,
    m.merchant_id,
    CAST(s.amt AS DECIMAL(10,2))                                 AS amount,
    CAST(s.is_fraud AS UNSIGNED)                                 AS is_fraud,
    CAST(s.unix_time AS UNSIGNED)                                AS unix_time,
    CAST(DATE_FORMAT(STR_TO_DATE(s.trans_date_trans_time, '%Y-%m-%d %H:%i:%s'), '%Y%m%d') AS UNSIGNED) AS date_key
FROM stg_transactions s
JOIN dim_merchants m ON s.merchant = m.merchant_name;

-- ============================================================================
-- STEP 7: Verification — Row counts across all tables
-- ============================================================================
SELECT 'stg_transactions' AS table_name, COUNT(*) AS row_count FROM stg_transactions
UNION ALL
SELECT 'dim_customers', COUNT(*) FROM dim_customers
UNION ALL
SELECT 'dim_merchants', COUNT(*) FROM dim_merchants
UNION ALL
SELECT 'dim_date', COUNT(*) FROM dim_date
UNION ALL
SELECT 'fact_transactions', COUNT(*) FROM fact_transactions;

-- Quick integrity check: staging rows should equal fact table rows
SELECT 
    (SELECT COUNT(*) FROM stg_transactions) AS staging_count,
    (SELECT COUNT(*) FROM fact_transactions) AS fact_count,
    CASE 
        WHEN (SELECT COUNT(*) FROM stg_transactions) = (SELECT COUNT(*) FROM fact_transactions)
        THEN '✅ COUNTS MATCH'
        ELSE '❌ MISMATCH — Investigate missing rows'
    END AS validation_result;
