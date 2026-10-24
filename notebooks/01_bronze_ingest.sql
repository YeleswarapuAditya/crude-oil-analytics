-- Databricks notebook source
-- MAGIC %md
-- MAGIC # 01 Bronze ingest
-- MAGIC Raw data loaded as delivered. No cleaning in this layer: every table keeps its source file name and load time.
-- MAGIC
-- MAGIC **Before running:** run the first cell, then upload the four CSVs listed in `data/README.md` to `/Volumes/crude_oil_analytics/bronze/raw_files/`.
-- MAGIC
-- MAGIC **Compute:** SQL warehouse or serverless.

-- COMMAND ----------

CREATE CATALOG IF NOT EXISTS crude_oil_analytics;
CREATE SCHEMA IF NOT EXISTS crude_oil_analytics.bronze;
CREATE SCHEMA IF NOT EXISTS crude_oil_analytics.silver;
CREATE SCHEMA IF NOT EXISTS crude_oil_analytics.gold;
CREATE VOLUME IF NOT EXISTS crude_oil_analytics.bronze.raw_files;

-- COMMAND ----------

LIST '/Volumes/crude_oil_analytics/bronze/raw_files/';

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.bronze.raw_brent_spot
USING DELTA AS
SELECT *, current_timestamp() AS ingestion_ts, 'eia_brent_spot_daily.csv' AS source_file
FROM read_files('/Volumes/crude_oil_analytics/bronze/raw_files/eia_brent_spot_daily.csv',
  format => 'csv', header => true, inferSchema => true);

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.bronze.raw_wti_spot
USING DELTA AS
SELECT *, current_timestamp() AS ingestion_ts, 'eia_wti_spot_daily.csv' AS source_file
FROM read_files('/Volumes/crude_oil_analytics/bronze/raw_files/eia_wti_spot_daily.csv',
  format => 'csv', header => true, inferSchema => true);

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.bronze.raw_opec
USING DELTA AS
SELECT Date, `OPEC Oil Production (Mb/d)` AS opec_oil_production_mbd,
       current_timestamp() AS ingestion_ts, 'OPEC_oil_production.csv' AS source_file
FROM read_files('/Volumes/crude_oil_analytics/bronze/raw_files/OPEC_oil_production.csv',
  format => 'csv', header => true, inferSchema => true);

-- COMMAND ----------

CREATE OR REPLACE TABLE crude_oil_analytics.bronze.raw_energy
USING DELTA AS
SELECT *, current_timestamp() AS ingestion_ts, 'owid-energy-data.csv' AS source_file
FROM read_files('/Volumes/crude_oil_analytics/bronze/raw_files/owid-energy-data.csv',
  format => 'csv', header => true, inferSchema => true);

-- COMMAND ----------

SELECT 'brent' AS series, COUNT(*) AS row_count, MIN(Date) AS first_date, MAX(Date) AS last_date, MIN(Price) AS min_price
FROM crude_oil_analytics.bronze.raw_brent_spot
UNION ALL
SELECT 'wti', COUNT(*), MIN(Date), MAX(Date), MIN(Price)
FROM crude_oil_analytics.bronze.raw_wti_spot;

-- COMMAND ----------

SELECT 'raw_opec' AS table_name, COUNT(*) AS row_count FROM crude_oil_analytics.bronze.raw_opec
UNION ALL
SELECT 'raw_energy', COUNT(*) FROM crude_oil_analytics.bronze.raw_energy;

-- COMMAND ----------

DESCRIBE TABLE crude_oil_analytics.bronze.raw_brent_spot;

-- COMMAND ----------

SELECT
  (SELECT COUNT(*) FROM crude_oil_analytics.bronze.raw_brent_spot WHERE _rescued_data IS NOT NULL) AS brent_rescued,
  (SELECT COUNT(*) FROM crude_oil_analytics.bronze.raw_wti_spot   WHERE _rescued_data IS NOT NULL) AS wti_rescued;