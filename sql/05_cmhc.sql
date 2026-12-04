-- =====================================================================
-- CMHC Canadian mortgage market data (aggregate; never joined to Home Credit).
-- Input: CSVs written by src/export_cmhc_csv.py (format change only).
-- Output tables, all "long" (one row per date x category) for SQL and Power BI:
--   cmhc.geography          reference table: geography -> level, province
--   cmhc.delinquency_rate   Equifax 90+ day mortgage delinquency, by geography x quarter
--   cmhc.mortgage_industry  OSFI / StatCan residential mortgage statistics, all 7 sheets
--   cmhc.v_nonbank_arrears  view: non-bank arrears rates by bucket
-- Run from the project root:  psql -X -v ON_ERROR_STOP=1 -f sql/05_cmhc.sql
-- =====================================================================
\timing on
DROP SCHEMA IF EXISTS cmhc CASCADE;
CREATE SCHEMA cmhc;

-- ---------------------------------------------------------------------
-- 1. Delinquency rate: load each CSV line as text, then unpivot in SQL.
--    This keeps working when CMHC adds new quarter columns.
-- ---------------------------------------------------------------------
CREATE TABLE cmhc.stg_delinquency_lines (
    line_no BIGINT GENERATED ALWAYS AS IDENTITY,   -- preserves file order
    line    TEXT
);
\copy cmhc.stg_delinquency_lines (line) FROM 'data/processed/cmhc/delinquency_wide.csv' WITH (FORMAT text)

CREATE TEMP VIEW delinquency_cells AS
WITH header AS (               -- line 1: row_order, Geography, 2012Q3, 2012Q4, ...
    SELECT string_to_array(line, ',') AS cols FROM cmhc.stg_delinquency_lines WHERE line_no = 1
),
body AS (
    SELECT string_to_array(line, ',') AS vals FROM cmhc.stg_delinquency_lines WHERE line_no > 1
)
SELECT b.vals[1]::int            AS row_order,
       b.vals[2]                 AS geography_source,
       h.cols[c.pos]             AS quarter_label,
       NULLIF(c.val, '')         AS rate_text
FROM body b
CROSS JOIN header h
CROSS JOIN LATERAL unnest(b.vals) WITH ORDINALITY AS c(val, pos)   -- one row per cell
WHERE c.pos > 2;                                                   -- skip row_order and Geography

-- Reference table. Geography level comes from the sheet's section headings
-- ("Provinces", "Selected Metropolitan Areas"), found by row order.
CREATE TABLE cmhc.geography AS
WITH r AS (SELECT DISTINCT row_order, geography_source FROM delinquency_cells),
     sec AS (SELECT max(row_order) FILTER (WHERE geography_source = 'Provinces')                   AS prov_row,
                    max(row_order) FILTER (WHERE geography_source = 'Selected Metropolitan Areas') AS cma_row
             FROM r)
SELECT r.row_order,
       r.geography_source,
       CASE WHEN r.row_order < sec.prov_row THEN 'Country'
            WHEN r.row_order < sec.cma_row  THEN 'Province'
            ELSE 'Metropolitan area' END AS geo_level
FROM r CROSS JOIN sec
WHERE r.geography_source NOT IN ('Provinces', 'Selected Metropolitan Areas');

ALTER TABLE cmhc.geography
    ADD PRIMARY KEY (geography_source),
    ADD COLUMN geography     TEXT,   -- display name
    ADD COLUMN province_code TEXT,
    ADD COLUMN province_name TEXT;

-- Province of each geography (CMAs mapped to their province; Ottawa-Gatineau spans ON/QC and
-- is assigned to Ontario, where most of its population lives).
UPDATE cmhc.geography g SET province_code = m.code
FROM (VALUES
    ('Canada', 'CA'),
    ('Newfoundland','NL'), ('Prince Edward Island','PE'), ('Nova Scotia','NS'), ('New Brunswick','NB'),
    ('Québec','QC'), ('Ontario','ON'), ('Manitoba','MB'), ('Saskatchewan','SK'), ('Alberta','AB'),
    ('British Columbia','BC'),
    ('St.John''s','NL'), ('Charlottetown','PE'), ('Halifax','NS'), ('Moncton','NB'), ('Saint John','NB'),
    ('Saguenay','QC'), ('Québec City','QC'), ('Sherbrooke','QC'), ('Trois-Riviéres','QC'), ('Montréal','QC'),
    ('Ottawa-Gatineau','ON'), ('Kingston','ON'), ('Peterborough','ON'), ('Oshawa','ON'), ('Toronto','ON'),
    ('Hamilton','ON'), ('St. Catharines-Niagara','ON'), ('Kitchener-Cambridge-Waterloo','ON'),
    ('Brantford','ON'), ('Guelph','ON'), ('London','ON'), ('Windsor','ON'), ('Barrie','ON'),
    ('Greater Sudbury','ON'), ('Thunder Bay','ON'), ('Winnipeg','MB'), ('Regina','SK'), ('Saskatoon','SK'),
    ('Calgary','AB'), ('Edmonton','AB'), ('Kelowna','BC'), ('Abbotsford-Mission','BC'), ('Vancouver','BC'),
    ('Victoria','BC')
) AS m(name, code)
WHERE g.geography_source = m.name;

