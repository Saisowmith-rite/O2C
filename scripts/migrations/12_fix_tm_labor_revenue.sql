--==============================================================
-- migrations/12_fix_tm_labor_revenue.sql
-- O2C Platform — Fix T&M Labor Revenue formula
--
-- Change: compute_pnl for Labor / T&M model now uses
--   uom_bill_rate (monthly flat amount) from oc_rc_labor_line
--   instead of bill_rate_per_hour × 8 × 21.
--
-- Formula (before): HC × bill_rate_per_hr × 8hrs × 21days × Util%
-- Formula (after):  HC × uom_bill_rate/month × Util%
--
-- The rate card value is looked up live via rc_labor_line_id
-- stored on each RLS row — no re-seeding required.
--
-- Step 1: recompile package body (paste 08_pkg_estimation.sql)
-- Step 2: run this script to recompute P&L for all active estimations
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Recomputing P&L for all active (Draft/PendingL1/PendingL2)
PROMPT T&M estimations after labor revenue formula fix
PROMPT ============================================================

DECLARE
  v_cnt NUMBER := 0;
BEGIN
  FOR est IN (
    SELECT estimation_id, estimation_number
      FROM oc_estimation
     WHERE status   IN ('Draft', 'PendingL1', 'PendingL2')
       AND is_latest = 'Y'
       AND model     = 'Labor / T&M'
     ORDER BY estimation_id
  ) LOOP
    BEGIN
      pkg_oc_estimation.compute_pnl(est.estimation_id, 'migration_12');
      v_cnt := v_cnt + 1;
      DBMS_OUTPUT.PUT_LINE('  Recomputed: ' || est.estimation_number
                           || ' (id=' || est.estimation_id || ')');
    EXCEPTION WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('  ERROR on ' || est.estimation_number
                           || ': ' || SQLERRM);
    END;
  END LOOP;
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Done. ' || v_cnt || ' T&M estimation(s) recomputed.');
END;
/

PROMPT ============================================================
PROMPT Migration 12 complete.
PROMPT ============================================================
