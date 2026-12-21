-- 01_staging_and_dq.sql
-- Warstwa staging + bramka jakości danych (Data Quality Gate) dla Projektu #1

-- 1. Czyszczenie wymiaru MPK
CREATE OR REPLACE VIEW stg_cost_centers AS
SELECT
    UPPER(TRIM(cost_center_id)) AS cost_center_id,
    TRIM(cost_center_name) AS cost_center_name,
    TRIM(bu_segment) AS bu_segment,
    UPPER(TRIM(cost_type)) AS cost_type,
    TRIM(owner_role) AS owner_role
FROM read_csv_auto('data/synthetic/cost_centers_dim.csv', header = TRUE);

-- 2. Indeks miesięczny (FX / makro)
CREATE OR REPLACE VIEW stg_fx_index AS
SELECT
    TRIM(period_id) AS period_id,
    CAST(plan_index AS DECIMAL(10, 4)) AS plan_index,
    CAST(actual_index AS DECIMAL(10, 4)) AS actual_index,
    CAST(is_estimated_flag AS INTEGER) AS is_estimated_flag
FROM read_csv_auto('data/synthetic/fx_index_monthly.csv', header = TRUE);

-- 3. Rejestr wykonania z flagami DQ (bez cichego gubienia rekordów)
CREATE OR REPLACE VIEW stg_actuals_flagged AS
WITH raw_ledger AS (
    SELECT
        TRIM(entry_id) AS entry_id,
        TRIM(period_id) AS period_id,
        CAST(posting_date AS DATE) AS posting_date,
        cost_center_id AS raw_cost_center_id,
        UPPER(TRIM(cost_center_id)) AS cost_center_id,
        UPPER(TRIM(account_code)) AS account_code,
        CAST(volume_units AS DECIMAL(18, 2)) AS volume_units,
        CAST(unit_price_pln AS DECIMAL(18, 2)) AS unit_price_pln,
        CAST(amount_pln AS DECIMAL(18, 2)) AS amount_pln,
        UPPER(TRIM(source_system)) AS source_system,
        UPPER(TRIM(revision_flag)) AS revision_flag
    FROM read_csv_auto('data/synthetic/actuals_ledger.csv', header = TRUE)
),
deduped AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY entry_id
            ORDER BY
                CASE WHEN amount_pln IS NOT NULL THEN 0 ELSE 1 END,
                CASE WHEN revision_flag = 'ADJ' THEN 0 ELSE 1 END,
                posting_date DESC
        ) AS rn_entry,
        COUNT(*) OVER (PARTITION BY entry_id) AS entry_dup_count
    FROM raw_ledger
)
SELECT
    entry_id,
    period_id,
    posting_date,
    cost_center_id,
    account_code,
    volume_units,
    unit_price_pln,
    amount_pln,
    source_system,
    revision_flag,
    rn_entry,
    entry_dup_count,
    CASE WHEN raw_cost_center_id <> cost_center_id THEN 1 ELSE 0 END AS dq_whitespace_flag,
    CASE WHEN entry_dup_count > 1 THEN 1 ELSE 0 END AS dq_duplicate_flag,
    CASE WHEN amount_pln IS NULL THEN 1 ELSE 0 END AS dq_null_amount_flag,
    CASE WHEN amount_pln < 0 THEN 1 ELSE 0 END AS dq_negative_amount_flag,
    CASE
        WHEN amount_pln IS NULL THEN 'CRITICAL_NULL_AMOUNT'
        WHEN amount_pln < 0 THEN 'REVIEW_NEGATIVE_AMOUNT'
        WHEN entry_dup_count > 1 THEN 'WARN_DUPLICATE_ENTRY'
        WHEN raw_cost_center_id <> cost_center_id THEN 'WARN_WHITESPACE_KEY'
        ELSE 'OK'
    END AS dq_status
FROM deduped;

-- 4. Rejestr wyjątków DQ (do zakładki Close Readiness w Power BI)
CREATE OR REPLACE VIEW dq_actuals_exceptions AS
SELECT *
FROM stg_actuals_flagged
WHERE dq_status <> 'OK';

-- 5. Czysty rejestr wykonania do dalszych etapów (bez duplikatów i bez NULL w kwocie)
CREATE OR REPLACE VIEW stg_actuals_clean AS
SELECT
    entry_id,
    period_id,
    posting_date,
    cost_center_id,
    account_code,
    volume_units,
    unit_price_pln,
    amount_pln,
    source_system,
    revision_flag,
    dq_whitespace_flag,
    dq_negative_amount_flag
FROM stg_actuals_flagged
WHERE rn_entry = 1
  AND amount_pln IS NOT NULL;

-- 6. Ostatnia zatwierdzona rewizja budżetu / Rolling Forecast na (okres, MPK, wersja)
CREATE OR REPLACE VIEW stg_budget_latest AS
WITH ranked_versions AS (
    SELECT
        TRIM(period_id) AS period_id,
        UPPER(TRIM(cost_center_id)) AS cost_center_id,
        UPPER(TRIM(version_code)) AS version_code,
        CAST(revision_no AS INTEGER) AS revision_no,
        CAST(posted_at AS TIMESTAMP) AS posted_at,
        CAST(budget_pln AS DECIMAL(18, 2)) AS budget_pln,
        CAST(forecast_pln AS DECIMAL(18, 2)) AS forecast_pln,
        ROW_NUMBER() OVER (
            PARTITION BY TRIM(period_id), UPPER(TRIM(cost_center_id)), UPPER(TRIM(version_code))
            ORDER BY CAST(revision_no AS INTEGER) DESC, CAST(posted_at AS TIMESTAMP) DESC
        ) AS rn_ver
    FROM read_csv_auto('data/synthetic/budget_versions.csv', header = TRUE)
)
SELECT
    period_id,
    cost_center_id,
    version_code,
    revision_no,
    posted_at,
    budget_pln,
    forecast_pln
FROM ranked_versions
WHERE rn_ver = 1;
