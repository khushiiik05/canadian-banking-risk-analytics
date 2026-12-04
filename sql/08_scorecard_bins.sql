-- =====================================================================
-- Scorecard step 1: sample split, factor binning, Weight of Evidence (WoE)
-- and Information Value (IV).
--
-- Key terms
--   good = payment_difficulty 0, bad = payment_difficulty 1
--   WoE(bin) = ln( share of all goods in this bin / share of all bads in this bin )
--              > 0  : bin is safer than average     < 0 : riskier than average
--   IV(factor) = sum over bins of (good share - bad share) * WoE
--              < 0.02 useless | 0.02-0.1 weak | 0.1-0.3 medium | > 0.3 strong
--
-- Fairness: gender, age, family status and children are protected grounds under
-- Canadian human-rights law and are NOT used as scorecard factors.
-- Run:  psql -X -v ON_ERROR_STOP=1 -f sql/08_scorecard_bins.sql
-- =====================================================================
DROP SCHEMA IF EXISTS scorecard CASCADE;
CREATE SCHEMA scorecard;

-- ---------- 70% development / 30% validation split ----------
-- Deterministic: based on an MD5 hash of the applicant ID, so it is identical on every run.
CREATE TABLE scorecard.sample AS
SELECT sk_id_curr,
       payment_difficulty AS bad,
       CASE WHEN ('x' || substr(md5(sk_id_curr::text), 1, 8))::bit(32)::bigint % 100 < 70
            THEN 'dev' ELSE 'val' END AS sample
FROM mart.applicant_risk;
ALTER TABLE scorecard.sample ADD PRIMARY KEY (sk_id_curr);

-- ---------- Bins: one row per applicant x factor ----------
-- Bin labels start with a number so they sort in risk-logical order.
CREATE TABLE scorecard.applicant_bins AS
WITH m AS (
    SELECT *,
           (SELECT avg(v) FROM unnest(ARRAY[ext_source_1, ext_source_2, ext_source_3]) v) AS ext_avg
    FROM mart.applicant_risk
)
SELECT m.sk_id_curr, f.factor, f.bin
FROM m
CROSS JOIN LATERAL (VALUES
    ('External credit score (avg)', CASE
        WHEN ext_avg IS NULL THEN '0 Missing'
        WHEN ext_avg < 0.30 THEN '1 < 0.30'   WHEN ext_avg < 0.40 THEN '2 0.30-0.40'
        WHEN ext_avg < 0.50 THEN '3 0.40-0.50' WHEN ext_avg < 0.60 THEN '4 0.50-0.60'
        WHEN ext_avg < 0.70 THEN '5 0.60-0.70' ELSE '6 >= 0.70' END),
    ('Years employed', CASE
        WHEN is_not_employed THEN '0 Not employed (pension etc.)'
        WHEN years_employed < 1 THEN '1 < 1'  WHEN years_employed < 3 THEN '2 1-3'
        WHEN years_employed < 5 THEN '3 3-5'  WHEN years_employed < 10 THEN '4 5-10'
        ELSE '5 10+' END),
    ('Payment-to-income (annuity/income)', CASE
        WHEN annuity_to_income IS NULL THEN '0 Missing'
        WHEN annuity_to_income < 0.10 THEN '1 < 10%'   WHEN annuity_to_income < 0.15 THEN '2 10-15%'
        WHEN annuity_to_income < 0.20 THEN '3 15-20%'  WHEN annuity_to_income < 0.30 THEN '4 20-30%'
        ELSE '5 >= 30%' END),
    ('Credit-to-income', CASE
        WHEN credit_to_income < 2 THEN '1 < 2x'  WHEN credit_to_income < 3 THEN '2 2-3x'
        WHEN credit_to_income < 4 THEN '3 3-4x'  WHEN credit_to_income < 6 THEN '4 4-6x'
        ELSE '5 >= 6x' END),
    ('Credit-to-goods price', CASE
        WHEN credit_to_goods IS NULL THEN '0 Missing (revolving)'
        WHEN credit_to_goods <= 1.00 THEN '1 <= 1.00'  WHEN credit_to_goods <= 1.15 THEN '2 1.00-1.15'
        WHEN credit_to_goods <= 1.25 THEN '3 1.15-1.25' ELSE '4 > 1.25' END),
    ('Education', CASE
        WHEN education IN ('Higher education', 'Academic degree') THEN '1 Higher / academic'
        WHEN education = 'Incomplete higher' THEN '2 Incomplete higher'
        WHEN education = 'Secondary / secondary special' THEN '3 Secondary'
        ELSE '4 Lower secondary' END),
    ('Income type', CASE
        WHEN income_type IN ('Working', 'Commercial associate', 'State servant', 'Pensioner')
             THEN '1 ' || income_type
        ELSE '2 Other (n < 100 each)' END),
    ('Contract type', CASE contract_type WHEN 'Cash loans' THEN '1 Cash loans' ELSE '2 Revolving loans' END),
    ('Owns car', CASE WHEN owns_car THEN '1 Yes' ELSE '2 No' END),
    ('Region rating', region_rating || ' Rating ' || region_rating),   -- e.g. '2 Rating 2'
    ('Bureau: active credits', CASE
        WHEN NOT has_bureau_history THEN '0 No bureau record'
        WHEN bureau_active_credits = 0 THEN '1 0'  WHEN bureau_active_credits <= 2 THEN '2 1-2'
        WHEN bureau_active_credits <= 4 THEN '3 3-4' ELSE '4 5+' END),
    ('Bureau: credit history length', CASE
        WHEN NOT has_bureau_history THEN '0 No bureau record'
        WHEN bureau_history_years < 2 THEN '1 < 2 yrs'  WHEN bureau_history_years < 5 THEN '2 2-5 yrs'
        WHEN bureau_history_years < 7 THEN '3 5-7 yrs'  ELSE '4 7+ yrs' END),
    ('Bureau: worst monthly delinquency', CASE
        WHEN NOT has_bureau_history THEN '0 No bureau record'
        WHEN bureau_worst_dpd_level IS NULL THEN '1 No monthly status data'
        WHEN bureau_worst_dpd_level = 0 THEN '2 Always on time'
        WHEN bureau_worst_dpd_level = 1 THEN '3 Worst 1-30 DPD'
        ELSE '4 Worst 31+ DPD' END),
    ('Previous applications: refusal rate', CASE
        WHEN NOT has_previous_application THEN '0 No previous application'
        WHEN prev_refusal_rate = 0 THEN '1 0%'      WHEN prev_refusal_rate <= 0.25 THEN '2 1-25%'
        WHEN prev_refusal_rate <= 0.50 THEN '3 26-50%' ELSE '4 > 50%' END),
    ('Instalments: share paid late', CASE
        WHEN NOT has_instalment_history THEN '0 No instalment history'
        WHEN inst_late_rate = 0 THEN '1 0%'          WHEN inst_late_rate <= 0.05 THEN '2 1-5%'
        WHEN inst_late_rate <= 0.15 THEN '3 6-15%'    WHEN inst_late_rate <= 0.30 THEN '4 16-30%'
        ELSE '5 > 30%' END),
    ('Instalments: max days late', CASE
        WHEN NOT has_instalment_history THEN '0 No instalment history'
        WHEN inst_max_days_late IS NULL THEN '5 Unpaid instalment'
        WHEN inst_max_days_late = 0 THEN '1 Never late'  WHEN inst_max_days_late <= 10 THEN '2 1-10 days'
        WHEN inst_max_days_late <= 30 THEN '3 11-30 days' ELSE '4 > 30 days' END),
    ('POS/cash loans: max days past due', CASE
        WHEN pos_max_dpd IS NULL THEN '0 No POS/cash history'
        WHEN pos_max_dpd = 0 THEN '1 0'  WHEN pos_max_dpd <= 30 THEN '2 1-30' ELSE '3 > 30' END),
    ('Credit card: avg utilization', CASE
        WHEN NOT has_credit_card THEN '0 No credit card'
        WHEN cc_avg_utilization IS NULL THEN '1 No limit data'
        WHEN cc_avg_utilization = 0 THEN '2 0%'       WHEN cc_avg_utilization <= 0.30 THEN '3 1-30%'
        WHEN cc_avg_utilization <= 0.70 THEN '4 31-70%' WHEN cc_avg_utilization <= 0.90 THEN '5 71-90%'
        ELSE '6 > 90%' END)
) AS f(factor, bin);
CREATE INDEX ON scorecard.applicant_bins (sk_id_curr);

