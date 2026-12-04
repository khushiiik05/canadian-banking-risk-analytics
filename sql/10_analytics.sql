-- =====================================================================
-- Phase 3: SQL analytics. Business-question views used for insights and Power BI.
-- Home Credit views start with hc_ ; CMHC (Canadian market) views start with cmhc_.
-- The two sources are never joined.
-- Home Credit amounts are in an undisclosed currency (NOT CAD). CMHC amounts are CAD.
-- Run:  psql -X -v ON_ERROR_STOP=1 -f sql/10_analytics.sql
-- =====================================================================
DROP SCHEMA IF EXISTS analytics CASCADE;
CREATE SCHEMA analytics;

-- =====================================================================
-- HOME CREDIT
-- =====================================================================

-- Q1. What does the portfolio look like? (one row of headline KPIs)
CREATE VIEW analytics.hc_portfolio_kpis AS
SELECT count(*)                                                        AS applicants,
       sum(payment_difficulty)                                         AS applicants_with_difficulty,
       round(avg(payment_difficulty) * 100, 2)                         AS difficulty_rate_pct,
       sum(credit_amount)                                              AS total_credit_exposure,
       sum(credit_amount) FILTER (WHERE payment_difficulty = 1)        AS exposure_with_difficulty,
       round(sum(credit_amount) FILTER (WHERE payment_difficulty = 1)
             / sum(credit_amount) * 100, 2)                            AS exposure_with_difficulty_pct,
       round(avg(credit_amount))                                       AS avg_credit_amount,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY income)::numeric) AS median_income,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY credit_to_income)::numeric, 2) AS median_credit_to_income,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY annuity_to_income)::numeric * 100, 1) AS median_payment_to_income_pct,
       round(avg(has_bureau_history::int) * 100, 1)                    AS pct_with_bureau_history,
       round(avg((contract_type = 'Revolving loans')::int) * 100, 1)   AS pct_revolving
FROM mart.applicant_risk;

-- Q2. Which segments carry the most risk and exposure?
-- GROUPING SETS computes every dimension in one pass; GROUPING() tells us which one a row belongs to.
-- lift = segment difficulty rate / portfolio rate (1.25 = 25% riskier than average).
CREATE VIEW analytics.hc_segment_risk AS
WITH base AS (
    SELECT *,
           -- boundaries = credit-amount quartiles (270,000 / 513,531 / 808,650), rounded for labels
           CASE WHEN credit_amount < 270000 THEN '1. < 270k'  WHEN credit_amount < 513000 THEN '2. 270k-513k'
                WHEN credit_amount < 808650 THEN '3. 513k-809k' ELSE '4. >= 809k' END AS credit_size_band
    FROM mart.applicant_risk
),
grouped AS (
    SELECT CASE
             WHEN GROUPING(contract_type) = 0     THEN 'Contract type'
             WHEN GROUPING(income_type) = 0       THEN 'Income type'
             WHEN GROUPING(education) = 0         THEN 'Education'
             WHEN GROUPING(housing_type) = 0      THEN 'Housing type'
             WHEN GROUPING(occupation) = 0        THEN 'Occupation'
             WHEN GROUPING(region_rating) = 0     THEN 'Region rating'
             WHEN GROUPING(income_quintile) = 0   THEN 'Income band'
             WHEN GROUPING(credit_size_band) = 0  THEN 'Credit amount band'
             WHEN GROUPING(owns_realty) = 0       THEN 'Owns real estate'
             WHEN GROUPING(has_bureau_history) = 0 THEN 'Credit bureau record'
             WHEN GROUPING(age_band) = 0          THEN 'Age band (descriptive only)'
             WHEN GROUPING(gender) = 0            THEN 'Gender (descriptive only)'
           END AS dimension,
           coalesce(contract_type, income_type, education, housing_type,
                    occupation, 'Rating ' || region_rating, income_quintile, credit_size_band,
                    CASE WHEN GROUPING(owns_realty) = 0 THEN CASE WHEN owns_realty THEN 'Yes' ELSE 'No' END END,
                    CASE WHEN GROUPING(has_bureau_history) = 0 THEN CASE WHEN has_bureau_history THEN 'Has record' ELSE 'No record' END END,
                    age_band, gender, 'Not stated')               AS segment,
           count(*)                                               AS applicants,
           sum(payment_difficulty)                                AS difficulties,
           sum(credit_amount)                                     AS credit_exposure
    FROM base
    GROUP BY GROUPING SETS ((contract_type), (income_type), (education), (housing_type), (occupation),
                            (region_rating), (income_quintile), (credit_size_band), (owns_realty),
                            (has_bureau_history), (age_band), (gender))
)
SELECT g.dimension, g.segment, g.applicants,
       round(g.applicants * 100.0 / t.applicants, 2)              AS pct_of_applicants,
       g.difficulties,
       round(g.difficulties * 100.0 / g.applicants, 2)            AS difficulty_rate_pct,
       round((g.difficulties::numeric / g.applicants) / t.rate, 2) AS lift,
       g.credit_exposure,
       round(g.credit_exposure * 100 / t.exposure, 2)              AS pct_of_exposure,
       (g.applicants < 500)                                       AS small_segment   -- interpret with caution
