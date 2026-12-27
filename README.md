# fpa-rolling-forecast-variance-engine

End-to-end FP&A variance & rolling forecast engine in SQL built on a synthetic 40k-row PLN ledger with data quality gates and window functions.

## Repository Structure
- `data/synthetic/`
  - `actuals_ledger.csv` — synthetic actuals transactions in PLN
  - `budget_versions.csv` — budget baseline and forecast versions
  - `cost_centers_dim.csv` — cost center dimension table
  - `fx_index_monthly.csv` — monthly FX index reference data
- `sql/`
  - `01_staging_and_dq.sql` — staging layer and data quality gates (validation checks before reporting)
  - `02_rolling_forecast_wf.sql` — rolling forecast and variance logic using SQL window functions

## Execution Order
1. Load the CSV files from `data/synthetic/`.
2. Run `sql/01_staging_and_dq.sql` to stage and validate the ledger data.
3. Run `sql/02_rolling_forecast_wf.sql` to compute rolling forecast and variance metrics.

## Key Technical Concepts
- **Data Quality Gates:** structured validation checks on synthetic financial ledger data prior to downstream modeling.
- **Window Functions:** `PARTITION BY`, `ORDER BY`, and explicit frame clauses (`ROWS BETWEEN ...`) for rolling calculations without losing row-level granularity.
- **FP&A Focus:** multi-version budgeting, cost center breakdown, and variance tracking across accounting periods.

## Roadmap
- Executive Power BI dashboard layer *(in progress)*.
