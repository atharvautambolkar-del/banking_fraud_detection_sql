-- ============================================================================
-- File:     00_schema_creation.sql
-- Purpose:  Create the banking_fraud database and star schema tables
-- Engine:   MySQL 8.0
-- Author:   Atharva Tambolkar
-- ============================================================================
-- Business Context:
-- A mid-size bank processes 1.85M+ card transactions annually. This schema
-- normalizes a flat CSV into a proper star schema for analytical querying.
-- ============================================================================

-- Create database
CREATE DATABASE IF NOT EXISTS banking_fraud;
USE banking_fraud;

-- ============================================================================
-- STAGING TABLE (mirrors raw CSV structure for initial import)
-- ============================================================================
DROP TABLE IF EXISTS stg_transactions;

CREATE TABLE stg_transactions (
    trans_date_trans_time    VARCHAR(30),
    cc_num                  VARCHAR(20),
    merchant                VARCHAR(150),
    category                VARCHAR(50),
    amt                     VARCHAR(20),
    first_name              VARCHAR(50),
    last_name               VARCHAR(50),
    gender                  VARCHAR(5),
    street                  VARCHAR(100),
    city                    VARCHAR(50),
    state                   VARCHAR(5),
    zip                     VARCHAR(10),
    lat                     VARCHAR(20),
    lon                     VARCHAR(20),
    city_pop                VARCHAR(15),
    job                     VARCHAR(100),
    dob                     VARCHAR(15),
    trans_num               VARCHAR(64),
    unix_time               VARCHAR(20),
    merch_lat               VARCHAR(20),
    merch_long              VARCHAR(20),
    is_fraud                VARCHAR(5)
);

-- ============================================================================
-- DIMENSION TABLE: Customers
-- ============================================================================
-- Stores unique cardholder profiles (demographics, location)
-- One row per credit card number
-- ============================================================================
DROP TABLE IF EXISTS dim_customers;

CREATE TABLE dim_customers (
    customer_id     INT AUTO_INCREMENT PRIMARY KEY,
    cc_num          BIGINT UNIQUE NOT NULL,
    first_name      VARCHAR(50),
    last_name       VARCHAR(50),
    gender          CHAR(1),
    dob             DATE,
    job             VARCHAR(100),
    street          VARCHAR(100),
    city            VARCHAR(50),
    state           VARCHAR(2),
    zip             INT,
    lat             DECIMAL(9,6),
    lon             DECIMAL(9,6),
    city_pop        INT,

    INDEX idx_state (state),
    INDEX idx_gender (gender)
);

-- ============================================================================
-- DIMENSION TABLE: Merchants
-- ============================================================================
-- Stores unique merchant profiles with category and location
-- ============================================================================
DROP TABLE IF EXISTS dim_merchants;

CREATE TABLE dim_merchants (
    merchant_id     INT AUTO_INCREMENT PRIMARY KEY,
    merchant_name   VARCHAR(150) UNIQUE NOT NULL,
    category        VARCHAR(50) NOT NULL,
    merch_lat       DECIMAL(9,6),
    merch_lon       DECIMAL(9,6),

    INDEX idx_category (category)
);

-- ============================================================================
-- DIMENSION TABLE: Date
-- ============================================================================
-- Pre-populated date dimension for time-based analysis
-- ============================================================================
DROP TABLE IF EXISTS dim_date;

CREATE TABLE dim_date (
    date_key        INT PRIMARY KEY,             -- YYYYMMDD format
    full_date       DATE NOT NULL,
    day_of_week     TINYINT NOT NULL,             -- 1=Sunday, 7=Saturday
    day_name        VARCHAR(10) NOT NULL,
    month_num       TINYINT NOT NULL,
    month_name      VARCHAR(10) NOT NULL,
    quarter         TINYINT NOT NULL,
    year            SMALLINT NOT NULL,
    is_weekend      TINYINT NOT NULL DEFAULT 0,

    INDEX idx_year_month (year, month_num),
    INDEX idx_full_date (full_date)
);

-- ============================================================================
-- FACT TABLE: Transactions
-- ============================================================================
-- Central fact table linking customers, merchants, and dates
-- Each row = one credit card transaction
-- ============================================================================
DROP TABLE IF EXISTS fact_transactions;

CREATE TABLE fact_transactions (
    trans_num           VARCHAR(64) PRIMARY KEY,
    trans_datetime      DATETIME NOT NULL,
    cc_num              BIGINT NOT NULL,
    merchant_id         INT NOT NULL,
    amount              DECIMAL(10,2) NOT NULL,
    is_fraud            TINYINT NOT NULL DEFAULT 0,
    unix_time           BIGINT NOT NULL,
    date_key            INT,

    INDEX idx_cc_num (cc_num),
    INDEX idx_datetime (trans_datetime),
    INDEX idx_fraud (is_fraud),
    INDEX idx_merchant (merchant_id),
    INDEX idx_date_key (date_key),
    INDEX idx_unix_time (unix_time),

    FOREIGN KEY (cc_num) REFERENCES dim_customers(cc_num),
    FOREIGN KEY (merchant_id) REFERENCES dim_merchants(merchant_id),
    FOREIGN KEY (date_key) REFERENCES dim_date(date_key)
);

-- ============================================================================
-- VERIFICATION: Confirm all tables were created
-- ============================================================================
SELECT 
    TABLE_NAME,
    TABLE_ROWS,
    TABLE_TYPE
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA = 'banking_fraud'
ORDER BY TABLE_NAME;