FROM grouped g
CROSS JOIN (SELECT count(*) AS applicants, avg(payment_difficulty) AS rate, sum(credit_amount) AS exposure
            FROM mart.applicant_risk) t;

-- Q3. Repayment behaviour and credit history vs payment difficulty (all 18 scorecard factors, all applicants)
CREATE VIEW analytics.hc_factor_risk AS
SELECT b.factor,
       b.bin,
       (sf.factor IS NOT NULL)                                    AS used_in_scorecard,
       iv.information_value,
       count(*)                                                   AS applicants,
       round(avg(s.bad) * 100, 2)                                 AS difficulty_rate_pct,
       round(avg(s.bad) / (SELECT avg(bad) FROM scorecard.sample), 2) AS lift
FROM scorecard.applicant_bins b
JOIN scorecard.sample s USING (sk_id_curr)
JOIN scorecard.factor_iv iv USING (factor)
LEFT JOIN scorecard.selected_factors sf USING (factor)
GROUP BY b.factor, b.bin, sf.factor, iv.information_value;

-- Q4a. Portfolio by scorecard risk band: how much exposure and how many difficulties sit in each band?
CREATE VIEW analytics.hc_risk_band_summary AS
SELECT s.risk_band,
       count(*)                                                    AS applicants,
       round(count(*) * 100.0 / sum(count(*)) OVER (), 2)          AS pct_of_applicants,
       min(s.score) AS min_score, max(s.score) AS max_score,
       sum(m.credit_amount)                                        AS credit_exposure,
       round(sum(m.credit_amount) * 100 / sum(sum(m.credit_amount)) OVER (), 2) AS pct_of_exposure,
       sum(s.bad)                                                  AS difficulties,
       round(avg(s.bad) * 100, 2)                                  AS difficulty_rate_pct,
       round(sum(s.bad) * 100.0 / sum(sum(s.bad)) OVER (), 2)      AS pct_of_all_difficulties
FROM scorecard.applicant_score s
JOIN mart.applicant_risk m USING (sk_id_curr)
GROUP BY s.risk_band;

-- Q4b. Approval strategy: if we approve only applicants at or above a cut-off score, what happens?
-- Uses the VALIDATION sample only, so the numbers are an honest out-of-sample estimate.
CREATE VIEW analytics.hc_cutoff_strategy AS
WITH v AS (SELECT score, bad FROM scorecard.applicant_score WHERE sample = 'val'),
     tot AS (SELECT count(*) AS n, sum(bad) AS bads, count(*) - sum(bad) AS goods FROM v)
SELECT c.cutoff,
       round(count(*) FILTER (WHERE v.score >= c.cutoff) * 100.0 / tot.n, 2)            AS approval_rate_pct,
       round(avg(v.bad) FILTER (WHERE v.score >= c.cutoff) * 100, 2)                   AS bad_rate_approved_pct,
       round(avg(v.bad) FILTER (WHERE v.score <  c.cutoff) * 100, 2)                   AS bad_rate_declined_pct,
       round(sum(v.bad) FILTER (WHERE v.score <  c.cutoff) * 100.0 / tot.bads, 2)      AS pct_of_bads_avoided,
       round(count(*) FILTER (WHERE v.score < c.cutoff AND v.bad = 0) * 100.0 / tot.goods, 2) AS pct_of_goods_declined
FROM generate_series(450, 650, 5) AS c(cutoff)
CROSS JOIN v
CROSS JOIN tot
GROUP BY c.cutoff, tot.n, tot.bads, tot.goods;

-- =====================================================================
-- CMHC (Canadian mortgage market)
-- =====================================================================

