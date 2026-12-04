-- =====================================================================
-- Clean layer: apply the Phase 1 data-quality rules.
-- The raw layer is never changed; every fix happens on a copy here.
-- Rule numbers (R1, R2, ...) are listed in documentation/cleaning_rules.md.
-- Run:  psql -X -v ON_ERROR_STOP=1 -f sql/03_clean.sql
-- =====================================================================
\timing on
DROP SCHEMA IF EXISTS clean CASCADE;
CREATE SCHEMA clean;

-- ---------------------------------------------------------------------
-- 1. Applications (train only: test has no outcome, so it stays in raw)
-- ---------------------------------------------------------------------
CREATE TABLE clean.application AS
SELECT * FROM raw.application_train;

ALTER TABLE clean.application
    ADD PRIMARY KEY (sk_id_curr),
    ADD COLUMN is_not_employed   BOOLEAN,
    ADD COLUMN is_income_outlier BOOLEAN;

-- R1: 365243 in DAYS_EMPLOYED is a code for "not employed" (pensioners/unemployed), not a number.
UPDATE clean.application SET is_not_employed = (days_employed = 365243);
UPDATE clean.application SET days_employed = NULL WHERE days_employed = 365243;

-- R2: hidden missing values written as text codes.
UPDATE clean.application SET code_gender        = NULL WHERE code_gender = 'XNA';
UPDATE clean.application SET organization_type  = NULL WHERE organization_type = 'XNA';
UPDATE clean.application SET name_family_status = NULL WHERE name_family_status = 'Unknown';

-- R3: flag (do not delete) implausible incomes; analysis uses medians or excludes flagged rows.
UPDATE clean.application SET is_income_outlier = (amt_income_total > 10000000);

-- ---------------------------------------------------------------------
-- 2. Credit bureau records (credits at other lenders)
-- ---------------------------------------------------------------------
CREATE TABLE clean.bureau AS
SELECT * FROM raw.bureau;
ALTER TABLE clean.bureau ADD PRIMARY KEY (sk_id_bureau);
CREATE INDEX ON clean.bureau (sk_id_curr);

-- R4: dates more than 100 years before the application are impossible.
UPDATE clean.bureau SET days_credit_enddate = NULL WHERE days_credit_enddate < -36500;
UPDATE clean.bureau SET days_enddate_fact   = NULL WHERE days_enddate_fact   < -36500;
UPDATE clean.bureau SET days_credit_update  = NULL WHERE days_credit_update  < -36500;

-- R5: negative debt = the client overpaid -> no debt outstanding. Negative limits are invalid.
UPDATE clean.bureau SET amt_credit_sum_debt  = 0    WHERE amt_credit_sum_debt  < 0;
UPDATE clean.bureau SET amt_credit_sum_limit = NULL WHERE amt_credit_sum_limit < 0;

-- Monthly bureau status, with the letter/number code translated to a days-past-due (DPD) level.
-- Kept as a view (27M rows) because it is only used for aggregation.
CREATE VIEW clean.bureau_balance AS
SELECT sk_id_bureau,
       months_balance,
       status,
       CASE status WHEN '0' THEN 0 WHEN '1' THEN 1 WHEN '2' THEN 2
                   WHEN '3' THEN 3 WHEN '4' THEN 4 WHEN '5' THEN 5 END AS dpd_level,  -- C / X -> NULL
       CASE status WHEN '0' THEN 'On time'      WHEN '1' THEN '1-30 DPD'  WHEN '2' THEN '31-60 DPD'
                   WHEN '3' THEN '61-90 DPD'    WHEN '4' THEN '91-120 DPD'
                   WHEN '5' THEN '120+ DPD / written off'
                   WHEN 'C' THEN 'Closed'       WHEN 'X' THEN 'Unknown' END AS status_label
FROM raw.bureau_balance;

-- ---------------------------------------------------------------------
-- 3. Previous Home Credit applications
-- ---------------------------------------------------------------------
CREATE TABLE clean.previous_application AS
SELECT * FROM raw.previous_application;
ALTER TABLE clean.previous_application ADD PRIMARY KEY (sk_id_prev);
CREATE INDEX ON clean.previous_application (sk_id_curr);

