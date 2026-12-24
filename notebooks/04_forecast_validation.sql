-- Databricks notebook source
-- MAGIC %md
-- MAGIC # 04 Forecast validation
-- MAGIC
-- MAGIC ## Forecast specification (written before modelling, 24 Oct 2026)
-- MAGIC
-- MAGIC | Item | Choice | Reason |
-- MAGIC |---|---|---|
-- MAGIC | Data | EIA Europe Brent spot price FOB (RBRTE), daily, USD/bbl, file generated 21 Oct 2026 | Public domain, runs to 20 Oct 2026 |
-- MAGIC | Target | Monthly average Brent spot price (USD/bbl) | Matches how budgets and outlooks quote oil; smooths daily noise; no calendar gaps |
-- MAGIC | Horizon | 1 month ahead | Gives 45 separate test forecasts; pairs with a monthly target |
-- MAGIC | Forecast origin | Last trading day of month t, forecasting the average of month t+1 | Latest point with no overlap with the target month: uses all available information without seeing any of the answer |
-- MAGIC | Train period | Jan 2000 to Dec 2022 (276 months) | Same start as the Gold layer |
-- MAGIC | Test period | Jan 2023 to Sep 2026 (45 months) | Recent; covers a calm stretch (2023 to 2025) and a shock (2026). Oct 2026 excluded: data ends 20 Oct |
-- MAGIC | Evaluation | Walk-forward (expanding window): refit each month on all data up to the origin, forecast month t+1, then add month t+1 to training | Mirrors real use; every forecast is out of sample |
-- MAGIC | Baselines | Naive A: last daily price on the origin day. Naive B: average of month t. Drift: last price plus the average monthly change in the training window | Oil is close to a random walk. Naive A is the stronger baseline and the bar to beat |
-- MAGIC | Scoring | MAE and RMSE (USD/bbl), MAPE (%), directional accuracy (% of months where the predicted direction matches the actual) | Dollars for clarity, percentages so high-price months don't dominate, direction for decision use |
-- MAGIC | Reporting | Full test period, plus 2023 to 2025 and 2026 separately | Stops one shock year from hiding the overall result |
-- MAGIC | Leakage rule | Every input must be dated on or before the origin. Inputs released with a delay are lagged to their release date | Checked in step 6 |
-- MAGIC | Success | The model beats Naive A on MAE over the full test period. If it doesn't, the README says so | Decided now, so it can't be moved after seeing results |
-- MAGIC
-- MAGIC **Compute:** SQL warehouse (AI_FORECAST does not run on serverless notebook compute).

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Monthly series and time split
-- MAGIC One row per forecast: what was known on the origin day, and next month's actual average.

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.gold.brent_forecast_base AS
WITH monthly AS (
  SELECT
    TRUNC(price_date, 'MM')         AS month_start,
    AVG(brent_usd)                  AS month_avg,
    MAX(price_date)                 AS last_trading_day,
    MAX_BY(brent_usd, price_date)   AS last_price,
    COUNT(*)                        AS trading_days
  FROM crude_oil_analytics.silver.brent_prices
  WHERE price_date >= '2000-01-01'
  GROUP BY TRUNC(price_date, 'MM')
)
SELECT
  month_start                                          AS origin_month,
  last_trading_day                                     AS origin_date,
  last_price                                           AS naive_a,
  month_avg                                            AS naive_b,
  trading_days                                         AS origin_month_days,
  ADD_MONTHS(month_start, 1)                           AS target_month,
  LEAD(month_avg)    OVER (ORDER BY month_start)       AS target_avg,
  LEAD(trading_days) OVER (ORDER BY month_start)       AS target_month_days,
  LEAD(month_start)  OVER (ORDER BY month_start)
    = ADD_MONTHS(month_start, 1)                       AS next_month_present,
  CASE
    WHEN ADD_MONTHS(month_start, 1) <= '2022-12-01' THEN 'train'
    WHEN ADD_MONTHS(month_start, 1) <= '2026-09-01' THEN 'test'
    ELSE 'excluded'
  END                                                  AS split
FROM monthly
ORDER BY origin_month;

-- COMMAND ----------

SELECT split, COUNT(*) AS forecasts,
       MIN(target_month) AS first_target, MAX(target_month) AS last_target,
       SUM(CASE WHEN NOT next_month_present THEN 1 ELSE 0 END) AS gaps
