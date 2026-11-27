-- ============================================================================
-- PHARMACEUTICAL SUPPLY CHAIN RELATIONAL SCHEMA & ANALYTICAL QUERIES
-- Compatible with SQLite 3.25+ (PRAGMA foreign_keys = ON) & PostgreSQL / MySQL
-- ============================================================================

PRAGMA foreign_keys = ON;

-- ----------------------------------------------------------------------------
-- PART A: DDL — RELATIONAL TABLE CREATION WITH PRIMARY & FOREIGN KEYS
-- ----------------------------------------------------------------------------

-- 1. Dimension Table: ATC Anatomical Therapeutic Chemical Drug Categories
CREATE TABLE IF NOT EXISTS atc_categories (
    atc_code VARCHAR(10) PRIMARY KEY,
    therapeutic_class VARCHAR(100) NOT NULL,
    common_examples VARCHAR(100),
    abc_priority_tier VARCHAR(20) DEFAULT 'Pending',
    target_service_level DECIMAL(4,2) DEFAULT 0.95
);

-- 2. Dimension Table: Pharmacy Operating Calendar
CREATE TABLE IF NOT EXISTS calendar_dates (
    date_id VARCHAR(15) PRIMARY KEY,      -- Format: M/D/YYYY (from datum)
    sales_year INT NOT NULL,
    sales_month INT NOT NULL,
    weekday_name VARCHAR(15) NOT NULL,
    operating_hours INT NOT NULL,
    is_closed_day BOOLEAN NOT NULL DEFAULT 0
);

-- 3. Fact Table: Normalized Daily Dispensing Transactions (Linked via Foreign Keys)
CREATE TABLE IF NOT EXISTS daily_dispensing (
    record_id INTEGER PRIMARY KEY AUTOINCREMENT,
    date_id VARCHAR(15) NOT NULL,
    atc_code VARCHAR(10) NOT NULL,
    units_dispensed DECIMAL(10, 4) NOT NULL CHECK (units_dispensed >= 0),
    FOREIGN KEY (date_id) REFERENCES calendar_dates(date_id) ON DELETE CASCADE,
    FOREIGN KEY (atc_code) REFERENCES atc_categories(atc_code) ON DELETE RESTRICT
);

-- 4. Fact Table: Normalized Weekly Aggregated Demand
CREATE TABLE IF NOT EXISTS weekly_dispensing (
    week_id INTEGER PRIMARY KEY AUTOINCREMENT,
    week_ending_date VARCHAR(15) NOT NULL,
    atc_code VARCHAR(10) NOT NULL,
    weekly_units DECIMAL(10, 4) NOT NULL CHECK (weekly_units >= 0),
    FOREIGN KEY (atc_code) REFERENCES atc_categories(atc_code) ON DELETE RESTRICT
);

-- Populate Master ATC Dimension Table
INSERT OR IGNORE INTO atc_categories (atc_code, therapeutic_class, common_examples, target_service_level) VALUES
('M01AB', 'Anti-inflammatory & Antirheumatic (Acetic Acid)', 'Diclofenac, Indomethacin', 0.95),
('M01AE', 'Anti-inflammatory & Antirheumatic (Propionic Acid)', 'Ibuprofen, Naproxen', 0.95),
('N02BA', 'Other Analgesics & Antipyretics (Salicylic Acid)', 'Aspirin', 0.95),
('N02BE', 'Other Analgesics & Antipyretics (Pyrazolones/Anilides)', 'Paracetamol / Acetaminophen', 0.99),
('N05B',  'Psycholeptics (Anxiolytics)', 'Diazepam, Alprazolam', 0.98),
('N05C',  'Psycholeptics (Hypnotics & Sedatives)', 'Zolpidem, Midazolam', 0.95),
('R03',   'Drugs for Obstructive Airway Diseases (Respiratory)', 'Salbutamol, Budesonide', 0.99),
('R06',   'Antihistamines for Systemic Use', 'Cetirizine, Loratadine', 0.95);


-- ----------------------------------------------------------------------------
-- PART B: BASIC SQL QUERIES (Filtering, Joins, Aggregations & Having)
-- ----------------------------------------------------------------------------

-- BASIC QUERY 1: Store Closure & Partial Operating Day Audit
SELECT 
    date_id,
    sales_year,
    sales_month,
    weekday_name,
    operating_hours,
    CASE 
        WHEN is_closed_day = 1 THEN 'Full Store Closure'
        WHEN operating_hours < 276 THEN 'Partial Operating Day'
        ELSE 'Normal Day'
    END AS status
FROM calendar_dates
WHERE is_closed_day = 1 OR operating_hours < 276
ORDER BY sales_year, sales_month;

