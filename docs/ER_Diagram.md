# O2C Platform — Entity Relationship Diagram

Paste the Mermaid block below into [mermaid.live](https://mermaid.live) to render.

Last updated: 2026-06-16  
Branch: `feature/revenue-estimation`

```mermaid
erDiagram

  %% ── MASTER DATA ──────────────────────────────────────────────

  OC_CUSTOMER_GROUP {
    NUMBER group_id PK
    VARCHAR2 group_name
    VARCHAR2 status
  }

  OC_CUSTOMER {
    NUMBER customer_id PK
    NUMBER group_id FK
    VARCHAR2 customer_name
    VARCHAR2 customer_code
    VARCHAR2 status
  }

  OC_COUNTRY {
    NUMBER country_id PK
    VARCHAR2 continent
    VARCHAR2 country_name UK
    VARCHAR2 country_code UK
    VARCHAR2 status
  }

  OC_CURRENCY {
    NUMBER currency_id PK
    NUMBER country_id FK
    VARCHAR2 currency_code UK
    VARCHAR2 status
  }

  OC_CONVERSION_FACTOR {
    NUMBER conversion_id PK
    VARCHAR2 currency_from FK
    VARCHAR2 currency_to FK
    DATE effective_start_date
    DATE effective_end_date
    NUMBER multiplier_rate
    VARCHAR2 status
  }

  OC_CATALOGUE_ITEM {
    NUMBER item_id PK
    VARCHAR2 item_name
    VARCHAR2 status
  }

  OC_CATALOGUE_UNIT {
    NUMBER unit_id PK
    VARCHAR2 unit_name
    VARCHAR2 status
  }

  %% ── AUTH ─────────────────────────────────────────────────────

  OC_USERS {
    NUMBER user_id PK
    VARCHAR2 email UK
    VARCHAR2 password_hash
    VARCHAR2 full_name
    VARCHAR2 role
    VARCHAR2 status
  }

  OC_SESSIONS {
    NUMBER session_id PK
    NUMBER user_id FK
    VARCHAR2 token UK
    TIMESTAMP expires_on
  }

  OC_INVITES {
    NUMBER invite_id PK
    NUMBER user_id FK
    VARCHAR2 invite_token UK
    TIMESTAMP expires_on
    CHAR used
  }

  %% ── RATE CARD HEADER ─────────────────────────────────────────

  OC_RATE_CARD {
    NUMBER rate_card_id PK
    VARCHAR2 rate_card_number
    NUMBER client_id FK
    VARCHAR2 opportunity_name
    VARCHAR2 currency_code FK
    VARCHAR2 revenue_model
    VARCHAR2 uom
    NUMBER estimated_revenue
    DATE contract_start_date
    DATE contract_end_date
    DATE effective_start_date
    DATE effective_end_date
    VARCHAR2 status
  }

  OC_RATE_CARD_APPROVAL {
    NUMBER approval_id PK
    NUMBER rate_card_id FK
    VARCHAR2 action
    VARCHAR2 prev_status
    VARCHAR2 new_status
    VARCHAR2 performed_by
    TIMESTAMP performed_on
  }

  OC_RATE_CARD_HISTORY {
    NUMBER history_id PK
    NUMBER rate_card_id FK
    NUMBER version_no
    CLOB snapshot_json
  }

  %% ── REVENUE CALC ─────────────────────────────────────────────

  OC_PROJECT {
    NUMBER project_id PK
    VARCHAR2 project_number UK
    VARCHAR2 project_name
    NUMBER customer_id FK
    VARCHAR2 status
  }

  OC_REVENUE_CALC {
    NUMBER calc_id PK
    VARCHAR2 calc_number
    NUMBER customer_id FK
    NUMBER project_id FK
    NUMBER rate_card_id FK
    VARCHAR2 period_label
    NUMBER period_year
    NUMBER period_month
    VARCHAR2 currency_code
    NUMBER total_calc_revenue
    VARCHAR2 status
  }

  OC_REVENUE_CALC_LINE {
    NUMBER line_id PK
    NUMBER calc_id FK
    NUMBER rate_card_line_id FK
    NUMBER line_no
    NUMBER accrued_volume
    NUMBER calculated_revenue
    NUMBER final_billing_amount
  }

  OC_REVENUE_CALC_APPROVAL {
    NUMBER approval_id PK
    NUMBER calc_id FK
    VARCHAR2 action
    VARCHAR2 performed_by
    TIMESTAMP performed_on
  }

  %% ── VOLUME MODEL ─────────────────────────────────────────────

  OC_RC_VOL_LINE {
    NUMBER line_id PK
    NUMBER rate_card_id FK
    NUMBER line_no
    NUMBER item_id FK
    NUMBER unit_id FK
    VARCHAR2 rate_type
    NUMBER rate
    VARCHAR2 mbg_applicable
    VARCHAR2 deadband_applicable
    VARCHAR2 deadband_type
  }

  OC_RC_VOL_SLAB {
    NUMBER slab_id PK
    NUMBER line_id FK
    NUMBER slab_no
    NUMBER volume_from
    NUMBER volume_to
    NUMBER slab_rate
  }

  OC_RC_VOL_TIER {
    NUMBER tier_id PK
    NUMBER line_id FK
    VARCHAR2 direction
    NUMBER tier_no
    VARCHAR2 tier_label
    NUMBER unit_rate_change_pct
  }

  %% ── T&M MODEL ────────────────────────────────────────────────

  OC_ROLE_CATALOGUE {
    NUMBER role_id PK
    NUMBER customer_id FK
    VARCHAR2 role_name
    VARCHAR2 band_grade
    VARCHAR2 country FK
    VARCHAR2 status
  }

  OC_BILLABLE_HOURS {
    NUMBER bh_id PK
    VARCHAR2 country FK
    VARCHAR2 uom
    NUMBER billable_hours
    DATE effective_from
    DATE effective_to
    VARCHAR2 status
  }

  OC_RC_LABOR_LINE {
    NUMBER line_id PK
    NUMBER rate_card_id FK
    NUMBER line_no
    NUMBER role_catalogue_id FK
    VARCHAR2 role_name
    VARCHAR2 country FK
    VARCHAR2 uom
    NUMBER uom_bill_rate
    NUMBER bill_rate_per_hour
  }

  OC_RC_TM_INFO {
    NUMBER info_id PK
    NUMBER rate_card_id FK
    VARCHAR2 scope_of_work
    VARCHAR2 sla_terms
    VARCHAR2 payment_terms
  }

  OC_RC_TM_COLA {
    NUMBER cola_id PK
    NUMBER rate_card_id FK
    VARCHAR2 country FK
    NUMBER cola_pct
    DATE effective_from
    DATE effective_to
  }

  OC_RC_TM_DISCOUNT {
    NUMBER discount_id PK
    NUMBER rate_card_id FK
    NUMBER slab_no
    NUMBER hours_from
    NUMBER hours_to
    NUMBER discount_pct
  }

  OC_RC_UOM_BILLABLE {
    NUMBER uom_billable_id PK
    NUMBER rate_card_id FK
    VARCHAR2 country FK
    NUMBER billable_hours
  }

  %% ── MILESTONE / CAPACITY MODEL ───────────────────────────────

  OC_RC_MILESTONE {
    NUMBER milestone_id PK
    NUMBER rate_card_id FK
    NUMBER line_no
    VARCHAR2 milestone_name
    DATE target_date
    NUMBER fixed_amount
    NUMBER percent_of_total
    VARCHAR2 sign_off_definition
    VARCHAR2 accrual_status
  }

  %% ── RELATIONSHIPS ────────────────────────────────────────────

  OC_CUSTOMER_GROUP ||--o{ OC_CUSTOMER : "has"
  OC_CUSTOMER ||--o{ OC_RATE_CARD : "owns"
  OC_CUSTOMER ||--o{ OC_PROJECT : "has"
  OC_CUSTOMER ||--o{ OC_REVENUE_CALC : "billed in"
  OC_CUSTOMER ||--o{ OC_ROLE_CATALOGUE : "defines"

  OC_COUNTRY ||--o{ OC_CURRENCY : "has"
  OC_CURRENCY ||--o{ OC_CONVERSION_FACTOR : "from"
  OC_CURRENCY ||--o{ OC_CONVERSION_FACTOR : "to"
  OC_CURRENCY ||--o{ OC_RATE_CARD : "priced in"

  OC_COUNTRY ||--o{ OC_ROLE_CATALOGUE : "located in"
  OC_COUNTRY ||--o{ OC_BILLABLE_HOURS : "standard for"
  OC_COUNTRY ||--o{ OC_RC_LABOR_LINE : "delivered in"
  OC_COUNTRY ||--o{ OC_RC_TM_COLA : "applies to"
  OC_COUNTRY ||--o{ OC_RC_UOM_BILLABLE : "override for"

  OC_RATE_CARD ||--o{ OC_RATE_CARD_APPROVAL : "audit trail"
  OC_RATE_CARD ||--o{ OC_RATE_CARD_HISTORY : "versioned by"
  OC_RATE_CARD ||--o{ OC_RC_VOL_LINE : "volume lines"
  OC_RATE_CARD ||--o{ OC_RC_LABOR_LINE : "T&M lines"
  OC_RATE_CARD ||--o{ OC_RC_TM_INFO : "T&M info"
  OC_RATE_CARD ||--o{ OC_RC_TM_COLA : "COLA"
  OC_RATE_CARD ||--o{ OC_RC_TM_DISCOUNT : "discounts"
  OC_RATE_CARD ||--o{ OC_RC_UOM_BILLABLE : "UOM override"
  OC_RATE_CARD ||--o{ OC_RC_MILESTONE : "milestones"
  OC_RATE_CARD ||--o{ OC_REVENUE_CALC : "calculated by"

  OC_RC_VOL_LINE ||--o{ OC_RC_VOL_SLAB : "slabs"
  OC_RC_VOL_LINE ||--o{ OC_RC_VOL_TIER : "tiers"
  OC_RC_VOL_LINE ||--o{ OC_REVENUE_CALC_LINE : "priced by"

  OC_CATALOGUE_ITEM ||--o{ OC_RC_VOL_LINE : "item"
  OC_CATALOGUE_UNIT ||--o{ OC_RC_VOL_LINE : "unit"

  OC_ROLE_CATALOGUE ||--o{ OC_RC_LABOR_LINE : "role"

  OC_PROJECT ||--o{ OC_REVENUE_CALC : "linked to"

  OC_REVENUE_CALC ||--o{ OC_REVENUE_CALC_LINE : "detail lines"
  OC_REVENUE_CALC ||--o{ OC_REVENUE_CALC_APPROVAL : "audit trail"

  OC_USERS ||--o{ OC_SESSIONS : "active sessions"
  OC_USERS ||--o{ OC_INVITES : "invite tokens"
```
