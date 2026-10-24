# Databricks notebook source
# MAGIC %md
# MAGIC # 05 Custom model: ridge regression, walk-forward
# MAGIC Predicts next month's % change from the origin price, so a prediction of 0 equals Naive A.
# MAGIC Features (all known on the origin day): 1-month momentum, last price vs month average, price vs 12-month average, Brent-WTI spread.
# MAGIC Ridge shrinks weak signals toward 0. Features are clipped at their training 1st and 99th percentiles.
# MAGIC
# MAGIC **Compute:** serverless (Python). Run after notebook 04, before notebook 06.

# COMMAND ----------

import numpy as np
import pandas as pd
from sklearn.linear_model import RidgeCV
from sklearn.model_selection import TimeSeriesSplit
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

FEATURES = ["f1_momentum_1m", "f2_last_vs_month_avg", "f3_vs_12m_avg", "f4_spread_usd"]
ALPHAS = np.logspace(-2, 4, 25)   # 25 shrinkage strengths from 0.01 to 10,000

df = (spark.table("crude_oil_analytics.gold.model_features")
      .toPandas()
      .sort_values("origin_month")
      .reset_index(drop=True))

print(df["split"].value_counts())

# COMMAND ----------

rows, coefs = [], []

for _, r in df[df["split"] == "test"].iterrows():
    # 1. Train only on forecasts whose answer was already known on this origin day
    train = df[df["target_month"] <= r["origin_month"]]

    # 2. Clipping limits come from training data only
    lo = train[FEATURES].quantile(0.01)
    hi = train[FEATURES].quantile(0.99)
    X_train = train[FEATURES].clip(lo, hi, axis=1)
    x_now = r[FEATURES].astype(float).clip(lo, hi).to_frame().T

    # 3. Scale, then ridge. Alpha is chosen by time-ordered cross-validation inside the training data
    model = make_pipeline(StandardScaler(),
                          RidgeCV(alphas=ALPHAS, cv=TimeSeriesSplit(n_splits=5)))
    model.fit(X_train, train["y_change"])

    # 4. Predict % change and convert it to a price
    pred = float(model.predict(x_now)[0])
    rows.append({
        "origin_month": r["origin_month"], "origin_date": r["origin_date"],
        "target_month": r["target_month"], "split": r["split"],
        "origin_price": r["origin_price"], "actual": r["actual"],
        "pred_change": pred, "forecast": r["origin_price"] * (1 + pred),
    })
    ridge = model[-1]
    coefs.append({"target_month": r["target_month"], "train_rows": len(train),
                  "alpha": ridge.alpha_, "intercept": ridge.intercept_,
                  **dict(zip(FEATURES, ridge.coef_))})

out = pd.DataFrame(rows)
coef_df = pd.DataFrame(coefs)
display(coef_df.iloc[[0, -1]])
display(out.head(1))

# COMMAND ----------

spark.createDataFrame(out).createOrReplaceTempView("ridge_out")

spark.sql("DELETE FROM crude_oil_analytics.gold.forecast_results WHERE method = 'ridge_core4'")
spark.sql("""
  INSERT INTO crude_oil_analytics.gold.forecast_results
  SELECT CAST(origin_month AS DATE), CAST(origin_date AS DATE), CAST(target_month AS DATE),
         split, origin_price, actual, 'ridge_core4', forecast
  FROM ridge_out
""")
display(spark.sql("""SELECT method, COUNT(*) AS forecasts FROM crude_oil_analytics.gold.forecast_results
                     WHERE split = 'test' GROUP BY method ORDER BY method"""))