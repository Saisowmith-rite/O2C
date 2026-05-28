# T&M (Labor / Time & Materials) Revenue Model — Design Document

**Project:** Opportunity to Cash (O2C)
**Author:** Design Review
**Date:** 2026-05-27
**Status:** Design Locked — Ready for SQL scripts

---

## 1. Overview

The Labor / T&M revenue model captures client-specific project role billing rates
for time-and-materials engagements. A PM defines which roles are billable, at what
rate, and for which period. The rate card then flows into revenue estimation and
revenue generation.

Key characteristics:
- Roles are **client-specific business definitions** — defined once per client, reused across all opportunities and rate cards for that client
- **Country is a pricing attribute**, not a role attribute — the same role (e.g. "Scrum Master") can be deployed across multiple countries with different rates on the same rate card
- Billing rate is **UOM-based** (Monthly, Daily, Hourly etc.) and set per rate card line — never stored on the role definition
- Rate Per Hour is **calculated at line entry and stored** — not recalculated later, to preserve historical integrity
- Additional commercial terms (COLA, discounts, caps, overtime) are captured separately per rate card

---

## 2. Entity Map

```
OC_CUSTOMER
    │
    │ one client → many rate cards
    │ one client → many catalogue roles
    │
    ├─────────────────────────────────────────────────────┐
    ▼                                                     ▼
OC_RATE_CARD                                  OC_ROLE_CATALOGUE
revenue_model = 'Labor / T&M'                 Pure business role definition
uom (Monthly / Daily / Hourly ...)            Role Code, Role Name, Band/Grade
effective_start_date / end_date               Skill Tags, Status
client_id, currency, contract_number          NO country, NO pricing
    │
    ├──────────────────────────────┐
    ▼                              ▼
OC_RC_LABOR_LINE          OC_RC_TM_ADDITIONAL_INFO
role_catalogue_id ──►     COLA entries → OC_RC_TM_COLA
role_name (snapshot)      Flat Discount (onsite / offshore %)
band_grade (snapshot)     Volume Discount → OC_RC_TM_VOL_DISCOUNT
country                   Billing Cap (amount + UOM)
effective_start_date      Capped Hours (onsite / offshore)
effective_end_date        Overtime Applicable (Y/N) + multiplier
uom_bill_rate             Shift Applicable (Y/N)
bill_rate_per_hour*

*bill_rate_per_hour = uom_bill_rate ÷ OC_BILLABLE_HOURS(country, uom)

OC_BILLABLE_HOURS (global config)          OC_RC_TM_COLA (per rate card)
Country | UOM         | Hours             Rate Card | Country | % | Dates
--------|-------------|------
India   | Hourly      | 1                 OC_RC_TM_VOL_DISCOUNT (per rate card)
India   | Daily       | 8                 Rate Card | Slab | Hours From/To | Discount %
India   | Weekly      | 40
India   | Fortnightly | 80
India   | Monthly     | 176
India   | Yearly      | 2112
USA     | Monthly     | 160
UK      | Monthly     | 162
```

---

## 3. Entity Descriptions

### 3.1 OC_RATE_CARD (Header)
Exists today. Relevant T&M fields:

| Column | Type | Description |
|---|---|---|
| RATE_CARD_ID | NUMBER | Primary key |
| REVENUE_MODEL | VARCHAR2(30) | 'Labor / T&M' |
| CLIENT_ID | NUMBER | FK → OC_CUSTOMER |
| CLIENT_NAME | VARCHAR2(200) | Denormalised for reporting |
| OPPORTUNITY_NAME | VARCHAR2(125) | Name of the engagement |
| OPPORTUNITY_ID | VARCHAR2(50) | CRM reference (future FK to OC_OPPORTUNITY) |
| CURRENCY_CODE | VARCHAR2(10) | Billing currency |
| CONTRACT_NUMBER | VARCHAR2(40) | Optional at creation; required for Revenue Generation |
| UOM | VARCHAR2(20) | Hourly / Daily / Weekly / Fortnightly / Monthly / Yearly |
| EFFECTIVE_START_DATE | DATE | Rate card validity start |
| EFFECTIVE_END_DATE | DATE | Rate card validity end |
| STATUS | VARCHAR2(20) | Draft → PendingL1 → PendingL2 → Approved |

---

### 3.2 OC_ROLE_CATALOGUE (Master — Client Specific)
**New table.** Pure business role definition scoped to a client.
Reused across all T&M rate cards and opportunities for that client.
**No pricing. No country. No rate.**