FROM crude_oil_analytics.gold.brent_forecast_base
GROUP BY split
ORDER BY first_target;

-- COMMAND ----------

SELECT origin_month, origin_date, ROUND(naive_a, 2) AS naive_a, ROUND(naive_b, 2) AS naive_b,
       target_month, ROUND(target_avg, 2) AS target_avg
FROM crude_oil_analytics.gold.brent_forecast_base
WHERE split = 'test'
ORDER BY origin_month
LIMIT 1;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Baselines
-- MAGIC Naive A, Naive B and drift, stored in long format (one row per forecast per method) so later methods are appended and scored the same way.

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.gold.forecast_results AS
WITH base AS (
  SELECT
    *,
    (naive_b - FIRST_VALUE(naive_b) OVER (ORDER BY origin_month))
      / NULLIF(ROW_NUMBER() OVER (ORDER BY origin_month) - 1, 0) AS drift_step
  FROM crude_oil_analytics.gold.brent_forecast_base
  WHERE split <> 'excluded'
)
SELECT origin_month, origin_date, target_month, split, naive_a AS origin_price, target_avg AS actual,
       'naive_a' AS method, naive_a AS forecast
FROM base
UNION ALL
SELECT origin_month, origin_date, target_month, split, naive_a, target_avg,
       'naive_b', naive_b
FROM base
UNION ALL
SELECT origin_month, origin_date, target_month, split, naive_a, target_avg,
       'drift', naive_a + drift_step
FROM base
WHERE drift_step IS NOT NULL;

-- COMMAND ----------

SELECT split, method, COUNT(*) AS forecasts
FROM crude_oil_analytics.gold.forecast_results
GROUP BY split, method
ORDER BY split DESC, method;

-- COMMAND ----------

SELECT method, ROUND(forecast, 2) AS forecast, ROUND(actual, 2) AS actual
FROM crude_oil_analytics.gold.forecast_results
WHERE target_month = '2023-01-01'
ORDER BY method;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## AI_FORECAST (version 1), walk-forward
-- MAGIC 45 copies of the history, each cut off at its origin month, forecast in one call with `group_col`. Only each group's 1-month-ahead forecast is kept.
-- MAGIC The two cells after the input audit are the 3-cutoff test run before the full run.

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.gold.ai_forecast_input AS
SELECT
  o.origin_month   AS cutoff,
  h.origin_month   AS ds,
  h.naive_b        AS y
FROM crude_oil_analytics.gold.brent_forecast_base o
JOIN crude_oil_analytics.gold.brent_forecast_base h
  ON h.origin_month <= o.origin_month
WHERE o.split = 'test';

-- COMMAND ----------

SELECT
  COUNT(*)                                   AS total_rows,
  COUNT(DISTINCT cutoff)                     AS cutoffs,
  SUM(CASE WHEN ds > cutoff THEN 1 ELSE 0 END) AS future_rows
FROM crude_oil_analytics.gold.ai_forecast_input;

-- COMMAND ----------

SELECT * FROM AI_FORECAST(
  TABLE(
    SELECT cutoff, ds, y
    FROM crude_oil_analytics.gold.ai_forecast_input
    WHERE cutoff IN ('2022-12-01', '2024-06-01', '2026-08-01')
  ),
  horizon   => '2026-10-01',
  time_col  => 'ds',
  value_col => 'y',
  group_col => 'cutoff'
)
ORDER BY cutoff, ds;

-- COMMAND ----------

WITH f AS (
  SELECT * FROM AI_FORECAST(
    TABLE(
      SELECT cutoff, ds, y
      FROM crude_oil_analytics.gold.ai_forecast_input
      WHERE cutoff IN ('2022-12-01', '2024-06-01', '2026-08-01')
    ),
    horizon   => '2026-10-01',
    time_col  => 'ds',
    value_col => 'y',
    group_col => 'cutoff'
  )
),
inp AS (
  SELECT cutoff, COUNT(*) AS input_rows, MAX(ds) AS last_input_month, MAX_BY(y, ds) AS last_input_value
  FROM crude_oil_analytics.gold.ai_forecast_input
  WHERE cutoff IN ('2022-12-01', '2024-06-01', '2026-08-01')
  GROUP BY cutoff
)
SELECT
  f.cutoff,
  i.input_rows,
  i.last_input_month,
  ROUND(i.last_input_value, 2) AS last_input_value,
  f.ds                         AS forecast_month,
  ROUND(f.y_forecast, 2)       AS ai_forecast,
  ROUND(b.target_avg, 2)       AS actual
