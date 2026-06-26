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
--     milestone/ → Milestone (Fixed Price / FPP)
--     capacity/  → Capacity (Fixed Capacity / FCP)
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
PROMPT [CORE 4/6] Authentication (Tables + Hash Function)...
@@core/06_auth.sql

PROMPT
PROMPT [CORE 5/6] Seed Data...
@@core/07_seed.sql

PROMPT
PROMPT [CORE 6/6 pre] Date Format Table + Seed...
@@core/08_date_format.sql

-- ============================================================
-- MODELS — Revenue model tables (before views — views depend on these)
-- ============================================================

PROMPT
PROMPT [VOLUME 1/2] Volume model tables...
@@models/volume/01_tables.sql

PROMPT
PROMPT [T&M 1/6] Role catalogue...
@@models/tm/01_role_catalogue.sql

PROMPT
PROMPT [T&M 2/6] Billable hours config + seed...
@@models/tm/02_billable_hours.sql

PROMPT
PROMPT [T&M 3/6] Labor rate lines...
@@models/tm/03_labor_lines.sql

PROMPT
PROMPT [T&M 4/6] Additional info (COLA, discounts)...
@@models/tm/04_additional_info.sql

PROMPT
PROMPT [T&M 5/6] Per-RC UOM billable hours...
@@models/tm/06_uom_billable_per_rc.sql

PROMPT
PROMPT [MILESTONE 1/1] Milestone / Capacity line table...
@@models/milestone/01_tables.sql

PROMPT
PROMPT [CAPACITY 1/1] Migrate oc_rc_capacity_milestone → oc_rc_milestone...
@@models/capacity/01_merge_milestone_tables.sql

-- ============================================================
-- ESTIMATION MODEL — Revenue Estimation module
-- (after all RC model tables; before pkg_calc and views)
-- ============================================================

PROMPT
PROMPT [ESTIMATION 1/9] Master / reference tables (Corp Role, Corp Rate, Cost Type LOV)...
@@models/estimation/01_master_tables.sql

PROMPT
PROMPT [ESTIMATION 2/9] Estimation header, approval, history...
@@models/estimation/02_estimation_header.sql

PROMPT
PROMPT [ESTIMATION 3/9] Resource Loading Sheet tables...
@@models/estimation/03_rls_tables.sql

PROMPT
PROMPT [ESTIMATION 4/9] Other Cost / Revenue tables...
@@models/estimation/04_other_cost_tables.sql

PROMPT
PROMPT [ESTIMATION 5/9] Volume estimation line tables...
@@models/estimation/05_vol_tables.sql

PROMPT
PROMPT [ESTIMATION 6/9] General Inputs + Country COLA tables...
@@models/estimation/06_general_input_tables.sql

PROMPT
PROMPT [ESTIMATION 7/9] Revenue Adjustment + P&L snapshot tables...
@@models/estimation/07_adjust_pnl_tables.sql

PROMPT
PROMPT [CORE 6/6] Calculation Engine Package (depends on model tables)...
@@core/05_pkg_calc.sql

PROMPT
PROMPT [ESTIMATION 8/9] Estimation Business Logic Package (pkg_oc_estimation)...
@@models/estimation/08_pkg_estimation.sql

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
PROMPT [ORDS 1/5] Enable ORDS on schema...
@@core/ords/01_ords_enable.sql

PROMPT
PROMPT [ORDS 2/5] LOV module...
@@core/ords/02_ords_lov.sql

PROMPT
PROMPT [ORDS 3/5] Masters module...
@@core/ords/03_ords_masters.sql

PROMPT
PROMPT [ORDS 4/5] Auth module...
@@core/ords/04_ords_auth.sql

PROMPT
PROMPT [ORDS 5/6] Milestone module...
@@core/ords/05_ords_milestone.sql

PROMPT
PROMPT [ORDS 6/6] Date Format module...
@@core/ords/06_ords_date_format.sql

PROMPT
PROMPT [VOLUME 2/2] Volume + Rate Card ORDS (oc.ratecard module)...
@@models/volume/02_ords.sql

PROMPT
PROMPT [T&M 6/6] T&M ORDS handlers (oc.tm module)...
@@models/tm/05_ords.sql

PROMPT
PROMPT [ESTIMATION 9/9] Estimation ORDS handlers (oc.estimation module)...
@@models/estimation/09_ords.sql

