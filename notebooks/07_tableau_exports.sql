-- Databricks notebook source
-- MAGIC %md
-- MAGIC # 07 Tableau exports
-- MAGIC Five CSVs for the Tableau Public dashboard. Runs after 06. Downloaded from each cell's result table.

-- COMMAND ----------

SELECT price_date, year, brent_usd, wti_usd, spread_usd, wti_negative_flag
FROM crude_oil_analytics.silver.brent_wti_spread
WHERE price_date >= '2000-01-01'
ORDER BY price_date;

-- COMMAND ----------

SELECT * FROM crude_oil_analytics.gold.event_annotations ORDER BY event_date;

-- COMMAND ----------

SELECT
  year,
  china_india_consumption_twh,
  g7_consumption_twh,
  ROUND(100 * china_india_consumption_twh / FIRST_VALUE(china_india_consumption_twh) OVER (ORDER BY year), 1) AS china_india_index_2000,
  ROUND(100 * g7_consumption_twh          / FIRST_VALUE(g7_consumption_twh)          OVER (ORDER BY year), 1) AS g7_index_2000
FROM crude_oil_analytics.gold.demand_shift
ORDER BY year;

-- COMMAND ----------

SELECT
  target_month,
  method,
  ROUND(forecast, 2)          AS forecast_usd,
  ROUND(actual, 2)            AS actual_usd,
  ROUND(origin_price, 2)      AS origin_price_usd,
  ROUND(forecast - actual, 2) AS error_usd,
  CASE WHEN YEAR(target_month) <= 2025 THEN '2023 to 2025' ELSE '2026' END AS sub_period
FROM crude_oil_analytics.gold.forecast_results
WHERE split = 'test'
ORDER BY target_month, method;

-- COMMAND ----------

SELECT
  CAST(LEFT(period, 1) AS INT) AS period_order,
  SUBSTRING(period, 5)         AS period,
  method, months, mae_usd, rmse_usd, mape_pct, direction_pct, actual_up_pct
FROM crude_oil_analytics.gold.forecast_metrics
ORDER BY period_order, mae_usd;

-- COMMAND ----------
