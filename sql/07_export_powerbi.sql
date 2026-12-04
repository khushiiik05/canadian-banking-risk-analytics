-- =====================================================================
-- Export analysis-ready tables to data/curated/ as CSV for Power BI.
-- (Alternative when PostgreSQL runs on the same PC as Power BI: connect
--  Power BI directly to the mart and cmhc schemas instead.)
-- Run from the project root:  psql -X -v ON_ERROR_STOP=1 -f sql/07_export_powerbi.sql
-- =====================================================================

-- Home Credit: one row per applicant (amounts in an undisclosed currency, NOT CAD)
\copy (SELECT * FROM mart.applicant_risk ORDER BY sk_id_curr) TO 'data/curated/hc_applicant_risk.csv' WITH (FORMAT csv, HEADER true)

-- CMHC: Canadian mortgage market (separate report pages; never related to Home Credit tables)
\copy (SELECT * FROM cmhc.delinquency_rate ORDER BY geo_level, geography, quarter_start) TO 'data/curated/cmhc_delinquency_rate.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM cmhc.geography ORDER BY row_order) TO 'data/curated/cmhc_geography.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM cmhc.mortgage_industry ORDER BY measure, reporting_date, lender_type, insurance_status, dimension, category) TO 'data/curated/cmhc_mortgage_industry.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM cmhc.v_nonbank_arrears ORDER BY reporting_date, lender_type, insurance_status, arrears_bucket) TO 'data/curated/cmhc_nonbank_arrears.csv' WITH (FORMAT csv, HEADER true)
