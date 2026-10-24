# Crude Oil Analytics Pipeline

A Databricks Medallion pipeline (Bronze, Silver, Gold) on EIA Brent and WTI spot prices, OPEC production and OWID country data, with an honest walk-forward test of 1-month-ahead Brent forecasts.

> Full write-up in progress: findings, results table, architecture diagram and dashboard link to follow.

Started as an individual project for Hult International Business School's AI & Big Data module (Jul 2026), then extended independently: new data source, rebuilt pipeline, forecast validation.

## Run order

| # | Notebook | Builds | Compute |
|---|---|---|---|
| 1 | `notebooks/01_bronze_ingest.sql` | Raw tables, loaded as delivered | SQL warehouse or serverless |
| 2 | `notebooks/02_silver_clean.sql` | Typed, filtered tables; unusual values flagged, not deleted | SQL warehouse or serverless |
| 3 | `notebooks/03_gold_aggregates.sql` | Annual KPIs, spread KPIs, producers, demand shift, event annotations | SQL warehouse or serverless |
| 4 | `notebooks/04_forecast_validation.sql` | Forecast spec, monthly series, baselines, AI_FORECAST walk-forward, model features, leakage audit | SQL warehouse (needed for AI_FORECAST) |
| 5 | `notebooks/05_custom_model.py` | Ridge regression, walk-forward | Serverless (Python) |
| 6 | `notebooks/06_evaluation.sql` | Metrics for every method on the test period | SQL warehouse or serverless |

Each notebook only reads tables written by earlier ones, so the pipeline rebuilds from the raw files in one pass. Data sources, licences and download steps are in [`data/README.md`](data/README.md).

## Author

Aditya Yeleswarapu · [LinkedIn](https://www.linkedin.com/in/aditya-yeleswarapu) · [GitHub](https://github.com/YeleswarapuAditya)