FROM f
JOIN inp i ON i.cutoff = f.cutoff
JOIN crude_oil_analytics.gold.brent_forecast_base b ON b.origin_month = f.cutoff
WHERE f.ds = ADD_MONTHS(f.cutoff, 1)
ORDER BY f.cutoff;

-- COMMAND ----------

DELETE FROM crude_oil_analytics.gold.forecast_results WHERE method = 'ai_forecast_v1';

INSERT INTO crude_oil_analytics.gold.forecast_results
SELECT
  b.origin_month,
  b.origin_date,
  b.target_month,
  b.split,
  b.naive_a          AS origin_price,
  b.target_avg       AS actual,
  'ai_forecast_v1'   AS method,
  f.y_forecast       AS forecast
FROM AI_FORECAST(
  TABLE(SELECT cutoff, ds, y FROM crude_oil_analytics.gold.ai_forecast_input),
  horizon   => '2026-10-01',
  time_col  => 'ds',
  value_col => 'y',
  group_col => 'cutoff'
) f
JOIN crude_oil_analytics.gold.brent_forecast_base b
  ON b.origin_month = f.cutoff
WHERE f.ds = ADD_MONTHS(f.cutoff, 1);

-- COMMAND ----------

SELECT method, split, COUNT(*) AS forecasts, MIN(target_month) AS first_target, MAX(target_month) AS last_target
FROM crude_oil_analytics.gold.forecast_results
WHERE method = 'ai_forecast_v1'
GROUP BY method, split;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Features for the custom model (used by notebook 05)
-- MAGIC Target: % change from the origin price to next month's average. Four features, all known on the origin day.

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.gold.model_features AS
WITH spread_m AS (
  SELECT TRUNC(price_date, 'MM') AS month_start, AVG(spread_usd) AS spread_avg
  FROM crude_oil_analytics.silver.brent_wti_spread
  WHERE NOT wti_negative_flag AND price_date >= '2000-01-01'
  GROUP BY TRUNC(price_date, 'MM')
),
f AS (
  SELECT
    b.origin_month,
    b.origin_date,
    b.target_month,
    b.split,
    b.naive_a                                              AS origin_price,
    b.target_avg                                           AS actual,
    b.target_avg / b.naive_a - 1                           AS y_change,
    b.naive_b / LAG(b.naive_b) OVER (ORDER BY b.origin_month) - 1
                                                           AS f1_momentum_1m,
    b.naive_a / b.naive_b - 1                              AS f2_last_vs_month_avg,
    b.naive_a / AVG(b.naive_b) OVER (ORDER BY b.origin_month
                  ROWS BETWEEN 11 PRECEDING AND CURRENT ROW) - 1
                                                           AS f3_vs_12m_avg,
    COUNT(*) OVER (ORDER BY b.origin_month
                  ROWS BETWEEN 11 PRECEDING AND CURRENT ROW)
                                                           AS months_in_window,
    s.spread_avg                                           AS f4_spread_usd
  FROM crude_oil_analytics.gold.brent_forecast_base b
  LEFT JOIN spread_m s ON s.month_start = b.origin_month
)
SELECT * EXCEPT (months_in_window)
FROM f
WHERE months_in_window = 12
  AND split <> 'excluded';

-- COMMAND ----------

SELECT split, COUNT(*) AS rows_, MIN(origin_month) AS first_origin, MAX(origin_month) AS last_origin,
       SUM(CASE WHEN f1_momentum_1m IS NULL OR f2_last_vs_month_avg IS NULL
                  OR f3_vs_12m_avg IS NULL OR f4_spread_usd IS NULL THEN 1 ELSE 0 END) AS null_features
FROM crude_oil_analytics.gold.model_features
GROUP BY split
ORDER BY first_origin;

-- COMMAND ----------

SELECT ROUND(y_change, 4) AS y_change, ROUND(f1_momentum_1m, 4) AS f1, ROUND(f2_last_vs_month_avg, 4) AS f2,
       ROUND(f3_vs_12m_avg, 4) AS f3, ROUND(f4_spread_usd, 2) AS f4
