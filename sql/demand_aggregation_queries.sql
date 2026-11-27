-- ============================================================================
-- Pharmaceutical Supply Chain: SQL Data Extraction, Audit & Feature Engineering
-- Compatible with SQLite 3.25+ & DuckDB
-- Source Tables: `daily_sales` (from salesdaily.csv), `weekly_sales` (from salesweekly.csv)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- QUERY 1: Store Closure & Partial-Day Anomaly Audit
-- Identifies days with zero dispensing across all 8 ATC classes or partial operating hours
-- ----------------------------------------------------------------------------
SELECT 
    datum,
    Year,
    Month,
    "Weekday Name" AS weekday_name,
    Hour AS operating_hours_metric,
    ROUND(M01AB + M01AE + N02BA + N02BE + N05B + N05C + R03 + R06, 2) AS total_units_dispensed,
    CASE 
        WHEN (M01AB + M01AE + N02BA + N02BE + N05B + N05C + R03 + R06) = 0 THEN 'Full Store Closure (Zero Sales)'
        WHEN Hour < 276 THEN 'Partial Operating Day'
        ELSE 'Normal Operating Day'
    END AS day_status
FROM daily_sales
WHERE (M01AB + M01AE + N02BA + N02BE + N05B + N05C + R03 + R06) = 0
   OR Hour < 276
ORDER BY Year, Month, datum;


-- ----------------------------------------------------------------------------
-- QUERY 2: ATC Drug Category Summary & Volatility (Coefficient of Variation)
-- Compares mean daily volume, standard deviation, and zero-demand frequency across categories
-- ----------------------------------------------------------------------------
WITH unpivoted_sales AS (
    SELECT 'M01AB (Anti-inflammatory Acetic Acid)' AS atc_category, M01AB AS qty FROM daily_sales WHERE Hour = 276
    UNION ALL
    SELECT 'M01AE (Anti-inflammatory Propionic Acid)', M01AE FROM daily_sales WHERE Hour = 276
    UNION ALL
    SELECT 'N02BA (Salicylic Acid Analgesics)', N02BA FROM daily_sales WHERE Hour = 276
    UNION ALL
    SELECT 'N02BE (Pyrazolones & Anilides / Paracetamol)', N02BE FROM daily_sales WHERE Hour = 276
    UNION ALL
    SELECT 'N05B (Anxiolytics)', N05B FROM daily_sales WHERE Hour = 276
    UNION ALL
    SELECT 'N05C (Hypnotics & Sedatives)', N05C FROM daily_sales WHERE Hour = 276
    UNION ALL
    SELECT 'R03 (Obstructive Airway / Respiratory)', R03 FROM daily_sales WHERE Hour = 276
    UNION ALL
    SELECT 'R06 (Systemic Antihistamines)', R06 FROM daily_sales WHERE Hour = 276
)
SELECT 
    atc_category,
    COUNT(*) AS active_days,
    ROUND(AVG(qty), 2) AS mean_daily_demand,
    ROUND(SQRT(AVG(qty * qty) - AVG(qty) * AVG(qty)), 2) AS std_daily_demand,
    ROUND(SQRT(AVG(qty * qty) - AVG(qty) * AVG(qty)) / NULLIF(AVG(qty), 0), 3) AS coeff_of_variation,
    SUM(CASE WHEN qty = 0 THEN 1 ELSE 0 END) AS zero_sale_days,
    ROUND(MAX(qty), 2) AS peak_daily_demand
FROM unpivoted_sales
GROUP BY atc_category
ORDER BY mean_daily_demand DESC;


-- ----------------------------------------------------------------------------
-- QUERY 3: Day-of-Week Dispensing Seasonality (Excluding Full Store Closures)
-- Quantifies weekday vs. weekend demand shifts for pharmacy staffing & reordering
-- ----------------------------------------------------------------------------
SELECT 
    "Weekday Name" AS weekday_name,
    COUNT(*) AS sample_days,
    ROUND(AVG(N02BE), 2) AS avg_analgesics_N02BE,
    ROUND(AVG(R03), 2) AS avg_respiratory_R03,
    ROUND(AVG(R06), 2) AS avg_antihistamines_R06,
    ROUND(AVG(M01AB + M01AE + N02BA + N02BE + N05B + N05C + R03 + R06), 2) AS avg_total_basket
FROM daily_sales
WHERE (M01AB + M01AE + N02BA + N02BE + N05B + N05C + R03 + R06) > 0
GROUP BY "Weekday Name"
ORDER BY avg_total_basket DESC;


