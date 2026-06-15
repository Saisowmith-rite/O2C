--==============================================================
-- core/cleanup_ratecard_data.sql
-- O2C Platform — Rate Card Data Reset
--
-- Deletes ALL rate card and revenue calc transaction data.
-- Resets RC and Calc number sequences to start fresh.
--
-- PRESERVED (not touched):
--   Master tables  : oc_country, oc_customer, oc_customer_group,
--                    oc_currency, oc_catalogue_item, oc_catalogue_unit
--   Auth tables    : oc_users, oc_sessions, oc_invites
--   Role catalogue : oc_role_catalogue
--   Billable hours : oc_billable_hours  (global reference data)
--
-- WARNING: This is irreversible. Run on dev/test only.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT  O2C — Rate Card Data Cleanup  (masters + auth preserved)
PROMPT ============================================================

-- ----------------------------------------------------------
-- Step 1: Revenue calc tables first (FK to oc_rate_card,
--         no cascade delete on that constraint)
-- ----------------------------------------------------------
PROMPT [1/4] Clearing revenue calc data...

BEGIN EXECUTE IMMEDIATE 'DELETE FROM oc_revenue_calc_approval'; EXCEPTION WHEN OTHERS THEN IF SQLCODE = -942 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'DELETE FROM oc_revenue_calc_line';     EXCEPTION WHEN OTHERS THEN IF SQLCODE = -942 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'DELETE FROM oc_revenue_calc';          EXCEPTION WHEN OTHERS THEN IF SQLCODE = -942 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'DELETE FROM oc_project';               EXCEPTION WHEN OTHERS THEN IF SQLCODE = -942 THEN NULL; ELSE RAISE; END IF; END;
/

-- ----------------------------------------------------------
-- Step 2: Rate card header — cascade deletes all children:
--   oc_rate_card_approval, oc_rate_card_history,
--   oc_rc_vol_line → oc_rc_vol_slab, oc_rc_vol_tier,
--   oc_rc_labor_line,
--   oc_rc_tm_info, oc_rc_tm_cola, oc_rc_tm_discount,
--   oc_rc_additional_info,
--   oc_rc_uom_billable,
--   oc_rc_capacity_milestone, oc_rc_milestone
-- ----------------------------------------------------------
PROMPT [2/4] Deleting all rate cards (cascades children)...

DELETE FROM oc_rate_card;
COMMIT;

PROMPT >> oc_rate_card and all child rows deleted.

-- ----------------------------------------------------------
-- Step 3: Reset RC number sequence
--         (seq_oc_rate_card_num drives RC-YYYY-NNNNNN)
-- ----------------------------------------------------------
PROMPT [3/4] Resetting rate card number sequence...

BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE seq_oc_rate_card_num'; EXCEPTION WHEN OTHERS THEN IF SQLCODE = -2289 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_oc_rate_card_num START WITH 100001 INCREMENT BY 1 NOCACHE NOCYCLE';
END;
/

-- ----------------------------------------------------------
-- Step 4: Reset Revenue Calc number sequence
-- ----------------------------------------------------------
PROMPT [4/4] Resetting revenue calc number sequence...

BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE seq_oc_calc_num'; EXCEPTION WHEN OTHERS THEN IF SQLCODE = -2289 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_oc_calc_num START WITH 100001 INCREMENT BY 1 NOCACHE NOCYCLE';
END;
/

-- ----------------------------------------------------------
-- Verification
-- ----------------------------------------------------------
PROMPT
PROMPT >> Verifying row counts after cleanup...
SELECT 'oc_rate_card'              AS tbl, COUNT(*) AS rows FROM oc_rate_card
UNION ALL SELECT 'oc_rc_labor_line',        COUNT(*) FROM oc_rc_labor_line
UNION ALL SELECT 'oc_rc_vol_line',          COUNT(*) FROM oc_rc_vol_line
UNION ALL SELECT 'oc_rc_uom_billable',      COUNT(*) FROM oc_rc_uom_billable
UNION ALL SELECT 'oc_rc_tm_cola',           COUNT(*) FROM oc_rc_tm_cola
UNION ALL SELECT 'oc_rc_tm_discount',       COUNT(*) FROM oc_rc_tm_discount
UNION ALL SELECT 'oc_rc_additional_info',   COUNT(*) FROM oc_rc_additional_info
UNION ALL SELECT 'oc_rate_card_approval',   COUNT(*) FROM oc_rate_card_approval
UNION ALL SELECT 'oc_rate_card_history',    COUNT(*) FROM oc_rate_card_history
UNION ALL SELECT 'oc_revenue_calc',         COUNT(*) FROM oc_revenue_calc
UNION ALL SELECT 'oc_project',              COUNT(*) FROM oc_project
-- preserved tables — should still have data
UNION ALL SELECT '-- oc_role_catalogue',    COUNT(*) FROM oc_role_catalogue
UNION ALL SELECT '-- oc_billable_hours',    COUNT(*) FROM oc_billable_hours
UNION ALL SELECT '-- oc_country',           COUNT(*) FROM oc_country
UNION ALL SELECT '-- oc_customer',          COUNT(*) FROM oc_customer;

PROMPT
PROMPT >> Cleanup complete. All counts above should be 0 except preserved tables.
PROMPT ============================================================