-- BASIC QUERY 2: Total & Average Dispensing Joined with ATC Therapeutic Class
SELECT 
    a.atc_code,
    a.therapeutic_class,
    COUNT(d.record_id) AS active_days,
    ROUND(SUM(d.units_dispensed), 2) AS total_units_sold,
    ROUND(AVG(d.units_dispensed), 2) AS avg_daily_units,
    ROUND(MAX(d.units_dispensed), 2) AS max_single_day_spike
FROM daily_dispensing d
INNER JOIN atc_categories a ON d.atc_code = a.atc_code
INNER JOIN calendar_dates c ON d.date_id = c.date_id
WHERE c.is_closed_day = 0
GROUP BY a.atc_code, a.therapeutic_class
ORDER BY total_units_sold DESC;

-- BASIC QUERY 3: High-Volume Respiratory Surge Days (Filtering with HAVING / WHERE)
SELECT 
    c.date_id,
    c.sales_year,
    c.sales_month,
    c.weekday_name,
    ROUND(d.units_dispensed, 2) AS r03_units_dispensed
FROM daily_dispensing d
INNER JOIN calendar_dates c ON d.date_id = c.date_id
WHERE d.atc_code = 'R03' 
  AND d.units_dispensed >= 30.0
ORDER BY d.units_dispensed DESC;


-- ----------------------------------------------------------------------------
-- PART C: ADVANCED SQL QUERIES (CTEs, Window Functions, LAG & Pareto Analysis)
-- ----------------------------------------------------------------------------

-- ADVANCED QUERY 4: ABC Pareto Inventory Classification (Cumulative Volume Share)
WITH category_volume AS (
    SELECT 
        a.atc_code,
        a.therapeutic_class,
        SUM(d.units_dispensed) AS total_units
    FROM daily_dispensing d
    JOIN atc_categories a ON d.atc_code = a.atc_code
    GROUP BY a.atc_code, a.therapeutic_class
),
pareto_calc AS (
    SELECT 
        atc_code,
        therapeutic_class,
        ROUND(total_units, 1) AS total_units,
        ROUND(total_units * 100.0 / SUM(total_units) OVER (), 2) AS share_pct,
        ROUND(SUM(total_units) OVER (ORDER BY total_units DESC) * 100.0 / SUM(total_units) OVER (), 2) AS cumulative_pct
    FROM category_volume
)
SELECT 
    atc_code,
    therapeutic_class,
    total_units,
    share_pct,
    cumulative_pct,
    CASE 
        WHEN cumulative_pct <= 80.0 THEN 'Class A (Tightest ROP Control)'
        WHEN cumulative_pct <= 95.0 THEN 'Class B (Moderate Control)'
        ELSE 'Class C (Low Velocity)'
    END AS abc_tier
FROM pareto_calc;

-- ADVANCED QUERY 5: 7-Day Rolling Moving Average & Volatility Window Function
SELECT 
    d.atc_code,
    c.date_id,
    c.sales_year,
    c.sales_month,
    ROUND(d.units_dispensed, 2) AS actual_daily,
    ROUND(AVG(d.units_dispensed) OVER (
        PARTITION BY d.atc_code 
        ORDER BY d.record_id 
        ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
    ), 2) AS rolling_7d_avg
FROM daily_dispensing d
JOIN calendar_dates c ON d.date_id = c.date_id
WHERE d.atc_code IN ('N02BE', 'R03')
ORDER BY d.atc_code, d.record_id;

-- ADVANCED QUERY 6: Year-over-Year (YoY) Monthly Growth via LAG() Window Function
WITH monthly_totals AS (
    SELECT 
        d.atc_code,
        c.sales_year,
        c.sales_month,
        ROUND(SUM(d.units_dispensed), 2) AS monthly_units
    FROM daily_dispensing d
    JOIN calendar_dates c ON d.date_id = c.date_id
    GROUP BY d.atc_code, c.sales_year, c.sales_month
)
SELECT 
    atc_code,
    sales_year,
    sales_month,
    monthly_units,
    LAG(monthly_units, 12) OVER (PARTITION BY atc_code ORDER BY sales_year, sales_month) AS prev_year_units,
    ROUND(
        ((monthly_units - LAG(monthly_units, 12) OVER (PARTITION BY atc_code ORDER BY sales_year, sales_month)) /
        NULLIF(LAG(monthly_units, 12) OVER (PARTITION BY atc_code ORDER BY sales_year, sales_month), 0)) * 100, 2
    ) AS yoy_growth_pct
FROM monthly_totals
WHERE atc_code = 'N02BE'
ORDER BY sales_year, sales_month;