FROM crude_oil_analytics.gold.model_features
WHERE origin_month = '2022-12-01';

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Leakage audit (step 6)
-- MAGIC
-- MAGIC | # | Risk | How it was handled | Evidence |
-- MAGIC |---|---|---|---|
-- MAGIC | 1 | Future data in AI_FORECAST input | Each of 45 history copies cut off at its origin month | Input audit cell (future_rows): 0 out of 13,410 |
-- MAGIC | 2 | Training on answers not yet known | Training rows limited to target_month <= origin_month | Notebook 05, walk-forward loop: 264 rows at the first origin, 308 at the last |
-- MAGIC | 3 | Features looking forward | LAG and PRECEDING windows only; no FOLLOWING | model_features cell |
-- MAGIC | 4 | Filtering before window functions | Windows computed in a CTE, filter applied after | model_features cell |
-- MAGIC | 5 | Scaling and clipping using test data | Both fitted on training rows only, refitted each month | Notebook 05, walk-forward loop |
-- MAGIC | 6 | Hyperparameter choice using the future | Alpha chosen by TimeSeriesSplit inside the training data | Notebook 05, walk-forward loop |
-- MAGIC | 7 | Inputs released after the origin | OPEC production excluded (published after month end; ends Mar 2025). OWID excluded (annual, ends 2024) | Feature selection notes |
-- MAGIC | 8 | Researcher leakage | Spec written before modelling (24 Oct 2026). Features chosen on training correlations only. No changes after test results | Spec cell; features fixed before scoring |
-- MAGIC | 9 | Not auditable | AI_FORECAST pre-training data is not published, so test-period prices may have been seen in pre-training | Stated as a limitation |

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Edge cases (step 7)
-- MAGIC
-- MAGIC | # | Edge case | Decision | Why | Effect |
-- MAGIC |---|---|---|---|---|
-- MAGIC | 1 | WTI spot closed at -36.98 USD/bbl on 20 Apr 2020 | Kept in Bronze and Silver with a flag (is_negative_price). Excluded from spread statistics and the spread feature | Real price, so not deleted. But it reflects a one-day storage and contract-expiry squeeze at Cushing (EIA, 27 Apr 2020), not the Brent-WTI relationship | Including it would make 20 Apr 2020 the record spread at 54.34 USD/bbl |
-- MAGIC | 2 | Brent and WTI trade on different calendars | Spread uses an inner join: shared trading days only | A spread needs both prices on the same day. Filling gaps would invent prices | Since Jan 2000: 6,491 Brent days, 6,342 WTI days, 6,050 shared |
-- MAGIC | 3 | Thin months in EIA Brent data | Kept and documented | No better public spot series. The monthly average still works | 16 months since 2000 have fewer than 15 trading days (minimum 9, Mar 2006). All are in 2000 to 2006 apart from Oct 2026 (excluded), so none fall in the test period |
-- MAGIC | 4 | 2026 is a partial year | Flagged (is_partial_year); Oct 2026 excluded from the test | A partial-year average isn't comparable to a full year | Annual tables show 2026 to 20 Oct; the test ends Sep 2026 |
-- MAGIC | 5 | Month-end on a weekend or holiday | Origin is the last trading day, not the calendar month end | Anchoring on a day with no price repeats the v1 weekend bug | Applies in 107 of 321 months since Jan 2000 |
-- MAGIC | 6 | OWID mixes countries with regional totals | Keep rows with an ISO country code only | A name list missed "Upper-middle-income countries" in v1 Silver | 216 countries; Kosovo dropped (no ISO code, negligible oil output) |
-- MAGIC | 7 | OPEC dates are year-month text (1987-01) | CAST to DATE | Works whether read as text or date | 459 months, Jan 1987 to Mar 2025 |
-- MAGIC | 8 | Spot vs futures | v2 uses EIA spot throughout | Public domain and runs to Oct 2026 | Brent high is 143.95 USD/bbl on 3 Jul 2008 (spot), not 146.08 (v1, futures) |
-- MAGIC | 9 | OWID gives no oil production for France, Germany and Japan from 2017 | Keep a country-year if it has production or consumption, not production only | The production-only filter silently dropped three G7 members, so G7 demand appeared to fall 36% from 2000 to 2022 | Correct fall is 16.2%. country_oil went from 4,051 to 4,395 rows. Notebook 03 now counts the members of each group and lists any year with one missing |