UPDATE cmhc.geography g SET province_name = p.name
FROM (VALUES ('CA','Canada'), ('NL','Newfoundland and Labrador'), ('PE','Prince Edward Island'),
             ('NS','Nova Scotia'), ('NB','New Brunswick'), ('QC','Quebec'), ('ON','Ontario'),
             ('MB','Manitoba'), ('SK','Saskatchewan'), ('AB','Alberta'), ('BC','British Columbia')) AS p(code, name)
WHERE g.province_code = p.code;

-- Display names: official province names; fix two spellings from the source file.
UPDATE cmhc.geography SET geography = CASE
    WHEN geo_level = 'Province'            THEN province_name
    WHEN geography_source = 'St.John''s'      THEN 'St. John''s'
    WHEN geography_source = 'Trois-Riviéres'  THEN 'Trois-Rivières'
    ELSE geography_source END;

-- Fact table: one row per geography x quarter
CREATE TABLE cmhc.delinquency_rate AS
SELECT g.geography,
       g.geo_level,
       g.province_code,
       g.province_name,
       d.quarter_label,                                                         -- e.g. 2026Q2
       left(d.quarter_label, 4)::int                                            AS year,
       right(d.quarter_label, 1)::int                                           AS quarter,
       make_date(left(d.quarter_label, 4)::int, right(d.quarter_label, 1)::int * 3 - 2, 1) AS quarter_start,
       (make_date(left(d.quarter_label, 4)::int, right(d.quarter_label, 1)::int * 3 - 2, 1)
            + interval '3 months - 1 day')::date                                AS quarter_end,
       d.rate_text::numeric                                                     AS delinquency_rate_pct
FROM delinquency_cells d
JOIN cmhc.geography g USING (geography_source);

ALTER TABLE cmhc.delinquency_rate ADD PRIMARY KEY (geography, quarter_label);

-- Year-over-year change (same quarter last year): a standard way to read seasonal data
ALTER TABLE cmhc.delinquency_rate ADD COLUMN yoy_change_pp NUMERIC;
UPDATE cmhc.delinquency_rate d SET yoy_change_pp = d.delinquency_rate_pct - p.delinquency_rate_pct
FROM cmhc.delinquency_rate p
WHERE p.geography = d.geography AND p.year = d.year - 1 AND p.quarter = d.quarter;

COMMENT ON TABLE cmhc.delinquency_rate IS
  'Share of mortgages 90+ days past due (%). Source: Equifax Canada via CMHC. Not seasonally adjusted.';

-- ---------------------------------------------------------------------
-- 2. Residential Mortgage Industry data: 7 sheets -> one long table
-- ---------------------------------------------------------------------
CREATE TABLE cmhc.stg_rmi_applications   (reporting_date DATE, lender_type TEXT, value NUMERIC);
CREATE TABLE cmhc.stg_rmi_approvals      (reporting_date DATE, lender_type TEXT, value NUMERIC);
CREATE TABLE cmhc.stg_rmi_decreases      (reporting_date DATE, lender_type TEXT, insurance_status TEXT, category TEXT, value NUMERIC);
CREATE TABLE cmhc.stg_rmi_n_originated   (reporting_date DATE, lender_type TEXT, insurance_status TEXT, category TEXT, value NUMERIC);
CREATE TABLE cmhc.stg_rmi_n_outstanding  (reporting_date DATE, lender_type TEXT, insurance_status TEXT, dimension TEXT, category TEXT, value NUMERIC);
CREATE TABLE cmhc.stg_rmi_v_outstanding  (reporting_date DATE, lender_type TEXT, insurance_status TEXT, dimension TEXT, category TEXT, value NUMERIC);
CREATE TABLE cmhc.stg_rmi_v_originated   (reporting_date DATE, lender_type TEXT, insurance_status TEXT, dimension TEXT, category TEXT, value NUMERIC);

