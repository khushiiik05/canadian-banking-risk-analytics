"""Convert the CMHC Excel workbooks to CSV so PostgreSQL can load them.

PostgreSQL cannot read .xlsx files. This script only changes the FILE FORMAT:
values are written exactly as they appear in the sheets. All reshaping and
cleaning is done afterwards in SQL (sql/05_cmhc.sql).

    python -m src.export_cmhc_csv
Outputs (data/processed/cmhc/):
    delinquency_wide.csv       data block of the delinquency sheet, rows in sheet order
    rmi_<sheet_name>.csv       one file per Residential Mortgage Industry sheet
"""
import pandas as pd

from src.data_loading import PROJECT_ROOT, cmhc_path

OUT_DIR = PROJECT_ROOT / "data" / "processed" / "cmhc"


def export_delinquency() -> None:
    raw = pd.read_excel(cmhc_path("mortgage_delinquency"), header=None, dtype=str).iloc[:, 1:]  # column A is empty
    first_col = raw.iloc[:, 0]
    header_row = first_col.index[first_col.eq("Geography")][0]
    source_row = first_col.index[first_col.str.startswith("Source", na=False)][0]
    block = raw.iloc[header_row + 1:source_row].set_axis(raw.iloc[header_row], axis=1)
    block = block[block["Geography"].notna()]                 # drop fully blank spacer rows
    block.insert(0, "row_order", range(1, len(block) + 1))    # keeps section order (Canada / Provinces / CMAs)
    block.to_csv(OUT_DIR / "delinquency_wide.csv", index=False)
    print(f"delinquency_wide.csv: {block.shape}")


def export_rmi() -> None:
    path = cmhc_path("residential_mortgage_industry")
    for sheet in pd.ExcelFile(path).sheet_names[1:]:          # first sheet is a legal notice
        df = pd.read_excel(path, sheet_name=sheet)
        name = "rmi_" + sheet.lower().replace(" ", "_") + ".csv"
        df.to_csv(OUT_DIR / name, index=False, date_format="%Y-%m-%d")
        print(f"{name}: {df.shape}")


if __name__ == "__main__":
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    export_delinquency()
    export_rmi()
