-- =====================================================================
-- Mart layer: analysis-ready tables for SQL analysis and Power BI.
-- mart.applicant_risk = ONE ROW PER APPLICANT (307,511 rows), combining the
-- application with summaries of the applicant's credit history.
--
-- History is aggregated by sk_id_curr (always present) rather than by chaining
-- through sk_id_prev / sk_id_bureau, which would drop orphan rows (Phase 1).
-- An applicant with no history gets has_* = FALSE and NULL summaries; we do not
-- invent zeros for history that does not exist.
--
-- Monetary amounts are in Home Credit's undisclosed currency (NOT Canadian dollars).
-- Run:  psql -X -v ON_ERROR_STOP=1 -f sql/04_mart.sql
-- =====================================================================
\timing on
DROP SCHEMA IF EXISTS mart CASCADE;
CREATE SCHEMA mart;

-- ---------- Credit bureau: other lenders ----------
CREATE TEMP TABLE agg_bureau AS
SELECT sk_id_curr,
       count(*)                                                       AS bureau_credits,
       count(*) FILTER (WHERE credit_active = 'Active')               AS bureau_active_credits,
       count(*) FILTER (WHERE credit_active IN ('Bad debt', 'Sold'))  AS bureau_bad_or_sold,
       sum(amt_credit_sum_debt)   FILTER (WHERE credit_active = 'Active') AS bureau_active_debt,
       sum(amt_credit_sum_overdue)                                    AS bureau_amt_overdue,
       max(credit_day_overdue)                                        AS bureau_max_days_overdue,
       min(days_credit)                                               AS bureau_oldest_credit_days
FROM clean.bureau
GROUP BY sk_id_curr;

-- Worst monthly delinquency ever reported on any bureau credit (0 = always on time .. 5 = 120+ DPD)
CREATE TEMP TABLE agg_bureau_balance AS
SELECT b.sk_id_curr, max(bb.dpd_level) AS bureau_worst_dpd_level
FROM clean.bureau b
JOIN clean.bureau_balance bb USING (sk_id_bureau)
GROUP BY b.sk_id_curr;

-- ---------- Previous Home Credit applications ----------
CREATE TEMP TABLE agg_prev AS
SELECT sk_id_curr,
       count(*)                                                      AS prev_applications,
       count(*) FILTER (WHERE name_contract_status = 'Approved')     AS prev_approved,
       count(*) FILTER (WHERE name_contract_status = 'Refused')      AS prev_refused,
       round(avg((name_contract_status = 'Refused')::int), 4)        AS prev_refusal_rate
FROM clean.previous_application
GROUP BY sk_id_curr;

-- ---------- Instalment repayment behaviour on previous Home Credit loans ----------
CREATE TEMP TABLE agg_inst AS
SELECT sk_id_curr,
       count(*)                                          AS inst_count,
       round(avg(is_late::int), 4)                       AS inst_late_rate,
       max(days_late)                                    AS inst_max_days_late,
       round(avg(days_late) FILTER (WHERE is_late)::numeric, 1) AS inst_avg_days_late_when_late,
       count(*) FILTER (WHERE days_late > 30)            AS inst_late_30plus,
       round(avg(is_underpaid::int), 4)                  AS inst_underpaid_rate,
       sum(amt_shortfall)                                AS inst_total_shortfall
FROM clean.instalment
GROUP BY sk_id_curr;

-- ---------- Monthly POS/cash loan status ----------
CREATE TEMP TABLE agg_pos AS
SELECT sk_id_curr,
       max(sk_dpd_def)                         AS pos_max_dpd,
       count(*) FILTER (WHERE sk_dpd_def > 0)  AS pos_months_in_dpd
FROM clean.pos_cash_balance
GROUP BY sk_id_curr;

-- ---------- Monthly credit card status ----------
CREATE TEMP TABLE agg_cc AS
SELECT sk_id_curr,
       round(avg(utilization)::numeric, 4)     AS cc_avg_utilization,
       round(max(utilization)::numeric, 4)     AS cc_max_utilization,
       max(sk_dpd_def)                         AS cc_max_dpd
FROM clean.credit_card_balance
GROUP BY sk_id_curr;

