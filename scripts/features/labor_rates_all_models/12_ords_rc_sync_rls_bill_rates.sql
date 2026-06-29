--==============================================================
-- features/labor_rates_all_models/12_ords_rc_sync_rls_bill_rates.sql
-- O2C Platform — Rate Card ORDS: Push RC bill rates to linked RLS lines
--
-- POST /oc/ratecards/:id/sync-rls-bill-rates
--
-- Called by saveRateCardChain (after labour-lines/sync) and by
-- loadEstimationDetailChain (before auto-save/compute_pnl) so that
-- compute_pnl always uses the current RC bill_rate_per_hour.
--
-- Match key: oc_rc_labor_line.role_name = oc_corp_role_master.role_name
--            where oc_corp_role_master.role_id = oc_est_rls_line.client_role_id
--            AND country (stored text vs oc_country.country_name)
-- This is the same resolution chain used by GET :id/rc-bill-rate.
--
-- Updates:
--   bill_rate_per_hr      — live effective rate (read by compute_pnl)
--   base_bill_rate_per_hr — anchor for future Apply Discount operations
--
-- Only Billable RLS lines with a matching RC labour line are touched.
-- Lines with no RC match are left unchanged.
-- Lines where bill_rate_per_hour = 0 or NULL are skipped.
--
-- Safe to re-run: DEFINE_HANDLER replaces existing handler.
-- Depends on: 03_ords_rc_labor_lines_all_models.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.ratecard',
    p_pattern     => ':id/sync-rls-bill-rates');

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => ':id/sync-rls-bill-rates',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body  CLOB          := :body_text;
  l_user  VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'), 'system');
  l_rc_id NUMBER        := :id;
  l_rows  NUMBER        := 0;
BEGIN
  -- Verify rate card exists
  BEGIN
    SELECT 1 INTO l_rows FROM oc_rate_card WHERE rate_card_id = l_rc_id;
    l_rows := 0;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    :status_code := 404;
    HTP.P('{"error":"Rate card not found"}');
    RETURN;
  END;

  -- Push current bill_rate_per_hour from every RC labour line to matching
  -- RLS lines across all estimations that reference this rate card.
  -- Match: oc_rc_labor_line.role_name = oc_corp_role_master.role_name
  --        where oc_corp_role_master.role_id = oc_est_rls_line.client_role_id
  --        AND country text (stored in oc_rc_labor_line) matches oc_country.country_name.
  UPDATE oc_est_rls_line rls
     SET bill_rate_per_hr      = (
           SELECT lbl.bill_rate_per_hour
             FROM oc_rc_labor_line   lbl
             JOIN oc_corp_role_master crm ON UPPER(crm.role_name) = UPPER(lbl.role_name)
             JOIN oc_country          c   ON UPPER(c.country_name) = UPPER(lbl.country)
            WHERE lbl.rate_card_id      = l_rc_id
              AND crm.role_id           = rls.client_role_id
              AND c.country_id          = rls.country_id
              AND lbl.bill_rate_per_hour > 0
              AND ROWNUM = 1
         ),
         base_bill_rate_per_hr = (
           SELECT lbl.bill_rate_per_hour
             FROM oc_rc_labor_line   lbl
             JOIN oc_corp_role_master crm ON UPPER(crm.role_name) = UPPER(lbl.role_name)
             JOIN oc_country          c   ON UPPER(c.country_name) = UPPER(lbl.country)
            WHERE lbl.rate_card_id      = l_rc_id
              AND crm.role_id           = rls.client_role_id
              AND c.country_id          = rls.country_id
              AND lbl.bill_rate_per_hour > 0
              AND ROWNUM = 1
         ),
         updated_by = l_user,
         updated_on = SYSTIMESTAMP
   WHERE rls.estimation_id IN (
           SELECT estimation_id
             FROM oc_estimation
            WHERE rate_card_id = l_rc_id
         )
     AND rls.billing_status = 'Billable'
     AND EXISTS (
           SELECT 1
             FROM oc_rc_labor_line   lbl
             JOIN oc_corp_role_master crm ON UPPER(crm.role_name) = UPPER(lbl.role_name)
             JOIN oc_country          c   ON UPPER(c.country_name) = UPPER(lbl.country)
            WHERE lbl.rate_card_id      = l_rc_id
              AND crm.role_id           = rls.client_role_id
              AND c.country_id          = rls.country_id
              AND lbl.bill_rate_per_hour > 0
         );

  l_rows := SQL%ROWCOUNT;
  COMMIT;
  HTP.P('{"synced":' || l_rows || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

PROMPT >> 12_ords_rc_sync_rls_bill_rates.sql complete.
