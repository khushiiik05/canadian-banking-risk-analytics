# Model Card – Application Risk Scorecard (built in SQL)

| Item | Detail |
|---|---|
| Purpose | Rank loan applicants by risk of **early payment difficulty** (Home Credit `TARGET`) |
| Type | Points-based application scorecard (Weight of Evidence), built entirely in PostgreSQL |
| Code | `sql/08_scorecard_bins.sql`, `sql/09_scorecard_model.sql`; tested in `sql/06_quality_checks.sql` |
| Data | `mart.applicant_risk`: 307,511 Home Credit applicants (international consumer lender; **not Canadian borrowers**) |
| Output | `scorecard.applicant_score`: score (higher = lower risk) and risk band A–E for every applicant |
| Status | Portfolio / educational model, not approved for real lending decisions |

## How it works
1. **Sample split:** 70% development (215,232) / 30% validation (92,279), assigned by an MD5 hash of the
   applicant ID (reproducible). Bad rates are 8.06% and 8.10%.
2. **Binning:** 18 candidate factors grouped into bins. "No history" is always its own bin.
3. **Weight of Evidence** per bin, from the development sample only: WoE = ln(% of goods ÷ % of bads).
4. **Factor selection:** Information Value ≥ 0.02, keeping the strongest factor in each family to limit double counting.
5. **Points:** points = 28.85 × WoE (scaling: 600 points = 50:1 good:bad odds; +20 points doubles the odds). Base = 557.
6. **Risk bands:** development-sample score quintiles. E < 538 ≤ D < 563 ≤ C < 583 ≤ B < 603 ≤ A.

## Factors and points
| Factor (IV) | Bins → points |
|---|---|
| External credit score avg (0.60) | <0.30: −35 · 0.30–0.40: −18 · 0.40–0.50: −2 · 0.50–0.60: +14 · 0.60–0.70: +28 · ≥0.70: +42 · missing: +3 |
| Years employed (0.11) | <1: −11 · 1–3: −10 · 3–5: −6 · 5–10: +3 · 10+: +14 · not employed (pension etc.): +12 |
| Bureau credit history length (0.08) | none: −7 · <2 yrs: −12 · 2–5: −1 · 5–7: +7 · 7+: +10 |
| Credit-to-goods price (0.07) | ≤1.00: +5 · 1.00–1.15: +7 · 1.15–1.25: −5 · >1.25: −13 · missing: −2 |
| Previous refusal rate (0.07) | none: +10 · 0%: +4 · 1–25%: 0 · 26–50%: −11 · >50%: −22 |
| Credit card utilization (0.07) | no card: +1 · 0%: +12 · 1–30%: +7 · 31–70%: −5 · 71–90%: −18 · >90%: −30 · no limit data: −17 |
| Instalments paid late (0.06) | none: +10 · 0%: +5 · 1–5%: +5 · 6–15%: −3 · 16–30%: −8 · >30%: −16 |
| Education (0.05) | higher/academic: +13 · incomplete higher: 0 · secondary: −3 · lower secondary: −10 |
| Region rating (0.05) | 1: +16 · 2: +1 · 3: −10 |

Not used: contract type, credit-to-income, payment-to-income, car ownership (IV < 0.02); income type, bureau active
credits, bureau worst delinquency, instalment max days late, POS days past due (overlap with a stronger factor in
the same family).

## Performance
| Sample | AUC | Gini | KS |
|---|---|---|---|
| Development | 0.7398 | 0.4796 | 0.3567 |
| **Validation** | **0.7356** | **0.4711** | **0.3447** |

AUC, Gini and KS were computed in SQL and confirmed independently with scikit-learn (identical to 4 decimals).
The small gap between samples means no meaningful overfitting. PSI between samples = 0.00006 (stable).

| Band (validation) | Score | Share | Bad rate |
|---|---|---|---|
| A (lowest risk) | 603–680 | 20.9% | 1.93% |
| B | 583–602 | 19.5% | 3.46% |
| C | 563–582 | 20.1% | 6.29% |
| D | 538–562 | 20.0% | 9.68% |
| E (highest risk) | 425–537 | 19.4% | 19.66% |

Band E applicants are about 10× as likely to have payment difficulty as band A.

## Fairness review
Gender, age, family status and number of children are protected grounds under Canadian human-rights law
and are **not** scorecard inputs. Outcomes were still checked by group (validation sample):

| Group | Share in bands D/E | Actual bad rate |
|---|---|---|
| Age < 25 | 82.2% | 12.29% |
| Age 25–34 | 56.8% | 10.75% |
| Age 35–44 | 38.2% | 8.41% |
| Age 45–54 | 31.2% | 7.00% |
| Age 55–64 | 24.0% | 5.51% |
| Age 65+ | 17.5% | 3.65% |
| Female | 36.3% | 6.99% |
| Male | 45.4% | 10.24% |

**Finding:** within the same band, applicants under 25 have a *lower* bad rate than older applicants
(band E: 17.1% vs 20–21% for ages 25–44; band C: 3.9% vs 6–7%). The score modestly **over-penalises young
applicants**, most likely because *years employed* and *credit history length* rise with age and act as proxies.
In band A, bad rates are similar across ages (1.1–2.1%).

**Options (decision pending):** cap or remove the age-correlated factors and re-measure; or keep them and
apply group-level monitoring. Any change must be re-validated.

## Limitations
- **Equal weights:** every factor has weight 1 (sum of WoE), a simplification compared with fitting weights by
  logistic regression. Correlated factors can still overlap partly.
- **Target definition:** "late more than X days on one of the first Y instalments". X and Y are undisclosed. It is
  not a write-off or 90-day default.
- **Scope:** one international lender's applicants, in an undisclosed currency, at one point in time. Not
  representative of Canadian borrowers and not comparable with the CMHC mortgage data.
- **Reject inference:** only booked loans have outcomes; applicants who were declined are not represented.
- The external credit scores (`EXT_SOURCE_*`) are anonymised third-party scores whose construction is unknown.
