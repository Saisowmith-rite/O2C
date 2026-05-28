--==============================================================
-- install_all.sql
-- OC Volume Billing -- Master installer
-- Runs all scripts in dependency order.
--
-- Usage:  @install_all.sql
--==============================================================

PROMPT ============================================================
PROMPT  OC Volume Billing -- Full Install
PROMPT  Started: %DATE% %TIME%
PROMPT ============================================================

PROMPT
PROMPT [Step 1/6] Master Data Tables ...
@01_oc_master_tables.sql

PROMPT
PROMPT [Step 2/6] Rate Card Tables ...
@02_oc_ratecard_tables.sql

PROMPT
PROMPT [Step 3/6] Revenue Calculation Tables ...
@03_oc_revenue_tables.sql

PROMPT
PROMPT [Step 4/6] Views ...
@04_oc_views.sql

PROMPT
PROMPT [Step 5/6] Calculation Engine Package ...
@05_oc_pkg_calc.sql

PROMPT
PROMPT [Step 6/6] Seed Data ...
@06_oc_seed.sql

PROMPT
PROMPT ============================================================
PROMPT  OC Volume Billing -- Install Complete
PROMPT ============================================================
PROMPT
PROMPT  Tables created:
PROMPT    OC_CUSTOMER_GROUP        OC_CUSTOMER
PROMPT    OC_COUNTRY               OC_CURRENCY
PROMPT    OC_CONVERSION_FACTOR     OC_CATALOGUE_ITEM
PROMPT    OC_CATALOGUE_UNIT        OC_RATE_CARD
PROMPT    OC_RATE_CARD_LINE        OC_RATE_CARD_SLAB
PROMPT    OC_RATE_CARD_TIER        OC_RATE_CARD_APPROVAL
PROMPT    OC_RATE_CARD_HISTORY     OC_PROJECT
PROMPT    OC_REVENUE_CALC          OC_REVENUE_CALC_LINE
PROMPT    OC_REVENUE_CALC_APPROVAL
PROMPT
PROMPT  Views created:
PROMPT    V_OC_CATALOGUE_ITEM_LOCK   V_OC_CATALOGUE_UNIT_LOCK
PROMPT    V_OC_PROJECT_WITH_RC       V_OC_RATE_CARD_SUMMARY
PROMPT
PROMPT  Package: PKG_OC_CALC
PROMPT  Sequences: SEQ_OC_RATE_CARD_NUM, SEQ_OC_CALC_NUM
PROMPT
PROMPT  Run self-test:
PROMPT    SET SERVEROUTPUT ON;
PROMPT    EXEC pkg_oc_calc.self_test;
PROMPT ============================================================
