-- =====================================================================
-- Data quality checks: re-runnable tests of the whole pipeline.
-- Each check returns PASS or FAIL with the actual value found.
-- Run:  psql -X -f sql/06_quality_checks.sql
-- =====================================================================
WITH checks(check_name, expected, actual) AS (
    -- Completeness: raw row counts equal the source files (Phase 1)
    SELECT 'raw.application_train rows',     307511::numeric,   (SELECT count(*) FROM raw.application_train)
    UNION ALL SELECT 'raw.bureau rows',               1716428,  (SELECT count(*) FROM raw.bureau)
    UNION ALL SELECT 'raw.bureau_balance rows',       27299925, (SELECT count(*) FROM raw.bureau_balance)
    UNION ALL SELECT 'raw.previous_application rows', 1670214,  (SELECT count(*) FROM raw.previous_application)
    UNION ALL SELECT 'raw.installments_payments rows',13605401, (SELECT count(*) FROM raw.installments_payments)
    UNION ALL SELECT 'raw.pos_cash_balance rows',     10001358, (SELECT count(*) FROM raw.pos_cash_balance)
    UNION ALL SELECT 'raw.credit_card_balance rows',  3840312,  (SELECT count(*) FROM raw.credit_card_balance)

    -- Cleaning rules applied (expected = 0 remaining problems)
    UNION ALL SELECT 'R1 no 365243 left in days_employed', 0, (SELECT count(*) FROM clean.application WHERE days_employed = 365243)
    UNION ALL SELECT 'R1 not-employed flag count',     55374, (SELECT count(*) FROM clean.application WHERE is_not_employed)
    UNION ALL SELECT 'R2 no XNA gender/organization',      0, (SELECT count(*) FROM clean.application WHERE 'XNA' IN (code_gender, organization_type))
    UNION ALL SELECT 'R4 no bureau dates < -100 years',    0, (SELECT count(*) FROM clean.bureau WHERE days_credit_enddate < -36500 OR days_enddate_fact < -36500)
    UNION ALL SELECT 'R5 no negative bureau debt',         0, (SELECT count(*) FROM clean.bureau WHERE amt_credit_sum_debt < 0)
    UNION ALL SELECT 'R6 no 365243 in previous dates',     0, (SELECT count(*) FROM clean.previous_application
                                                               WHERE 365243 IN (days_first_drawing, days_first_due, days_last_due_1st_version, days_last_due, days_termination))
    UNION ALL SELECT 'R7 no XNA/XAP in reject reason',     0, (SELECT count(*) FROM clean.previous_application WHERE code_reject_reason IN ('XNA','XAP'))

    -- R9 conservation: aggregating payments must not lose or invent money
    UNION ALL SELECT 'R9 payments conserved (count)',
              (SELECT count(amt_payment) FROM raw.installments_payments), (SELECT sum(n_payments) FROM clean.instalment)
    UNION ALL SELECT 'R9 payments conserved (amount)',
              (SELECT sum(amt_payment) FROM raw.installments_payments),  (SELECT sum(amt_paid) FROM clean.instalment)

    -- Mart: one row per applicant, target preserved
    UNION ALL SELECT 'mart rows = applicants', (SELECT count(*) FROM raw.application_train), (SELECT count(*) FROM mart.applicant_risk)
    UNION ALL SELECT 'mart payment-difficulty count',
              (SELECT sum(target) FROM raw.application_train), (SELECT sum(payment_difficulty) FROM mart.applicant_risk)
    -- raw.bureau also holds application_test applicants' records (excluded from the mart by design),
    -- so compare with the bureau rows that belong to train applicants. (JOIN, not IN: much faster.)
    UNION ALL SELECT 'mart bureau count = train applicants'' bureau rows',
              (SELECT count(*) FROM raw.bureau b JOIN raw.application_train t USING (sk_id_curr)),
              (SELECT sum(bureau_credits) FROM mart.applicant_risk)
    UNION ALL SELECT 'income bands do not overlap', 0,
              (SELECT count(*) FROM (SELECT income FROM mart.applicant_risk GROUP BY income HAVING count(DISTINCT income_quintile) > 1) s)

    -- CMHC
    UNION ALL SELECT 'cmhc delinquency rows (45 x 56)',  2520, (SELECT count(*) FROM cmhc.delinquency_rate)
    UNION ALL SELECT 'cmhc delinquency missing rates',   0,    (SELECT count(*) FROM cmhc.delinquency_rate WHERE delinquency_rate_pct IS NULL)
    UNION ALL SELECT 'cmhc geographies without province',0,    (SELECT count(*) FROM cmhc.geography WHERE province_code IS NULL)
    UNION ALL SELECT 'cmhc industry rows (7 sheets)',    11896,(SELECT count(*) FROM cmhc.mortgage_industry)
    UNION ALL SELECT 'cmhc suppressed cells kept NULL',  1958, (SELECT count(*) FROM cmhc.mortgage_industry WHERE is_suppressed)

    -- Scorecard
    UNION ALL SELECT 'scorecard: every applicant scored',  (SELECT count(*) FROM mart.applicant_risk), (SELECT count(*) FROM scorecard.applicant_score)
    UNION ALL SELECT 'scorecard: 9 bins per applicant',    0, (SELECT count(*) FROM (SELECT sk_id_curr FROM scorecard.applicant_bins b
                                                               JOIN scorecard.selected_factors USING (factor) GROUP BY 1 HAVING count(*) <> 9) s)
    UNION ALL SELECT 'scorecard: every bin has points',    0, (SELECT count(*) FROM scorecard.bin_woe w JOIN scorecard.selected_factors USING (factor)
                                                               LEFT JOIN scorecard.points p USING (factor, bin) WHERE p.points IS NULL)
    UNION ALL SELECT 'scorecard: validation AUC >= 0.70',  1, (SELECT (auc >= 0.70)::int FROM scorecard.v_performance WHERE sample = 'val')
    -- Analytics
    UNION ALL SELECT 'analytics: each segment dimension covers all applicants', 0,
              (SELECT count(*) FROM (SELECT dimension FROM analytics.hc_segment_risk GROUP BY 1
                                     HAVING sum(applicants) <> (SELECT count(*) FROM mart.applicant_risk)) s)
    UNION ALL SELECT 'analytics: risk bands hold all difficulties', (SELECT sum(payment_difficulty) FROM mart.applicant_risk),
              (SELECT sum(difficulties) FROM analytics.hc_risk_band_summary)
    UNION ALL SELECT 'analytics: delinquency summary has 45 geographies', 45, (SELECT count(*) FROM analytics.cmhc_delinquency_summary)
    UNION ALL SELECT 'analytics: market shares sum to 100% per quarter', 0,
              (SELECT count(*) FROM (SELECT reporting_date FROM analytics.cmhc_market_share WHERE market_share_pct IS NOT NULL
                                     GROUP BY 1 HAVING abs(sum(market_share_pct) - 100) > 0.05) s)
    UNION ALL SELECT 'scorecard: bad rate rises A->E (val)', 1, (SELECT (bool_and(bad_rate_pct > prev))::int FROM (
                                                               SELECT bad_rate_pct, lag(bad_rate_pct) OVER (ORDER BY risk_band) prev
                                                               FROM scorecard.v_band_performance WHERE sample = 'val') s WHERE prev IS NOT NULL)
)
SELECT CASE WHEN expected = actual THEN 'PASS' ELSE 'FAIL' END AS result, check_name, expected, actual
FROM checks;
