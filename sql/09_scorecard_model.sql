-- =====================================================================
-- Scorecard step 2: factor selection, points, applicant scores, risk bands,
-- and validation (AUC, Gini, KS, PSI, fairness check).
--
-- Scaling convention: 600 points = odds of 50 goods per 1 bad, and every
-- +20 points doubles the odds ("PDO" = points to double the odds = 20).
--   factor = PDO / ln(2)       offset = 600 - factor * ln(50)
--   points(bin) = factor * WoE(bin)
--   score = offset + factor * ln(dev goods / dev bads) + sum of the applicant's bin points
--
-- Simplification (documented): each selected factor gets weight 1 (sum of WoE).
-- To limit double counting, only one factor per family is kept (see selected_factors).
-- Run:  psql -X -v ON_ERROR_STOP=1 -f sql/09_scorecard_model.sql
-- =====================================================================

-- ---------- Selected factors (IV >= 0.02, strongest in each family) ----------
DROP TABLE IF EXISTS scorecard.selected_factors CASCADE;
CREATE TABLE scorecard.selected_factors (factor TEXT PRIMARY KEY, family TEXT, reason TEXT);
INSERT INTO scorecard.selected_factors VALUES
 ('External credit score (avg)',         'External scores',  'Strongest factor (IV 0.60)'),
 ('Years employed',                      'Employment',       'Medium IV; chosen over Income type, whose Pensioner group duplicates Not employed'),
 ('Bureau: credit history length',       'Credit bureau',    'Strongest bureau factor; active credits and worst delinquency share its No-record bin'),
 ('Credit-to-goods price',               'Loan structure',   'Strongest loan-structure factor; affordability ratios had IV < 0.02'),
 ('Previous applications: refusal rate', 'Home Credit history', 'Past refusals'),
 ('Instalments: share paid late',        'Home Credit repayment', 'Chosen over max days late (higher IV)'),
 ('Credit card: avg utilization',        'Revolving credit', 'Utilization is a standard revolving-risk signal'),
 ('Education',                           'Profile',          'Weak but stable'),
 ('Region rating',                       'Profile',          'Home Credit''s own regional risk rating');

-- ---------- Points table (the scorecard itself) ----------
DROP TABLE IF EXISTS scorecard.points CASCADE;
CREATE TABLE scorecard.points AS
WITH scale AS (SELECT 20 / ln(2) AS factor, 600 - (20 / ln(2)) * ln(50) AS offset_pts)
SELECT w.factor, w.bin, w.applicants AS dev_applicants, w.bad_rate_pct AS dev_bad_rate_pct,
       round(w.woe::numeric, 4)                  AS woe,
       round((s.factor * w.woe)::numeric)::int   AS points
FROM scorecard.bin_woe w
JOIN scorecard.selected_factors f USING (factor)
CROSS JOIN scale s;
ALTER TABLE scorecard.points ADD PRIMARY KEY (factor, bin);

-- Base points: score of an applicant whose every bin is exactly average (WoE = 0)
DROP TABLE IF EXISTS scorecard.base CASCADE;
CREATE TABLE scorecard.base AS
SELECT round(600 - (20 / ln(2)) * ln(50)
             + (20 / ln(2)) * ln(sum(1 - bad)::numeric / sum(bad)))::int AS base_points
FROM scorecard.sample WHERE sample = 'dev';

-- ---------- Score every applicant ----------
DROP TABLE IF EXISTS scorecard.applicant_score CASCADE;
CREATE TABLE scorecard.applicant_score AS
SELECT s.sk_id_curr, s.sample, s.bad,
       (SELECT base_points FROM scorecard.base) + sum(p.points) AS score
FROM scorecard.sample s
JOIN scorecard.applicant_bins b USING (sk_id_curr)
JOIN scorecard.points p ON p.factor = b.factor AND p.bin = b.bin
GROUP BY s.sk_id_curr, s.sample, s.bad;
ALTER TABLE scorecard.applicant_score ADD PRIMARY KEY (sk_id_curr);

-- ---------- Risk bands: cut-offs = development-sample score quintiles ----------
DROP TABLE IF EXISTS scorecard.band_cutoffs CASCADE;
CREATE TABLE scorecard.band_cutoffs AS
SELECT percentile_disc(ARRAY[0.2, 0.4, 0.6, 0.8]) WITHIN GROUP (ORDER BY score) AS cuts
FROM scorecard.applicant_score WHERE sample = 'dev';

ALTER TABLE scorecard.applicant_score ADD COLUMN risk_band TEXT;
UPDATE scorecard.applicant_score a SET risk_band = CASE
    WHEN a.score <  c.cuts[1] THEN 'E (highest risk)'
    WHEN a.score <  c.cuts[2] THEN 'D'
    WHEN a.score <  c.cuts[3] THEN 'C'
    WHEN a.score <  c.cuts[4] THEN 'B'
    ELSE 'A (lowest risk)' END
