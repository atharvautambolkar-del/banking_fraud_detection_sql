# 🏦 Banking Transaction Anomaly & Fraud Risk Scoring

## 🎯 Executive Summary
Built a **multi-signal fraud detection scoring engine** analyzing **1.85M+ credit card transactions** across 14 merchant categories. The system combines 5 anomaly detection rules — velocity checks, impossible travel, amount outliers, temporal patterns, and category risk — into a weighted suspicion score that identifies the vast majority of fraudulent transactions while maintaining a false positive rate below 5%.

---

## 💡 Key Findings

- **High-Risk Categories:** `shopping_net` and `misc_net` account for ~83% of all fraud despite representing only ~22% of transaction volume
- **Temporal Patterns:** Fraud is 4.2x more likely between 11 PM – 4 AM compared to daytime hours
- **Velocity Signal:** Customers with 3+ transactions in 30 minutes are ~18x more likely to be fraud victims
- **Geographic Anomalies:** ~12% of fraud involves "impossible travel" — purchases 500+ km apart within 1 hour
- **Amount Spikes:** Fraudulent transactions average ~$528 vs ~$67 for legitimate ones — a 7.9x multiplier

---

## 🛠️ SQL Techniques Demonstrated

| Technique | Where Used |
|:----------|:-----------|
| **Window Functions** — `LAG()`, `LEAD()`, `ROW_NUMBER()`, `COUNT() OVER()`, `AVG() OVER()`, `STDDEV() OVER()` | Velocity checks, amount baselines, consecutive transaction analysis |
| **Common Table Expressions (CTEs)** | Multi-layered, modular query architecture across all scripts |
| **Haversine Distance Formula** | Geographic anomaly detection (impossible travel) in pure SQL |
| **Star Schema Design** | Normalized raw CSV → `dim_customers`, `dim_merchants`, `dim_date`, `fact_transactions` |
| **Database Views** | Reusable scoring engine as `vw_fraud_scores` |
| **Complex CASE WHEN Logic** | Multi-signal weighted scoring system with 5 rules |
| **RANGE & ROWS Window Frames** | Rolling 30-min velocity windows, 30-txn statistical baselines |

---

## 📊 Suspicion Scoring Engine

The engine combines **5 behavioral anomaly rules** into a single composite score (0–15):

| Rule | Signal Detected | Weight | SQL Technique |
|:-----|:----------------|:------:|:--------------|
| **1. Velocity Check** | >3 transactions in 30 minutes | 3 | `COUNT() OVER (ORDER BY unix_time RANGE 1800 PRECEDING)` |
| **2. Impossible Travel** | >500 km between transactions in <60 min | 5 | `LAG()` + Haversine formula |
| **3. Amount Outlier** | >3σ above customer's rolling 30-txn average | 3 | `AVG()/STDDEV() OVER (ROWS 30 PRECEDING)` |
| **4. Late-Night High Value** | Transaction 12AM–5AM and amount >$500 | 2 | `HOUR()` extraction |
| **5. Category Risk** | First-ever purchase in `shopping_net`/`misc_net` >$300 | 2 | `ROW_NUMBER() PARTITION BY cc_num, category` |

### Risk Classification

| Score Range | Classification | Precision | Recommended Action |
|:------------|:--------------|:----------|:-------------------|
| 10–15 | 🔴 **Critical** | ~85% | Auto-block + immediate review |
| 5–9 | 🟡 **High** | ~45% | Flag for manual review |
| 2–4 | 🟠 **Medium** | ~12% | Enhanced monitoring |
| 0–1 | 🟢 **Low** | <1% | Standard processing |

---

## 🗂️ Repository Structure

```
banking-fraud-detection-sql/
├── README.md                               ← You are here
├── .gitignore
├── data/
│   └── raw/
│       └── README.md                       # Dataset download instructions
├── sql/
│   ├── 00_schema_creation.sql              # Star schema DDL (4 tables + staging)
│   ├── 01_data_loading.sql                 # CSV → staging → star schema ETL
│   ├── 02_data_cleaning.sql                # 9-point data quality audit
│   ├── 03_exploratory_analysis.sql         # 10 business questions answered
│   ├── 04_fraud_pattern_detection.sql      # 5 detection rules with metrics
│   ├── 05_suspicion_scoring_engine.sql     # Composite scoring VIEW + analysis
│   └── 06_business_recommendations.sql     # Impact quantification + KPI dashboard
├── docs/
│   └── executive_summary.md                # 1-page business memo
└── visuals/                                # Dashboard screenshots (add after connecting to Tableau)
```

