--==============================================================
-- migrations/11_fix_pnl_formulas.sql
-- O2C Platform — Fix P&L formula bases per Estimation_Formulas_15june26.xlsx
--
-- Changes in pkg_oc_estimation.compute_pnl:
--   1. Travel, Contingency, Innovation: base changed from Net Revenue
--      to Resource Cost (per Excel spec)
--   2. Total Direct Cost now includes Total Other Cost
--      (Travel + Contingency + Commission + Innovation)
--   3. Gross Margin = Direct GM - Mgmt Overhead (not Direct GM minus
--      all other costs, which was double-subtracting)
--   4. Total Cost = Total Direct Cost + Mgmt OH + SGA
--   5. Head Count: prorated by active days / total days in month
--      for lines whose eff_start or eff_end falls mid-month
--
-- Run as schema owner in SQL Developer.
-- Step 1: recompile package body (paste 08_pkg_estimation.sql or run it)
-- Step 2: run this script to recompute P&L for all Draft estimations
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Recomputing P&L for all active (Draft/PendingL1/PendingL2)
PROMPT estimations after formula fix
PROMPT ============================================================

DECLARE
  v_cnt NUMBER := 0;
BEGIN
  FOR est IN (
    SELECT estimation_id, estimation_number
      FROM oc_estimation
     WHERE status IN ('Draft', 'PendingL1', 'PendingL2')
       AND is_latest = 'Y'
     ORDER BY estimation_id
  ) LOOP
    BEGIN
      pkg_oc_estimation.compute_pnl(est.estimation_id, 'migration_11');
      v_cnt := v_cnt + 1;
      DBMS_OUTPUT.PUT_LINE('  Recomputed: ' || est.estimation_number
                           || ' (id=' || est.estimation_id || ')');
    EXCEPTION WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('  ERROR on ' || est.estimation_number
                           || ': ' || SQLERRM);
    END;
  END LOOP;
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Done. ' || v_cnt || ' estimation(s) recomputed.');
END;
/

PROMPT ============================================================
PROMPT Migration 11 complete.
PROMPT ============================================================
