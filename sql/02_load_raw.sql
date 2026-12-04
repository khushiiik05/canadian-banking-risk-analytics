-- Load the Home Credit CSV files into the raw layer, then add keys and indexes.
-- Run from the project root with psql (\copy reads files from the client machine):
--     psql -X -v ON_ERROR_STOP=1 -f sql/01_raw_tables.sql -f sql/02_load_raw.sql
-- In CSV format, an empty unquoted field is loaded as NULL.

\timing on

\copy raw.application_train     FROM 'data/raw/home_credit/application_train.csv'     WITH (FORMAT csv, HEADER true)
\copy raw.application_test      FROM 'data/raw/home_credit/application_test.csv'      WITH (FORMAT csv, HEADER true)
\copy raw.bureau                FROM 'data/raw/home_credit/bureau.csv'                WITH (FORMAT csv, HEADER true)
\copy raw.bureau_balance        FROM 'data/raw/home_credit/bureau_balance.csv'        WITH (FORMAT csv, HEADER true)
\copy raw.previous_application  FROM 'data/raw/home_credit/previous_application.csv'  WITH (FORMAT csv, HEADER true)
\copy raw.installments_payments FROM 'data/raw/home_credit/installments_payments.csv' WITH (FORMAT csv, HEADER true)
\copy raw.pos_cash_balance      FROM 'data/raw/home_credit/POS_CASH_balance.csv'      WITH (FORMAT csv, HEADER true)
\copy raw.credit_card_balance   FROM 'data/raw/home_credit/credit_card_balance.csv'   WITH (FORMAT csv, HEADER true)

-- Primary keys (verified unique and non-null in Phase 1).
-- installments_payments has no natural key (one row = one payment), so it gets none.
ALTER TABLE raw.application_train    ADD PRIMARY KEY (sk_id_curr);
ALTER TABLE raw.application_test     ADD PRIMARY KEY (sk_id_curr);
ALTER TABLE raw.bureau               ADD PRIMARY KEY (sk_id_bureau);
ALTER TABLE raw.bureau_balance       ADD PRIMARY KEY (sk_id_bureau, months_balance);
ALTER TABLE raw.previous_application ADD PRIMARY KEY (sk_id_prev);
ALTER TABLE raw.pos_cash_balance     ADD PRIMARY KEY (sk_id_prev, months_balance);
ALTER TABLE raw.credit_card_balance  ADD PRIMARY KEY (sk_id_prev, months_balance);

-- Indexes on the columns used to join tables (speed up GROUP BY / JOIN on sk_id_curr).
-- No FOREIGN KEY constraints: Phase 1 found orphan rows (e.g. bureau_balance credits missing
-- from bureau), which are kept on purpose in the raw layer.
CREATE INDEX ON raw.bureau (sk_id_curr);
CREATE INDEX ON raw.previous_application (sk_id_curr);
CREATE INDEX ON raw.installments_payments (sk_id_curr);
CREATE INDEX ON raw.installments_payments (sk_id_prev, num_instalment_version, num_instalment_number);
CREATE INDEX ON raw.pos_cash_balance (sk_id_curr);
CREATE INDEX ON raw.credit_card_balance (sk_id_curr);

ANALYZE;  -- refresh the planner's statistics after a bulk load
