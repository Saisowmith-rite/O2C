--==============================================================
-- migrations/31_ratecard_sync_milestone_pnl.sql
-- O2C Platform — New endpoint: POST /oc/ratecards/:id/sync-milestone-pnl
--
-- The updateRateCard handler only recomputes PNL for Volume estimations.
-- For Capacity and Milestone RCs, after saving lines the RC header
-- estimated_revenue stays stale and linked estimation PNL is never updated.
--
-- This endpoint is called by saveRateCardChain.js after a successful
-- Capacity/Milestone RC save. It:
--   1. Recalculates oc_rate_card.estimated_revenue = SUM(fixed_amount)
--   2. Recalculates percent_of_total for each active milestone
--   3. Calls compute_pnl for all active estimations linked to this RC
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.ratecard',
    p_pattern     => ':id/sync-milestone-pnl'
  );
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => ':id/sync-milestone-pnl',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body  CLOB         := :body_text;
  l_user  VARCHAR2(100):= NVL(JSON_VALUE(l_body, '$.user'), 'system');
  l_total NUMBER;
BEGIN
  -- 1. Sync RC header estimated_revenue = SUM of active milestone amounts
  SELECT NVL(SUM(fixed_amount), 0)
    INTO l_total
    FROM oc_rc_milestone
   WHERE rate_card_id              = TO_NUMBER(:id)
     AND NVL(accrual_status, 'Pending') != 'Cancelled';

  UPDATE oc_rate_card
     SET estimated_revenue = l_total
   WHERE rate_card_id = TO_NUMBER(:id);

  -- 2. Recalculate percent_of_total for every active milestone
  IF l_total > 0 THEN
    UPDATE oc_rc_milestone
       SET percent_of_total = ROUND(fixed_amount / l_total * 100, 3)
     WHERE rate_card_id              = TO_NUMBER(:id)
       AND NVL(accrual_status, 'Pending') != 'Cancelled';
  END IF;

  -- 3. Recompute PNL for all active estimations linked to this RC
  FOR est IN (
    SELECT estimation_id
      FROM oc_estimation
     WHERE rate_card_id = TO_NUMBER(:id)
       AND status       IN ('Draft', 'PendingL1', 'PendingL2')
       AND is_latest    = 'Y'
  ) LOOP
    pkg_oc_estimation.compute_pnl(est.estimation_id, l_user);
  END LOOP;

  COMMIT;
  HTP.P('{"status":"synced","estimatedRevenue":' || l_total || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~'
  );
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT Migration 31 complete.
PROMPT POST /oc/ratecards/:id/sync-milestone-pnl endpoint created.
PROMPT ============================================================
