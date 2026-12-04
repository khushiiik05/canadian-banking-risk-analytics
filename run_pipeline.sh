#!/usr/bin/env bash
# Rebuild the whole database from the raw files, then run the quality checks.
# Usage (from the project root, with .env filled in and raw data downloaded):
#     ./run_pipeline.sh
set -euo pipefail
cd "$(dirname "$0")"
set -a; source .env; set +a
export PGOPTIONS="-c client_min_messages=warning"   # hide routine NOTICEs, keep errors
PSQL="psql -X -q -v ON_ERROR_STOP=1"

echo "1/7 Raw layer: create tables and load Home Credit CSVs (~3 min)"
$PSQL -f sql/01_raw_tables.sql -f sql/02_load_raw.sql > /dev/null
echo "2/7 Clean layer: apply data-quality rules (~7 min)"
$PSQL -f sql/03_clean.sql > /dev/null
echo "3/7 Mart layer: one row per applicant"
$PSQL -f sql/04_mart.sql > /dev/null
echo "4/7 CMHC: convert Excel to CSV, then load and reshape in SQL"
.venv/bin/python -m src.export_cmhc_csv > /dev/null
$PSQL -f sql/05_cmhc.sql > /dev/null
echo "5/7 Risk scorecard: bins, WoE/IV, points, scores, validation"
$PSQL -f sql/08_scorecard_bins.sql -f sql/09_scorecard_model.sql > /dev/null
echo "   + SQL analytics views"
$PSQL -f sql/10_analytics.sql > /dev/null
echo "6/7 Export curated CSVs for Power BI"
$PSQL -f sql/07_export_powerbi.sql
echo "7/7 Data quality checks"
RESULTS=$($PSQL -f sql/06_quality_checks.sql)
echo "$RESULTS"
if grep -q "FAIL" <<< "$RESULTS"; then
    echo "QUALITY CHECKS FAILED"
    exit 1
fi
echo "Pipeline complete: all quality checks passed."
