# fpa-rolling-forecast-variance-engine

End-to-end FP&A variance & rolling forecast engine in SQL built on a synthetic 40k-row PLN ledger with data quality gates and window functions.

## Repository Structure
- `sql/02_rolling_forecast_wf.sql` — core SQL logic using window functions for rolling forecast calculations and period-over-period comparisons.
- `data/synthetic/` — synthetic 40k-row PLN ledger (`FactActuals`, `FactBudget`) used to test and validate transformations.

## Key Technical Concepts
- **Window Functions:** `PARTITION BY`, `ORDER BY`, and explicit frame clauses (`ROWS BETWEEN ...`) for rolling calculations without losing row-level granularity.
- **Data Quality Gates:** structured validation checks on synthetic financial ledger data prior to reporting.
- **FP&A Focus:** rolling forecast modeling and variance tracking across cost centers and accounting periods.

## Roadmap
- Executive Power BI dashboard layer *(in progress)*.
