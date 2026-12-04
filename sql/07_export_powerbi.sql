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

-- Scorecard (Home Credit). Score = points total; higher = lower risk.
\copy (SELECT s.sk_id_curr, s.sample, s.score, s.risk_band FROM scorecard.applicant_score s ORDER BY 1) TO 'data/curated/hc_applicant_score.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT p.factor, f.family, p.bin, p.points, p.woe, p.dev_applicants, p.dev_bad_rate_pct FROM scorecard.points p JOIN scorecard.selected_factors f USING (factor) ORDER BY 1, 3) TO 'data/curated/hc_scorecard_points.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM scorecard.factor_iv ORDER BY information_value DESC) TO 'data/curated/hc_factor_iv.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM scorecard.v_band_performance ORDER BY sample, risk_band) TO 'data/curated/hc_band_performance.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM scorecard.v_fairness ORDER BY attribute, grp) TO 'data/curated/hc_scorecard_fairness.csv' WITH (FORMAT csv, HEADER true)

-- Phase 3 analytics views
\copy (SELECT * FROM analytics.hc_portfolio_kpis) TO 'data/curated/hc_portfolio_kpis.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analytics.hc_segment_risk ORDER BY dimension, segment) TO 'data/curated/hc_segment_risk.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analytics.hc_factor_risk ORDER BY factor, bin) TO 'data/curated/hc_factor_risk.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analytics.hc_risk_band_summary ORDER BY risk_band) TO 'data/curated/hc_risk_band_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analytics.hc_cutoff_strategy ORDER BY cutoff) TO 'data/curated/hc_cutoff_strategy.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analytics.cmhc_delinquency_summary ORDER BY geo_level, geography) TO 'data/curated/cmhc_delinquency_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analytics.cmhc_market_share ORDER BY reporting_date, lender_type) TO 'data/curated/cmhc_market_share.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analytics.cmhc_risk_mix ORDER BY reporting_date, lender_type, measure, dimension, category) TO 'data/curated/cmhc_risk_mix.csv' WITH (FORMAT csv, HEADER true)
