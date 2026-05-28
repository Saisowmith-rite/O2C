SET DEFINE OFF
SET SERVEROUTPUT ON
--==============================================================
-- install_all.sql
-- O2C Platform — Master Installer
--
-- Runs all scripts in dependency order.
-- Execute in SQL Developer as the ORDS-enabled schema.
--
-- Structure:
--   core/        → foundation tables, ORDS, auth, seed data
--   models/      → revenue model specific scripts
--     volume/    → Volume Billing
--     tm/        → Labor / T&M
--     milestone/ → Milestone (Fixed Price)
--     capacity/  → Capacity
--
-- Usage: @install_all.sql
--==============================================================

PROMPT ============================================================
PROMPT  O2C Platform — Full Install
PROMPT  Started.
PROMPT ============================================================

-- ============================================================
-- DROP ALL — Wipe existing business objects for clean reinstall
-- ============================================================

PROMPT
PROMPT [DROP] Dropping all existing business objects...
@@core/00_drop_all.sql

-- ============================================================
-- CORE — Foundation tables (no model dependencies yet)
-- ============================================================

PROMPT
PROMPT [CORE 1/6] Master Data Tables...
@@core/01_master_tables.sql

PROMPT
PROMPT [CORE 2/6] Rate Card Header Table...
@@core/02_rate_card_header.sql

PROMPT
PROMPT [CORE 3/6] Revenue Calculation Tables...
@@core/03_revenue_tables.sql

PROMPT
PROMPT [CORE 4/5] Authentication (Tables + Hash Function)...
@@core/06_auth.sql

PROMPT
PROMPT [CORE 5/5] Seed Data...
@@core/07_seed.sql

-- ============================================================
-- MODELS — Revenue model tables (before views — views depend on these)
-- ============================================================

PROMPT
PROMPT [VOLUME 1/2] Volume model tables...
@@models/volume/01_tables.sql

PROMPT
PROMPT [T&M 1/5] Role catalogue...
@@models/tm/01_role_catalogue.sql

PROMPT
PROMPT [T&M 2/5] Billable hours config + seed...
@@models/tm/02_billable_hours.sql

PROMPT
PROMPT [T&M 3/5] Labor rate lines...
@@models/tm/03_labor_lines.sql

PROMPT
PROMPT [T&M 4/5] Additional info (COLA, discounts)...
@@models/tm/04_additional_info.sql

PROMPT
PROMPT [CORE] Calculation Engine Package (depends on model tables)...
@@core/05_pkg_calc.sql

-- ============================================================
-- CORE VIEWS — Run AFTER model tables (views reference model tables)
-- ============================================================

PROMPT
PROMPT [VIEWS] Core views (depends on model tables)...
@@core/04_views.sql

-- ============================================================
-- ORDS — Service modules
-- ============================================================

PROMPT
PROMPT [ORDS 1/4] Enable ORDS on schema...
@@core/ords/01_ords_enable.sql

PROMPT
PROMPT [ORDS 2/4] LOV module...
@@core/ords/02_ords_lov.sql

PROMPT
PROMPT [ORDS 3/4] Masters module...
@@core/ords/03_ords_masters.sql

PROMPT
PROMPT [ORDS 4/4] Auth module...
@@core/ords/04_ords_auth.sql

PROMPT
PROMPT [VOLUME 2/2] Volume model ORDS (oc.ratecard module)...
@@models/volume/02_ords.sql

PROMPT
PROMPT [T&M 5/5] T&M ORDS handlers (oc.tm module)...
@@models/tm/05_ords.sql

-- ============================================================

PROMPT
PROMPT ============================================================
PROMPT  O2C Platform — Install Complete
PROMPT ============================================================
PROMPT
PROMPT  Core tables:
PROMPT    OC_CUSTOMER_GROUP    OC_CUSTOMER       OC_COUNTRY
PROMPT    OC_CURRENCY          OC_CONVERSION_FACTOR
PROMPT    OC_CATALOGUE_ITEM    OC_CATALOGUE_UNIT
PROMPT    OC_RATE_CARD         OC_RATE_CARD_APPROVAL
PROMPT    OC_RATE_CARD_HISTORY OC_REVENUE_CALC   OC_PROJECT
PROMPT    OC_USERS             OC_SESSIONS       OC_INVITES
PROMPT
PROMPT  Volume model:
PROMPT    OC_RC_VOL_LINE       OC_RC_VOL_SLAB    OC_RC_VOL_TIER
PROMPT
PROMPT  T&M model:
PROMPT    OC_ROLE_CATALOGUE    OC_BILLABLE_HOURS
PROMPT    OC_RC_LABOR_LINE
PROMPT    OC_RC_TM_INFO        OC_RC_TM_COLA     OC_RC_TM_DISCOUNT
PROMPT
PROMPT  ORDS modules:
PROMPT    /oc/auth/   /oc/lov/   /oc/masters/
PROMPT    /oc/ratecards/         /oc/tm/
PROMPT ============================================================
