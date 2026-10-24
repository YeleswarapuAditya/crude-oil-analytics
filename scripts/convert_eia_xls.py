"""Convert EIA spot price workbooks into the two CSVs used by notebook 01.

Inputs (download from EIA, see data/README.md):
  RBRTEd.xls            Europe Brent spot price FOB, daily (sheet "Data 1", column B)
  PET_PRI_SPT_S1_D.xls  Spot prices for crude oil and petroleum products, daily
                        (sheet "Data 1", column B = Cushing WTI, RWTC)

Outputs:
  eia_brent_spot_daily.csv  columns Date (yyyy-mm-dd), Price (USD/bbl)
  eia_wti_spot_daily.csv    columns Date (yyyy-mm-dd), Price (USD/bbl)

What it does:
  1. Skips the 3 header rows EIA puts above the data.
  2. Converts Excel date serials to ISO dates (31917 -> 1987-05-20).
  3. Drops blank cells (Brent is empty before 20 May 1987 in the combined file).
  4. Checks that the Brent column in the combined file matches RBRTEd.xls exactly.

Usage:
  pip install xlrd
  python convert_eia_xls.py --in-dir path/to/downloads --out-dir ../data

Do not open and re-save the CSVs in Excel: UK Excel rewrites dates as dd/mm/yyyy.
"""

import argparse
import csv
from pathlib import Path

import xlrd


def read_series(path: Path, sheet: str, col: int) -> list[tuple[str, float]]:
    wb = xlrd.open_workbook(str(path))
    sh = wb.sheet_by_name(sheet)
    rows = []
    for r in range(3, sh.nrows):  # rows 1 to 3 are EIA headers
        cell = sh.cell(r, col)
        if cell.ctype in (xlrd.XL_CELL_EMPTY, xlrd.XL_CELL_BLANK) or cell.value == "":
            continue
        date = xlrd.xldate_as_datetime(sh.cell_value(r, 0), wb.datemode).date()
        rows.append((date.isoformat(), float(cell.value)))
    return rows


def write_csv(rows: list[tuple[str, float]], path: Path) -> None:
    with path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(["Date", "Price"])
        writer.writerows(rows)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--in-dir", type=Path, required=True)
    parser.add_argument("--out-dir", type=Path, required=True)
    args = parser.parse_args()
    args.out_dir.mkdir(parents=True, exist_ok=True)

    brent = read_series(args.in_dir / "RBRTEd.xls", "Data 1", 1)
    wti = read_series(args.in_dir / "PET_PRI_SPT_S1_D.xls", "Data 1", 1)
    brent_check = read_series(args.in_dir / "PET_PRI_SPT_S1_D.xls", "Data 1", 2)
    if brent != brent_check:
        raise SystemExit("Brent in RBRTEd.xls does not match the combined file. Re-download both on the same day.")

    for name, rows in [("eia_brent_spot_daily.csv", brent), ("eia_wti_spot_daily.csv", wti)]:
        dates = [d for d, _ in rows]
        if len(dates) != len(set(dates)) or dates != sorted(dates):
            raise SystemExit(f"{name}: duplicate or unsorted dates")
        write_csv(rows, args.out_dir / name)
        print(f"{name}: {len(rows)} rows, {dates[0]} to {dates[-1]}, min {min(p for _, p in rows)}")


if __name__ == "__main__":
    main()
