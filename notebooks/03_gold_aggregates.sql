-- Databricks notebook source
-- MAGIC %md
-- MAGIC # 03 Gold aggregates
-- MAGIC One Gold table = one dashboard panel. Window: 2000 onwards. 2026 is partial (data to 20 Oct 2026) and flagged.

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.gold.annual_brent_kpis AS
SELECT
  year,
  ROUND(AVG(brent_usd), 2)                    AS avg_brent,
  ROUND(MAX(brent_usd), 2)                    AS max_brent,
  ROUND(MIN(brent_usd), 2)                    AS min_brent,
  ROUND(MAX(brent_usd) - MIN(brent_usd), 2)   AS annual_range,
  ROUND(STDDEV(brent_usd), 2)                 AS volatility,
  COUNT(*)                                    AS trading_days,
  MAX(price_date) < MAKE_DATE(year, 12, 15)   AS is_partial_year,
  CASE
    WHEN year < 2003                THEN 'Pre-Supercycle'
    WHEN year BETWEEN 2003 AND 2008 THEN 'Commodity Supercycle'
    WHEN year BETWEEN 2009 AND 2014 THEN 'Post-GFC Recovery'
    WHEN year BETWEEN 2015 AND 2019 THEN 'Shale Era and OPEC War'
    WHEN year = 2020                THEN 'COVID-19 Shock'
    ELSE                                 'Energy Transition Era'
  END AS market_era
FROM crude_oil_analytics.silver.brent_prices
WHERE year >= 2000
GROUP BY year
ORDER BY year;

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.gold.annual_spread_kpis AS
SELECT
  year,
  ROUND(AVG(spread_usd), 2) AS avg_spread,
  ROUND(MAX(spread_usd), 2) AS max_spread,
  ROUND(MIN(spread_usd), 2) AS min_spread,
  SUM(CASE WHEN spread_signal = 'Large Arbitrage (over 8 USD)' THEN 1 ELSE 0 END) AS arb_days,
  SUM(CASE WHEN spread_signal = 'WTI Premium (Unusual)'        THEN 1 ELSE 0 END) AS wti_premium_days,
  COUNT(*) AS shared_trading_days
FROM crude_oil_analytics.silver.brent_wti_spread
WHERE year >= 2000
  AND NOT wti_negative_flag
GROUP BY year
ORDER BY year;

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.gold.seasonal_patterns AS
SELECT
  month,
  CASE month
    WHEN 1 THEN '01-Jan' WHEN 2 THEN '02-Feb' WHEN 3 THEN '03-Mar'
    WHEN 4 THEN '04-Apr' WHEN 5 THEN '05-May' WHEN 6 THEN '06-Jun'
    WHEN 7 THEN '07-Jul' WHEN 8 THEN '08-Aug' WHEN 9 THEN '09-Sep'
    WHEN 10 THEN '10-Oct' WHEN 11 THEN '11-Nov' WHEN 12 THEN '12-Dec'
  END AS month_name,
  ROUND(AVG(brent_usd), 2)    AS avg_brent_price,
  ROUND(STDDEV(brent_usd), 2) AS monthly_volatility,
  COUNT(*)                    AS observations
FROM crude_oil_analytics.silver.brent_prices
WHERE year BETWEEN 2000 AND 2025
GROUP BY month
ORDER BY month;

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.gold.top_producers AS
SELECT
  country,
  producer_group,
  ROUND(AVG(oil_production_twh), 2)                             AS avg_production_twh,
  ROUND(AVG(oil_consumption_twh), 2)                            AS avg_consumption_twh,
  ROUND(AVG(oil_production_twh) - AVG(oil_consumption_twh), 2)  AS net_export_twh
FROM crude_oil_analytics.silver.country_oil
WHERE year >= 2015
GROUP BY country, producer_group
HAVING AVG(oil_production_twh) > 100
ORDER BY avg_production_twh DESC
LIMIT 15;

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.gold.opec_vs_price AS
SELECT
  b.year,
  b.avg_brent                      AS avg_brent_price,
  ROUND(AVG(o.opec_total_mbd), 2)  AS avg_opec_production_mbd,
  COUNT(o.opec_total_mbd)          AS opec_months,
  b.is_partial_year
