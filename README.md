# KYB Merchant Onboarding – Process Improvement Case

Portfolio project by **Fadhil Rahman**: how a process improvement manager diagnoses a merchant KYB (Know Your Business) onboarding flow with SQL, writes the BRD, builds the cost-benefit case, designs controls and plans UAT and hypercare.

> The e-wallet is **fictional** and all data is **synthetic** (12,000 merchants, Jun–Nov 2026). Figures and unit costs are illustrative.

## The case in one page

| Problem (from SQL) | Value |
|---|---|
| First-time approval rate | 63.9% |
| Rejections caused by fixable document issues | 92.4% |
| Low-risk applications missing the 24-hour SLA | 74.1% |
| Merchants who give up after a fixable rejection | 37.6% |
| Complaint rate when SLA is missed vs met | 18.9% vs 6.3% |
| Confirmed fraud rate on shared-ID applications | 47.1% |
| Applications eligible for straight-through approval | 44.8% |

**Solution:** guided capture with real-time document checks, risk-based routing with straight-through approval for clean low-risk cases, system-enforced EDD for high-risk merchants, duplicate-ID screening, and clear status and fix instructions.

**Value:** about IDR 1.29 bn annual benefit at full adoption, payback of about 20 months, with stronger fraud and AML/CFT controls.

## Workbook tabs (`Portfolio_KYB_Onboarding_Process_Improvement.xlsx`)

| Tab | Content |
|---|---|
| Summary | Headline metrics and storyline |
| As-Is vs To-Be | 8-step process with pain points, To-Be design and control notes |
| BRD | Background, problem statement, objectives, scope, stakeholders, 9 business requirements with acceptance criteria, cost-benefit summary, impact analysis, sign-off |
| Cost-Benefit | Assumptions, annual benefits and costs, 3-year cash flow, ROI, payback |
| Risk & Controls | Risk and control matrix for the To-Be process |
| UAT & Hypercare | UAT test cases and a 30-day post-go-live hypercare log |
| K1–K7 | SQL analyses: funnel, rejection Pareto, SLA by risk tier, resubmission loop, fraud patterns, complaint drivers, straight-through eligibility |

## SQL

`Portfolio_KYB_Onboarding_queries.sql` runs on `Portfolio_KYB_Onboarding_data.db` (SQLite). Techniques: CTEs, conditional aggregation, window functions (running Pareto share), correlated subqueries, `julianday` time calculations, `EXISTS`, `UNION ALL`.

Open the database in [DB Browser for SQLite](https://sqlitebrowser.org/) and run any query from the `.sql` file.

## Data model

- `kyb_applications` — one row per submission attempt: channel, merchant type, risk tier, ID number, address key, submitted and decided timestamps, automated check result, decision, rejection reason, confirmed fraud flag
- `complaints` — merchant complaints by category