\copy cmhc.stg_rmi_applications  FROM 'data/processed/cmhc/rmi_applications.csv'                 WITH (FORMAT csv, HEADER true)
\copy cmhc.stg_rmi_approvals     FROM 'data/processed/cmhc/rmi_approvals.csv'                    WITH (FORMAT csv, HEADER true)
\copy cmhc.stg_rmi_decreases     FROM 'data/processed/cmhc/rmi_mortgage_decreases.csv'           WITH (FORMAT csv, HEADER true)
\copy cmhc.stg_rmi_n_originated  FROM 'data/processed/cmhc/rmi_number_of_loans_originated.csv'   WITH (FORMAT csv, HEADER true)
\copy cmhc.stg_rmi_n_outstanding FROM 'data/processed/cmhc/rmi_number_of_loans_outstanding.csv'  WITH (FORMAT csv, HEADER true)
\copy cmhc.stg_rmi_v_outstanding FROM 'data/processed/cmhc/rmi_total_loan_value_outstanding.csv' WITH (FORMAT csv, HEADER true)
\copy cmhc.stg_rmi_v_originated  FROM 'data/processed/cmhc/rmi_total_loan_value_originated.csv'  WITH (FORMAT csv, HEADER true)

CREATE TABLE cmhc.mortgage_industry AS
SELECT reporting_date, lender_type, 'All' AS insurance_status, 'No Dimension' AS dimension, 'No Category' AS category,
       'Applications' AS measure, 'count' AS unit, value FROM cmhc.stg_rmi_applications
UNION ALL
SELECT reporting_date, lender_type, 'All', 'No Dimension', 'No Category',
       'Approvals', 'count', value FROM cmhc.stg_rmi_approvals
UNION ALL
SELECT reporting_date, lender_type, insurance_status, 'Mortgage Decrease Type', category,
       'Mortgage decreases', 'CAD', value FROM cmhc.stg_rmi_decreases
UNION ALL
SELECT reporting_date, lender_type, insurance_status, 'Mortgage Increase Type', category,
       'Loans originated', 'count', value FROM cmhc.stg_rmi_n_originated
UNION ALL
SELECT reporting_date, lender_type, insurance_status, dimension, category,
       'Loans outstanding', 'count', value FROM cmhc.stg_rmi_n_outstanding
UNION ALL
SELECT reporting_date, lender_type, insurance_status, dimension, category,
       'Value outstanding', 'CAD', value FROM cmhc.stg_rmi_v_outstanding
UNION ALL
SELECT reporting_date, lender_type, insurance_status, dimension, category,
       'Value originated', 'CAD', value FROM cmhc.stg_rmi_v_originated;

-- The two "outstanding" sheets spell the same dimension differently; standardise it.
UPDATE cmhc.mortgage_industry SET dimension = 'Loan to Value Ratio Category'
WHERE dimension = 'Loan To Value Ratio Category';
UPDATE cmhc.mortgage_industry SET dimension = 'Mortgage Increase Type'
WHERE dimension = 'Mortgage Increases Type';

-- Blank cells were suppressed by CMHC for confidentiality: keep them NULL and flag them.
ALTER TABLE cmhc.mortgage_industry
    ADD COLUMN is_suppressed BOOLEAN,
    ADD COLUMN year INT,
    ADD COLUMN quarter INT;
UPDATE cmhc.mortgage_industry SET
    is_suppressed = (value IS NULL),
    year          = extract(year FROM reporting_date),
    quarter       = extract(quarter FROM reporting_date);
ALTER TABLE cmhc.mortgage_industry
    ADD PRIMARY KEY (measure, reporting_date, lender_type, insurance_status, dimension, category);

COMMENT ON TABLE cmhc.mortgage_industry IS
  'CMHC Residential Mortgage Industry data (OSFI E2 for chartered banks; StatCan Survey of Non-Bank Mortgage Lenders). '
  'Quarterly. NULL value = suppressed for confidentiality, not zero. Amounts in Canadian dollars.';

-- ---------------------------------------------------------------------
-- 3. Non-bank arrears rates (chartered banks are not covered by this source)
-- ---------------------------------------------------------------------
CREATE VIEW cmhc.v_nonbank_arrears AS
SELECT a.reporting_date,
       a.year,
       a.quarter,
       a.lender_type,
       a.insurance_status,
       a.category                                   AS arrears_bucket,
       a.value                                      AS loans_in_arrears,
       t.value                                      AS loans_outstanding,
       round(a.value / NULLIF(t.value, 0) * 100, 3) AS arrears_rate_pct
FROM cmhc.mortgage_industry a
JOIN cmhc.mortgage_industry t
  ON  t.measure = 'Loans outstanding' AND t.dimension = 'No Dimension'
  AND t.reporting_date = a.reporting_date AND t.lender_type = a.lender_type
  AND t.insurance_status = a.insurance_status
WHERE a.measure = 'Loans outstanding' AND a.dimension = 'Arrear Type';

DROP TABLE cmhc.stg_rmi_applications, cmhc.stg_rmi_approvals, cmhc.stg_rmi_decreases,
           cmhc.stg_rmi_n_originated, cmhc.stg_rmi_n_outstanding, cmhc.stg_rmi_v_outstanding,
           cmhc.stg_rmi_v_originated;
DROP TABLE cmhc.stg_delinquency_lines CASCADE;
