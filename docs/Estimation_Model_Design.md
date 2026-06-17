# Revenue Estimation Module — Data Model Design

**Project:** Opportunity to Cash (O2C)
**Author:** Design Review
**Date:** 2026-06-16
**Status:** Implementation Complete — DDL, PL/SQL packages, and ORDS handlers delivered 2026-06-16.
**Sources:**
- `O2C_Redwood_Prototype 1.html` — prototype screens and calculation engine (updated)
- `Estimation BRD_10June26 (1).docx` — business requirements
- `Volume Estimation/Estimation_Formulas_15june26.xlsx` — P&L formula chain
- `scripts/core/05_pkg_calc.sql` — Volume billing calculation engine (updated — Cases 5a/5b/5c)
- `scripts/models/estimation/08_pkg_estimation.sql` — Estimation business logic package
- `scripts/models/estimation/09_ords.sql` — Estimation ORDS REST handlers

---

## 1. Overview

The Revenue Estimation module lets a pre-sales or PMO user build a multi-year financial
estimate for an opportunity before the project is formally contracted. An estimation is
built on one of four engagement models:

| Model | DB Value | UI Label |
|---|---|---|
| Time & Material | `Labor / T&M` | T&M |
| Fixed Capacity | `Capacity` | Fixed Capacity |
| Milestone / Fixed Price | `Milestone` | Milestone |
| Volume-based | `Volume` | Volume |

Each estimation combines five input sections and produces a monthly P&L:

```
Inputs                          Output
──────                          ──────
Resource Loading Sheet (RLS)  ─┐
Other Costs / Revenue         ─┤─► Monthly P&L (OC_EST_PNL_MONTHLY)
Volume Lines (Volume only)    ─┤     saved on Save / Submit / Approve
General Inputs (% factors)    ─┤
Adjust Revenue (manual)       ─┘
```

The approval workflow mirrors the existing Rate Card workflow:
`Draft → PendingL1 → PendingL2 → Approved`, with `Reject` and `Cancel` paths.

Versioning follows the BRD rule:
- `V0.001` (first draft) → copy → `V0.002` (old version locked)
- On final approval → `V1.000`
- Copy of approved → `V1.001` → on approval → `V2.000`

---

## 2. Existing Schema Snapshot (Relevant Tables)

```
Core / Master            Rate Card                 Volume Model
─────────────            ─────────                 ────────────
OC_CUSTOMER_GROUP        OC_RATE_CARD              OC_RC_VOL_LINE
OC_CUSTOMER              OC_RATE_CARD_APPROVAL     OC_RC_VOL_SLAB
OC_COUNTRY               OC_RATE_CARD_HISTORY      OC_RC_VOL_TIER
OC_CURRENCY
OC_CONVERSION_FACTOR     T&M Model                 Capacity / Milestone
OC_CATALOGUE_ITEM        ─────────                 ────────────────────
OC_CATALOGUE_UNIT        OC_ROLE_CATALOGUE         OC_RC_MILESTONE
OC_PROJECT               OC_BILLABLE_HOURS
                         OC_RC_LABOR_LINE          Auth
Revenue Calc             OC_RC_TM_ADDITIONAL_INFO  ────
────────────             OC_RC_TM_COLA             OC_USERS
OC_REVENUE_CALC          OC_RC_TM_VOL_DISCOUNT     OC_SESSIONS
OC_REVENUE_CALC_LINE                               OC_INVITES
OC_REVENUE_CALC_APPROVAL
```

---

## 3. Existing Tables Reusable As-Is

| Existing Table | Reused For | Notes |
|---|---|---|
| `OC_CUSTOMER` | `OC_ESTIMATION.CLIENT_ID` | Same client master as Rate Card |
| `OC_COUNTRY` | `OC_EST_RLS_LINE.COUNTRY_ID`, `OC_EST_GI_COUNTRY.COUNTRY_ID` | `COUNTRY_ID NUMBER` — numeric FK (not free text) |
| `OC_CURRENCY` | `OC_ESTIMATION.CURRENCY_CODE` | Currency at estimation header level |
| `OC_CATALOGUE_ITEM` | `OC_EST_VOL_LINE.ITEM_ID` | Same item master as Rate Card volume lines |
| `OC_CATALOGUE_UNIT` | `OC_EST_VOL_LINE.UNIT_ID` | Same unit master |
| `OC_RATE_CARD` | `OC_ESTIMATION.RATE_CARD_ID` | FK set when estimation is linked to an RC |
| `OC_RC_VOL_LINE` | `OC_EST_VOL_LINE.RATE_CARD_LINE_ID` | Read-only at calc time — billing config sourced from here, never snapshotted |
| `OC_RC_VOL_SLAB` | Read at calc time | Slab definitions sourced from RC |
| `OC_RC_VOL_TIER` | Read at calc time | Deadband tier definitions sourced from RC |
| `OC_RC_MILESTONE` | Milestone revenue validation on submit | Total milestone revenue in RC must equal estimation total on submit |
| `OC_ROLE_CATALOGUE` | `OC_EST_RLS_LINE.CLIENT_ROLE_ID` | Client-facing role label (LOV from Revenue Model Definition) |
| `OC_BILLABLE_HOURS` | HC cost/revenue calculations | Global config for std hours per day/month |
| `OC_CONVERSION_FACTOR` | Multi-currency P&L rollup | USD view on Financial Summary |
| `OC_USERS` | All `CREATED_BY` / approval columns | |
| `OC_RC_TM_COLA` | Employee COLA in labor revenue formula | COLA% for employee bill rate escalation — sourced from RC Additional Info at calc time |

---

## 4. Existing Tables Needing a Small Extension

### 4.1 `OC_CURRENCY` — add `CURRENCY_SYMBOL`

The prototype displays currency symbols (₹, $, €, £) in all monetary grids.
`OC_CURRENCY` has no symbol column.

```sql
ALTER TABLE oc_currency ADD currency_symbol VARCHAR2(5 CHAR);
```

One-time backfill required for existing rows.

---

## 5. New Master / Reference Tables

### 5.1 `OC_CORP_ROLE_MASTER`

Corporate role catalogue — internal, not client-specific. Source for RLS role selection.
Distinct from `OC_ROLE_CATALOGUE` (which is a client-specific T&M billing catalogue).

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `ROLE_ID` | NUMBER IDENTITY | Y | Primary key |
| `ROLE_CODE` | VARCHAR2(20 CHAR) | Y | Short code, e.g. `R001` |
| `ROLE_NAME` | VARCHAR2(200 CHAR) | Y | e.g. `Java Developer` |
| `GRADE` | VARCHAR2(50 CHAR) | Y | e.g. `G3` |
| `SKILLS` | VARCHAR2(500 CHAR) | N | Comma-separated skill tags |
| `SKILL_COMPLEXITY` | VARCHAR2(20 CHAR) | N | `Basic / Intermediate / Advanced` |
| `STATUS` | VARCHAR2(20) | Y | `Active / Inactive` |
| `CREATED_BY`, `CREATED_ON` | VARCHAR2(100), TIMESTAMP | Y | |
| `UPDATED_BY`, `UPDATED_ON` | VARCHAR2(100), TIMESTAMP | N | |

**Unique:** `(ROLE_NAME, GRADE)`

### 5.2 `OC_CORP_RATE_MASTER`

Corporate cost and revenue rates per role, country, and effective period.
Source of cost/revenue rate snapshots stored on `OC_EST_RLS_LINE`.

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `RATE_ID` | NUMBER IDENTITY | Y | Primary key |
| `ROLE_ID` | NUMBER | Y | FK → `OC_CORP_ROLE_MASTER` |
| `COUNTRY_ID` | NUMBER | Y | FK → `OC_COUNTRY` |
| `CURRENCY_ID` | NUMBER | Y | FK → `OC_CURRENCY` |
| `COST_PER_MONTH` | NUMBER(18,4) | Y | Fully-loaded monthly cost |
| `COST_PER_HR` | NUMBER(18,4) | Y | `COST_PER_MONTH / (8 × 21)` — or entered directly |
| `MARGIN_PCT` | NUMBER(5,2) | N | Target margin used to derive revenue rate |
| `REVENUE_RATE_PER_HR` | NUMBER(18,4) | Y | Sell rate — computed from margin or entered directly |
| `EFFECTIVE_START_DATE` | DATE | Y | |
| `EFFECTIVE_END_DATE` | DATE | N | NULL = open-ended |
| `STATUS` | VARCHAR2(20) | Y | `Active / Inactive` |
| `CREATED_BY`, `CREATED_ON` | VARCHAR2(100), TIMESTAMP | Y | |
| `UPDATED_BY`, `UPDATED_ON` | VARCHAR2(100), TIMESTAMP | N | |

**Unique:** `(ROLE_ID, COUNTRY_ID, EFFECTIVE_START_DATE)`

> **Governance note:** This table requires a named owner (Finance / PMO / HR) and a
> defined update cadence. Without ownership it will become a stale shadow rate card.

### 5.3 `OC_EST_COST_TYPE`

LOV for Other Cost / Revenue categories and type names. Seed-only; maintained by admins.

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `COST_TYPE_ID` | NUMBER IDENTITY | Y | Primary key |
| `CATEGORY` | VARCHAR2(50 CHAR) | Y | `Other Cost - Labor` / `Other Cost Non-Labor` / `Other Revenue` |
| `TYPE_NAME` | VARCHAR2(100 CHAR) | Y | e.g. `Shift Allowance`, `Software - Trade` |
| `STATUS` | VARCHAR2(20) | Y | `Active / Inactive` |
| `CREATED_BY`, `CREATED_ON` | VARCHAR2(100), TIMESTAMP | Y | |

**Unique:** `(CATEGORY, TYPE_NAME)`

**Seed data:**