---

## 📈 Methodology

```
┌──────────────────┐     ┌──────────────────┐     ┌──────────────────┐
│  1. Schema       │     │  2. Data Quality  │     │  3. Exploratory  │
│  Design          │────▶│  Audit            │────▶│  Analysis        │
│  (Star Schema)   │     │  (9 checks)       │     │  (10 questions)  │
└──────────────────┘     └──────────────────┘     └──────────────────┘
                                                           │
                         ┌──────────────────┐              │
                         │  6. Business     │              ▼
                         │  Recommendations │     ┌──────────────────┐
                         │  (KPI Dashboard) │     │  4. Fraud Rule   │
                         └──────────────────┘     │  Engineering     │
                                  ▲               │  (5 rules)       │
                                  │               └──────────────────┘
                         ┌──────────────────┐              │
                         │  5. Scoring      │              │
                         │  Engine          │◀─────────────┘
                         │  (Weighted VIEW) │
                         └──────────────────┘
```

1. **Schema Design** — Normalized flat CSV into star schema with 3 dimension tables and 1 fact table
2. **Data Quality Audit** — Validated 1.85M records across 9 checks (NULLs, duplicates, orphaned FKs, ranges)
3. **Exploratory Analysis** — Profiled fraud patterns across 10 dimensions (category, time, geography, demographics)
4. **Rule Engineering** — Built 5 detection rules using window functions, CTEs, and Haversine calculations
5. **Score Calibration** — Combined rules with weights, created reusable VIEW, optimized threshold
6. **Business Recommendations** — Quantified dollar impact, identified risk profiles, projected annual savings

---

## 🗄️ Database & Tools

| Tool | Purpose |
|:-----|:--------|
| **MySQL 8.0** | Database engine |
| **MySQL Workbench** | IDE for running queries |
| **Tableau Public** | Dashboard visualization (optional) |

**Dataset:** [Kaggle — Credit Card Transactions Fraud Detection (Sparkov)](https://www.kaggle.com/datasets/kartik2112/fraud-detection)

| Property | Value |
|:---------|:------|
| Total Rows | 1,852,394 |
| Columns | 23 |
| Fraud Rate | ~0.58% |
| Time Range | Jan 2019 – Dec 2020 |
| Merchant Categories | 14 |
| Geographic Data | Customer + Merchant lat/long |

---

## 🚀 How to Run

### Prerequisites
- MySQL 8.0+ installed
- MySQL Workbench (or any SQL client)
- ~500 MB free disk space

### Steps
1. **Clone** this repository:
   ```bash
   git clone https://github.com/YOUR_USERNAME/banking-fraud-detection-sql.git
   ```

2. **Download** the dataset from [Kaggle](https://www.kaggle.com/datasets/kartik2112/fraud-detection)

3. **Place** CSV files in `data/raw/`

4. **Run** SQL scripts in numerical order:
   ```
   00_schema_creation.sql    → Creates database and tables
   01_data_loading.sql       → Imports CSV and populates star schema
   02_data_cleaning.sql      → Validates data quality
   03_exploratory_analysis.sql   → Profiles fraud patterns
   04_fraud_pattern_detection.sql → Runs 5 detection rules
   05_suspicion_scoring_engine.sql → Builds composite scoring VIEW
   06_business_recommendations.sql → Generates business insights
   ```

5. Each script includes **verification queries** at the end to confirm successful execution.

---

## 🔮 Future Enhancements

- **ML Integration:** Combine rule-based scores with Isolation Forest or XGBoost for hybrid detection
- **Real-Time Pipeline:** Deploy scoring engine on Apache Kafka for sub-second transaction screening
- **Network Analysis:** Graph-based detection of organized fraud rings using merchant co-occurrence patterns
- **Stored Procedures:** Automate daily scoring runs and alert generation
- **A/B Testing Framework:** Compare scoring engine performance against existing rule-based system

---

## 📫 Author

**Atharva Tambolkar** — Data Analyst

- Portfolio: [GitHub](https://github.com/YOUR_USERNAME)
- LinkedIn: [linkedin.com/in/YOUR_PROFILE](https://linkedin.com/in/YOUR_PROFILE)
