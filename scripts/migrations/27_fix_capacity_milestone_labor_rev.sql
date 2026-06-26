--==============================================================
-- migrations/27_fix_capacity_milestone_labor_rev.sql
-- O2C Platform — Fix double-counted revenue on Capacity/Milestone
--
-- Bug: compute_pnl was computing labor_revenue from RLS bill_rate_per_hr
--      for ALL non-T&M models, including Capacity and Milestone.
--      These models bill via fixed RC milestones (fixed_revenue), so
--      labor_revenue must be 0 to avoid double-counting.
--
-- Fix in 08_pkg_estimation.sql:
--      Changed the outer IF condition from:
--        IF rls.billing_status = 'Billable' THEN
--      to:
--        IF rls.billing_status = 'Billable'
--           AND v_est.model NOT IN ('Capacity', 'Milestone') THEN
--
-- Steps:
--   1. Recompile pkg_oc_estimation body (run 08_pkg_estimation.sql).
--   2. Run this script to recompute PNL for all active Capacity and
--      Milestone estimations.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Recomputing P&L for Capacity and Milestone estimations
PROMPT after labor_revenue double-count fix
PROMPT ============================================================

DECLARE
  v_cnt NUMBER := 0;
BEGIN
  FOR est IN (
    SELECT estimation_id, estimation_number
      FROM oc_estimation
     WHERE model          IN ('Capacity', 'Milestone')
       AND status        IN ('Draft', 'PendingL1', 'PendingL2')
       AND is_latest      = 'Y'
     ORDER BY estimation_id
  ) LOOP
    BEGIN
      pkg_oc_estimation.compute_pnl(est.estimation_id, 'migration_27');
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
PROMPT Migration 27 complete.
PROMPT Capacity and Milestone estimations: labor_revenue is now 0,
PROMPT gross_revenue = fixed_revenue from RC milestones only.
PROMPT ============================================================