-- Q5. Mortgage delinquency (90+ days) by geography: latest vs one year ago vs pre-COVID (2019) vs peak.
CREATE VIEW analytics.cmhc_delinquency_summary AS
WITH latest AS (SELECT max(quarter_start) AS q FROM cmhc.delinquency_rate),
stats AS (
    SELECT geography, geo_level, province_code,
           avg(delinquency_rate_pct) FILTER (WHERE year = 2019)    AS avg_2019,
           max(delinquency_rate_pct)                               AS peak_rate,
           min(delinquency_rate_pct)                               AS low_rate,
           (array_agg(quarter_label ORDER BY delinquency_rate_pct DESC, quarter_start DESC))[1] AS peak_quarter,
           (array_agg(quarter_label ORDER BY delinquency_rate_pct ASC,  quarter_start DESC))[1] AS low_quarter
    FROM cmhc.delinquency_rate GROUP BY geography, geo_level, province_code
)
SELECT d.geography, d.geo_level, d.province_code,
       d.quarter_label                                             AS latest_quarter,
       d.delinquency_rate_pct                                      AS latest_rate_pct,
       d.yoy_change_pp,
       round(s.avg_2019, 3)                                        AS avg_2019_rate_pct,
       round(d.delinquency_rate_pct - s.avg_2019, 3)               AS change_vs_2019_pp,
       s.peak_rate AS peak_rate_pct, s.peak_quarter,
       s.low_rate  AS low_rate_pct,  s.low_quarter,
       CASE WHEN d.yoy_change_pp >= 0.02 THEN 'Rising'
            WHEN d.yoy_change_pp <= -0.02 THEN 'Falling' ELSE 'Stable' END AS yoy_trend,
       rank() OVER (PARTITION BY d.geo_level ORDER BY d.delinquency_rate_pct DESC) AS rank_highest_in_level
FROM cmhc.delinquency_rate d
JOIN stats s USING (geography, geo_level, province_code)
WHERE d.quarter_start = (SELECT q FROM latest);

-- Q6. Who holds Canada's residential mortgages? Balance outstanding by lender type.
-- Market share is only computed for quarters where all four lender types report (2020 Q1 onward).
CREATE VIEW analytics.cmhc_market_share AS
WITH t AS (
    SELECT reporting_date, year, quarter, lender_type,
           sum(value)                                      AS value_outstanding_cad,
           sum(value) FILTER (WHERE insurance_status = 'Insured') AS insured_value_cad,
           count(*) FILTER (WHERE is_suppressed)           AS suppressed_cells
    FROM cmhc.mortgage_industry
    WHERE measure = 'Value outstanding' AND dimension = 'No Dimension'
    GROUP BY reporting_date, year, quarter, lender_type
)
SELECT t.*,
       round(insured_value_cad * 100 / value_outstanding_cad, 2) AS pct_insured,
       CASE WHEN count(*) OVER (PARTITION BY reporting_date) = 4
            THEN round(value_outstanding_cad * 100 / sum(value_outstanding_cad) OVER (PARTITION BY reporting_date), 2)
       END                                                         AS market_share_pct,
       round((value_outstanding_cad / lag(value_outstanding_cad, 4) OVER (PARTITION BY lender_type ORDER BY reporting_date) - 1) * 100, 2)
                                                                   AS yoy_growth_pct
FROM t;

-- Q7. Risk mix: share of balances / originations in each risk category
-- (debt-service ratio, loan-to-value, credit score, arrears...), by lender type and quarter.
-- Shares are only meaningful when no cell in the group is suppressed (complete_group = TRUE).
CREATE VIEW analytics.cmhc_risk_mix AS
WITH g AS (
    SELECT reporting_date, year, quarter, lender_type, measure, dimension, category,
           sum(value)                              AS value,
           count(*) FILTER (WHERE is_suppressed)   AS suppressed_cells
    FROM cmhc.mortgage_industry
    WHERE dimension NOT IN ('No Dimension', 'Mortgage Decrease Type', 'Mortgage Increase Type')
    GROUP BY reporting_date, year, quarter, lender_type, measure, dimension, category
)
SELECT g.*,
       round(value * 100 / sum(value) OVER w, 2)              AS share_pct,
       (sum(suppressed_cells) OVER w = 0)                     AS complete_group
FROM g
WINDOW w AS (PARTITION BY reporting_date, lender_type, measure, dimension);