| Column | Type | Mandatory | Description |
|---|---|---|---|
| ROLE_ID | NUMBER | Y | Primary key |
| ROLE_CODE | VARCHAR2(20) | Y | Stable short code e.g. SM001 — for integrations and reporting |
| ROLE_NAME | VARCHAR2(200) | Y | e.g. "Scrum Master", "Tech Lead" |
| CLIENT_ID | NUMBER | Y | FK → OC_CUSTOMER |
| CLIENT_NAME | VARCHAR2(200) | Y | Denormalised for reporting |
| BAND_GRADE | VARCHAR2(50) | N | Junior / Senior / Lead / Principal / Manager / Director |
| SKILL_TAGS | VARCHAR2(500) | N | Comma-separated: "PMP, Agile, JIRA" (child table in future phase) |
| STATUS | VARCHAR2(20) | Y | Active / Inactive |
| CREATED_BY | VARCHAR2(100) | Y | |
| CREATED_ON | TIMESTAMP | Y | |
| UPDATED_BY | VARCHAR2(100) | N | |
| UPDATED_ON | TIMESTAMP | N | |

**Unique constraint:** `UNIQUE(CLIENT_ID, ROLE_NAME, BAND_GRADE)` — same role name can exist in multiple grades per client (e.g. "Scrum Master / Senior" and "Scrum Master / Lead" are distinct entries)

**Indexes:** CLIENT_ID, STATUS

> **Design note:** COUNTRY is intentionally excluded. Country is a commercial pricing attribute applied at the rate card line level, not a property of the role definition.

> **Future:** SKILL_TAGS to be normalised into a child table `OC_ROLE_SKILL` once search, filtering, or AI matching is required.

---

### 3.3 OC_RC_LABOR_LINE (Rate Card Line Items)
Exists today but needs restructuring — currently references `OC_CATALOGUE_ITEM`
(generic volume items, wrong for T&M). Restructured to reference `OC_ROLE_CATALOGUE`.

| Column | Type | Mandatory | Description |
|---|---|---|---|
| LINE_ID | NUMBER | Y | Primary key |
| RATE_CARD_ID | NUMBER | Y | FK → OC_RATE_CARD |
| LINE_NO | NUMBER | Y | Display order |
| ROLE_CATALOGUE_ID | NUMBER | Y | FK → OC_ROLE_CATALOGUE |
| ROLE_NAME | VARCHAR2(200) | Y | Snapshot from catalogue at time of entry — preserved for history |
| BAND_GRADE | VARCHAR2(50) | N | Snapshot from catalogue at time of entry |
| COUNTRY | VARCHAR2(50) | Y | Billing geography for this line |
| EFFECTIVE_START_DATE | DATE | Y | Rate validity start — must be within rate card period |
| EFFECTIVE_END_DATE | DATE | Y | Rate validity end — must be within rate card period |
| UOM_BILL_RATE | NUMBER(18,4) | Y | PM-entered rate per the UOM on the rate card header |
| BILL_RATE_PER_HOUR | NUMBER(18,4) | N | Calculated at entry: UOM_BILL_RATE ÷ OC_BILLABLE_HOURS(country, uom) and stored |
| CREATED_BY | VARCHAR2(100) | Y | |
| CREATED_ON | TIMESTAMP | Y | |
| UPDATED_BY | VARCHAR2(100) | N | |
| UPDATED_ON | TIMESTAMP | N | |

**Validation rules:**
- EFFECTIVE_START_DATE / EFFECTIVE_END_DATE must fall within the rate card's effective period
- Same ROLE_CATALOGUE_ID + COUNTRY combination is allowed on the same rate card only if effective date ranges do not overlap
- BILL_RATE_PER_HOUR is calculated and stored at save time — never recalculated after approval

> **Design note:** ROLE_NAME and BAND_GRADE are stored as snapshots so that future changes to the role catalogue do not mutate approved commercial records.

---

### 3.4 OC_BILLABLE_HOURS (Global Config)
**New table.** Standard billable hours per country per UOM.
Global — not client-specific. Client exceptions handled via negotiation at line level if needed.
Used to calculate BILL_RATE_PER_HOUR when a labor line is saved.

