# Data Cleaning Rules (Phase 2)

Every rule comes from a Phase 1 finding and was measured before it was applied.
Rules are implemented in `sql/03_clean.sql` and tested in `sql/06_quality_checks.sql`.
**The raw layer is never modified.** Every rule works on a copy in the `clean` schema.

| Rule | Table | Problem (evidence) | Treatment | Rows affected |
|---|---|---|---|---|
| R1 | application | `DAYS_EMPLOYED = 365243` is a code for "not employed" (55,352 pensioners + 22 unemployed) | Set to NULL; add `is_not_employed` flag | 55,374 |
| R2 | application | Hidden missing values: `CODE_GENDER = 'XNA'`, `ORGANIZATION_TYPE = 'XNA'`, `NAME_FAMILY_STATUS = 'Unknown'` | Set to NULL | 4 / 55,374 / 2 |
| R3 | application | Income outliers (max 117,000,000; 99.9th percentile 900,000) | **Flag** `is_income_outlier` (> 10,000,000); not deleted | 3 |
| R4 | bureau | Dates more than 100 years before the application | Set to NULL | 134 end dates + 1 fact date |
| R5 | bureau | Negative outstanding debt (overpayment); negative credit limits | Debt → 0; limit → NULL | 8,418 / 351 |
| R6 | previous_application | `365243` placeholder in 5 date columns | Set to NULL | up to 934,444 per column |
| R7 | previous_application | `XNA` (not available) / `XAP` (not applicable) in text columns | Set to NULL (all text columns) | e.g. 1.35M reject reasons = XAP |
| R8 | previous_application | `SELLERPLACE_AREA = -1`; negative down payments | Set to NULL | 762,675 / 2 |
| R9 | installments_payments | One instalment paid in several partial payments (640,905 instalments) | Sum payments per instalment → `clean.instalment` | 13.6M payments → 12.95M instalments |

## Design decisions
- **application_test is excluded** from clean and mart: it has no outcome, so it cannot inform risk rates.
  It stays in `raw` for any later model scoring.
- **Missing history is not filled with zeros.** An applicant with no bureau record gets
  `has_bureau_history = FALSE` and NULL bureau measures. "No credit file" is itself a risk signal
  (payment-difficulty rate 10.12% vs 7.73%).
- **History is aggregated by `SK_ID_CURR`**, which is always present, to avoid losing the orphan rows found in Phase 1.
- **Income bands use fixed percentile boundaries**, so identical incomes always fall in the same band
  (bands are therefore not exactly equal in size; many incomes are round numbers).
- **Why R9 matters:** measured per payment row, 9.5% of rows look underpaid; measured per instalment
  after summing split payments, only 0.04% are. Without R9 the underpayment problem would be overstated about 240×.
- **CMHC suppressed cells** stay NULL with `is_suppressed = TRUE`, and are never treated as zero.
- **CMHC display names:** provinces use official names (e.g. "Newfoundland and Labrador"); two source spellings
  are corrected for display ("Trois-Rivières", "St. John's"). The original value is kept in `cmhc.geography.geography_source`.