PROMPT
PROMPT [MIGRATION] T&M estimation wiring (RC_LABOR_LINE_ID on RLS line)...
@@migrations/26_tm_estimation_wiring.sql

-- ============================================================
-- ACCRUAL — Revenue Accrual & Confirmation module
-- (after core + models + opportunity master migration)
-- Requires: migrations/05_opportunity_master.sql (oc_opportunities_master)
-- ============================================================

PROMPT
PROMPT [ACCRUAL 1/7] Extend OC_PROJECT for accrual...
@@accrual/01_extend_project.sql

PROMPT
PROMPT [ACCRUAL 2/7] Resource Allocation table...
@@accrual/02_resource_allocation.sql

PROMPT
PROMPT [ACCRUAL 3/7] Client Calendar table...
@@accrual/03_client_calendar.sql

PROMPT
PROMPT [ACCRUAL 4/7] Timesheet header + line tables...
@@accrual/04_timesheet.sql

PROMPT
PROMPT [ACCRUAL 5/7] Accrual header/line/milestone-snap/BTG tables...
@@accrual/05_accrual.sql

PROMPT
PROMPT [ACCRUAL 6/7] Accrual views...
@@accrual/06_accrual_views.sql

PROMPT
PROMPT [ACCRUAL 7/7] Accrual ORDS module (oc.accrual)...
@@accrual/07_accrual_ords.sql

-- ============================================================

PROMPT
PROMPT ============================================================
PROMPT  O2C Platform — Install Complete
PROMPT ============================================================
PROMPT
PROMPT  Core tables:
PROMPT    OC_CUSTOMER_GROUP    OC_CUSTOMER       OC_COUNTRY
PROMPT    OC_CURRENCY          OC_CONVERSION_FACTOR
PROMPT    OC_CATALOGUE_ITEM    OC_CATALOGUE_UNIT    OC_ITEM_GROUPING
PROMPT    OC_RATE_CARD         OC_RATE_CARD_APPROVAL
PROMPT    OC_RATE_CARD_HISTORY OC_REVENUE_CALC   OC_PROJECT
PROMPT    OC_USERS             OC_SESSIONS       OC_INVITES
PROMPT
PROMPT  Volume model:
PROMPT    OC_RC_VOL_LINE       OC_RC_VOL_SLAB    OC_RC_VOL_TIER
PROMPT
PROMPT  T&M model:
PROMPT    OC_ROLE_CATALOGUE    OC_BILLABLE_HOURS
PROMPT    OC_RC_LABOR_LINE     OC_RC_UOM_BILLABLE
PROMPT    OC_RC_TM_INFO        OC_RC_TM_COLA     OC_RC_TM_DISCOUNT
PROMPT
PROMPT  Milestone / Capacity model:
PROMPT    OC_RC_MILESTONE
PROMPT
PROMPT  Estimation model:
PROMPT    OC_CORP_ROLE_MASTER  OC_CORP_RATE_MASTER  OC_EST_COST_TYPE
PROMPT    OC_ESTIMATION        OC_ESTIMATION_APPROVAL  OC_ESTIMATION_HISTORY
PROMPT    OC_EST_RLS_LINE      OC_EST_RLS_MONTHLY
PROMPT    OC_EST_OTHER_COST    OC_EST_OTHER_COST_MONTHLY
PROMPT    OC_EST_VOL_LINE      OC_EST_VOL_MONTHLY
PROMPT    OC_EST_GENERAL_INPUT OC_EST_GI_COUNTRY  OC_EST_GI_COUNTRY_COLA
PROMPT    OC_EST_ADJUST_REVENUE  OC_EST_PNL_MONTHLY
PROMPT
PROMPT  ORDS modules:
PROMPT    /oc/auth/   /oc/lov/   /oc/masters/
PROMPT    /oc/ratecards/         /oc/tm/     /oc/milestone/
PROMPT    /oc/estimations/
PROMPT
PROMPT  Estimation packages:
PROMPT    pkg_oc_calc (updated — Cases 5a/5b/5c, REVENUE_CALC_FROM, QUARTERLY_ADHOC)
PROMPT    pkg_oc_estimation (save/submit/approve/reject/cancel/copy + P&L engine)
PROMPT ============================================================
