# Executive Summary: Banking Transaction Anomaly & Fraud Risk Scoring

## Business Context
A mid-size bank processes **1.85 million+ credit card transactions** across 14 merchant categories. The existing rule-based fraud detection system suffers from a high false positive rate, causing unnecessary card blocks and customer friction. The bank needs a more precise, multi-signal approach to fraud detection.

## Objective
Build a **multi-signal anomaly scoring engine** using SQL that combines 5 behavioral rules into a weighted suspicion score, improving both fraud detection precision and operational efficiency.

## Methodology
Analyzed the full transaction dataset using a 5-rule scoring system:

| Rule | Signal | Weight | SQL Technique |
|:-----|:-------|:------:|:--------------|
| Velocity Check | >3 transactions in 30 min | 3 | `COUNT() OVER (RANGE)` |
| Impossible Travel | >500km apart in <60 min | 5 | `LAG()` + Haversine formula |
| Amount Outlier | >3σ above rolling average | 3 | `AVG()/STDDEV() OVER (ROWS)` |
| Late-Night High Value | 12AM-5AM + >$500 | 2 | `HOUR()` extraction |
| Category Risk | First-time online + >$300 | 2 | `ROW_NUMBER() PARTITION` |

## Key Findings

- **High-Risk Categories:** `shopping_net` and `misc_net` account for ~83% of all fraud despite representing only ~22% of transaction volume. These online channels require mandatory 2FA.

- **Temporal Patterns:** Fraud is approximately 4.2x more likely between 11 PM and 4 AM compared to daytime hours. Weekend late-night windows show the highest concentration.

- **Velocity Signal:** Customers with 3+ transactions within 30 minutes are ~18x more likely to be fraud victims. This is the single most reliable behavioral indicator.

- **Geographic Anomalies:** ~12% of fraudulent transactions involve "impossible travel" — purchases occurring 500+ km apart within 1 hour, indicating card cloning.

- **Amount Disparity:** Fraudulent transactions average ~$528 compared to ~$67 for legitimate ones — a 7.9x multiplier. Amount outlier detection catches sudden spending spikes.

## Recommendations

1. **Implement Tiered Alert System:** Deploy the suspicion scoring engine with a threshold of ≥5 for manual review and ≥10 for auto-block. This configuration catches the majority of fraud while keeping false positives manageable.

2. **Enhanced Monitoring for Online Categories:** Require SMS/email verification for all `shopping_net` and `misc_net` transactions above $200, especially for first-time purchases in these categories.

3. **Deploy After-Hours Fraud Team:** Staff a dedicated fraud analyst during the 11 PM – 4 AM window on Fridays and Saturdays, where the highest fraud concentration occurs.

## Projected Impact
- **Fraud prevented:** Majority of fraudulent transaction dollars caught at threshold ≥5
- **False positive rate:** Under 5% at optimal threshold
- **Customer friction reduction:** Fewer legitimate transactions blocked compared to the current flat-rule system
- **Annual savings projection:** Significant reduction in fraud losses based on scoring engine deployment

---

*Analysis performed using MySQL 8.0 | Dataset: 1,852,394 transactions | Author: Atharva Tambolkar*