| Column | Type | Mandatory | Description |
|---|---|---|---|
| BH_ID | NUMBER | Y | Primary key |
| COUNTRY | VARCHAR2(50) | Y | e.g. "India", "USA", "UK" |
| UOM | VARCHAR2(20) | Y | Hourly / Daily / Weekly / Fortnightly / Monthly / Yearly |
| HOURS | NUMBER(8,2) | Y | Standard billable hours for this country + UOM combination |
| EFFECTIVE_FROM | DATE | Y | When this config became effective |
| EFFECTIVE_TO | DATE | N | NULL = currently active |
| STATUS | VARCHAR2(20) | Y | Active / Inactive |
| CREATED_BY | VARCHAR2(100) | Y | |
| CREATED_ON | TIMESTAMP | Y | |

**Unique constraint:** `UNIQUE(COUNTRY, UOM, EFFECTIVE_FROM)`

**Seed defaults:**

| Country | Hourly | Daily | Weekly | Fortnightly | Monthly | Yearly |
|---|---|---|---|---|---|---|
| India | 1 | 8 | 40 | 80 | 176 | 2,112 |
| USA | 1 | 8 | 40 | 80 | 160 | 1,920 |
| UK | 1 | 7.5 | 37.5 | 75 | 162 | 1,944 |
| Australia | 1 | 7.6 | 38 | 76 | 165 | 1,976 |
| Germany | 1 | 8 | 40 | 80 | 168 | 2,016 |

---

### 3.5 OC_RC_TM_ADDITIONAL_INFO (Per Rate Card)
**New table.** Commercial terms beyond base labor rates. One row per rate card.
Created on demand when PM clicks "Additional Info" — not auto-created.

| Column | Type | Description |
|---|---|---|
| INFO_ID | NUMBER | Primary key |
| RATE_CARD_ID | NUMBER | FK → OC_RATE_CARD (unique — one row per rate card) |
| ONSITE_DISCOUNT_PCT | NUMBER(5,2) | Flat discount % for onsite resources |
| OFFSHORE_DISCOUNT_PCT | NUMBER(5,2) | Flat discount % for offshore resources |
| BILLING_CAP_APPLICABLE | VARCHAR2(3) | Yes / No |
| BILLING_CAP_AMOUNT | NUMBER(18,4) | Max billing amount per cap period |
| BILLING_CAP_UOM | VARCHAR2(20) | Daily / Weekly / Monthly etc. |
| CAPPED_HOURS_ONSITE | NUMBER(8,2) | Max billable hours for onsite |
| CAPPED_HOURS_OFFSHORE | NUMBER(8,2) | Max billable hours for offshore |
| OVERTIME_APPLICABLE | VARCHAR2(3) | Yes / No |
| OVERTIME_RATE_MULTIPLIER | NUMBER(5,2) | e.g. 1.5 = time and a half |
| SHIFT_APPLICABLE | VARCHAR2(3) | Yes / No |
| CREATED_BY | VARCHAR2(100) | |
| CREATED_ON | TIMESTAMP | |
| UPDATED_BY | VARCHAR2(100) | |
| UPDATED_ON | TIMESTAMP | |

---

### 3.6 OC_RC_TM_COLA (COLA per Country — Per Rate Card)
**New table.** COLA (Cost of Living Adjustment) is country-specific and date-bound.
Child table of rate card — multiple rows per rate card (one per country per period).

| Column | Type | Description |
|---|---|---|
| COLA_ID | NUMBER | Primary key |
| RATE_CARD_ID | NUMBER | FK → OC_RATE_CARD |
| COUNTRY | VARCHAR2(50) | Country this COLA applies to |
| COLA_PCT | NUMBER(5,2) | Adjustment % e.g. 8.5 = 8.5% increase |
| EFFECTIVE_FROM | DATE | When this adjustment kicks in |
| EFFECTIVE_TO | DATE | NULL = open-ended |
| CREATED_BY | VARCHAR2(100) | |
| CREATED_ON | TIMESTAMP | |

---

### 3.7 OC_RC_TM_VOL_DISCOUNT (Volume Discount Slabs — Per Rate Card)
**New table.** Hour-based volume discount slabs applied at billing time.

| Column | Type | Description |
|---|---|---|
| DISCOUNT_ID | NUMBER | Primary key |
| RATE_CARD_ID | NUMBER | FK → OC_RATE_CARD |
| SLAB_NO | NUMBER | Slab order |
| HOURS_FROM | NUMBER(10,2) | Lower bound of hours slab |
| HOURS_TO | NUMBER(10,2) | Upper bound (NULL = open-ended) |
| DISCOUNT_PCT | NUMBER(5,2) | Discount % for this slab |
| CREATED_BY | VARCHAR2(100) | |
| CREATED_ON | TIMESTAMP | |

