# Phase 3 – Key Insights (SQL Analytics)

All figures come from the views in `sql/10_analytics.sql`, verified by `sql/06_quality_checks.sql`.
Home Credit and CMHC are **separate analyses**: Home Credit is an international consumer lender
(undisclosed currency, not Canadian borrowers); CMHC is the Canadian residential mortgage market (CAD).

---

## Part A – Consumer loan portfolio (Home Credit)

### A1. Portfolio at a glance (`hc_portfolio_kpis`)
| KPI | Value |
|---|---|
| Applicants | 307,511 |
| Payment-difficulty rate | **8.07%** (24,825 applicants) |
| Share of credit exposure with difficulty | 7.52% |
| Median payment-to-income | 16.3% |
| Median credit-to-income | 3.27× |
| Applicants with a credit bureau record | 85.7% |
| Revolving loans | 9.5% of applicants |

### A2. Where the risk concentrates (`hc_segment_risk`)
Segments with at least 1% of applicants. Lift = segment rate ÷ portfolio rate.

| Higher risk | Rate | Lift | | Lower risk | Rate | Lift |
|---|---|---|---|---|---|---|
| Renting an apartment | 12.3% | 1.53 | | Accountants | 4.8% | 0.60 |
| Living with parents | 11.7% | 1.45 | | Region rating 1 | 4.8% | 0.60 |
| Drivers | 11.3% | 1.40 | | Higher education | 5.4% | 0.66 |
| Region rating 3 | 11.1% | 1.38 | | Pensioners | 5.4% | 0.67 |
| Lower secondary education | 10.9% | 1.35 | | Revolving loans | 5.5% | 0.68 |
| Laborers | 10.6% | 1.31 | | State servants | 5.8% | 0.71 |

- **Concentration risk:** laborers are 17.1% of credit exposure and are 31% riskier than average.
  Region-rating-3 areas hold 15.1% of exposure at 1.38× lift.
- **Mid-sized loans are riskiest.** Difficulty rates by loan-size quartile: 7.4% (smallest), 9.4%, 9.1%, 6.4% (largest).
  The largest loans are the safest, probably because they get stricter underwriting.
- **Home ownership barely matters** (7.96% owners vs 8.32% non-owners), but **housing situation does**:
  renters and people living with parents are clearly riskier.

### A3. Repayment behaviour signals (`hc_factor_risk`)
- Past behaviour at Home Credit predicts future difficulty. More than 30% of past instalments paid late → 13.1% rate.
  More than 50% of previous applications refused → 15.8%.
- **Credit card utilization** is a strong warning sign: above 90% → 19.9%, versus 5.4% for cards with 0% utilization.
- **Thin credit file:** no credit bureau record → 10.1%, versus 7.7% with a record.
- **Affordability ratios are weak predictors** in this data (Information Value < 0.02). Payment-to-income does not
  separate good and bad borrowers as well as behaviour and external scores do.

### A4. Scorecard bands and approval strategy (`hc_risk_band_summary`, `hc_cutoff_strategy`)
| Band | Share of applicants | Share of exposure | Difficulty rate | Share of all difficulties |
|---|---|---|---|---|
| A (lowest risk) | 20.8% | 25.0% | 1.9% | 4.9% |
| B | 19.7% | 20.9% | 3.6% | 8.7% |
| C | 20.0% | 19.9% | 5.9% | 14.5% |
| D | 20.1% | 18.4% | 9.7% | 24.1% |
| E (highest risk) | 19.5% | 15.9% | 19.8% | **47.8%** |

**Band E holds almost half of all payment difficulties but only 16% of exposure.**

Cut-off trade-off, on the validation sample (applicants the scorecard never saw):

| Approve if score ≥ | Approval rate | Bad rate of approved | Bads avoided | Goods declined |
|---|---|---|---|---|
| 500 | 96.5% | 7.3% | 13.4% | 2.6% |
| 520 | 90.2% | 6.3% | 30.0% | 8.1% |
| **540** | **79.3%** | **5.2%** | **49.2%** | **18.2%** |
| 560 | 63.5% | 4.1% | 68.2% | 33.8% |
| 580 | 43.5% | 2.9% | 84.6% | 54.0% |

