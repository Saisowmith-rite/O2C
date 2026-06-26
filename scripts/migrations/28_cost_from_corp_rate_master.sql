--==============================================================
-- migrations/28_cost_from_corp_rate_master.sql
-- O2C Platform — Resource cost from Corp Rate Master
--
-- Bug: compute_pnl was using corp_rate_per_hr stored on the RLS
--      line (captured at resource-add time) for Employee cost.
--      This meant stale rates from the master were never reflected.
--
-- Fix in 08_pkg_estimation.sql (compute_pnl — Resource Cost block):
--   Employee cost now fetched live from OC_CORP_RATE_MASTER using
--   cost_per_month filtered by (role_id, country_id, currency_code,
--   status='Active', SYSDATE within effective dates).
--   Currency filter prevents INR and USD entries for the same role
--   from mixing.
--   Fallback: stored corp_rate_per_hr × std hours when no master
--   entry exists.
--   Contractor cost: unchanged (negotiated rate on RLS, COLA-compounded).
--
-- Steps:
--   1. Recompile pkg_oc_estimation body (run 08_pkg_estimation.sql).
--   2. Run this script to recompute PNL for all active estimations.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Recomputing P&L for all active estimations
PROMPT after Employee cost_per_month lookup fix
PROMPT ============================================================

DECLARE
  v_cnt NUMBER := 0;
BEGIN
  FOR est IN (
    SELECT estimation_id, estimation_number
      FROM oc_estimation
     WHERE status   IN ('Draft', 'PendingL1', 'PendingL2')
       AND is_latest = 'Y'
     ORDER BY estimation_id
  ) LOOP
    BEGIN
      pkg_oc_estimation.compute_pnl(est.estimation_id, 'migration_28');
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
PROMPT Migration 28 complete.
PROMPT Employee resource cost now reads cost_per_month from
PROMPT OC_CORP_RATE_MASTER (role + country + currency filtered).
PROMPT ============================================================
