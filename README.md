# Pharmaceutical Supply Chain: Probabilistic Demand Forecasting & Stochastic Safety-Stock Optimization

![Python](https://shields.io)(https://python.org)
![SQL](https://shields.io)(https://sql.org)
![Statsmodels](https://shields.io)(https://statsmodels.org)
![SciPy](https://shields.io)(https://scipy.org)
![License: MIT](https://shields.io)(https://license.org)

## 📌 Project Overview
Traditional pharmacy inventory systems rely on static reorder thresholds and deterministic lead-time averages, leaving supply chains vulnerable to stockouts during seasonal surges or supplier delays. Extending the inventory architecture of my **MediStock** capstone project, this study builds an end-to-end **SQL, probabilistic time-series forecasting, and Monte Carlo inventory optimization pipeline** across ATC anatomical drug categories (`2014–2019`, `2,106` daily POS records / `301` complete weeks).

---

## 🎯 Problem Statement
Retail pharmacies and hospital dispensaries face a costly operational dilemma: **overstocking** perishable medications ties up working capital and increases expiry write-offs, while **understocking** essential drugs leads to life-critical stockouts during seasonal spikes.

Most pharmacy inventory systems (including traditional static threshold rules) rely on **deterministic averages**—assuming constant daily demand and fixed supplier delivery times—which systematically underestimate risk when demand is right-skewed and supplier lead times fluctuate.

---

## 💡 How We Solved It (End-to-End Pipeline)
Instead of relying on single-point estimates, we built a four-stage statistical and operations research framework:

1. **Relational SQL Warehousing & Audit (`sql/` + Notebook 01):**
   * Structured pharmacy POS data (`2014–2019`) into normalized tables (`atc_categories`, `calendar_dates`, `daily_dispensing`, `weekly_dispensing`).
   * Used SQL window functions (`LAG`, rolling averages, cumulative Pareto shares) to isolate **Class A priority drugs** (`N02BE` analgesics and `R03` respiratory medications) and filter out holiday store closures.
2. **Time-Series Decomposition & Stationarity Verification (Notebook 01):**
   * Applied **STL decomposition** (`period = 52`) to separate long-term trends from strong winter (`N02BE`, `R03`) and spring allergy (`R06`) seasonal cycles, verifying differencing orders via **ADF** and **KPSS** unit-root tests.
3. **Probabilistic Forecasting & Calibration (Notebooks 02 & 03):**
   * Trained **SARIMA** models using chronological splits and **4-fold Rolling-Origin Cross-Validation** to prevent temporal data leakage.
   * Generated **80% and 95% prediction intervals** (achieving **100.0%** out-of-sample coverage for `N02BE` and outperforming the 52-week Seasonal Naive baseline by **+7.6% RMSE** on `R03`), validated with **Ljung-Box** white-noise and **Jarque-Bera** tail tests.
4. **Stochastic Monte Carlo Inventory Optimization (Notebook 04):**
   * Simulated **10,000 stochastic inventory cycles** combining empirical operating-day demand distributions with right-skewed **Gamma-distributed supplier lead times** ($\mu = 5.0\text{d}, \sigma = 1.8\text{d}$) to compute true **Reorder Points (ROP)** and **Safety Stock (SS)** buffers.


---



## 🔍 Key Analytical & Operations Research Findings

### 1. Classical Deterministic Formulas Severely Under-Protect Stockouts
Simulating **10,000 stochastic inventory cycles** (sampling daily demand from empirical operating-day POS distributions and supplier lead times from a right-skewed Gamma distribution: μ = 5.0d, σ = 1.8d) reveals that textbook Normal ROP formulas fail to hit target availability:

| Metric | N02BE (Analgesics / Paracetamol) | R03 (Respiratory / Asthma) |
| :--- | :---: | :---: |
| **Mean Daily Operating Demand** | `30.29 units/day` | `5.58 units/day` |
| **Expected Lead-Time Demand (5d)** | `151.5 units` | `27.9 units` |
| **Classical Normal ROP (95% Target)** | `207.8 units` *(True SL: **82.2%**)* | `51.6 units` *(True SL: **89.7%**)* |
| **Monte Carlo Optimal ROP (95% Target)** | **`272.2 units`** *(SS: 120.7)* | **`61.0 units`** *(SS: 33.1)* |
| **Classical Normal ROP (99% Target)** | `231.2 units` *(True SL: **88.5%**)* | `61.4 units` *(True SL: **95.0%**)* |
| **Monte Carlo Optimal ROP (99% Target)** | **`337.8 units`** *(SS: 186.3)* | **`82.0 units`** *(SS: 54.1)* |

* **Operational Impact:** Relying on the classical 99% ROP for `N02BE` results in an **11.5% stockout rate** (11× higher than the 1% target). Switching to the Monte Carlo ROP (`337.8 units`) eliminates tail stockout exposure during winter peaks.

---

### 2. Probabilistic SARIMA Forecasting & Calibration (52-Week Out-of-Sample)
Using a strict chronological split (`249` training weeks vs. `52` held-out test weeks) and **4-fold Rolling-Origin Cross-Validation**:

| ATC Category | SARIMA Specification | Out-of-Sample RMSE | 80% Band Coverage | 95% Band Coverage | Benchmark Comparison |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **`N02BE` (Analgesics)** | `(1, 1, 1) × (1, 0, 1, 52)` | `77.18` | `98.1%` | `100.0%` | Rolling-Origin CV avg 95% coverage: **`98.1%`** |
| **`R03` (Respiratory)** | `(1, 0, 1) × (1, 0, 1, 52)` | `30.74` | `76.9%` | `82.7%` | **`+7.6%` RMSE improvement** over 52w Seasonal Naive (`33.25`) |

---

### 3. Residual Diagnostics & Tail Non-Normality
* **Ljung-Box Portmanteau Test:** `N02BE` residuals pass white-noise independence across all lags (`Lag 10 p = 0.1916`, `Lag 20 p = 0.3914`, `Lag 52 p = 0.5745`). `R03` captures short-term dynamics (`Lag 10 p = 0.0626`, `Lag 30 p = 0.1431`) while showing mild residual seasonal pulse spikes at `Lag 52 (p = 0.0422)`.
* **Jarque-Bera Tail Test (p < 0.001):** Confirms significant right-skewness and heavy upper tails in pharmaceutical demand—directly justifying our non-parametric empirical Monte Carlo sampling over Gaussian assumptions.

---

## 📊 Visual Highlights

| Stochastic Lead-Time Demand & Reorder Points | Service-Level vs. Safety-Stock Frontier |
| :---: | :---: |
| ![Monte Carlo ROP](reports/figures/05_monte_carlo_rop_distributions.png) | ![Trade-Off Curve](reports/figures/06_service_level_tradeoff_curve.png) |

| Probabilistic Forecasts (80% & 95% Intervals) | Monthly Seasonal Regimes Across ATC Classes |
| :---: | :---: |
| ![Probabilistic Forecasts](reports/figures/03_probabilistic_forecasts_pi.png) | ![Seasonal Heatmaps](reports/figures/01_seasonal_heatmaps.png) |

| STL Trend & Seasonal Decomposition | SARIMA Residual & ACF/PACF Diagnostics |
| :---: | :---: |
| ![STL Decomposition](reports/figures/02_stl_decomposition.png) | ![Residual Diagnostics](reports/figures/04_residual_diagnostics_N02BE.png) |

---

## 📂 Repository Structure

```text
pharma-supply-chain-probabilistic-forecasting/
├── data/
│   ├── raw/                  # Kaggle Pharma Sales CSVs (ignored in Git)
│   └── processed/            # Cleaned daily/weekly series, forecasts & residuals
├── notebooks/
│   ├── 01_sql_eda_and_stationarity.ipynb        # SQLite queries, EDA, STL, ADF & KPSS
│   ├── 02_probabilistic_forecasting_sarimax.ipynb # SARIMA, 80%/95% PI & Rolling-Origin CV
│   ├── 03_residual_diagnostics_ljungbox.ipynb   # ACF/PACF, Ljung-Box & Jarque-Bera tests
│   └── 04_monte_carlo_safety_stock.ipynb        # 10,000-cycle Monte Carlo ROP optimization
├── reports/
│   └── figures/              # Saved diagnostic, forecast, and simulation figures
├── sql/
│   ├── demand_aggregation_queries.sql           # Analytical SQL queries (Windows, LAG, Pareto)
│   └── pharma_supply_chain_db.sql               # Normalized 4-table DDL with Primary/Foreign Keys
├── .gitignore
├── LICENSE
├── README.md
└── requirements.txt
```

---


## ✅ Conclusions & Business Impact
* **Deterministic Formulas Fail Under Skewed Demand:** Classical Normal ROP formulas targeting a 99% service level actually delivered only an **88.5% service level** for `N02BE` (an **11.5% stockout rate**) and **95.0%** for `R03`.
* **Actionable Reorder Policies:** Replacing static rules with Monte Carlo thresholds—**ROP = 337.8 units** (`SS = 186.3`) for `N02BE` and **ROP = 82.0 units** (`SS = 54.1`) for `R03`—reduces stockout probability below **1%** while quantifying the exact safety-stock cost frontier across service levels (`80%` to `99.5%`).

---

## 🚀 Future Scope
1. **Exogenous Regressors (SARIMAX / Prophet with Weather & Flu Surveillance):** Incorporate external drivers such as local temperature drops, air quality index (AQI), and public influenza/allergy trends to sharpen `R03` peak predictions.
2. **Multi-Echelon & Expiry-Aware Simulation (FEFO Integration):** Extend the Monte Carlo engine to track batch-level shelf life (`EXPIRY_DATE`), penalizing holding costs when high safety stock risks expiration—connecting directly to the **MediStock** database schema.
3. **Conformal Prediction Intervals:** Apply distribution-free **Conformal Prediction** to tighten the 95% intervals for intermittent, heavy-tailed drugs like `R03` (`82.7%` -> `95.0%` nominal coverage).
4. **Interactive Decision Dashboard:** Deploy a **Streamlit** web interface where pharmacy managers can adjust lead-time parameters, holding costs, and target service levels in real time.

---


---


## 🚀 How to Run Locally

1. **Clone the repository:**
   ```bash
   git clone https://github.com
   cd pharma-supply-chain-probabilistic-forecasting
   ```

2. **Create and activate the virtual environment:**
   ```bash
   python -m venv venv
   # Windows (PowerShell):
   .\venv\Scripts\Activate.ps1
   # Mac / Linux:
   source venv/bin/activate
   ```

3. **Install dependencies:**
   ```bash
   pip install -r requirements.txt
   ```

4. **Run the notebooks in numerical order (`01` → `04`)** using VS Code or Jupyter Notebook.
