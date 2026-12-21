-- 02_rolling_forecast_wf.sql
-- Silnik analityczny FP&A: funkcje okna (YTD, Rolling 3M, MoM, YoY, Variance vs BUD/RF)

CREATE OR REPLACE VIEW mart_fpa_monthly_variance AS
WITH monthly_actuals AS (
    SELECT
        period_id,
        cost_center_id,
        SUM(amount_pln) AS actual_pln,
        SUM(volume_units) AS total_volume_units,
        COUNT(*) AS tx_count
    FROM stg_actuals_clean
    GROUP BY period_id, cost_center_id
),
budget_pivot AS (
    SELECT
        period_id,
        cost_center_id,
        MAX(CASE WHEN version_code = 'BUD' THEN budget_pln END) AS budget_pln,
        MAX(CASE WHEN version_code = 'RF3' THEN forecast_pln END) AS rf3_pln,
        MAX(CASE WHEN version_code = 'RF2' THEN forecast_pln END) AS rf2_pln,
        MAX(CASE WHEN version_code = 'RF1' THEN forecast_pln END) AS rf1_pln
    FROM stg_budget_latest
    GROUP BY period_id, cost_center_id
),
base AS (
    SELECT
        a.period_id,
        CAST(SUBSTRING(a.period_id, 1, 4) AS INTEGER) AS fiscal_year,
        CAST(SUBSTRING(a.period_id, 6, 2) AS INTEGER) AS fiscal_month,
        a.cost_center_id,
        c.cost_center_name,
        c.bu_segment,
        c.cost_type,
        c.owner_role,
        a.actual_pln,
        COALESCE(b.budget_pln, 0) AS budget_pln,
        COALESCE(b.rf3_pln, b.rf2_pln, b.rf1_pln, b.budget_pln, 0) AS latest_forecast_pln,
        a.total_volume_units,
        a.tx_count,
        f.plan_index,
        f.actual_index,
        f.is_estimated_flag
    FROM monthly_actuals a
    LEFT JOIN budget_pivot b
        ON a.period_id = b.period_id
       AND a.cost_center_id = b.cost_center_id
    LEFT JOIN stg_cost_centers c
        ON a.cost_center_id = c.cost_center_id
    LEFT JOIN stg_fx_index f
        ON a.period_id = f.period_id
),
window_calcs AS (
    SELECT
        *,
        -- Odchylenia bieżącego miesiąca
        ROUND(actual_pln - budget_pln, 2) AS var_vs_budget_pln,
        ROUND(
            CASE WHEN budget_pln = 0 THEN NULL
                 ELSE (actual_pln - budget_pln) / budget_pln * 100
            END, 2
        ) AS var_vs_budget_pct,
        ROUND(actual_pln - latest_forecast_pln, 2) AS var_vs_rf_pln,

        -- Narastająco YTD (partycja: MPK + rok)
        SUM(actual_pln) OVER (
            PARTITION BY cost_center_id, fiscal_year
            ORDER BY period_id
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS actual_ytd_pln,
        SUM(budget_pln) OVER (
            PARTITION BY cost_center_id, fiscal_year
            ORDER BY period_id
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS budget_ytd_pln,

        -- Krocząca suma i średnia 3-miesięczna (Rolling 3M)
        SUM(actual_pln) OVER (
            PARTITION BY cost_center_id
            ORDER BY period_id
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) AS actual_rolling_3m_pln,
        AVG(actual_pln) OVER (
            PARTITION BY cost_center_id
            ORDER BY period_id
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) AS actual_rolling_3m_avg_pln,

        -- Dynamika MoM i YoY
        LAG(actual_pln, 1) OVER (
            PARTITION BY cost_center_id
            ORDER BY period_id
        ) AS actual_prev_month_pln,
        LAG(actual_pln, 12) OVER (
            PARTITION BY cost_center_id
            ORDER BY period_id
        ) AS actual_prev_year_pln
    FROM base
)
SELECT
    *,
    ROUND(actual_ytd_pln - budget_ytd_pln, 2) AS var_ytd_vs_budget_pln,
    ROUND(
        CASE WHEN COALESCE(actual_prev_month_pln, 0) = 0 THEN NULL
             ELSE (actual_pln - actual_prev_month_pln) / actual_prev_month_pln * 100
        END, 2
    ) AS mom_pct,
    ROUND(
        CASE WHEN COALESCE(actual_prev_year_pln, 0) = 0 THEN NULL
             ELSE (actual_pln - actual_prev_year_pln) / actual_prev_year_pln * 100
        END, 2
    ) AS yoy_pct
FROM window_calcs
ORDER BY cost_center_id, period_id;