-- ---------- One row per applicant ----------
CREATE TABLE mart.applicant_risk AS
SELECT
    a.sk_id_curr,
    a.target                                                          AS payment_difficulty,  -- 1 = yes

    -- loan
    a.name_contract_type                                              AS contract_type,
    a.amt_credit                                                      AS credit_amount,
    a.amt_annuity                                                     AS annuity_amount,
    a.amt_goods_price                                                 AS goods_price,
    a.amt_income_total                                                AS income,
    round(a.amt_credit  / NULLIF(a.amt_income_total, 0), 3)           AS credit_to_income,
    round(a.amt_annuity / NULLIF(a.amt_income_total, 0), 4)           AS annuity_to_income,  -- payment burden
    round(a.amt_credit  / NULLIF(a.amt_goods_price, 0), 3)            AS credit_to_goods,    -- loan-to-value style

    -- borrower
    a.code_gender                                                     AS gender,
    round(-a.days_birth / 365.25, 1)                                  AS age_years,
    round(-a.days_employed / 365.25, 1)                               AS years_employed,
    a.is_not_employed,
    a.name_income_type                                                AS income_type,
    a.name_education_type                                             AS education,
    a.name_family_status                                              AS family_status,
    a.name_housing_type                                               AS housing_type,
    a.occupation_type                                                 AS occupation,
    a.organization_type                                               AS organization,
    a.cnt_children                                                    AS children,
    a.cnt_fam_members                                                 AS family_members,
    (a.flag_own_car = 'Y')                                            AS owns_car,
    (a.flag_own_realty = 'Y')                                         AS owns_realty,
    a.region_rating_client                                            AS region_rating,
    a.ext_source_1, a.ext_source_2, a.ext_source_3,
    a.is_income_outlier,

    -- bands for reporting
    CASE WHEN -a.days_birth / 365.25 < 25 THEN '1. <25'
         WHEN -a.days_birth / 365.25 < 35 THEN '2. 25-34'
         WHEN -a.days_birth / 365.25 < 45 THEN '3. 35-44'
         WHEN -a.days_birth / 365.25 < 55 THEN '4. 45-54'
         WHEN -a.days_birth / 365.25 < 65 THEN '5. 55-64'
         ELSE '6. 65+' END                                            AS age_band,
    -- fixed percentile boundaries, so equal incomes always fall in the same band
    CASE WHEN a.amt_income_total <= q.p20 THEN 'Q1 (lowest)'
         WHEN a.amt_income_total <= q.p40 THEN 'Q2'
         WHEN a.amt_income_total <= q.p60 THEN 'Q3'
         WHEN a.amt_income_total <= q.p80 THEN 'Q4'
         ELSE 'Q5 (highest)' END                                      AS income_quintile,

    -- history flags: "no history" is information, not a gap
    (b.sk_id_curr  IS NOT NULL)                                       AS has_bureau_history,
    (p.sk_id_curr  IS NOT NULL)                                       AS has_previous_application,
    (i.sk_id_curr  IS NOT NULL)                                       AS has_instalment_history,
    (cc.sk_id_curr IS NOT NULL)                                       AS has_credit_card,

    -- history summaries
    b.bureau_credits, b.bureau_active_credits, b.bureau_bad_or_sold, b.bureau_active_debt,
    b.bureau_amt_overdue, b.bureau_max_days_overdue,
    round(-b.bureau_oldest_credit_days / 365.25, 1)                   AS bureau_history_years,
    bb.bureau_worst_dpd_level,
    p.prev_applications, p.prev_approved, p.prev_refused, p.prev_refusal_rate,
    i.inst_count, i.inst_late_rate, i.inst_max_days_late, i.inst_avg_days_late_when_late,
    i.inst_late_30plus, i.inst_underpaid_rate, i.inst_total_shortfall,
    pc.pos_max_dpd, pc.pos_months_in_dpd,
    cc.cc_avg_utilization, cc.cc_max_utilization, cc.cc_max_dpd
FROM clean.application a
CROSS JOIN (SELECT percentile_cont(0.2) WITHIN GROUP (ORDER BY amt_income_total) AS p20,
                   percentile_cont(0.4) WITHIN GROUP (ORDER BY amt_income_total) AS p40,
                   percentile_cont(0.6) WITHIN GROUP (ORDER BY amt_income_total) AS p60,
                   percentile_cont(0.8) WITHIN GROUP (ORDER BY amt_income_total) AS p80
            FROM clean.application) q
LEFT JOIN agg_bureau         b  USING (sk_id_curr)
LEFT JOIN agg_bureau_balance bb USING (sk_id_curr)
LEFT JOIN agg_prev           p  USING (sk_id_curr)
LEFT JOIN agg_inst           i  USING (sk_id_curr)
LEFT JOIN agg_pos            pc USING (sk_id_curr)
LEFT JOIN agg_cc             cc USING (sk_id_curr);

ALTER TABLE mart.applicant_risk ADD PRIMARY KEY (sk_id_curr);
ANALYZE mart.applicant_risk;
