--==============================================================
-- features/labor_rates_all_models/12_ords_rc_sync_rls_bill_rates.sql
-- O2C Platform — Rate Card ORDS: Push RC bill rates to linked RLS lines
--
-- POST /oc/ratecards/:id/sync-rls-bill-rates
--
-- Called by saveRateCardChain immediately after labour-lines/sync so
-- that any change to a labour line bill rate is reflected in real-time
-- on Resource Loading (oc_est_rls_line) for every estimation that uses
-- this rate card.
--
-- Match key: role_catalogue_id = client_role_id AND country (via oc_country)
--
-- Updates:
--   bill_rate_per_hr      — the live effective rate shown in Resource Loading
--   base_bill_rate_per_hr — reset to the new RC rate so a future Apply Discount
--                           recalculates from the correct base
--
-- Only Billable RLS lines with a matching RC labour line are touched.
-- Lines with no match (role/country not in RC) are left unchanged.
-- Lines where the RC labour line has no bill_rate_per_hour are skipped.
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
  -- Match: role_catalogue_id = client_role_id AND country (via oc_country join).
  UPDATE oc_est_rls_line rls
     SET bill_rate_per_hr      = (
           SELECT lbl.bill_rate_per_hour
             FROM oc_rc_labor_line lbl
             JOIN oc_country       c   ON UPPER(c.country_name) = UPPER(lbl.country)
            WHERE lbl.rate_card_id      = l_rc_id
              AND lbl.role_catalogue_id = rls.client_role_id
              AND c.country_id          = rls.country_id
              AND lbl.bill_rate_per_hour > 0
              AND ROWNUM = 1
         ),
         base_bill_rate_per_hr = (
           SELECT lbl.bill_rate_per_hour
             FROM oc_rc_labor_line lbl
             JOIN oc_country       c   ON UPPER(c.country_name) = UPPER(lbl.country)
            WHERE lbl.rate_card_id      = l_rc_id
              AND lbl.role_catalogue_id = rls.client_role_id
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
             FROM oc_rc_labor_line lbl
             JOIN oc_country       c ON UPPER(c.country_name) = UPPER(lbl.country)
            WHERE lbl.rate_card_id      = l_rc_id
              AND lbl.role_catalogue_id = rls.client_role_id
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
