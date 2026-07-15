--==============================================================
-- features/labor_rates_all_models/05_ords_adjust_revenue_save.sql
-- O2C Platform — Estimation ORDS: Adjust Revenue save with bill rate update
--
-- Replaces the existing oc.estimation :id/adjust-revenue/save handler.
--
-- Changes vs existing handler:
--   1. After saving the discount, stamps BASE_BILL_RATE_PER_HR on any
--      Billable RLS line that does not yet have a base recorded
--      (protects first-time discount application).
--   2. Applies the discount to BILL_RATE_PER_HR for all Billable lines
--      using BASE_BILL_RATE_PER_HR as the source, so compute_pnl
--      reads the correct effective rate.
--   3. Setting discountPct to 0 or null restores BILL_RATE_PER_HR
--      to BASE_BILL_RATE_PER_HR (full rate).
--
-- Depends on: 01_add_base_bill_rate.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- ORDS.DEFINE_HANDLER upserts (replaces if already exists) — no explicit delete needed.

-- ================================================================
-- ADJUST REVENUE SAVE  POST /oc/estimations/:id/adjust-revenue/save
-- Body: {"user":"...", "adjustedRevenue":45000, "discountPct":10.0,
--        "applyUniformly":"Y"}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/adjust-revenue/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/adjust-revenue/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body       CLOB          := :body_text;
  l_user       VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_disc_pct   NUMBER        := NVL(TO_NUMBER(JSON_VALUE(l_body,'$.discountPct')), 0);
  l_adj_rev    NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.adjustedRevenue'));
  l_apply_uni  VARCHAR2(1)   := JSON_VALUE(l_body,'$.applyUniformly');
BEGIN
  pkg_oc_estimation.assert_editable(:id);
  -- [1] Save / update the discount header record
  MERGE INTO oc_est_adjust_revenue dest
  USING (SELECT :id AS estimation_id FROM DUAL) src
  ON (dest.estimation_id = src.estimation_id)
  WHEN MATCHED THEN UPDATE SET
    adjusted_revenue = l_adj_rev,
    discount_pct     = l_disc_pct,
    apply_uniformly  = l_apply_uni,
    updated_by       = l_user,
    updated_on       = SYSTIMESTAMP
  WHEN NOT MATCHED THEN INSERT (
    estimation_id, adjusted_revenue, discount_pct, apply_uniformly, updated_by, updated_on
  ) VALUES (
    :id, l_adj_rev, l_disc_pct, l_apply_uni, l_user, SYSTIMESTAMP
  );

  -- [2] Stamp BASE_BILL_RATE_PER_HR for Billable lines not yet anchored.
  --     This captures the pre-discount rate on first application.
  UPDATE oc_est_rls_line
     SET base_bill_rate_per_hr = bill_rate_per_hr,
         updated_by            = l_user,
         updated_on            = SYSTIMESTAMP
   WHERE estimation_id         = :id
     AND billing_status        = 'Billable'
     AND base_bill_rate_per_hr IS NULL
     AND bill_rate_per_hr      IS NOT NULL;

  -- [3] Apply discount to BILL_RATE_PER_HR for all Billable lines.
  --     Always computed from BASE to avoid compounding on re-saves.
  --     disc_pct = 0 restores the full base rate.
  UPDATE oc_est_rls_line
     SET bill_rate_per_hr = ROUND(base_bill_rate_per_hr * (1 - l_disc_pct / 100), 4),
         updated_by       = l_user,
         updated_on       = SYSTIMESTAMP
   WHERE estimation_id        = :id
     AND billing_status       = 'Billable'
     AND base_bill_rate_per_hr IS NOT NULL;

  COMMIT;
  HTP.P('{"status":"saved","discountPct":' || l_disc_pct ||
        ',"billableRatesUpdated":' || SQL%ROWCOUNT || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

PROMPT >> 05_ords_adjust_revenue_save.sql complete.