---

## 4. Data Flow — End to End

```
Step 1: PM creates T&M Rate Card
        → Selects Client, UOM (e.g. Monthly), Currency, Effective Dates
        → Revenue Model auto-set to 'Labor / T&M'

Step 2: PM adds Labor Rate Lines
        → Picks Role from OC_ROLE_CATALOGUE (filtered by client)
        → Role Name + Band/Grade snapshot copied to line
        → Selects Country, Effective Start/End Date
        → Enters UOM Bill Rate (e.g. ₹2,00,000 / month)
        → System looks up OC_BILLABLE_HOURS (India + Monthly = 176 hrs)
        → Calculates and stores Bill Rate Per Hour = ₹2,00,000 ÷ 176 = ₹1,136.36/hr
        → Validates: same Role + Country must not have overlapping date ranges
        → Saves to OC_RC_LABOR_LINE

Step 3: PM fills Additional Info (optional — on demand only)
        → COLA per country with effective dates → OC_RC_TM_COLA
        → Flat discounts, caps, overtime flags → OC_RC_TM_ADDITIONAL_INFO
        → Volume discount slabs → OC_RC_TM_VOL_DISCOUNT

Step 4: PM submits Rate Card → Approval workflow
        → Draft → PendingL1 → PendingL2 → Approved
        → Snapshot stored in OC_RATE_CARD_HISTORY on each approval action

Step 5: Approved Rate Card flows to:
        → Revenue Estimation module (next phase)
        → Revenue Generation module (Contract Number required)
```

---

## 5. Design Decisions — All Confirmed

| # | Decision | Answer | Rationale |
|---|---|---|---|
| 1 | **COUNTRY on OC_ROLE_CATALOGUE** | **Removed** | Country is a pricing/commercial attribute — belongs on the rate card line only |
| 2 | **ROLE_CODE** | **Added** | Stable reference for integrations, reporting, and future ERP sync |
| 3 | **Unique constraint on catalogue** | **UNIQUE(CLIENT_ID, ROLE_NAME, BAND_GRADE)** | Same role name in different grades = distinct entries (Option B) — reversible if needed |
| 4 | **Bill Rate Per Hour** | **Calculated + stored at save time** | Prevents drift if billable hours config changes after approval |
| 5 | **OC_BILLABLE_HOURS scope** | **Global** | Standard industry hours per country; client-specific exceptions are rare |
| 6 | **Additional Info creation** | **On demand only** | No empty rows auto-created |
| 7 | **COLA storage** | **Separate child table** | Queryable, reportable, auditable — consistent with project patterns |
| 8 | **Role snapshot on line** | **ROLE_NAME + BAND_GRADE stored** | Protects approved commercial records from catalogue edits |
| 9 | **Duplicate role+country on same rate card** | **Allowed if date ranges do not overlap** | Standard enterprise pricing behavior |
| 10 | **SKILL_TAGS** | **VARCHAR2(500) now — child table in future phase** | Sufficient for current needs; normalise when search/AI matching required |

---

## 6. Scripts Required

| Script | Purpose | Status |
|---|---|---|
| `39_role_catalogue.sql` | Create OC_ROLE_CATALOGUE + ORDS handlers (listRoleCatalogue, createRole) | **Ready to write** |
| `40_billable_hours.sql` | Create OC_BILLABLE_HOURS + seed defaults + ORDS LOV handler | **Ready to write** |
| `41_alter_labor_line.sql` | Restructure OC_RC_LABOR_LINE: drop ITEM_ID, add ROLE_CATALOGUE_ID, ROLE_NAME, BAND_GRADE, UOM_BILL_RATE, BILL_RATE_PER_HOUR | **Ready to write** |
| `42_tm_additional_info.sql` | Create OC_RC_TM_ADDITIONAL_INFO + OC_RC_TM_COLA + OC_RC_TM_VOL_DISCOUNT + ORDS handlers | **Ready to write** |
| `43_patch_ords_tm.sql` | Update ORDS GET/POST/UPDATE handlers for T&M lines to use new structure | **Ready to write** |

---

*Design locked. All decisions confirmed. Proceed to scripts.*