FROM scorecard.band_cutoffs c;

-- ---------- Validation metrics ----------
-- AUC = probability that a random good applicant scores higher than a random bad one
--       (0.5 = coin flip, 1.0 = perfect). Computed with the rank-sum (Mann-Whitney) formula;
--       tied scores get their average rank.
-- Gini = 2*AUC - 1.   KS = largest gap between the cumulative good and bad distributions.
CREATE OR REPLACE VIEW scorecard.v_performance AS
WITH ranked AS (
    SELECT sample, bad, score,
           rank() OVER w + (count(*) OVER (PARTITION BY sample, score) - 1) / 2.0 AS avg_rank
    FROM scorecard.applicant_score
    WINDOW w AS (PARTITION BY sample ORDER BY score)
),
auc AS (
    SELECT sample,
           (sum(avg_rank) FILTER (WHERE bad = 0)
             - count(*) FILTER (WHERE bad = 0) * (count(*) FILTER (WHERE bad = 0) + 1) / 2.0)
           / (count(*) FILTER (WHERE bad = 0) * count(*) FILTER (WHERE bad = 1)) AS auc,
           count(*) AS applicants,
           round(avg(bad) * 100, 2) AS bad_rate_pct
    FROM ranked GROUP BY sample
),
cum AS (
    SELECT sample, score,
           sum(count(*) FILTER (WHERE bad = 0)) OVER (PARTITION BY sample ORDER BY score)
             / sum(count(*) FILTER (WHERE bad = 0)) OVER (PARTITION BY sample) AS cum_good,
           sum(count(*) FILTER (WHERE bad = 1)) OVER (PARTITION BY sample ORDER BY score)
             / sum(count(*) FILTER (WHERE bad = 1)) OVER (PARTITION BY sample) AS cum_bad
    FROM scorecard.applicant_score GROUP BY sample, score
),
ks AS (SELECT sample, max(cum_bad - cum_good) AS ks FROM cum GROUP BY sample)
SELECT a.sample, a.applicants, a.bad_rate_pct,
       round(a.auc, 4) AS auc, round(2 * a.auc - 1, 4) AS gini, round(k.ks, 4) AS ks
FROM auc a JOIN ks k USING (sample);

-- Bad rate by risk band (should rise steadily from A to E, in both samples)
CREATE OR REPLACE VIEW scorecard.v_band_performance AS
SELECT sample, risk_band, count(*) AS applicants,
       round(count(*) * 100.0 / sum(count(*)) OVER (PARTITION BY sample), 1) AS pct_of_sample,
       min(score) AS min_score, max(score) AS max_score,
       round(avg(bad) * 100, 2) AS bad_rate_pct
FROM scorecard.applicant_score
GROUP BY sample, risk_band;

-- PSI (population stability index): do dev and val have the same band mix?
-- < 0.10 stable | 0.10-0.25 some shift | > 0.25 major shift
CREATE OR REPLACE VIEW scorecard.v_psi AS
WITH d AS (SELECT risk_band, pct_of_sample / 100 AS p FROM scorecard.v_band_performance WHERE sample = 'dev'),
     v AS (SELECT risk_band, pct_of_sample / 100 AS p FROM scorecard.v_band_performance WHERE sample = 'val')
SELECT round(sum((v.p - d.p) * ln(v.p / d.p)), 5) AS psi FROM d JOIN v USING (risk_band);

-- Fairness check on the validation sample: protected attributes are not in the score,
-- but results are monitored by group. "Flagged" = bands D or E.
CREATE OR REPLACE VIEW scorecard.v_fairness AS
SELECT 'Gender' AS attribute, coalesce(m.gender, 'Unknown') AS grp,
       count(*) AS applicants, round(avg(s.score), 1) AS avg_score,
       round(avg((s.risk_band IN ('D', 'E (highest risk)'))::int) * 100, 1) AS pct_flagged_d_e,
       round(avg(s.bad) * 100, 2) AS actual_bad_rate_pct
FROM scorecard.applicant_score s JOIN mart.applicant_risk m USING (sk_id_curr)
WHERE s.sample = 'val' GROUP BY 2
UNION ALL
SELECT 'Age band', m.age_band, count(*), round(avg(s.score), 1),
       round(avg((s.risk_band IN ('D', 'E (highest risk)'))::int) * 100, 1),
       round(avg(s.bad) * 100, 2)
FROM scorecard.applicant_score s JOIN mart.applicant_risk m USING (sk_id_curr)
WHERE s.sample = 'val' GROUP BY 2;

ANALYZE scorecard.applicant_score;
