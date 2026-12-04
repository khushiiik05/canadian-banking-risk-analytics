#!/usr/bin/env bash
# Rebuild the whole database from the raw files, then run the quality checks.
# Usage (from the project root, with .env filled in and raw data downloaded):
#     ./run_pipeline.sh
set -euo pipefail
cd "$(dirname "$0")"
set -a; source .env; set +a
export PGOPTIONS="-c client_min_messages=warning"   # hide routine NOTICEs, keep errors
PSQL="psql -X -q -v ON_ERROR_STOP=1"

echo "1/6 Raw layer: create tables and load Home Credit CSVs (~3 min)"
$PSQL -f sql/01_raw_tables.sql -f sql/02_load_raw.sql > /dev/null
echo "2/6 Clean layer: apply data-quality rules (~7 min)"
$PSQL -f sql/03_clean.sql > /dev/null
echo "3/6 Mart layer: one row per applicant"
$PSQL -f sql/04_mart.sql > /dev/null
echo "4/6 CMHC: convert Excel to CSV, then load and reshape in SQL"
.venv/bin/python -m src.export_cmhc_csv > /dev/null
$PSQL -f sql/05_cmhc.sql > /dev/null
echo "5/6 Export curated CSVs for Power BI"
$PSQL -f sql/07_export_powerbi.sql
echo "6/6 Data quality checks"
RESULTS=$($PSQL -f sql/06_quality_checks.sql)
echo "$RESULTS"
if grep -q "FAIL" <<< "$RESULTS"; then
    echo "QUALITY CHECKS FAILED"
    exit 1
fi
echo "Pipeline complete: all quality checks passed."