FROM crude_oil_analytics.gold.annual_brent_kpis b
LEFT JOIN crude_oil_analytics.silver.opec_production o
  ON b.year = o.year
GROUP BY b.year, b.avg_brent, b.is_partial_year
ORDER BY b.year;

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.gold.demand_shift AS
SELECT
  year,
  ROUND(SUM(CASE WHEN country IN ('China','India') THEN oil_consumption_twh ELSE 0 END), 0) AS china_india_consumption_twh,
  ROUND(SUM(CASE WHEN country IN ('United States','Germany','France','United Kingdom','Japan','Canada','Italy')
                 THEN oil_consumption_twh ELSE 0 END), 0) AS g7_consumption_twh,
  COUNT(CASE WHEN country IN ('China','India') AND oil_consumption_twh IS NOT NULL THEN 1 END) AS china_india_countries,
  COUNT(CASE WHEN country IN ('United States','Germany','France','United Kingdom','Japan','Canada','Italy')
              AND oil_consumption_twh IS NOT NULL THEN 1 END) AS g7_countries
FROM crude_oil_analytics.silver.country_oil
GROUP BY year
ORDER BY year;

-- COMMAND ----------

SELECT year, china_india_countries, g7_countries
FROM crude_oil_analytics.gold.demand_shift
WHERE china_india_countries <> 2 OR g7_countries <> 7;

-- COMMAND ----------

SELECT 'annual_brent rows' AS check_name, CAST(COUNT(*) AS STRING) AS result FROM crude_oil_analytics.gold.annual_brent_kpis
UNION ALL SELECT 'partial years', CONCAT_WS(',', COLLECT_LIST(CAST(year AS STRING))) FROM crude_oil_analytics.gold.annual_brent_kpis WHERE is_partial_year
UNION ALL SELECT 'top avg spread year', CONCAT(year, ' at ', avg_spread) FROM (SELECT * FROM crude_oil_analytics.gold.annual_spread_kpis ORDER BY avg_spread DESC LIMIT 1)
UNION ALL SELECT 'overall avg spread', CAST(ROUND(SUM(avg_spread * shared_trading_days) / SUM(shared_trading_days), 2) AS STRING) FROM crude_oil_analytics.gold.annual_spread_kpis
UNION ALL SELECT 'seasonal rows', CAST(COUNT(*) AS STRING) FROM crude_oil_analytics.gold.seasonal_patterns
UNION ALL SELECT 'top 3 producers', CONCAT_WS(' > ', SLICE(ARRAY_SORT(COLLECT_LIST(STRUCT(-avg_production_twh AS k, country AS c))).c, 1, 3)) FROM crude_oil_analytics.gold.top_producers
UNION ALL SELECT 'opec null years', CONCAT_WS(',', COLLECT_LIST(CAST(year AS STRING))) FROM crude_oil_analytics.gold.opec_vs_price WHERE avg_opec_production_mbd IS NULL
UNION ALL SELECT 'demand 2000', CONCAT(china_india_consumption_twh, ' vs ', g7_consumption_twh) FROM crude_oil_analytics.gold.demand_shift WHERE year = 2000
UNION ALL SELECT 'demand 2022', CONCAT(china_india_consumption_twh, ' vs ', g7_consumption_twh) FROM crude_oil_analytics.gold.demand_shift WHERE year = 2022;

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.gold.event_annotations (
  event_date  DATE,
  series      STRING,
  value_usd   DOUBLE,
  headline    STRING,
  detail      STRING,
  evidence    STRING,
  source_name STRING,
  source_url  STRING
);