-- ----------------------------------------------------------------------------
-- QUERY 4: Monthly Seasonal Index & Year-over-Year (YoY) Demand Growth
-- Uses SQL Window Functions (LAG) to compute YoY percentage growth by month
-- ----------------------------------------------------------------------------
WITH monthly_agg AS (
    SELECT 
        Year,
        Month,
        ROUND(SUM(N02BE), 2) AS monthly_N02BE,
        ROUND(SUM(R03), 2) AS monthly_R03,
        ROUND(SUM(R06), 2) AS monthly_R06
    FROM daily_sales
    GROUP BY Year, Month
)
SELECT 
    Year,
    Month,
    monthly_N02BE,
    LAG(monthly_N02BE, 12) OVER (ORDER BY Year, Month) AS prev_year_N02BE,
    ROUND(
        ((monthly_N02BE - LAG(monthly_N02BE, 12) OVER (ORDER BY Year, Month)) / 
        NULLIF(LAG(monthly_N02BE, 12) OVER (ORDER BY Year, Month), 0)) * 100, 2
    ) AS yoy_growth_pct_N02BE,
    monthly_R03,
    monthly_R06
FROM monthly_agg
ORDER BY Year, Month;


-- ----------------------------------------------------------------------------
-- QUERY 5: Clean Time-Series Extraction with 7-Day Rolling Moving Average & Volatility
-- Generates the clean feature table exported for SARIMAX & Monte Carlo Simulation
-- ----------------------------------------------------------------------------
SELECT 
    datum,
    Year,
    Month,
    "Weekday Name" AS weekday_name,
    CASE WHEN (M01AB + M01AE + N02BA + N02BE + N05B + N05C + R03 + R06) = 0 THEN 1 ELSE 0 END AS is_closed_day,
    ROUND(N02BE, 3) AS N02BE_demand,
    ROUND(R03, 3) AS R03_demand,
    ROUND(R06, 3) AS R06_demand,
    ROUND(M01AB, 3) AS M01AB_demand,
    ROUND(AVG(N02BE) OVER (ORDER BY Year, Month, rowid ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 2) AS N02BE_7d_rolling_avg,
    ROUND(AVG(R03) OVER (ORDER BY Year, Month, rowid ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 2) AS R03_7d_rolling_avg
FROM daily_sales
ORDER BY rowid;


-- ----------------------------------------------------------------------------
-- QUERY 6: ABC Inventory Classification (Pareto 80/20 Volume Contribution)
-- Ranks ATC categories by cumulative % share of total pharmacy units dispensed
-- ----------------------------------------------------------------------------
WITH category_totals AS (
    SELECT 'N02BE (Paracetamol/Analgesics)' AS atc_category, SUM(N02BE) AS total_units FROM daily_sales
    UNION ALL SELECT 'N05B (Anxiolytics)', SUM(N05B) FROM daily_sales
    UNION ALL SELECT 'R03 (Respiratory/Asthma)', SUM(R03) FROM daily_sales
    UNION ALL SELECT 'M01AB (Anti-inflammatory Acetic)', SUM(M01AB) FROM daily_sales
    UNION ALL SELECT 'N02BA (Salicylic Analgesics)', SUM(N02BA) FROM daily_sales
    UNION ALL SELECT 'M01AE (Anti-inflammatory Propionic)', SUM(M01AE) FROM daily_sales
    UNION ALL SELECT 'R06 (Systemic Antihistamines)', SUM(R06) FROM daily_sales
    UNION ALL SELECT 'N05C (Hypnotics & Sedatives)', SUM(N05C) FROM daily_sales
),
ranked_categories AS (
    SELECT 
        atc_category,
        ROUND(total_units, 2) AS total_units,
        ROUND(total_units * 100.0 / SUM(total_units) OVER (), 2) AS pct_share,
        ROUND(SUM(total_units) OVER (ORDER BY total_units DESC) * 100.0 / SUM(total_units) OVER (), 2) AS cumulative_pct
    FROM category_totals
)
SELECT 
    atc_category,
    total_units,
    pct_share,
    cumulative_pct,
    CASE 
        WHEN cumulative_pct <= 80.0 THEN 'Class A (High Velocity - Tightest ROP)'
        WHEN cumulative_pct <= 95.0 THEN 'Class B (Moderate Velocity)'
        ELSE 'Class C (Slow Moving / Intermittent)'
    END AS abc_class
FROM ranked_categories
ORDER BY total_units DESC;


-- ----------------------------------------------------------------------------
-- QUERY 7: Demand Surge & Stockout Risk Event Detection (> 2.5x 14-Day Moving Avg)
-- Flags acute demand spikes where static reorder rules fail
-- ----------------------------------------------------------------------------
WITH rolling_baseline AS (
    SELECT 
        datum,
        Year,
        Month,
        R03 AS r03_daily,
        N02BE AS n02be_daily,
        AVG(R03) OVER (ORDER BY rowid ROWS BETWEEN 14 PRECEDING AND 1 PRECEDING) AS r03_14d_baseline,
        AVG(N02BE) OVER (ORDER BY rowid ROWS BETWEEN 14 PRECEDING AND 1 PRECEDING) AS n02be_14d_baseline
    FROM daily_sales
)
SELECT 
    datum,
    Year,
    Month,
    ROUND(r03_daily, 2) AS R03_actual,
    ROUND(r03_14d_baseline, 2) AS R03_14d_baseline,
    ROUND(r03_daily / NULLIF(r03_14d_baseline, 0), 2) AS R03_surge_ratio,
    ROUND(n02be_daily, 2) AS N02BE_actual,
    ROUND(n02be_14d_baseline, 2) AS N02BE_14d_baseline
FROM rolling_baseline
WHERE r03_14d_baseline > 0 
  AND (r03_daily / r03_14d_baseline) >= 2.5
ORDER BY R03_surge_ratio DESC
LIMIT 20;


-- ----------------------------------------------------------------------------
-- QUERY 8: Quarter-over-Quarter (QoQ) Seasonal Demand Matrix
-- Compares Q1 (Winter), Q2 (Spring), Q3 (Summer), Q4 (Autumn/Winter) demand
-- ----------------------------------------------------------------------------
SELECT 
    CASE 
        WHEN Month IN (1, 2, 3) THEN 'Q1 (Jan-Mar: Peak Winter)'
        WHEN Month IN (4, 5, 6) THEN 'Q2 (Apr-Jun: Spring Allergy)'
        WHEN Month IN (7, 8, 9) THEN 'Q3 (Jul-Sep: Summer Lull)'
        ELSE 'Q4 (Oct-Dec: Autumn/Winter Surge)'
    END AS quarter_season,
    COUNT(*) AS total_days,
    ROUND(AVG(N02BE), 2) AS avg_daily_N02BE,
    ROUND(AVG(R03), 2) AS avg_daily_R03,
    ROUND(AVG(R06), 2) AS avg_daily_R06,
    ROUND(AVG(M01AB), 2) AS avg_daily_M01AB
FROM daily_sales
WHERE (M01AB + M01AE + N02BA + N02BE + N05B + N05C + R03 + R06) > 0
GROUP BY quarter_season
ORDER BY avg_daily_N02BE DESC;


-- ----------------------------------------------------------------------------
-- QUERY 9: Empirical Lead-Time Demand Distribution (7-Day Rolling Sum)
-- Computes historical 7-day cumulative demand windows to benchmark Monte Carlo ROP
-- ----------------------------------------------------------------------------
WITH lead_time_windows AS (
    SELECT 
        datum,
        Year,
        SUM(N02BE) OVER (ORDER BY rowid ROWS BETWEEN CURRENT ROW AND 6 FOLLOWING) AS n02be_7d_lead_demand,
        SUM(R03) OVER (ORDER BY rowid ROWS BETWEEN CURRENT ROW AND 6 FOLLOWING) AS r03_7d_lead_demand,
        COUNT(*) OVER (ORDER BY rowid ROWS BETWEEN CURRENT ROW AND 6 FOLLOWING) AS window_days
    FROM daily_sales
)
SELECT 
    ROUND(AVG(n02be_7d_lead_demand), 2) AS mean_7d_demand_N02BE,
    ROUND(MAX(n02be_7d_lead_demand), 2) AS max_7d_demand_N02BE,
    ROUND(AVG(r03_7d_lead_demand), 2) AS mean_7d_demand_R03,
    ROUND(MAX(r03_7d_lead_demand), 2) AS max_7d_demand_R03
FROM lead_time_windows
WHERE window_days = 7;


-- ----------------------------------------------------------------------------
-- QUERY 10: Weekly Series Audit & Train/Test Split Tagging (weekly_sales table)
-- Prepares `salesweekly.csv` with chronological train vs. out-of-sample test labels
-- ----------------------------------------------------------------------------
SELECT 
    rowid AS week_index,
    datum AS week_ending_date,
    ROUND(N02BE, 2) AS N02BE_weekly,
    ROUND(R03, 2) AS R03_weekly,
    ROUND(R06, 2) AS R06_weekly,
    ROUND(M01AB, 2) AS M01AB_weekly,
    CASE 
        WHEN rowid <= (SELECT COUNT(*) - 52 FROM weekly_sales) THEN 'Train (Historical)'
        ELSE 'Test (Out-of-Sample 52 Weeks)'
    END AS validation_split
FROM weekly_sales
ORDER BY rowid;


