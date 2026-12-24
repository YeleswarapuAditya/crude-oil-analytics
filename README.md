# Can a model beat "next month's oil price equals today's"?

I tested two forecasting methods on Brent crude, and neither did. Over 45 months, simply repeating the last price missed by $5.21 a barrel on average. My own model missed by $5.36, and the forecasting tool built into Databricks missed by $14.33.

This repo holds the full pipeline behind that result: raw oil data in, tested forecasts and a [Tableau dashboard](https://public.tableau.com/views/CrudeOilAnalytics/CrudeOilAnalytics) out.

![Crude oil dashboard](images/dashboard.png)

## Key findings

1. **The simplest forecast won.** My model was closer than the last price in only 21 of 45 months.
2. **The gap between Brent and WTI hit $37.62 a barrel on 2 October 2026**, the widest since 2000, against an average of $3.64. Both figures leave out 20 April 2020, when WTI went negative and the gap reached $54.34. I found no source that proves what caused that day's jump.
3. **China and India's combined oil use tripled from 2000 to 2024 (up 207%), while the G7's fell 17%.**

## The forecast test

The rules were written down before any modelling, so I couldn't move the goalposts afterwards.

| Item | Choice |
|---|---|
| Forecast | Average Brent spot price for the next month |
| Made on | The last trading day of the current month |
| Test period | January 2023 to September 2026, 45 months |
| Method | Walk-forward: refit every month using only data available on that day |
| Bar to beat | The last daily price |

| Method | Average miss (MAE), $ | RMSE, $ | MAPE, % | Direction right, % |
|---|---|---|---|---|
| **Last price** | **5.21** | **7.98** | **6.03** | n/a |
| Last price plus average trend | 5.23 | 7.98 | 6.06 | 46.7 |
| Ridge regression, my model | 5.36 | 8.06 | 6.23 | 48.9 |
| Last month's average | 5.56 | 8.36 | 6.42 | 57.8 |
| Databricks AI_FORECAST | 14.33 | 18.49 | 17.43 | 68.9 |

**Why the last price is so hard to beat.** You can't account for every factor that moves oil, up or down. Today's price already includes what traders know, so it's the best simple guess you can make.

**One result worth a second look.** AI_FORECAST got the direction right 68.9% of the time. Always guessing "down" would have scored 53.3%. Over 45 months that is suggestive, not proof.

**2026 was a different market.** The last price missed by $3.29 on average from 2023 to 2025, and by $12.89 from January to September 2026, a year when conflict in the Middle East disrupted supply.

## How it works

```mermaid
flowchart LR
    A[EIA Brent and WTI prices] --> B[Bronze: raw copies]
    C[OPEC output] --> B
    D[Our World in Data energy] --> B
    B --> E[Silver: cleaned and flagged]
    E --> F[Gold: one table per question]
    F --> G[Forecast tests]
    F --> H[Tableau dashboard]
    G --> H
```

| Layer | What it does | Why |
|---|---|---|
| Bronze | Stores 42,475 raw rows exactly as downloaded | Any result can be traced back to its source |
| Silver | Fixes types, removes regional totals, flags odd values | Nothing is deleted silently |
| Gold | Builds yearly prices, spreads, demand and forecast tables | Each table answers one question |

| Notebook | Job |
|---|---|
| 01 | Load the raw files |
| 02 | Clean them |
| 03 | Build the summary tables and event list |
| 04 | Set the forecast rules, baselines, AI_FORECAST and leakage checks |
| 05 | Ridge regression, refitted every month |
| 06 | Score every method |
| 07 | Export the five dashboard files |

## Data

| Source | Used for | Period | Rows | Licence |
|---|---|---|---|---|
| [EIA, Brent spot price](https://www.eia.gov/dnav/pet/hist/RBRTED.htm) | Prices, forecast target | 20 May 1987 to 20 Oct 2026, daily | 9,112 | Public domain |
| [EIA, WTI spot price](https://www.eia.gov/dnav/pet/hist/RWTCD.htm) | Brent-WTI spread | 2 Jan 1986 to 20 Oct 2026, daily | 9,527 | Public domain |
| [OPEC production, via Kaggle](https://www.kaggle.com/datasets/arushirawat/opec-total-monthly-oil-production-1987-2025) | Output against price | Jan 1987 to Mar 2025, monthly | 459 | Linked, not copied here |
| [Our World in Data, energy, via Kaggle](https://www.kaggle.com/datasets/pralabhpoudel/world-energy-consumption) | Production and consumption by country | Oil data to 2024, yearly | 23,377 | CC BY, linked, not copied here |

The country table covers 216 countries and territories for production. Only 79 of them have consumption figures. More detail is in [`data/README.md`](data/README.md).

## A mistake I caught

My first version said G7 oil demand fell 36% from 2000 to 2022. The real figure is 16%.

The cleaning step kept only rows with an oil *production* figure. From 2017 the source has none for France, Germany and Japan, so three of the seven countries quietly vanished from the *demand* total. I found it while checking the dashboard. The filter is fixed, and the pipeline now counts the countries in each group and flags any year with one missing.

## Limitations

- One horizon (one month) and one test period. A different window could rank the methods differently.
- Nine months of 2026 account for about half of the last price's total error.
- These are spot prices, not futures, so this is not a trading test.
- Databricks doesn't publish what AI_FORECAST was trained on, so it may already have seen some test-period prices.

## What I would do next

Add US oil inventories. My model only used past prices, and stock levels would tell it something new: whether supply is running short or building up.

I also thought about modelling calm and crisis months separately. But you can't forecast when a crisis will come, how far it will move the price, or which way, so inventories are the better bet.

## Run it yourself

1. In Databricks, run the first cell of notebook 01 to create the catalog and storage volume.
2. The two EIA files are in [`data/`](data). Download the other two from the links above.
3. Upload the four files to `/Volumes/crude_oil_analytics/bronze/raw_files/`.
4. Run notebooks 01 to 07 in order. Notebook 04 needs a SQL warehouse, because AI_FORECAST doesn't run on serverless notebook compute.

## About

Built by [Aditya Yeleswarapu](https://www.linkedin.com/in/aditya-yeleswarapu). Started as an individual project for Hult's AI & Big Data module (Jul 2026), extended independently.