| Category | Type Names |
|---|---|
| Other Cost - Labor | Shift Allowance |
| Other Cost Non-Labor | Software - Trade, Third Party Tools, Hardware Purchases, Communication, Services - Passthrough, Cost of Capital, Others - Opex |
| Other Revenue | Software - Trade, Third Party Tools, Hardware Purchases, Communication, Services - Passthrough, Cost of Capital, Others - Opex, Shift Allowance, Transition Revenue |

---

## 6. New Estimation Tables

### Entity Hierarchy

```
OC_ESTIMATION (header)
│  MODEL, RATE_CARD_ID, TRANSITION_END_DATE
│  VERSION_NO (V0.001 → V1.000 → V2.000...)
│  IS_LATEST, PARENT_ESTIMATION_ID (copy chain)
│
├── OC_ESTIMATION_APPROVAL     (audit trail of status changes)
├── OC_ESTIMATION_HISTORY      (JSON snapshots at each approval)
│
├── OC_EST_VOL_LINE            (Volume model only — one per RC line)
│   └── OC_EST_VOL_MONTHLY     (monthly estimated volume + computed revenue)
│        reads OC_RC_VOL_LINE / SLAB / TIER at calc time (no snapshot)
│
├── OC_EST_RLS_LINE            (one per role assignment)
│   └── OC_EST_RLS_MONTHLY     (monthly headcount — computed or overridden)
│
├── OC_EST_OTHER_COST          (other cost / revenue header lines)
│   └── OC_EST_OTHER_COST_MONTHLY  (monthly amounts)
│
├── OC_EST_GENERAL_INPUT       (one row per year index 0–7)
├── OC_EST_GI_COUNTRY          (which countries are in scope)
└── OC_EST_GI_COUNTRY_COLA     (per-country, per-year COLA% and discount%)
│
├── OC_EST_ADJUST_REVENUE      (single total revenue adjustment per estimation)
└── OC_EST_PNL_MONTHLY         (computed P&L snapshot — saved at Save/Submit/Approve)
```

---

### 6.1 `OC_ESTIMATION` — Header

Mirrors `OC_RATE_CARD` structurally: same status workflow, same approval pattern,
same human-readable number trigger.

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `ESTIMATION_ID` | NUMBER IDENTITY | Y | Primary key |
| `ESTIMATION_NUMBER` | VARCHAR2(40 CHAR) | Y (trigger) | Auto `EST-YYYY-NNNNNN` |
| `ESTIMATION_NAME` | VARCHAR2(200 CHAR) | Y | Free-text name |
| `CLIENT_ID` | NUMBER | Y | FK → `OC_CUSTOMER` |
| `OPPORTUNITY_NAME` | VARCHAR2(200 CHAR) | Y | Free text — no OC_OPPORTUNITY master yet |
| `OPPORTUNITY_ID` | VARCHAR2(50 CHAR) | N | CRM reference, free text |
| `CONTRACT_NUMBER` | VARCHAR2(40 CHAR) | N | Optional at estimation time |
| `PROJECT_ID` | NUMBER | N | FK → `OC_PROJECT` (nullable — estimation may pre-date project) |
| `MODEL` | VARCHAR2(30 CHAR) | Y | `Volume / Labor / T&M / Capacity / Milestone` — canonical, same as `OC_RATE_CARD.REVENUE_MODEL` |
| `CURRENCY_ID` | NUMBER | Y | FK → `OC_CURRENCY` — drives all monetary columns |
| `RATE_CARD_ID` | NUMBER | N | FK → `OC_RATE_CARD` — set when estimation is linked to an RC |
| `START_DATE` | DATE | Y | Project estimated start date |
| `END_DATE` | DATE | Y | Project estimated end date |
| `TRANSITION_END_DATE` | DATE | N | End of transition period — drives `YEAR_INDEX` bucketing in General Inputs |
| `VERSION_NO` | VARCHAR2(10 CHAR) | Y | `V0.001` on creation. See versioning rules (Section 8) |
| `IS_LATEST` | CHAR(1) | Y | `Y` = this is the latest version. Only one `Y` per copy chain |
| `PARENT_ESTIMATION_ID` | NUMBER | N | Self-FK → `OC_ESTIMATION` — set on copy; traces the version lineage |
| `STATUS` | VARCHAR2(20) | Y | `Draft / PendingL1 / PendingL2 / Approved / Rejected / Cancelled` |
| `SUBMITTED_BY` | VARCHAR2(100) | N | |
| `SUBMITTED_ON` | TIMESTAMP | N | |
| `L1_APPROVED_BY` | VARCHAR2(100) | N | |
| `L1_APPROVED_ON` | TIMESTAMP | N | |
| `L2_APPROVED_BY` | VARCHAR2(100) | N | |
| `L2_APPROVED_ON` | TIMESTAMP | N | |
| `CANCELLED_BY` | VARCHAR2(100) | N | |
| `CANCELLED_ON` | TIMESTAMP | N | |
| `REJECTION_REASON` | VARCHAR2(500 CHAR) | N | |
| `NOTES` | VARCHAR2(4000 CHAR) | N | |
| `CREATED_BY`, `CREATED_ON` | VARCHAR2(100), TIMESTAMP | Y | |
| `UPDATED_BY`, `UPDATED_ON` | VARCHAR2(100), TIMESTAMP | N | |

**Constraints:**
- `CHECK (model IN ('Volume','Labor / T&M','Capacity','Milestone'))`
- `CHECK (status IN ('Draft','PendingL1','PendingL2','Approved','Rejected','Cancelled'))`
- `CHECK (is_latest IN ('Y','N'))`
- `CHECK (end_date >= start_date)`
- `CHECK (transition_end_date IS NULL OR (transition_end_date > start_date AND transition_end_date <= start_date + 365))`

**Indexes:** `CLIENT_ID`, `STATUS`, `MODEL`, `PARENT_ESTIMATION_ID`, `RATE_CARD_ID`

---

### 6.2 `OC_ESTIMATION_APPROVAL` — Audit Trail

Direct structural copy of `OC_RATE_CARD_APPROVAL`.

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `APPROVAL_ID` | NUMBER IDENTITY | Y | Primary key |
| `ESTIMATION_ID` | NUMBER | Y | FK → `OC_ESTIMATION` ON DELETE CASCADE |
| `ACTION` | VARCHAR2(20 CHAR) | Y | `Submit / ApproveL1 / ApproveL2 / Reject / Cancel / Copy` |
| `PREV_STATUS` | VARCHAR2(20) | N | |
| `NEW_STATUS` | VARCHAR2(20) | N | |
| `PERFORMED_BY` | VARCHAR2(100) | Y | |
| `PERFORMED_ON` | TIMESTAMP | Y | Default `SYSTIMESTAMP` |
| `COMMENTS` | VARCHAR2(1000 CHAR) | N | Rejection reason or approval note |

---

### 6.3 `OC_ESTIMATION_HISTORY` — Version Snapshots

Direct structural copy of `OC_RATE_CARD_HISTORY`. JSON snapshot taken at each approval.

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `HISTORY_ID` | NUMBER IDENTITY | Y | Primary key |
| `ESTIMATION_ID` | NUMBER | Y | FK → `OC_ESTIMATION` ON DELETE CASCADE |
| `VERSION_NO` | VARCHAR2(10 CHAR) | Y | Matches `OC_ESTIMATION.VERSION_NO` at snapshot time |
| `SNAPSHOT_JSON` | CLOB | Y | Full estimation state: header + RLS + Other Costs + Volume Lines + General Inputs + PNL |
| `CREATED_BY`, `CREATED_ON` | VARCHAR2(100), TIMESTAMP | Y | |

---

### 6.4 `OC_EST_RLS_LINE` — Resource Loading Sheet Line

One row per role assignment. All rate fields are snapshots taken at line-entry time —
changes to `OC_CORP_RATE_MASTER` or `OC_RC_LABOR_LINE` after entry do not affect
existing lines.

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `LINE_ID` | NUMBER IDENTITY | Y | Primary key |
| `ESTIMATION_ID` | NUMBER | Y | FK → `OC_ESTIMATION` ON DELETE CASCADE |
| `LINE_NO` | NUMBER | Y | Display order — enforced by `UNIQUE(ESTIMATION_ID, LINE_NO)` |
| `ROLE_ID` | NUMBER | Y | FK → `OC_CORP_ROLE_MASTER` (internal corporate role) |
| `ROLE_NAME` | VARCHAR2(200 CHAR) | Y | Snapshot from role master |
| `GRADE` | VARCHAR2(50 CHAR) | N | Snapshot from role master |
| `DESCRIPTION` | VARCHAR2(500 CHAR) | N | Free-text notes on role responsibilities |
| `CLIENT_ROLE_ID` | NUMBER | N | FK → `OC_ROLE_CATALOGUE` (client-facing label). Mandatory for T&M and Fixed Capacity; optional for Milestone and Volume |
| `RESOURCE_TYPE` | VARCHAR2(20) | Y | `Employee / Contractor` |
| `CLIENT_INTERVIEW` | CHAR(1) | Y | `Y / N` — whether client interview is required |
| `BILLING_STATUS` | VARCHAR2(20) | Y | `Billable / Non-Billable`. If `Non-Billable`, bill rate = 0 |
| `COUNTRY_ID` | NUMBER | Y | FK → `OC_COUNTRY` — location/cost geography |
| `CITY` | VARCHAR2(100 CHAR) | N | |
| `RESOURCE_COUNT` | NUMBER | Y | Total number of resources for this role line |
| `ALLOCATION_PCT` | NUMBER(5,2) | Y | Default 100. Range 0–100 |
| `BILLABLE_HRS_PER_DAY` | NUMBER(4,2) | Y | Default 8. Editable for T&M and FCP; fixed at 8 for Milestone and Volume |
| `UTILIZATION_PCT` | NUMBER(5,2) | Y | Default 100. Used in labor revenue formula. BRD: *"might be used for calculation purposes"* |
| `BILL_RATE_PER_HR` | NUMBER(18,4) | N | Snapshot from `OC_RC_LABOR_LINE`. Zero if `Non-Billable` |
| `CORP_RATE_PER_HR` | NUMBER(18,4) | N | Snapshot from `OC_CORP_RATE_MASTER` (corporate sell rate) |
| `COST_RATE_PER_HR` | NUMBER(18,4) | N | Snapshot from `OC_CORP_RATE_MASTER` (employee cost rate) |
| `CONTRACTOR_COST_PER_HR` | NUMBER(18,4) | N | User input when `RESOURCE_TYPE = Contractor` |
| `EFF_START_DATE` | DATE | Y | Role start date — must be ≥ `OC_ESTIMATION.START_DATE` |
| `TRANSITION_END_DATE` | DATE | N | Line-level transition end — must be ≤ estimation-level `TRANSITION_END_DATE` |
| `EFF_END_DATE` | DATE | Y | Role end date — must be ≤ `OC_ESTIMATION.END_DATE` |
| `IS_ACTIVE` | CHAR(1) | Y | `Y / N` — soft delete. Preserves auditability across versions |
| `CREATED_BY`, `CREATED_ON` | VARCHAR2(100), TIMESTAMP | Y | |
| `UPDATED_BY`, `UPDATED_ON` | VARCHAR2(100), TIMESTAMP | N | |