At a cut-off of 540, the lender would approve about 4 in 5 applicants, avoid about half of the future payment
difficulties, and cut the bad rate among approved loans from 8.1% to 5.2%. The cost is declining 18% of good
customers. The right cut-off depends on the margin earned on a good loan versus the loss on a bad one.

---

## Part B – Canadian mortgage market (CMHC)

### B1. Mortgage delinquency, 90+ days (`cmhc_delinquency_summary`; Equifax via CMHC; 2026 Q2)
| Geography | Rate | 1-yr change | 2019 average | Trend |
|---|---|---|---|---|
| Canada | 0.25% | +0.03 pp | 0.285% | Rising |
| **Ontario** | **0.30%** | **+0.08 pp** | **0.130%** | Rising: **2.3× its 2019 level**, near its series high (0.31%, 2012 Q3) |
| British Columbia | 0.24% | +0.06 pp | 0.155% | Rising, above 2019 |
| Saskatchewan | 0.36% (highest province) | −0.03 pp | 0.723% | Falling, about half its 2019 level |
| Quebec | 0.17% (lowest province) | −0.01 pp | 0.360% | Stable |

- **Nationally, delinquency is still slightly below its pre-COVID level** (0.25% vs 0.285%) but has been rising
  since the low of 0.14% in 2022 Q4.
- **The increase is concentrated in Ontario and BC.** Every other province is below its 2019 average.
- **Greater Toronto and Hamilton Area hot spots:** Barrie has the highest city rate in Canada (0.46%, +0.22 pp in one year),
  followed by Oshawa (0.39%), Brantford (0.39%), St. Catharines-Niagara (0.35%) and Toronto (0.34%). All are 0.24–0.35 pp above 2019.
- **21 of 34 cities are rising**, 10 are stable and 3 are falling.

### B2. Who holds Canada's mortgages (`cmhc_market_share`; 2026 Q2)
| Lender type | Balance outstanding | Market share | Insured share |
|---|---|---|---|
| Chartered banks | $1,726.5 B | 80.4% | 25.1% |
| Credit unions | $295.2 B | 13.8% | 22.1% |
| MFC, insurance & trust companies | $89.1 B | 4.2% | 69.4% |
| Mortgage investment entities (MIE) | $35.9 B | 1.7% | 27.7% |

- Bank mortgage balances grew from $950.0 B (2015 Q1) to $1,726.5 B (2026 Q2).
  Over the same period, **the insured share fell from 56.6% to 25.1%**. Banks now carry far more of the credit risk themselves.
- MIE balances shrank 3.9% in the last year, the only lender type that contracted.

### B3. Non-bank lender risk (`cmhc_risk_mix`, `cmhc.v_nonbank_arrears`)
- **90+ day arrears at non-bank lenders more than doubled from their low:** 0.134% (2022 Q2) → 0.295% (2026 Q2).
- **Uninsured MIE mortgages: 3.31% are 90+ days in arrears**, versus 0.13% for uninsured credit-union mortgages.
- **Debt-service stress is rising.** The share of non-bank mortgage balances with a total debt service ratio ≥ 40%
  rose for every lender type from 2020 Q1 to 2026 Q2: MIEs 34.2% → 39.9%, MFC/insurance/trust 32.8% → 35.5%,
  credit unions 26.5% → 29.7%.
- *Not used:* bank originations by credit score, because those groups contain suppressed cells, so their shares are incomplete.

---

## Caveats
- Home Credit results describe one international lender's applicants. They are **not** estimates for Canadian borrowers.
- Home Credit `TARGET` is early payment difficulty, not a formal default. Amounts are in an undisclosed currency.
- CMHC delinquency is not seasonally adjusted, so it is compared year-over-year (same quarter). History may be revised.
- CMHC arrears data covers non-bank lenders only. Chartered banks are not included in that source.
