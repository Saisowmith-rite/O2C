-- ================================================================
-- APPLY UNIFORM DISCOUNT  POST /oc/estimations/:id/apply-discount
-- ================================================================
-- Body: { "discountPct": 10.0, "adjustedRevenue": 54000, "user": "..." }
--
-- Single-pass discount application (Ravi direction: rates updated in
-- Revenue Model Definition and flow through to RLS and PNL):
--
--   1. RC Labour Lines  -- reduces uom_bill_rate + bill_rate_per_hour
--   2. RLS Bill Rates   -- reduces bill_rate_per_hr (all active lines)
--   3. RC Milestones    -- reduces fixed_amount (Capacity/Milestone only)
--   4. RC Header        -- updates estimated_revenue = new milestone total
--   5. Adjust Revenue   -- records target; discount_pct=0 so compute_pnl
--                          does not apply a second deduction
--   6. PNL Recompute    -- calls pkg_estimation.compute_pnl
--
-- Safe to re-run: DEFINE_HANDLER replaces existing handler.
-- ================================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/apply-discount');

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/apply-discount',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body         CLOB          := :body_text;
  l_user         VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_disc_pct     NUMBER        := NVL(TO_NUMBER(JSON_VALUE(l_body,'$.discountPct')),0);
  l_adj_rev      NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.adjustedRevenue'));
  l_factor       NUMBER;
  l_rc_id        NUMBER;
  l_model        VARCHAR2(50);
  l_mil_total    NUMBER := 0;
  l_rls_rows     NUMBER := 0;
  l_lab_rows     NUMBER := 0;
  l_mil_rows     NUMBER := 0;
BEGIN
  IF l_disc_pct < 0 OR l_disc_pct >= 100 THEN
    :status_code := 400;
    HTP.P('{"error":"discountPct must be between 0 and 99.999"}');
    RETURN;
  END IF;

  l_factor := 1 - (l_disc_pct / 100);

  -- Get estimation model and linked RC
  SELECT rate_card_id, model
    INTO l_rc_id, l_model
    FROM oc_estimation
   WHERE estimation_id = :id;

  -- [1] RC Labour Lines: reduce uom_bill_rate and derived hourly rate
  IF l_rc_id IS NOT NULL THEN
    UPDATE oc_rc_labor_line
    SET    uom_bill_rate      = ROUND(uom_bill_rate * l_factor, 4),
           bill_rate_per_hour = CASE
                                  WHEN NVL(bill_rate_per_hour, 0) > 0
                                  THEN ROUND(bill_rate_per_hour * l_factor, 4)
                                  ELSE bill_rate_per_hour
                                END,
           updated_by         = l_user,
           updated_on         = SYSTIMESTAMP
    WHERE  rate_card_id       = l_rc_id
      AND  uom_bill_rate      > 0;
    l_lab_rows := SQL%ROWCOUNT;
  END IF;

  -- [2] RLS Bill Rates: reduce bill_rate_per_hr for all active lines
  UPDATE oc_est_rls_line
  SET    bill_rate_per_hr = CASE
                              WHEN NVL(bill_rate_per_hr, 0) > 0
                              THEN ROUND(bill_rate_per_hr * l_factor, 4)
                              ELSE bill_rate_per_hr
                            END,
         updated_by       = l_user,
         updated_on       = SYSTIMESTAMP
  WHERE  estimation_id    = :id
    AND  is_active        = 'Y'
    AND  NVL(bill_rate_per_hr, 0) > 0;
  l_rls_rows := SQL%ROWCOUNT;

  -- [3] RC Milestones: reduce fixed_amount (Capacity and Milestone models)
  --     percent_of_total stays unchanged — all milestones reduced by same factor
  IF l_rc_id IS NOT NULL AND l_model IN ('Capacity','Milestone') THEN
    UPDATE oc_rc_milestone
    SET    fixed_amount   = ROUND(fixed_amount * l_factor, 2),
           updated_by     = l_user,
           updated_on     = SYSTIMESTAMP
    WHERE  rate_card_id   = l_rc_id
      AND  accrual_status NOT IN ('Cancelled')
      AND  fixed_amount   > 0;
    l_mil_rows := SQL%ROWCOUNT;

    -- [4] RC Header: estimated_revenue = new milestone total
    SELECT NVL(SUM(fixed_amount), 0)
      INTO l_mil_total
      FROM oc_rc_milestone
     WHERE rate_card_id   = l_rc_id
       AND accrual_status NOT IN ('Cancelled');

    UPDATE oc_rate_card
    SET    estimated_revenue = l_mil_total,
           updated_by        = l_user,
           updated_on        = SYSTIMESTAMP
    WHERE  rate_card_id      = l_rc_id;
  END IF;

  -- [5] Record adjusted revenue target.
  --     discount_pct = 0: the discount is now baked into the rates,
  --     so compute_pnl must not apply a second deduction.
  MERGE INTO oc_est_adjust_revenue dest
  USING (SELECT :id AS estimation_id FROM DUAL) src
  ON (dest.estimation_id = src.estimation_id)
  WHEN MATCHED THEN UPDATE SET
    adjusted_revenue = l_adj_rev,
    discount_pct     = 0,
    apply_uniformly  = 'Y',
    updated_by       = l_user,
    updated_on       = SYSTIMESTAMP
  WHEN NOT MATCHED THEN INSERT (
    estimation_id, adjusted_revenue, discount_pct, apply_uniformly, updated_by, updated_on
  ) VALUES (
    :id, l_adj_rev, 0, 'Y', l_user, SYSTIMESTAMP
  );

  -- [6] Recompute PNL from updated rates
  pkg_estimation.compute_pnl(p_estimation_id => :id, p_computed_by => l_user);

  COMMIT;
  HTP.P('{"status":"applied"' ||
        ',"rlsRows":'        || l_rls_rows  ||
        ',"labourLineRows":' || l_lab_rows  ||
        ',"milestoneRows":'  || l_mil_rows  ||
        ',"newRevenue":'     || CASE WHEN l_mil_total > 0 THEN l_mil_total ELSE l_adj_rev END ||
        '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/