**Constraints:**
- `CHECK (resource_type IN ('Employee','Contractor'))`
- `CHECK (client_interview IN ('Y','N'))`
- `CHECK (billing_status IN ('Billable','Non-Billable'))`
- `CHECK (is_active IN ('Y','N'))`
- `CHECK (allocation_pct BETWEEN 0 AND 100)`
- `CHECK (utilization_pct BETWEEN 0 AND 100)`
- `CHECK (resource_count > 0)`
- `CHECK (eff_end_date >= eff_start_date)`
- `UNIQUE (estimation_id, line_no)`

---

### 6.5 `OC_EST_RLS_MONTHLY` — Monthly Headcount Grid

One row per RLS line per month. Headcount is auto-computed by formula and
may be manually overridden by the user.

**HC formula (BRD §4.1.1):**
```
HC = resource_count × (days_worked / days_in_month) × (allocation_pct / 100)

days_worked = overlap of [EFF_START_DATE, EFF_END_DATE] with the calendar month
```
If the user manually edits a month's HC, `IS_OVERRIDE = 'Y'` is set.
HC must not exceed `RESOURCE_COUNT`.

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `MONTHLY_ID` | NUMBER IDENTITY | Y | Primary key |
| `LINE_ID` | NUMBER | Y | FK → `OC_EST_RLS_LINE` ON DELETE CASCADE |
| `PERIOD_YEAR` | NUMBER(4) | Y | Calendar year |
| `PERIOD_MONTH` | NUMBER(2) | Y | Calendar month 1–12 |
| `MONTH_INDEX` | NUMBER | Y | 0-based sequential index from estimation start date |
| `HEADCOUNT` | NUMBER(8,4) | Y | Fractional FTE. Formula-computed or user override. `≥ 0` |
| `IS_OVERRIDE` | CHAR(1) | Y | `Y` = user manually entered this value; `N` = formula-computed |
| `CREATED_BY`, `CREATED_ON` | VARCHAR2(100), TIMESTAMP | Y | |
| `UPDATED_BY`, `UPDATED_ON` | VARCHAR2(100), TIMESTAMP | N | |

**Constraints:**
- `CHECK (period_month BETWEEN 1 AND 12)`
- `CHECK (headcount >= 0)`
- `CHECK (is_override IN ('Y','N'))`
- `UNIQUE (line_id, period_year, period_month)`

---

### 6.6 `OC_EST_OTHER_COST` — Other Cost / Revenue Header

One row per other cost or revenue line. Category drives which P&L bucket the amount
flows into.

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `COST_ID` | NUMBER IDENTITY | Y | Primary key |
| `ESTIMATION_ID` | NUMBER | Y | FK → `OC_ESTIMATION` ON DELETE CASCADE |
| `LINE_NO` | NUMBER | Y | Display order |
| `CATEGORY` | VARCHAR2(50 CHAR) | Y | `Other Cost - Labor / Other Cost Non-Labor / Other Revenue` |
| `COST_TYPE_ID` | NUMBER | Y | FK → `OC_EST_COST_TYPE` |
| `VENDOR_NAME` | VARCHAR2(200 CHAR) | N | |
| `DESCRIPTION` | VARCHAR2(500 CHAR) | N | Free-text note |
| `IS_ACTIVE` | CHAR(1) | Y | `Y / N` — soft delete |
| `CREATED_BY`, `CREATED_ON` | VARCHAR2(100), TIMESTAMP | Y | |
| `UPDATED_BY`, `UPDATED_ON` | VARCHAR2(100), TIMESTAMP | N | |

**Constraints:**
- `CHECK (category IN ('Other Cost - Labor','Other Cost Non-Labor','Other Revenue'))`
- `CHECK (is_active IN ('Y','N'))`
- `UNIQUE (estimation_id, line_no)`

**P&L routing:**

| Category | P&L Column |
|---|---|
| `Other Cost - Labor` | `OC_EST_PNL_MONTHLY.OTHER_DIRECT_LABOR` |
| `Other Cost Non-Labor` | `OC_EST_PNL_MONTHLY.OTHER_DIRECT_NON_LABOR` |
| `Other Revenue` | `OC_EST_PNL_MONTHLY.OTHER_REVENUE_TOTAL` |

---

### 6.7 `OC_EST_OTHER_COST_MONTHLY` — Monthly Cost / Revenue Amounts

One row per other cost line per month.

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `MONTHLY_ID` | NUMBER IDENTITY | Y | Primary key |
| `COST_ID` | NUMBER | Y | FK → `OC_EST_OTHER_COST` ON DELETE CASCADE |
| `PERIOD_YEAR` | NUMBER(4) | Y | |
| `PERIOD_MONTH` | NUMBER(2) | Y | |
| `MONTH_INDEX` | NUMBER | Y | 0-based sequential index from estimation start |
| `AMOUNT` | NUMBER(18,2) | Y | Monthly amount in estimation currency. `≥ 0` |
| `CREATED_BY`, `CREATED_ON` | VARCHAR2(100), TIMESTAMP | Y | |
| `UPDATED_BY`, `UPDATED_ON` | VARCHAR2(100), TIMESTAMP | N | |

**Constraints:**
- `CHECK (period_month BETWEEN 1 AND 12)`
- `CHECK (amount >= 0)`
- `UNIQUE (cost_id, period_year, period_month)`

---

### 6.8 `OC_EST_VOL_LINE` — Volume Estimation Lines

One row per volume billing line. Mandatory for Volume model only.
Billing configuration (rate type, slabs, deadband, MBG) is **not snapshotted** — it is
read from `OC_RC_VOL_LINE / SLAB / TIER` at calculation time.

The Rate Card is version-controlled and approval-locked. `RATE_CARD_LINE_ID` as an
immutable FK is sufficient to reproduce historical calculations — no separate snapshot
of billing config is needed.

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `LINE_ID` | NUMBER IDENTITY | Y | Primary key |
| `ESTIMATION_ID` | NUMBER | Y | FK → `OC_ESTIMATION` ON DELETE CASCADE |
| `LINE_NO` | NUMBER | Y | Display order |
| `ITEM_ID` | NUMBER | Y | FK → `OC_CATALOGUE_ITEM` |
| `UNIT_ID` | NUMBER | Y | FK → `OC_CATALOGUE_UNIT` |
| `RATE_CARD_LINE_ID` | NUMBER | Y | FK → `OC_RC_VOL_LINE` (NOT NULL — billing config must come from RC) |
| `IS_ACTIVE` | CHAR(1) | Y | `Y / N` — soft delete |
| `CREATED_BY`, `CREATED_ON` | VARCHAR2(100), TIMESTAMP | Y | |
| `UPDATED_BY`, `UPDATED_ON` | VARCHAR2(100), TIMESTAMP | N | |

**Constraints:**
- `CHECK (is_active IN ('Y','N'))`
- `UNIQUE (estimation_id, line_no)`

---

### 6.9 `OC_EST_VOL_MONTHLY` — Monthly Volume and Computed Revenue

One row per volume line per month. `EST_VOLUME` is user input. `EST_REVENUE` is
computed server-side by `pkg_oc_calc.compute_line` and stored at Save/Submit/Approve.

