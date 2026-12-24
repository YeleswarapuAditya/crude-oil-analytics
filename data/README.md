# Data

Four source files feed the pipeline. The two EIA files are public domain and are included here. The other two are linked, not copied, because their licences are unclear or carry third-party terms.

## Sources

| File | Publisher | Series | Frequency | Range used | Rows | Licence | In this repo |
|---|---|---|---|---|---|---|---|
| `eia_brent_spot_daily.csv` | U.S. Energy Information Administration | Europe Brent spot price FOB (RBRTE), USD/bbl | Daily (trading days) | 20 May 1987 to 20 Oct 2026 | 9,112 | Public domain ([EIA reuse policy](https://www.eia.gov/about/copyrights_reuse.php)) | Yes |
| `eia_wti_spot_daily.csv` | U.S. Energy Information Administration | Cushing, OK WTI spot price FOB (RWTC), USD/bbl | Daily (trading days) | 2 Jan 1986 to 20 Oct 2026 | 9,527 | Public domain ([EIA reuse policy](https://www.eia.gov/about/copyrights_reuse.php)) | Yes |
| `OPEC_oil_production.csv` | Kaggle user arushirawat | OPEC total oil production, Mb/d | Monthly | Jan 1987 to Mar 2025 | 459 | Not stated on the Kaggle page; upstream source not stated | No: [download from Kaggle](https://www.kaggle.com/datasets/arushirawat/opec-total-monthly-oil-production-1987-2025) |
| `owid-energy-data.csv` | Our World in Data, via a Kaggle mirror | Energy data by country, 130 columns (oil production and consumption in TWh used here) | Annual | 1900 to 2025 (oil series end 2024) | 23,377 | OWID data is CC BY; third-party series (Energy Institute, EIA and others) keep their own terms | No: [Kaggle mirror used](https://www.kaggle.com/datasets/pralabhpoudel/world-energy-consumption); upstream at [owid/energy-data](https://github.com/owid/energy-data) |

EIA files generated 21 Oct 2026.

**Credit line for charts:** Source: U.S. Energy Information Administration (Oct 2026). EIA asks for an acknowledgement that includes the publication date.

## Rebuilding the EIA CSVs

1. Download the daily workbooks:
   - Brent: [RBRTEd.xls](https://www.eia.gov/dnav/pet/hist_xls/RBRTEd.xls)
   - WTI: the daily XLS on the [EIA spot prices page](https://www.eia.gov/dnav/pet/pet_pri_spt_s1_d.htm) (`PET_PRI_SPT_S1_D.xls`)
2. Run `python scripts/convert_eia_xls.py --in-dir <download folder> --out-dir data`
3. A later download will include more recent days, and EIA occasionally revises history, so row counts and some figures may differ from this repo.

## Loading into Databricks

Run the first cell of `notebooks/01_bronze_ingest.sql`, then upload all four CSVs to `/Volumes/crude_oil_analytics/bronze/raw_files/`. The `LIST` cell should show 4 files.

## Known data issues

| Issue | Handling |
|---|---|
| WTI spot closed at -36.98 on 20 Apr 2020 | Kept and flagged in Silver; excluded from spread statistics |
| Brent and WTI trade on different calendars | Spread uses shared trading days only (6,050 since Jan 2000) |
| 16 months since 2000 have fewer than 15 Brent trading days (minimum 9, Mar 2006) | Kept; none fall in the forecast test period |
| OWID mixes countries with regional totals | Silver keeps rows with an ISO country code only |
| OWID gives no oil production for France, Germany and Japan from 2017 | Silver keeps a country-year if it has production or consumption; Gold lists any year with a G7, China or India figure missing |
| 216 countries and territories have production records, 79 have consumption figures | Demand comparisons use only China, India and the G7, which are complete from 2000 to 2024 |
| OPEC data ends Mar 2025 | Not used as a forecasting feature |