INSERT INTO crude_oil_analytics.gold.event_annotations VALUES
(DATE'2008-07-03','brent',143.95,'Brent spot all-time high','End of the 2003 to 2008 price run. WTI closed at 145.31 the same day','data only','EIA Europe Brent spot price (RBRTE)','https://www.eia.gov/dnav/pet/hist/rbrted.htm'),
(DATE'2008-09-22','spread',-22.18,'Record WTI premium: expiring contract squeeze','October WTI rose 16.37 to 120.92 on NYMEX, the largest one-day gain at the time. Low Cushing stocks after Hurricane Ike','sourced','Oil and Gas Journal, 23 Sep 2008','https://www.ogj.com/general-interest/article/17268217/market-watch-expiring-crude-contract-shoots-up-16-bbl'),
(DATE'2011-09-23','spread',29.59,'Peak of the Cushing glut','Canadian and Bakken crude overwhelmed pipelines out of Cushing. Spread fell below 10 after the Seaway reversal plan in Nov 2011. EIA reported 29.70 on 22 Sep 2011; current EIA file shows 28.92 that day','sourced','EIA Today in Energy, 5 Dec 2011','https://www.eia.gov/todayinenergy/detail.php?id=4170'),
(DATE'2020-04-20','wti',-36.98,'WTI spot closes negative','Low liquidity at contract expiry and scarce storage at Cushing. Excluded from spread statistics','sourced','EIA Today in Energy, 27 Apr 2020','https://www.eia.gov/todayinenergy/detail.php?id=43495'),
(DATE'2020-04-21','brent',9.12,'Brent lowest in decades','COVID-19 demand collapse','sourced','EIA Today in Energy, 5 Jan 2021','https://www.eia.gov/todayinenergy/detail.php?id=46336'),
(DATE'2026-03-02','brent',77.24,'Middle East conflict begins; Hormuz de facto closed','Military action on 28 Feb. Brent 71.32 on 27 Feb, above 100 by 12 Mar','sourced','EIA Today in Energy, 7 Apr 2026','https://www.eia.gov/todayinenergy/detail.php?id=67424'),
(DATE'2026-04-07','brent',138.21,'2026 Brent spot high','Dated Brent traded more than 25 above front-month futures on extreme short-term tightness','sourced','EIA Today in Energy, 24 Apr 2026','https://www.eia.gov/todayinenergy/detail.php?id=67544'),
(DATE'2026-04-08','spread',25.94,'Two-week ceasefire announced','US-Iran ceasefire. Brent futures fell as much as 17 percent','sourced','Bloomberg Government, 8 Apr 2026','https://news.bloomberglaw.com/bloomberg-government-news/oil-and-gas-prices-plunge-after-us-and-iran-agree-to-a-ceasefire'),
(DATE'2026-06-17','spread',-0.32,'Memorandum of Understanding; Hormuz flows rise','Spread back near zero; Brent 72 by 1 Jul','sourced','EIA Today in Energy, 5 Oct 2026','https://www.eia.gov/todayinenergy/detail.php?id=68245'),
(DATE'2026-09-15','brent',130.80,'Attacks on Saudi East-West pipeline','Spot 130.80 while Brent futures peaked at 109 the same day','sourced','EIA Today in Energy, 5 Oct 2026','https://www.eia.gov/todayinenergy/detail.php?id=68245'),
(DATE'2026-10-02','spread',37.62,'Widest Brent-WTI spread since 2000, excluding 20 Apr 2020','Brent spot rose 20.69 in one day while WTI spot was flat. Same day: Dated Brent reported above 120 with ICE Brent futures near 101, a physical-cargo premium; G7 agreed a 100 million barrel emergency release of crude and diesel. No source establishes the cause of the full one-day move. Including 20 Apr 2020 (negative WTI), the widest spread is 54.34','context only','Reuters, 2 Oct 2026; Talay Insight citing Oilprice, 4 Oct 2026','https://www.staradvertiser.com/2026/10/02/breaking-news/g7-agrees-to-release-100-million-barrels-of-oil-and-diesel/');

-- COMMAND ----------

SELECT e.event_date, e.series, e.value_usd,
       CASE e.series
         WHEN 'brent' THEN b.brent_usd
         WHEN 'wti'   THEN w.wti_usd
         ELSE ROUND(b.brent_usd - w.wti_usd, 2)
       END AS value_in_silver,
       e.evidence,
       e.headline
FROM crude_oil_analytics.gold.event_annotations e
LEFT JOIN crude_oil_analytics.silver.brent_prices b ON b.price_date = e.event_date
LEFT JOIN crude_oil_analytics.silver.wti_prices  w ON w.price_date = e.event_date
ORDER BY e.event_date;
