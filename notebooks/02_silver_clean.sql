-- Databricks notebook source
-- MAGIC %md
-- MAGIC # 02 Silver clean
-- MAGIC Typed, filtered tables built from Bronze. Nothing is deleted silently: unusual values are flagged.

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.silver.brent_prices AS
SELECT
  Date         AS price_date,
  YEAR(Date)   AS year,
  MONTH(Date)  AS month,
  Price        AS brent_usd,
  CASE
    WHEN Price > 100 THEN 'High (over 100 USD)'
    WHEN Price > 60  THEN 'Medium (60 to 100 USD)'
    ELSE                  'Low (under 60 USD)'
  END AS price_regime
FROM crude_oil_analytics.bronze.raw_brent_spot
WHERE Price IS NOT NULL;

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.silver.wti_prices AS
SELECT
  Date         AS price_date,
  YEAR(Date)   AS year,
  MONTH(Date)  AS month,
  Price        AS wti_usd,
  Price < 0    AS is_negative_price
FROM crude_oil_analytics.bronze.raw_wti_spot
WHERE Price IS NOT NULL;

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.silver.brent_wti_spread AS
SELECT
  b.price_date,
  b.year,
  b.month,
  b.brent_usd,
  w.wti_usd,
  ROUND(b.brent_usd - w.wti_usd, 2) AS spread_usd,
  CASE
    WHEN b.brent_usd - w.wti_usd > 8 THEN 'Large Arbitrage (over 8 USD)'
    WHEN b.brent_usd - w.wti_usd < 0 THEN 'WTI Premium (Unusual)'
    ELSE                                  'Normal Spread'
  END AS spread_signal,
  w.is_negative_price AS wti_negative_flag,
  b.price_regime
FROM crude_oil_analytics.silver.brent_prices b
INNER JOIN crude_oil_analytics.silver.wti_prices w
  ON b.price_date = w.price_date;

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.silver.opec_production AS
SELECT
  CAST(Date AS DATE)              AS month_start,
  YEAR(CAST(Date AS DATE))        AS year,
  MONTH(CAST(Date AS DATE))       AS month,
  opec_oil_production_mbd         AS opec_total_mbd
FROM crude_oil_analytics.bronze.raw_opec
WHERE opec_oil_production_mbd IS NOT NULL;

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.silver.country_oil AS
SELECT
  country,
  iso_code,
  year,
  CAST(population          AS DOUBLE) AS population,
  CAST(gdp                 AS DOUBLE) AS gdp_usd,
  CAST(oil_production      AS DOUBLE) AS oil_production_twh,
  CAST(oil_consumption     AS DOUBLE) AS oil_consumption_twh,
  CAST(oil_share_energy    AS DOUBLE) AS oil_share_of_energy_pct,
  CAST(oil_prod_change_pct AS DOUBLE) AS oil_prod_yoy_pct,
  CASE
    WHEN country IN ('Saudi Arabia','Iraq','United Arab Emirates','Iran',
                     'Kuwait','Venezuela','Nigeria','Libya','Algeria',
                     'Gabon','Equatorial Guinea','Congo')
      THEN 'OPEC Member'
    WHEN country IN ('Russia','United States','Canada','Norway',
                     'Brazil','Mexico','Kazakhstan')
      THEN 'Non-OPEC Major'
    ELSE 'Other'
  END AS producer_group
FROM crude_oil_analytics.bronze.raw_energy
WHERE (oil_production IS NOT NULL OR oil_consumption IS NOT NULL)
  AND year >= 2000
  AND iso_code IS NOT NULL;

-- COMMAND ----------

SELECT 'brent_prices' AS tbl, COUNT(*) AS row_count, CAST(MIN(price_date) AS STRING) AS first_value, CAST(MAX(price_date) AS STRING) AS last_value FROM crude_oil_analytics.silver.brent_prices
UNION ALL SELECT 'wti_prices', COUNT(*), CAST(MIN(price_date) AS STRING), CAST(MAX(price_date) AS STRING) FROM crude_oil_analytics.silver.wti_prices
UNION ALL SELECT 'wti_negative_days', COUNT(*), CAST(MIN(price_date) AS STRING), CAST(MAX(price_date) AS STRING) FROM crude_oil_analytics.silver.wti_prices WHERE is_negative_price
UNION ALL SELECT 'spread', COUNT(*), CAST(MIN(spread_usd) AS STRING), CAST(MAX(spread_usd) AS STRING) FROM crude_oil_analytics.silver.brent_wti_spread
UNION ALL SELECT 'opec', COUNT(*), CAST(MIN(month_start) AS STRING), CAST(MAX(month_start) AS STRING) FROM crude_oil_analytics.silver.opec_production
UNION ALL SELECT 'country_oil', COUNT(*), CAST(COUNT(DISTINCT country) AS STRING), CAST(MAX(year) AS STRING) FROM crude_oil_analytics.silver.country_oil;