-- ---------- WoE per bin, calculated on the DEVELOPMENT sample only ----------
CREATE TABLE scorecard.bin_woe AS
WITH counts AS (
    SELECT b.factor, b.bin,
           count(*) FILTER (WHERE s.bad = 0) AS goods,
           count(*) FILTER (WHERE s.bad = 1) AS bads
    FROM scorecard.applicant_bins b
    JOIN scorecard.sample s USING (sk_id_curr)
    WHERE s.sample = 'dev'
    GROUP BY b.factor, b.bin
),
totals AS (
    SELECT factor, sum(goods) AS total_goods, sum(bads) AS total_bads FROM counts GROUP BY factor
)
SELECT c.factor, c.bin, c.goods, c.bads,
       c.goods + c.bads                                         AS applicants,
       round(c.bads::numeric / (c.goods + c.bads) * 100, 2)     AS bad_rate_pct,
       -- +0.5 smoothing avoids ln(0) for bins with no goods or no bads
       ln(((c.goods + 0.5) / t.total_goods) / ((c.bads + 0.5) / t.total_bads))  AS woe,
       ((c.goods + 0.5) / t.total_goods - (c.bads + 0.5) / t.total_bads)
         * ln(((c.goods + 0.5) / t.total_goods) / ((c.bads + 0.5) / t.total_bads)) AS iv_part
FROM counts c JOIN totals t USING (factor);
ALTER TABLE scorecard.bin_woe ADD PRIMARY KEY (factor, bin);

-- ---------- Information Value per factor ----------
CREATE VIEW scorecard.factor_iv AS
SELECT factor,
       round(sum(iv_part)::numeric, 4) AS information_value,
       CASE WHEN sum(iv_part) < 0.02 THEN 'Not useful'
            WHEN sum(iv_part) < 0.10 THEN 'Weak'
            WHEN sum(iv_part) < 0.30 THEN 'Medium'
            ELSE 'Strong' END        AS strength,
       count(*)                       AS bins
FROM scorecard.bin_woe
GROUP BY factor;