Actual volume and actual revenue are **never populated** in the estimation module
(BRD: *"The actual volume should not be input if user is navigating from the revenue
estimation module."*).

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `MONTHLY_ID` | NUMBER IDENTITY | Y | Primary key |
| `LINE_ID` | NUMBER | Y | FK → `OC_EST_VOL_LINE` ON DELETE CASCADE |
| `PERIOD_YEAR` | NUMBER(4) | Y | |
| `PERIOD_MONTH` | NUMBER(2) | Y | |
| `MONTH_INDEX` | NUMBER | Y | 0-based sequential index from estimation start |
| `EST_VOLUME` | NUMBER(18,4) | N | User-entered estimated volume. Whole numbers per BRD. NULL = not yet entered |
| `EST_REVENUE` | NUMBER(18,2) | N | Computed by `pkg_oc_calc.compute_line`. NULL until first Save |
| `CREATED_BY`, `CREATED_ON` | VARCHAR2(100), TIMESTAMP | Y | |
| `UPDATED_BY`, `UPDATED_ON` | VARCHAR2(100), TIMESTAMP | N | |

**Constraints:**
- `CHECK (period_month BETWEEN 1 AND 12)`
- `CHECK (est_volume IS NULL OR est_volume >= 0)`
- `UNIQUE (line_id, period_year, period_month)`

---

### 6.10 `OC_EST_GENERAL_INPUT` — Per-Year Percentage Factors

One row per year index (0–7). Year index is mapped from a calendar month using:

```
Month falls in transition period (≤ TRANSITION_END_DATE)     → YEAR_INDEX = 0
Months 1–12 after TRANSITION_END_DATE (or after START_DATE)  → YEAR_INDEX = 1
Months 13–24 after transition                                 → YEAR_INDEX = 2
... (max YEAR_INDEX = 7)
```

Six factors are stored here (not country-specific). Two factors that **are**
country-specific (`CONTRACTOR_COLA_PCT` and `ANNUAL_RATE_DISCOUNT_PCT`) are stored
in `OC_EST_GI_COUNTRY_COLA` (see §6.12).

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `GI_ID` | NUMBER IDENTITY | Y | Primary key |
| `ESTIMATION_ID` | NUMBER | Y | FK → `OC_ESTIMATION` ON DELETE CASCADE |
| `YEAR_INDEX` | NUMBER(1) | Y | 0–7 |
| `TRAVEL_PCT` | NUMBER(6,3) | Y | % of net revenue. Default 0 |
| `CONTINGENCY_PCT` | NUMBER(6,3) | Y | % of net revenue. Default 0 |
| `COMMISSIONS_PCT` | NUMBER(6,3) | Y | % of net revenue. Default 0 |
| `INNOVATION_FUND_PCT` | NUMBER(6,3) | Y | % of net revenue. Default 0 |
| `MGMT_OVERHEADS_PCT` | NUMBER(6,3) | Y | % of net revenue. Default 0 |
| `SGA_COSTS_PCT` | NUMBER(6,3) | Y | % of net revenue. Default 0 |
| `CREATED_BY`, `CREATED_ON` | VARCHAR2(100), TIMESTAMP | Y | |
| `UPDATED_BY`, `UPDATED_ON` | VARCHAR2(100), TIMESTAMP | N | |

**Constraints:**
- `CHECK (year_index BETWEEN 0 AND 7)`
- `UNIQUE (estimation_id, year_index)`

---

### 6.11 `OC_EST_GI_COUNTRY` — Country Applicability

Which countries are in scope for this estimation. Drives which countries appear
in the COLA and Annual Rate Discount configuration (§6.12).
BRD: *"The countries should be listed only for which rate card is available."*

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `GI_COUNTRY_ID` | NUMBER IDENTITY | Y | Primary key |
| `ESTIMATION_ID` | NUMBER | Y | FK → `OC_ESTIMATION` ON DELETE CASCADE |
| `COUNTRY_ID` | NUMBER | Y | FK → `OC_COUNTRY` |
| `CREATED_BY`, `CREATED_ON` | VARCHAR2(100), TIMESTAMP | Y | |

**Constraints:**
- `UNIQUE (estimation_id, country_id)`

---

### 6.12 `OC_EST_GI_COUNTRY_COLA` — Per-Country, Per-Year Cost Escalation

Contractor COLA and Annual Rate Discount are both country-specific and year-specific
(BRD: *"Contractor cost COLA should be country wise… Annual rate discount should be at
country level. Just like COLA, there should be option to select multiple countries and
apply discount year wise."*).

Separated from `OC_EST_GI_COUNTRY` (applicability) to allow different COLA rates
per year without duplicating the country applicability row.

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `COLA_ID` | NUMBER IDENTITY | Y | Primary key |
| `GI_COUNTRY_ID` | NUMBER | Y | FK → `OC_EST_GI_COUNTRY` ON DELETE CASCADE |
| `YEAR_INDEX` | NUMBER(1) | Y | 0–7 — same bucketing as `OC_EST_GENERAL_INPUT` |
| `CONTRACTOR_COLA_PCT` | NUMBER(6,3) | Y | Annual cost hike % for contractor resources in this country for this year |
| `ANNUAL_RATE_DISCOUNT_PCT` | NUMBER(6,3) | Y | Discount % applied to gross revenue for this country for this year |
| `CREATED_BY`, `CREATED_ON` | VARCHAR2(100), TIMESTAMP | Y | |
| `UPDATED_BY`, `UPDATED_ON` | VARCHAR2(100), TIMESTAMP | N | |

**Constraints:**
- `CHECK (year_index BETWEEN 0 AND 7)`
- `CHECK (contractor_cola_pct BETWEEN 0 AND 100)`
- `CHECK (annual_rate_discount_pct BETWEEN 0 AND 100)`
- `UNIQUE (gi_country_id, year_index)`

---

### 6.13 `OC_EST_ADJUST_REVENUE` — Manual Revenue Adjustment

One row per estimation (not per-month). The user enters a desired total adjusted
revenue. The system computes the implied discount %. The user may then choose to apply
that discount uniformly to all RC bill rates.

BRD: *"If the user wants to provide a discount on this revenue, the desired revenue
should be entered in the adjusted revenue field… Once discount% is calculated, there
should be a pop-up asking the user whether the discount % should be applied uniformly
for all the roles. If yes, then the discount should be applied to the rates of all
the roles in the rate card."*

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `ADJ_ID` | NUMBER IDENTITY | Y | Primary key |
| `ESTIMATION_ID` | NUMBER | Y | FK → `OC_ESTIMATION` ON DELETE CASCADE. `UNIQUE` — one row per estimation |
| `ADJUSTED_REVENUE` | NUMBER(18,2) | N | User-entered desired total revenue. NULL = no adjustment |
| `DISCOUNT_PCT` | NUMBER(6,3) | N | Computed: `(total_revenue - adjusted_revenue) / total_revenue × 100` |
| `APPLY_UNIFORMLY` | CHAR(1) | N | `Y` = user confirmed discount applied uniformly to RC rates; `N` = user chose to edit RC manually |
| `UPDATED_BY`, `UPDATED_ON` | VARCHAR2(100), TIMESTAMP | N | |

**Constraint:** `UNIQUE (estimation_id)`

> **Note:** `GROSS_REVENUE` is NOT stored here — it is read from `OC_EST_PNL_MONTHLY`
> for display. Storing it here would create a second source of truth.

---

### 6.14 `OC_EST_PNL_MONTHLY` — Monthly P&L Snapshot

Regenerated (delete + re-insert, or MERGE) by a PL/SQL package at three trigger points:
**Save**, **Submit**, and each **Approve** step. Not recalculated on every screen load.

One row per estimation per calendar month. Stores the complete P&L breakdown.

| Column | Type | Mandatory | Description |
|---|---|---|---|
| `PNL_ID` | NUMBER IDENTITY | Y | Primary key |
| `ESTIMATION_ID` | NUMBER | Y | FK → `OC_ESTIMATION` ON DELETE CASCADE |
| `PERIOD_YEAR` | NUMBER(4) | Y | |
| `PERIOD_MONTH` | NUMBER(2) | Y | |
| `MONTH_INDEX` | NUMBER | Y | 0-based sequential index from estimation start |
| `HEADCOUNT_TOTAL` | NUMBER(8,4) | Y | Sum of `OC_EST_RLS_MONTHLY.HEADCOUNT` for the month |
| `BILLED_HRS` | NUMBER(12,2) | Y | `HC × BILLABLE_HRS_PER_DAY × 21` (Billable lines only) |
| `WORKING_HRS` | NUMBER(12,2) | Y | `HC × 8 × 21` (all lines) |
| `LABOR_REVENUE` | NUMBER(18,2) | Y | `HC × BILL_RATE_PER_HR × BILLABLE_HRS_PER_DAY × 21 × (UTILIZATION_PCT/100) × (1 + COLA%)` |
| `VOLUME_REVENUE` | NUMBER(18,2) | Y | Sum of `OC_EST_VOL_MONTHLY.EST_REVENUE` for the month. 0 for non-Volume models |
| `FIXED_REVENUE` | NUMBER(18,2) | Y | Milestone/FCP revenue from `OC_RC_MILESTONE` at calc time. 0 for T&M and Volume |
| `OTHER_REVENUE_TOTAL` | NUMBER(18,2) | Y | Sum of `OC_EST_OTHER_COST_MONTHLY.AMOUNT` where `CATEGORY = Other Revenue` |
| `GROSS_REVENUE` | NUMBER(18,2) | Y | `LABOR_REVENUE + VOLUME_REVENUE + FIXED_REVENUE + OTHER_REVENUE_TOTAL` |
| `DISCOUNT` | NUMBER(18,2) | Y | `GROSS_REVENUE × ANNUAL_RATE_DISCOUNT_PCT / 100` (country-weighted average) |
| `NET_REVENUE` | NUMBER(18,2) | Y | `GROSS_REVENUE - DISCOUNT` |
| `RESOURCE_COST` | NUMBER(18,2) | Y | `HC × COST_RATE_PER_HR × BILLABLE_HRS_PER_DAY × 21` (Employee) or `HC × CONTRACTOR_COST_PER_HR × BILLABLE_HRS_PER_DAY × 21 × (1 + CONTRACTOR_COLA_PCT/100)` (Contractor) |
| `OTHER_DIRECT_LABOR` | NUMBER(18,2) | Y | Sum of `OC_EST_OTHER_COST_MONTHLY` where `CATEGORY = Other Cost - Labor` |
| `OTHER_DIRECT_NON_LABOR` | NUMBER(18,2) | Y | Sum of `OC_EST_OTHER_COST_MONTHLY` where `CATEGORY = Other Cost Non-Labor` |
| `TOTAL_DIRECT_COST` | NUMBER(18,2) | Y | `RESOURCE_COST + OTHER_DIRECT_LABOR + OTHER_DIRECT_NON_LABOR` |
| `DIRECT_GM` | NUMBER(18,2) | Y | `NET_REVENUE - TOTAL_DIRECT_COST` |
| `TRAVEL_COST` | NUMBER(18,2) | Y | `NET_REVENUE × TRAVEL_PCT / 100` |
| `CONTINGENCY_COST` | NUMBER(18,2) | Y | `NET_REVENUE × CONTINGENCY_PCT / 100` |
| `COMMISSION_COST` | NUMBER(18,2) | Y | `NET_REVENUE × COMMISSIONS_PCT / 100` |
| `INNOVATION_COST` | NUMBER(18,2) | Y | `NET_REVENUE × INNOVATION_FUND_PCT / 100` |
| `MGMT_OVERHEAD` | NUMBER(18,2) | Y | `NET_REVENUE × MGMT_OVERHEADS_PCT / 100` |
| `GROSS_MARGIN` | NUMBER(18,2) | Y | `DIRECT_GM - TRAVEL_COST - CONTINGENCY_COST - COMMISSION_COST - INNOVATION_COST - MGMT_OVERHEAD` |
| `SGA_COST` | NUMBER(18,2) | Y | `NET_REVENUE × SGA_COSTS_PCT / 100` |
| `TOTAL_COST` | NUMBER(18,2) | Y | `TOTAL_DIRECT_COST + TRAVEL_COST + CONTINGENCY_COST + COMMISSION_COST + INNOVATION_COST + MGMT_OVERHEAD + SGA_COST` |
| `OPERATING_MARGIN` | NUMBER(18,2) | Y | `NET_REVENUE - TOTAL_COST` |
| `COMPUTED_BY` | VARCHAR2(100) | Y | |
| `COMPUTED_ON` | TIMESTAMP | Y | Default `SYSTIMESTAMP` |

**Constraints:**
- `CHECK (period_month BETWEEN 1 AND 12)`
- `UNIQUE (estimation_id, period_year, period_month)`

---

## 7. Screen-to-Table Mapping

| Screen | User Action | Tables Read | Tables Written |
|---|---|---|---|
| Landing / Dashboard | View estimations list | `OC_ESTIMATION` | — |
| New Estimation | Create header | `OC_CUSTOMER`, `OC_CURRENCY`, `OC_RATE_CARD` | `OC_ESTIMATION`, `OC_ESTIMATION_APPROVAL` |
| Copy Estimation | Copy version | `OC_ESTIMATION` (source) | `OC_ESTIMATION` (new row, IS_LATEST=Y; old row IS_LATEST=N) |
| RLS Page | Add / edit role lines | `OC_CORP_ROLE_MASTER`, `OC_CORP_RATE_MASTER`, `OC_ROLE_CATALOGUE`, `OC_RC_LABOR_LINE`, `OC_COUNTRY` | `OC_EST_RLS_LINE`, `OC_EST_RLS_MONTHLY` |
| RLS Monthly Grid | Edit headcount override | `OC_EST_RLS_MONTHLY` | `OC_EST_RLS_MONTHLY` (IS_OVERRIDE=Y) |
| Volume (Revenue Calc) | Enter estimated volumes | `OC_RC_VOL_LINE`, `OC_CATALOGUE_ITEM`, `OC_CATALOGUE_UNIT` | `OC_EST_VOL_LINE`, `OC_EST_VOL_MONTHLY` |
| Other Costs Page | Add cost / revenue lines | `OC_EST_COST_TYPE` | `OC_EST_OTHER_COST`, `OC_EST_OTHER_COST_MONTHLY` |
| General Inputs Page | Enter % factors | — | `OC_EST_GENERAL_INPUT`, `OC_EST_GI_COUNTRY`, `OC_EST_GI_COUNTRY_COLA` |
| Adjust Revenue Page | Enter adjusted total revenue | `OC_EST_PNL_MONTHLY` (to show gross revenue) | `OC_EST_ADJUST_REVENUE` |
| Financial Summary (P&L) | View MoM / YoY P&L | `OC_EST_PNL_MONTHLY` | — |
| Save | Persist + compute P&L | All input tables | `OC_EST_PNL_MONTHLY` (MERGE) |
| Submit | Trigger L1 approval | `OC_EST_RLS_LINE` (validation: ≥1 RLS required) | `OC_ESTIMATION.STATUS`, `OC_ESTIMATION_APPROVAL` |
| Approve L1 / L2 | Advance status | `OC_ESTIMATION` | `OC_ESTIMATION.STATUS`, `OC_ESTIMATION_APPROVAL`, `OC_ESTIMATION_HISTORY` (snapshot) |
| Reject | Return to Draft | `OC_ESTIMATION` | `OC_ESTIMATION.STATUS`, `OC_ESTIMATION_APPROVAL` |
| Cancel | Withdraw submission | `OC_ESTIMATION` | `OC_ESTIMATION.STATUS`, `OC_ESTIMATION_APPROVAL` |

---

## 8. Versioning Rules (BRD §4.2.6)

```
Create estimation          → VERSION_NO = 'V0.001', IS_LATEST = 'Y'
Copy estimation            → New row: VERSION_NO = 'V0.002', IS_LATEST = 'Y'
                             Old row: IS_LATEST = 'N' (locked, read-only)
Copy again                 → VERSION_NO = 'V0.003' ... and so on
Submit + all approvals     → VERSION_NO changes to 'V1.000' on final approval
Copy approved estimation   → New row: VERSION_NO = 'V1.001', IS_LATEST = 'Y'
Submit + all approvals     → VERSION_NO changes to 'V2.000'
```

**Rules:**
- Only `IS_LATEST = 'Y'` version can be submitted or edited
- No deletion of any version
- Old versions are always read-only (for audit and comparison)
- Revenue model may be changed on copy, unless a contract is already linked
- `PARENT_ESTIMATION_ID` traces the full version lineage

**Status transitions:**

```
Draft
  → Submit → PendingL1
      → ApproveL1 → PendingL2
          → ApproveL2 → Approved (IS_LATEST version_no becomes V1.000, V2.000, etc.)
          → Reject    → Draft (editable)
      → Reject → Draft (editable)
      → Cancel → Draft (editable, can resubmit)
```

---

## 9. P&L Formula Chain

All percentage factors are sourced from `OC_EST_GENERAL_INPUT` and
`OC_EST_GI_COUNTRY_COLA` using the `YEAR_INDEX` for the calendar month being computed.

```
LABOR_REVENUE   = HC × BILL_RATE_PER_HR × BILLABLE_HRS_PER_DAY × 21
                  × (UTILIZATION_PCT / 100)
                  × (1 + COLA_PCT / 100)          ← from OC_RC_TM_COLA (employee)

VOLUME_REVENUE  = SUM(OC_EST_VOL_MONTHLY.EST_REVENUE)
                  computed by pkg_oc_calc.compute_line against OC_RC_VOL_LINE

FIXED_REVENUE   = SUM(OC_RC_MILESTONE) for the month
                  (Milestone / Fixed Capacity models only)

OTHER_REVENUE   = SUM(OC_EST_OTHER_COST_MONTHLY where CATEGORY = 'Other Revenue')

GROSS_REVENUE   = LABOR_REVENUE + VOLUME_REVENUE + FIXED_REVENUE + OTHER_REVENUE

DISCOUNT        = GROSS_REVENUE × ANNUAL_RATE_DISCOUNT_PCT / 100
                  (country-weighted; from OC_EST_GI_COUNTRY_COLA)

NET_REVENUE     = GROSS_REVENUE - DISCOUNT

─── Resource Cost ───────────────────────────────────────────────────────────────
Employee:       HC × COST_RATE_PER_HR × BILLABLE_HRS_PER_DAY × 21
Contractor:     HC × CONTRACTOR_COST_PER_HR × BILLABLE_HRS_PER_DAY × 21
                × (1 + CONTRACTOR_COLA_PCT / 100)   ← from OC_EST_GI_COUNTRY_COLA
─────────────────────────────────────────────────────────────────────────────────

OTHER_DIRECT_LABOR     = SUM(amounts where CATEGORY = 'Other Cost - Labor')
OTHER_DIRECT_NON_LABOR = SUM(amounts where CATEGORY = 'Other Cost Non-Labor')

TOTAL_DIRECT_COST = RESOURCE_COST + OTHER_DIRECT_LABOR + OTHER_DIRECT_NON_LABOR

DIRECT_GM       = NET_REVENUE - TOTAL_DIRECT_COST

TRAVEL_COST     = NET_REVENUE × TRAVEL_PCT / 100
CONTINGENCY     = NET_REVENUE × CONTINGENCY_PCT / 100
COMMISSION      = NET_REVENUE × COMMISSIONS_PCT / 100
INNOVATION      = NET_REVENUE × INNOVATION_FUND_PCT / 100
MGMT_OVERHEAD   = NET_REVENUE × MGMT_OVERHEADS_PCT / 100

GROSS_MARGIN    = DIRECT_GM - TRAVEL - CONTINGENCY - COMMISSION
                            - INNOVATION - MGMT_OVERHEAD

SGA_COST        = NET_REVENUE × SGA_COSTS_PCT / 100

TOTAL_COST      = TOTAL_DIRECT_COST + TRAVEL + CONTINGENCY + COMMISSION
                + INNOVATION + MGMT_OVERHEAD + SGA_COST

OPERATING_MARGIN = NET_REVENUE - TOTAL_COST
```

---

## 10. Volume Billing Calculation

For Volume model estimations, `EST_REVENUE` per `OC_EST_VOL_MONTHLY` row is computed
by `pkg_oc_estimation.compute_vol_rev`, which dispatches to `pkg_oc_calc` functions.
The dispatcher reads billing configuration from:
- `OC_RC_VOL_LINE` — rate type, flat rate, fixed amount, MBG, deadband config, baseline, `QUARTERLY_ADHOC`, `REVENUE_CALC_FROM`
- `OC_RC_VOL_SLAB` — slab definitions (for Slab Incremental and Slab Bulk)
- `OC_RC_VOL_TIER` — deadband tier definitions

**`QUARTERLY_ADHOC`**: When `'Yes'`, the deadband evaluation uses the sum of volumes
across all months in the same calendar quarter (same project, same rate card line,
same year and quarter). Useful for contracts with quarterly volume commitments.

**`REVENUE_CALC_FROM`**: Controls the reference point for tier offset counting in
deadband tier calculations. `'Deadband'` (default) measures from the deadband boundary
(ARC upper / RRC lower). `'Baseline'` measures both ARC and RRC offsets from baseline
volume. Tier `VOLUME_FROM` / `VOLUME_TO` are 1-based relative offsets from the chosen
reference point, not absolute volumes.

All 10 billing cases are supported:

| Case | Rate Type | Deadband | Function |
|---|---|---|---|
| 1 | Flat | None | `compute_flat` |
| 2 | Slab Incremental | None or with DB | `compute_slab_incremental` |
| 3 | Slab Bulk | None or with DB | `compute_slab_bulk` |
| 4a | Fixed Amount | Tier-based DB | `compute_fixed_tier_db` |
| 4b | Fixed Amount | Flat DB | `compute_fixed_flat_db` |
| 4c | Fixed Amount | None | `compute_fixed` |
| 5a | Flat | Tier-based DB | `compute_flat_tier_db` |
| 5b | Flat | Flat DB | `compute_flat_flat_db` |
| 5c | Flat | Tier Range DB | `compute_flat_tier_db` (range_based='Y') |
| MBG | Any | Any | Floor applied universally inside each function |

Calculation is triggered server-side (ORDS → PL/SQL) at Save/Submit/Approve.
Not recalculated on every keypress.

---

## 11. Milestone / Fixed Capacity Validation

For Milestone and Fixed Capacity models, milestones are defined in Revenue Model
Definition (`OC_RC_MILESTONE`), not in the estimation.

On submit, the system validates:
```
SUM(OC_RC_MILESTONE.AMOUNT) = OC_EST_PNL_MONTHLY.FIXED_REVENUE (total across all months)
```

If they do not match, submission is blocked with an error message directing the user
to reconcile milestone amounts in Revenue Model Definition.

---

## 12. Design Decisions

### Resolved

| # | Decision | Resolution |
|---|---|---|
| 1 | `OC_ESTIMATION.MODEL` naming | Reuse `OC_RATE_CARD.REVENUE_MODEL` canonical values. UI displays `Labor / T&M → T&M`, `Capacity → Fixed Capacity` |
| 2 | RLS role source | Hard FK `OC_EST_RLS_LINE.ROLE_ID → OC_CORP_ROLE_MASTER`. No free-text role names |
| 3 | P&L persistence | Hybrid — `OC_EST_PNL_MONTHLY` regenerated at Save / Submit / Approve via PL/SQL. Not on every read |
| 4 | Estimation ↔ Rate Card linkage | `OC_ESTIMATION.RATE_CARD_ID` FK — set when Rate Card is linked |
| 5 | Volume billing config snapshot | **No snapshot.** `RATE_CARD_LINE_ID NOT NULL` is the sole link. RC is version-controlled and approval-locked; the FK is sufficient to reproduce historical calculations. BRD overrules earlier Decision 5 (snapshot approach) |
| 6 | Country tables | `OC_EST_GI_COUNTRY` (applicability) and `OC_EST_GI_COUNTRY_COLA` (COLA + discount per country per year). Separated because applicability and cost escalation are independent concerns |
| 7 | CONTRACTOR_COLA_PCT and ANNUAL_RATE_DISCOUNT_PCT location | Moved from `OC_EST_GENERAL_INPUT` to `OC_EST_GI_COUNTRY_COLA`. BRD requires both to be country-specific and year-specific |
| 8 | Adjust Revenue scope | Single row per estimation (not per-month). BRD shows total cost / total revenue / adjusted revenue as aggregate fields, not monthly. `OC_EST_ADJUST_REVENUE` has `UNIQUE(ESTIMATION_ID)` |
| 9 | `OC_EST_VOL_LINE` scope | Volume model only. Not used for T&M, Milestone, or Fixed Capacity |
| 10 | `FIXED_REVENUE` column | Added to `OC_EST_PNL_MONTHLY` for Milestone / FCP revenue. Keeps model revenue streams separately reportable |
| 11 | `IS_ACTIVE` soft delete | Added to `OC_EST_RLS_LINE`, `OC_EST_VOL_LINE`, `OC_EST_OTHER_COST`. Preserves audit trail across versions and approvals |
| 12 | `UTILIZATION_PCT` | Added to `OC_EST_RLS_LINE`. BRD §4.1.1: *"Add a field called utilization% in the backend table."* Used in labor revenue formula |
| 13 | `CLIENT_ROLE_ID` | FK → `OC_ROLE_CATALOGUE` (not free text). Mandatory for T&M and Fixed Capacity; optional for Milestone and Volume |
| 14 | `CORP_RATE_PER_HR` | Added to `OC_EST_RLS_LINE` as separate column alongside `COST_RATE_PER_HR` and `BILL_RATE_PER_HR`. All three are displayed in the RLS grid |
| 15 | Milestone / FCP input screens | No new estimation input tables required. Milestones are defined in Revenue Model Definition. Estimation validates against RC milestone totals on submit |
| 16 | Opportunity master | No `OC_OPPORTUNITY` table. `OPPORTUNITY_NAME` and `OPPORTUNITY_ID` remain free text, consistent with `OC_RATE_CARD` and `OC_PROJECT` |

### Open

| # | Decision | Detail |
|---|---|---|
| A | `OC_CORP_RATE_MASTER` ownership | Which function (Finance / PMO / HR) owns and maintains corporate role rates? What is the update cadence and approval process? Without a named owner this table risks becoming stale |
| B | Country naming alignment | `OC_COUNTRY.COUNTRY_NAME` values must exactly match `OC_BILLABLE_HOURS.COUNTRY` (currently free text). Confirm or define a mapping before the first COST_PER_HR calculation |

---

## 13. Implementation — Delivered Scripts

All scripts are created under `scripts/models/estimation/` and wired into
`scripts/install_all.sql` and `scripts/core/00_drop_all.sql`.

| Script | Status | Content |
|---|---|---|
| `01_master_tables.sql` | ✓ Created | `OC_CORP_ROLE_MASTER`, `OC_CORP_RATE_MASTER`, `OC_EST_COST_TYPE` + seed data |
| `02_estimation_header.sql` | ✓ Created | `OC_ESTIMATION`, `OC_ESTIMATION_APPROVAL`, `OC_ESTIMATION_HISTORY` + sequence + number trigger |
| `03_rls_tables.sql` | ✓ Created | `OC_EST_RLS_LINE`, `OC_EST_RLS_MONTHLY` |
| `04_other_cost_tables.sql` | ✓ Created | `OC_EST_OTHER_COST`, `OC_EST_OTHER_COST_MONTHLY` |
| `05_vol_tables.sql` | ✓ Created | `OC_EST_VOL_LINE`, `OC_EST_VOL_MONTHLY` |
| `06_general_input_tables.sql` | ✓ Created | `OC_EST_GENERAL_INPUT`, `OC_EST_GI_COUNTRY`, `OC_EST_GI_COUNTRY_COLA` |
| `07_adjust_pnl_tables.sql` | ✓ Created | `OC_EST_ADJUST_REVENUE`, `OC_EST_PNL_MONTHLY` |
| `08_pkg_estimation.sql` | ✓ Created | PL/SQL package: P&L engine, save/submit/approve/reject/cancel/copy handlers |
| `09_ords.sql` | ✓ Created | ORDS REST handlers — `oc.estimation` module, base path `/oc/estimations/` |

`scripts/core/05_pkg_calc.sql` updated with Cases 5a/5b/5c, `REVENUE_CALC_FROM` wiring,
and `QUARTERLY_ADHOC` support.

`O2C_Redwood_Prototype 1.html` updated with a full 10-case JavaScript billing engine
replacing the original flat `vol × rate` formula.

---

## 14. Implementation Summary

### 14.1 `pkg_oc_calc` Updates (`scripts/core/05_pkg_calc.sql`)

Three gaps from the original implementation were resolved:

| Gap | Fix |
|---|---|
| Cases 5a/5b/5c missing | Added `compute_flat_tier_db` (Cases 5a/5c) and `compute_flat_flat_db` (Case 5b) |
| `REVENUE_CALC_FROM` never wired | `compute_fixed_tier_db` now branches on `'Baseline'` vs `'Deadband'` reference point for tier offset counting |
| `QUARTERLY_ADHOC` not handled | `compute_line` aggregates volumes across the calendar quarter before evaluating deadband when flag is `'Yes'` |

Self-test cases are embedded in the package body for all new functions.

### 14.2 `pkg_oc_estimation` (`scripts/models/estimation/08_pkg_estimation.sql`)

Public procedures:

| Procedure | Description |
|---|---|
| `save_estimation` | Upserts all input sections and regenerates `OC_EST_PNL_MONTHLY` |
| `submit_estimation` | Validates (≥1 RLS line, milestone totals) then transitions to `PendingL1` |
| `approve_estimation` | Advances L1 → L2 → Approved; L2 approval bumps version to V1.000 / V2.000 and writes history snapshot |
| `reject_estimation` | Returns any pending status to `Draft`; stores rejection reason |
| `cancel_estimation` | Withdraws pending submission back to `Draft` |
| `copy_estimation` | Deep-copies all input tables; sets IS_LATEST=Y on new, N on source; increments minor version |
| `compute_pnl` | Month-loop P&L engine — iterates every calendar month from START_DATE to END_DATE |

Key implementation details:
- `get_year_index` maps any calendar month to YEAR_INDEX 0–7 using `TRANSITION_END_DATE` as the boundary
- COLA compounding: employee bill rate — `bill_rate × (1 - rate_disc/100)^max(0,year_idx-1)`; contractor cost — `contractor_cost_per_hr × (1 + contractor_cola/100)^max(0,year_idx-1)`. Year 1 = no compounding
- All six GI% factors (travel, contingency, commission, innovation, mgmt_oh, sga) are applied to `NET_REVENUE`
- `copy_estimation` uses PL/SQL associative arrays (`TYPE t_id_map IS TABLE OF NUMBER INDEX BY PLS_INTEGER`) to remap old line IDs to new ones across all child tables
- Constants: `STD_DAYS = 21`, `STD_HRS = 8`

### 14.3 ORDS Module (`scripts/models/estimation/09_ords.sql`)

Module: `oc.estimation` — base path `/oc/estimations/`

| Method | Template | Description |
|---|---|---|
| GET | `/` | List all estimations (paginated, filterable by status/client/model) |
| POST | `/` | Create new estimation header |
| GET | `/:id` | Get full estimation detail |
| PUT | `/:id` | Update estimation header |
| POST | `/:id/save` | Save all sections + recompute P&L |
| POST | `/:id/submit` | Submit for L1 approval |
| POST | `/:id/approve` | Approve (L1 or L2 based on current status) |
| POST | `/:id/reject` | Reject with reason |
| POST | `/:id/cancel` | Cancel pending submission |
| POST | `/:id/copy` | Copy estimation (new draft version) |
| GET/PUT | `/:id/rls` | Resource loading sheet lines (array upsert via JSON_TABLE) |
| GET/PUT | `/:id/rls/:line_id/monthly` | Monthly headcount grid |
| GET/PUT | `/:id/other-costs` | Other cost / revenue lines |
| GET/PUT | `/:id/volumes` | Volume estimation lines |
| GET/PUT | `/:id/volumes/:line_id/monthly` | Monthly volume grid |
| GET/PUT | `/:id/general-inputs` | Year-indexed % factors |
| GET/PUT | `/:id/countries` | Country applicability + COLA (nested JSON_TABLE upsert) |
| GET/PUT | `/:id/adjust-revenue` | Revenue adjustment |
| GET | `/:id/pnl` | Monthly P&L snapshot |

All write handlers follow the pattern: `l_body CLOB := :body_text` → `JSON_VALUE` /
`JSON_TABLE` parse → DML → `HTP.P(JSON response)` → `:status_code := 200/201`.

---

*Implementation complete as of 2026-06-16. Decisions 1–16 resolved. Open items A and B
are governance questions that do not block operation.*

---

## 15. Entity Relationship Diagram (Full Schema)

37 tables across 7 domains. Generated 2026-06-17.

```mermaid
erDiagram

    %% ─── MASTER TABLES ────────────────────────────────────────
    OC_CUSTOMER_GROUP {
        number GROUP_ID PK
        varchar GROUP_NAME
        varchar STATUS
    }
    OC_CUSTOMER {
        number CUSTOMER_ID PK
        number GROUP_ID FK
        varchar CUSTOMER_NAME
        varchar CUSTOMER_CODE
        varchar STATUS
    }
    OC_COUNTRY {
        number COUNTRY_ID PK
        varchar COUNTRY_NAME
        varchar COUNTRY_CODE
        varchar CONTINENT
        varchar STATUS
    }
    OC_CURRENCY {
        number CURRENCY_ID PK
        number COUNTRY_ID FK
        varchar CURRENCY_CODE
        varchar STATUS
    }
    OC_CONVERSION_FACTOR {
        number CONVERSION_ID PK
        varchar CURRENCY_FROM FK
        varchar CURRENCY_TO FK
        date EFFECTIVE_START_DATE
        number MULTIPLIER_RATE
        varchar STATUS
    }
    OC_CATALOGUE_ITEM {
        number ITEM_ID PK
        varchar ITEM_NAME
        varchar STATUS
    }
    OC_CATALOGUE_UNIT {
        number UNIT_ID PK
        varchar UNIT_NAME
        varchar STATUS
    }

    %% ─── RATE CARD ────────────────────────────────────────────
    OC_RATE_CARD {
        number RATE_CARD_ID PK
        varchar RATE_CARD_NUMBER
        number CLIENT_ID FK
        varchar OPPORTUNITY_NAME
        varchar OPPORTUNITY_ID
        varchar CURRENCY_CODE FK
        varchar REVENUE_MODEL
        varchar STATUS
        date CONTRACT_START_DATE
        date CONTRACT_END_DATE
    }
    OC_RATE_CARD_APPROVAL {
        number APPROVAL_ID PK
        number RATE_CARD_ID FK
        varchar ACTION
        varchar PREV_STATUS
        varchar NEW_STATUS
        varchar PERFORMED_BY
        timestamp PERFORMED_ON
    }
    OC_RATE_CARD_HISTORY {
        number HISTORY_ID PK
        number RATE_CARD_ID FK
        number VERSION_NO
        clob SNAPSHOT_JSON
    }

    %% ─── VOLUME MODEL (Rate Card lines) ──────────────────────
    OC_RC_VOL_LINE {
        number LINE_ID PK
        number RATE_CARD_ID FK
        number LINE_NO
        number ITEM_ID FK
        number UNIT_ID FK
        varchar RATE_TYPE
        number RATE
        number FIXED_AMOUNT
        varchar MBG_APPLICABLE
        number MBG_AMOUNT
        varchar DEADBAND_APPLICABLE
        varchar DEADBAND_TYPE
        number BASELINE_VOLUME
        varchar REVENUE_CALC_FROM
        varchar QUARTERLY_ADHOC
    }
    OC_RC_VOL_SLAB {
        number SLAB_ID PK
        number LINE_ID FK
        number SLAB_NO
        number VOLUME_FROM
        number VOLUME_TO
        number SLAB_RATE
    }
    OC_RC_VOL_TIER {
        number TIER_ID PK
        number LINE_ID FK
        varchar DIRECTION
        number TIER_NO
        varchar TIER_LABEL
        number UNIT_RATE_CHANGE_PCT
        number TIER_UNIT_RATE
        number VOLUME_FROM
        number VOLUME_TO
    }

    %% ─── MILESTONE / CAPACITY ────────────────────────────────
    OC_RC_MILESTONE {
        number MILESTONE_ID PK
        number RATE_CARD_ID FK
        number LINE_NO
        varchar MILESTONE_NAME
        date TARGET_DATE
        number FIXED_AMOUNT
        number PERCENT_OF_TOTAL
        varchar ACCRUAL_STATUS
    }

    %% ─── T&M / LABOR ─────────────────────────────────────────
    OC_ROLE_CATALOGUE {
        number ROLE_ID PK
        number CUSTOMER_ID FK
        varchar ROLE_NAME
        varchar BAND_GRADE
        varchar COUNTRY FK
        varchar STATUS
    }
    OC_BILLABLE_HOURS {
        number BH_ID PK
        varchar COUNTRY FK
        varchar UOM
        number BILLABLE_HOURS
        date EFFECTIVE_FROM
        varchar STATUS
    }

    %% ─── PROJECT & REVENUE CALC ──────────────────────────────
    OC_PROJECT {
        number PROJECT_ID PK
        varchar PROJECT_NUMBER
        varchar PROJECT_NAME
        number CUSTOMER_ID FK
        varchar STATUS
    }
    OC_REVENUE_CALC {
        number CALC_ID PK
        varchar CALC_NUMBER
        number CUSTOMER_ID FK
        number PROJECT_ID FK
        number RATE_CARD_ID FK
        varchar PERIOD_LABEL
        number PERIOD_YEAR
        number PERIOD_MONTH
        number TOTAL_CALC_REVENUE
        varchar STATUS
    }
    OC_REVENUE_CALC_LINE {
        number LINE_ID PK
        number CALC_ID FK
        number RATE_CARD_LINE_ID FK
        number LINE_NO
        varchar RATE_TYPE
        number ACCRUED_VOLUME
        number CALCULATED_REVENUE
        number FINAL_BILLING_AMOUNT
    }
    OC_REVENUE_CALC_APPROVAL {
        number APPROVAL_ID PK
        number CALC_ID FK
        varchar ACTION
        varchar PREV_STATUS
        varchar NEW_STATUS
        varchar PERFORMED_BY
    }

    %% ─── ESTIMATION MASTER ───────────────────────────────────
    OC_CORP_ROLE_MASTER {
        number ROLE_ID PK
        varchar ROLE_CODE
        varchar ROLE_NAME
        varchar GRADE
        varchar SKILL_COMPLEXITY
        varchar STATUS
    }
    OC_CORP_RATE_MASTER {
        number RATE_ID PK
        number ROLE_ID FK
        number COUNTRY_ID FK
        varchar CURRENCY_CODE FK
        number COST_PER_MONTH
        number COST_PER_HR
        number MARGIN_PCT
        number REVENUE_RATE_PER_HR
        date EFFECTIVE_START_DATE
        varchar STATUS
    }
    OC_EST_COST_TYPE {
        number COST_TYPE_ID PK
        varchar CATEGORY
        varchar TYPE_NAME
        varchar STATUS
    }

    %% ─── ESTIMATION HEADER ───────────────────────────────────
    OC_ESTIMATION {
        number ESTIMATION_ID PK
        varchar ESTIMATION_NUMBER
        varchar ESTIMATION_NAME
        number CLIENT_ID FK
        varchar OPPORTUNITY_NAME
        varchar OPPORTUNITY_ID
        varchar CONTRACT_NUMBER
        number PROJECT_ID FK
        varchar MODEL
        varchar CURRENCY_CODE FK
        number RATE_CARD_ID FK
        date START_DATE
        date END_DATE
        date TRANSITION_END_DATE
        varchar VERSION_NO
        char IS_LATEST
        number PARENT_ESTIMATION_ID FK
        varchar STATUS
    }
    OC_ESTIMATION_APPROVAL {
        number APPROVAL_ID PK
        number ESTIMATION_ID FK
        varchar ACTION
        varchar PREV_STATUS
        varchar NEW_STATUS
        varchar PERFORMED_BY
        timestamp PERFORMED_ON
    }
    OC_ESTIMATION_HISTORY {
        number HISTORY_ID PK
        number ESTIMATION_ID FK
        varchar VERSION_NO
        clob SNAPSHOT_JSON
    }

    %% ─── ESTIMATION RLS ──────────────────────────────────────
    OC_EST_RLS_LINE {
        number LINE_ID PK
        number ESTIMATION_ID FK
        number LINE_NO
        number ROLE_ID FK
        varchar ROLE_NAME
        varchar GRADE
        number CLIENT_ROLE_ID FK
        varchar RESOURCE_TYPE
        varchar BILLING_STATUS
        number COUNTRY_ID FK
        varchar CITY
        number RESOURCE_COUNT
        number ALLOCATION_PCT
        number BILLABLE_HRS_PER_DAY
        number BILL_RATE_PER_HR
        number CORP_RATE_PER_HR
        number COST_RATE_PER_HR
        number CONTRACTOR_COST_PER_HR
        date EFF_START_DATE
        date EFF_END_DATE
        char IS_ACTIVE
    }
    OC_EST_RLS_MONTHLY {
        number MONTHLY_ID PK
        number LINE_ID FK
        number PERIOD_YEAR
        number PERIOD_MONTH
        number MONTH_INDEX
        number HEADCOUNT
        char IS_OVERRIDE
    }

    %% ─── ESTIMATION OTHER COST ───────────────────────────────
    OC_EST_OTHER_COST {
        number COST_ID PK
        number ESTIMATION_ID FK
        number LINE_NO
        varchar CATEGORY
        number COST_TYPE_ID FK
        varchar VENDOR_NAME
        varchar DESCRIPTION
        char IS_ACTIVE
    }
    OC_EST_OTHER_COST_MONTHLY {
        number MONTHLY_ID PK
        number COST_ID FK
        number PERIOD_YEAR
        number PERIOD_MONTH
        number MONTH_INDEX
        number AMOUNT
    }

    %% ─── ESTIMATION VOLUME ───────────────────────────────────
    OC_EST_VOL_LINE {
        number LINE_ID PK
        number ESTIMATION_ID FK
        number LINE_NO
        number ITEM_ID FK
        number UNIT_ID FK
        number RATE_CARD_LINE_ID FK
        char IS_ACTIVE
    }
    OC_EST_VOL_MONTHLY {
        number MONTHLY_ID PK
        number LINE_ID FK
        number PERIOD_YEAR
        number PERIOD_MONTH
        number MONTH_INDEX
        number EST_VOLUME
        number EST_REVENUE
    }

    %% ─── ESTIMATION GENERAL INPUTS ───────────────────────────
    OC_EST_GENERAL_INPUT {
        number GI_ID PK
        number ESTIMATION_ID FK
        number YEAR_INDEX
        number TRAVEL_PCT
        number CONTINGENCY_PCT
        number COMMISSIONS_PCT
        number INNOVATION_FUND_PCT
        number MGMT_OVERHEADS_PCT
        number SGA_COSTS_PCT
    }
    OC_EST_GI_COUNTRY {
        number GI_COUNTRY_ID PK
        number ESTIMATION_ID FK
        number COUNTRY_ID FK
    }
    OC_EST_GI_COUNTRY_COLA {
        number COLA_ID PK
        number GI_COUNTRY_ID FK
        number YEAR_INDEX
        number CONTRACTOR_COLA_PCT
        number ANNUAL_RATE_DISCOUNT_PCT
    }

    %% ─── ESTIMATION ADJUST / P&L ─────────────────────────────
    OC_EST_ADJUST_REVENUE {
        number ADJ_ID PK
        number ESTIMATION_ID FK
        number ADJUSTED_REVENUE
        number DISCOUNT_PCT
        char APPLY_UNIFORMLY
    }
    OC_EST_PNL_MONTHLY {
        number PNL_ID PK
        number ESTIMATION_ID FK
        number PERIOD_YEAR
        number PERIOD_MONTH
        number MONTH_INDEX
        number HEADCOUNT_TOTAL
        number LABOR_REVENUE
        number VOLUME_REVENUE
        number FIXED_REVENUE
        number OTHER_REVENUE_TOTAL
        number GROSS_REVENUE
        number DISCOUNT
        number NET_REVENUE
        number RESOURCE_COST
        number OTHER_DIRECT_LABOR
        number OTHER_DIRECT_NON_LABOR
        number TOTAL_DIRECT_COST
        number DIRECT_GM
        number TRAVEL_COST
        number CONTINGENCY_COST
        number COMMISSION_COST
        number INNOVATION_COST
        number MGMT_OVERHEAD
        number GROSS_MARGIN
        number SGA_COST
        number TOTAL_COST
        number OPERATING_MARGIN
    }

    %% ─── RELATIONSHIPS ────────────────────────────────────────

    OC_CUSTOMER_GROUP ||--o{ OC_CUSTOMER : "groups"
    OC_COUNTRY ||--o{ OC_CURRENCY : "has currency"
    OC_CURRENCY ||--o{ OC_CONVERSION_FACTOR : "converts"

    OC_CUSTOMER ||--o{ OC_RATE_CARD : "owns"
    OC_CURRENCY ||--o{ OC_RATE_CARD : "denominated in"
    OC_RATE_CARD ||--o{ OC_RATE_CARD_APPROVAL : "audit trail"
    OC_RATE_CARD ||--o{ OC_RATE_CARD_HISTORY : "versioned"

    OC_RATE_CARD ||--o{ OC_RC_VOL_LINE : "volume lines"
    OC_CATALOGUE_ITEM ||--o{ OC_RC_VOL_LINE : "item"
    OC_CATALOGUE_UNIT ||--o{ OC_RC_VOL_LINE : "unit"
    OC_RC_VOL_LINE ||--o{ OC_RC_VOL_SLAB : "slabs"
    OC_RC_VOL_LINE ||--o{ OC_RC_VOL_TIER : "tiers"

    OC_RATE_CARD ||--o{ OC_RC_MILESTONE : "milestones"

    OC_CUSTOMER ||--o{ OC_ROLE_CATALOGUE : "client roles"
    OC_COUNTRY ||--o{ OC_BILLABLE_HOURS : "billable hrs"

    OC_CUSTOMER ||--o{ OC_PROJECT : "projects"
    OC_CUSTOMER ||--o{ OC_REVENUE_CALC : "billed via"
    OC_PROJECT ||--o{ OC_REVENUE_CALC : "tracked in"
    OC_RATE_CARD ||--o{ OC_REVENUE_CALC : "applied in"
    OC_REVENUE_CALC ||--o{ OC_REVENUE_CALC_LINE : "line items"
    OC_RC_VOL_LINE ||--o{ OC_REVENUE_CALC_LINE : "sourced from"
    OC_REVENUE_CALC ||--o{ OC_REVENUE_CALC_APPROVAL : "audit trail"

    OC_CORP_ROLE_MASTER ||--o{ OC_CORP_RATE_MASTER : "has rates"
    OC_COUNTRY ||--o{ OC_CORP_RATE_MASTER : "by country"
    OC_CURRENCY ||--o{ OC_CORP_RATE_MASTER : "in currency"

    OC_CUSTOMER ||--o{ OC_ESTIMATION : "scoped to"
    OC_PROJECT ||--o{ OC_ESTIMATION : "linked to"
    OC_CURRENCY ||--o{ OC_ESTIMATION : "currency"
    OC_RATE_CARD ||--o{ OC_ESTIMATION : "uses RC"
    OC_ESTIMATION ||--o| OC_ESTIMATION : "copied from"
    OC_ESTIMATION ||--o{ OC_ESTIMATION_APPROVAL : "audit trail"
    OC_ESTIMATION ||--o{ OC_ESTIMATION_HISTORY : "versioned"

    OC_ESTIMATION ||--o{ OC_EST_RLS_LINE : "resource plan"
    OC_CORP_ROLE_MASTER ||--o{ OC_EST_RLS_LINE : "corp role"
    OC_ROLE_CATALOGUE ||--o{ OC_EST_RLS_LINE : "client role"
    OC_COUNTRY ||--o{ OC_EST_RLS_LINE : "location"
    OC_EST_RLS_LINE ||--o{ OC_EST_RLS_MONTHLY : "monthly HC"

    OC_ESTIMATION ||--o{ OC_EST_OTHER_COST : "other costs"
    OC_EST_COST_TYPE ||--o{ OC_EST_OTHER_COST : "typed as"
    OC_EST_OTHER_COST ||--o{ OC_EST_OTHER_COST_MONTHLY : "monthly spread"

    OC_ESTIMATION ||--o{ OC_EST_VOL_LINE : "vol items"
    OC_CATALOGUE_ITEM ||--o{ OC_EST_VOL_LINE : "item"
    OC_CATALOGUE_UNIT ||--o{ OC_EST_VOL_LINE : "unit"
    OC_RC_VOL_LINE ||--o{ OC_EST_VOL_LINE : "rate ref"
    OC_EST_VOL_LINE ||--o{ OC_EST_VOL_MONTHLY : "monthly vol"

    OC_ESTIMATION ||--o{ OC_EST_GENERAL_INPUT : "GI factors"
    OC_ESTIMATION ||--o{ OC_EST_GI_COUNTRY : "countries"
    OC_COUNTRY ||--o{ OC_EST_GI_COUNTRY : "country"
    OC_EST_GI_COUNTRY ||--o{ OC_EST_GI_COUNTRY_COLA : "COLA by year"

    OC_ESTIMATION ||--o| OC_EST_ADJUST_REVENUE : "revenue adj"
    OC_ESTIMATION ||--o{ OC_EST_PNL_MONTHLY : "P&L monthly"
```
