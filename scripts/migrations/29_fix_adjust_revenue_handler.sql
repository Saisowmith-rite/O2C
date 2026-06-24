--==============================================================
-- migrations/29_fix_adjust_revenue_handler.sql
-- O2C Platform — Fix Adjust Revenue save handler
--
-- Bugs fixed:
--   1. ORDS handler was reading camelCase JSON keys (adjustedRevenue,
--      discountPct, applyUniformly) but frontend sent snake_case
--      (adjusted_revenue, apply_uniformly) with no discountPct at all.
--      Result: all three columns stored as NULL.
--   2. compute_pnl was never called after save, so the discount was
--      stored but never reflected in P&L rows / gross revenue KPIs.
--   3. apply_uniformly='Y' was stored but no line-level update was done.
--      Now, when Y:
--        T&M          → scale bill_rate_per_hr on billable RLS lines
--        Capacity/FCP → scale fixed_amount on RC milestones
--
-- Steps:
--   Run this script on SIT to redefine the ORDS handler.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/adjust-revenue/save'
  );

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/adjust-revenue/save',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body      CLOB          := :body_text;
  l_est_id    NUMBER        := TO_NUMBER(:id);
  l_adj_rev   NUMBER        := TO_NUMBER(JSON_VALUE(l_body, '$.adjustedRevenue'));
  l_disc_pct  NUMBER        := TO_NUMBER(JSON_VALUE(l_body, '$.discountPct'));
  l_apply_uni VARCHAR2(1)   := NVL(JSON_VALUE(l_body, '$.applyUniformly'), 'N');
  l_user      VARCHAR2(100) := NVL(JSON_VALUE(l_body, '$.user'), 'system');
  l_model     VARCHAR2(50);
  l_rc_id     NUMBER;
BEGIN
  -- 1. Store adjustment (upsert)
  MERGE INTO oc_est_adjust_revenue dest
  USING (SELECT l_est_id AS estimation_id FROM DUAL) src
  ON (dest.estimation_id = src.estimation_id)
  WHEN MATCHED THEN UPDATE SET
    adjusted_revenue = l_adj_rev,
    discount_pct     = l_disc_pct,
    apply_uniformly  = l_apply_uni,
    updated_by       = l_user,
    updated_on       = SYSTIMESTAMP
  WHEN NOT MATCHED THEN INSERT
    (estimation_id, adjusted_revenue, discount_pct, apply_uniformly, updated_by, updated_on)
  VALUES
    (l_est_id, l_adj_rev, l_disc_pct, l_apply_uni, l_user, SYSTIMESTAMP);

  -- 2. When applying uniformly, update line-level rates before recomputing
  IF l_apply_uni = 'Y' AND l_disc_pct > 0 THEN
    BEGIN
      SELECT model, rate_card_id
        INTO l_model, l_rc_id
        FROM oc_estimation
       WHERE estimation_id = l_est_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN NULL;
    END;

    IF l_model IN ('Capacity', 'Milestone') THEN
      -- Scale RC milestone fixed amounts proportionally
      UPDATE oc_rc_milestone
         SET fixed_amount = ROUND(fixed_amount * (1 - l_disc_pct / 100), 2)
       WHERE rate_card_id = l_rc_id;
    ELSE
      -- T&M: scale bill rate on each billable RLS line
      UPDATE oc_est_rls_line
         SET bill_rate_per_hr = ROUND(bill_rate_per_hr * (1 - l_disc_pct / 100), 2)
       WHERE estimation_id  = l_est_id
         AND billing_status = 'Billable'
         AND bill_rate_per_hr IS NOT NULL;
    END IF;
  END IF;

  -- 3. Recompute P&L so discount/rate changes flow through
  pkg_oc_estimation.compute_pnl(l_est_id, l_user);

  COMMIT;
  HTP.P('{"status":"saved"}');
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
PROMPT Migration 29 complete.
PROMPT Adjust Revenue save handler updated:
PROMPT   - Reads camelCase JSON keys (adjustedRevenue, discountPct, applyUniformly)
PROMPT   - Calls compute_pnl after every save
PROMPT   - apply_uniformly=Y: updates bill rates (T&M) or milestones (Capacity/FCP)
PROMPT ============================================================
