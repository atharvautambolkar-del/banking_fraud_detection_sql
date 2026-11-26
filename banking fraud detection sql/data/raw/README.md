# 📥 Dataset Download Instructions

## Dataset: Credit Card Transactions Fraud Detection (Sparkov)

**Source:** [Kaggle - kartik2112/fraud-detection](https://www.kaggle.com/datasets/kartik2112/fraud-detection)

### Files Required
| File | Rows | Size |
|:-----|:-----|:-----|
| `fraudTrain.csv` | 1,296,675 | ~150 MB |
| `fraudTest.csv` | 555,719 | ~65 MB |

### Download Steps
1. Create a free [Kaggle account](https://www.kaggle.com/) if you don't have one
2. Go to the [dataset page](https://www.kaggle.com/datasets/kartik2112/fraud-detection)
3. Click **Download** (ZIP ~75 MB compressed)
4. Extract and place both CSV files in this `data/raw/` folder

### Dataset Description
This dataset was generated using the **Sparkov Data Generation** tool to simulate realistic credit card transactions with:
- **23 columns** including real timestamps, merchant categories, geographic coordinates
- **14 merchant categories:** grocery_pos, gas_transport, shopping_net, shopping_pos, misc_net, misc_pos, food_dining, entertainment, health_fitness, travel, kids_pets, home, personal_care
- **Fraud labels** (`is_fraud`: 0 = legitimate, 1 = fraudulent)
- **~0.58% fraud rate** (realistic for real-world card fraud)

### Schema Preview
| Column | Type | Description |
|:-------|:-----|:------------|
| `trans_date_trans_time` | DATETIME | Transaction timestamp |
| `cc_num` | BIGINT | Credit card / customer account number |
| `merchant` | VARCHAR | Merchant name |
| `category` | VARCHAR | Merchant category (14 types) |
| `amt` | DECIMAL | Transaction amount in USD |
| `first`, `last` | VARCHAR | Cardholder name |
| `gender` | CHAR(1) | M or F |
| `street`, `city`, `state`, `zip` | VARCHAR/INT | Cardholder address |
| `lat`, `long` | DECIMAL | Cardholder residential coordinates |
| `city_pop` | INT | City population |
| `job` | VARCHAR | Cardholder profession |
| `dob` | DATE | Date of birth |
| `trans_num` | VARCHAR | Unique transaction ID |
| `unix_time` | BIGINT | Unix epoch timestamp |
| `merch_lat`, `merch_long` | DECIMAL | Merchant location coordinates |
| `is_fraud` | INT | Fraud label (0/1) |

> ⚠️ These CSV files are excluded from Git via `.gitignore` due to their size. Each collaborator must download them independently.
