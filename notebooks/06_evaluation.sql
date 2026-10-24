-- Databricks notebook source
-- MAGIC %md # 06 Evaluation: Runs last. Scores every method in forecast_results on the test period.

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.gold.forecast_metrics AS
WITH test AS (
  SELECT *,
         CASE WHEN YEAR(target_month) <= 2025 THEN '2 | 2023 to 2025' ELSE '3 | 2026 (Jan to Sep)' END AS sub_period
  FROM crude_oil_analytics.gold.forecast_results
  WHERE split = 'test'
),
periods AS (
  SELECT *, '1 | Full (Jan 2023 to Sep 2026)' AS period FROM test
  UNION ALL
  SELECT *, sub_period FROM test
)
SELECT
  period,
  method,
  COUNT(*)                                                   AS months,
  ROUND(AVG(ABS(forecast - actual)), 2)                      AS mae_usd,
  ROUND(SQRT(AVG(POWER(forecast - actual, 2))), 2)           AS rmse_usd,
  ROUND(100 * AVG(ABS(forecast - actual) / actual), 2)       AS mape_pct,
  ROUND(100 * AVG(
    CASE WHEN SIGN(forecast - origin_price) <> 0 THEN
      CASE WHEN SIGN(forecast - origin_price) = SIGN(actual - origin_price) THEN 1.0 ELSE 0.0 END
    END), 1)                                                 AS direction_pct,
  ROUND(100 * AVG(CASE WHEN actual > origin_price THEN 1.0 ELSE 0.0 END), 1) AS actual_up_pct
FROM periods
GROUP BY period, method
ORDER BY period, mae_usd;

-- COMMAND ----------

SELECT * FROM crude_oil_analytics.gold.forecast_metrics;

-- COMMAND ----------

SELECT
  SUM(CASE WHEN forecast < origin_price THEN 1 ELSE 0 END)                              AS predicted_down,
  SUM(CASE WHEN forecast > origin_price THEN 1 ELSE 0 END)                              AS predicted_up,
  SUM(CASE WHEN forecast < origin_price AND actual < origin_price THEN 1 ELSE 0 END)    AS down_calls_right,
  SUM(CASE WHEN forecast > origin_price AND actual > origin_price THEN 1 ELSE 0 END)    AS up_calls_right
FROM crude_oil_analytics.gold.forecast_results
WHERE method = 'ai_forecast_v1' AND split = 'test';