-- R6: 365243 placeholder in date columns.
UPDATE clean.previous_application SET days_first_drawing        = NULL WHERE days_first_drawing        = 365243;
UPDATE clean.previous_application SET days_first_due            = NULL WHERE days_first_due            = 365243;
UPDATE clean.previous_application SET days_last_due_1st_version = NULL WHERE days_last_due_1st_version = 365243;
UPDATE clean.previous_application SET days_last_due             = NULL WHERE days_last_due             = 365243;
UPDATE clean.previous_application SET days_termination          = NULL WHERE days_termination          = 365243;

-- R7: XNA ("not available") and XAP ("not applicable") -> NULL in every text column.
--     Done with a loop over the table's text columns instead of 16 near-identical statements.
DO $$
DECLARE col text;
BEGIN
    FOR col IN
        SELECT column_name FROM information_schema.columns
        WHERE table_schema = 'clean' AND table_name = 'previous_application' AND data_type = 'text'
    LOOP
        EXECUTE format('UPDATE clean.previous_application SET %I = NULL WHERE %I IN (''XNA'', ''XAP'')', col, col);
    END LOOP;
END $$;

-- R8: -1 means "unknown seller area"; negative down payments are invalid.
UPDATE clean.previous_application SET sellerplace_area  = NULL WHERE sellerplace_area  = -1;
UPDATE clean.previous_application SET amt_down_payment  = NULL WHERE amt_down_payment  < 0;
UPDATE clean.previous_application SET rate_down_payment = NULL WHERE rate_down_payment < 0;

-- ---------------------------------------------------------------------
-- 4. Instalments: one row per INSTALMENT (raw = one row per payment)
-- ---------------------------------------------------------------------
-- R9: partial payments are summed so a split instalment is not mistaken for an underpayment.
CREATE TABLE clean.instalment AS
SELECT sk_id_prev,
       min(sk_id_curr)                AS sk_id_curr,
       num_instalment_version,
       num_instalment_number,
       min(days_instalment)           AS days_due,
       max(amt_instalment)            AS amt_due,           -- identical within an instalment (Phase 1)
       count(amt_payment)             AS n_payments,
       sum(amt_payment)               AS amt_paid,
       max(days_entry_payment)        AS days_last_payment
FROM raw.installments_payments
GROUP BY sk_id_prev, num_instalment_version, num_instalment_number;

ALTER TABLE clean.instalment
    ADD PRIMARY KEY (sk_id_prev, num_instalment_version, num_instalment_number),
    ADD COLUMN days_late    DOUBLE PRECISION,
    ADD COLUMN is_late      BOOLEAN,
    ADD COLUMN amt_shortfall NUMERIC,
    ADD COLUMN is_underpaid BOOLEAN,
    ADD COLUMN is_unpaid    BOOLEAN;

UPDATE clean.instalment SET
    days_late     = greatest(days_last_payment - days_due, 0),            -- NULL if never paid
    is_late       = (days_last_payment > days_due),
    amt_shortfall = greatest(amt_due - coalesce(amt_paid, 0), 0),
    is_underpaid  = (coalesce(amt_paid, 0) < amt_due * 0.99),             -- 1% tolerance for rounding
    is_unpaid     = (n_payments = 0);
CREATE INDEX ON clean.instalment (sk_id_curr);

-- ---------------------------------------------------------------------
-- 5. Monthly POS/cash loan and credit card snapshots (no fixes needed -> views)
-- ---------------------------------------------------------------------
CREATE VIEW clean.pos_cash_balance AS
SELECT * FROM raw.pos_cash_balance;

CREATE VIEW clean.credit_card_balance AS
SELECT *,
       CASE WHEN amt_credit_limit_actual > 0
            THEN amt_balance / amt_credit_limit_actual END AS utilization   -- NULL when no limit
FROM raw.credit_card_balance;

ANALYZE;
