--==============================================================
-- 26_remove_client_name.sql
-- Removes redundant CLIENT_NAME column from OC_RATE_CARD.
-- CLIENT_NAME was a denormalized copy of OC_CUSTOMER.CUSTOMER_NAME
-- that caused display mismatches when the customer name was updated.
-- All references now resolve via the FK (CLIENT_ID -> OC_CUSTOMER).
--
-- Depends on: 02, 04, 12, 20
-- Safe to re-run: YES (handlers use DEFINE_HANDLER which replaces)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/4] Redeploy GET /oc/ratecards/:id  (drop rc.client_name)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => ':id',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_media,
    p_source       => q'[
SELECT 'application/json',
 JSON_OBJECT(
   'rateCardId'       VALUE rc.rate_card_id,
   'rateCardNumber'   VALUE rc.rate_card_number,
   'clientId'         VALUE rc.client_id,
   'clientName'       VALUE (SELECT customer_name FROM oc_customer WHERE customer_id = rc.client_id),
   'opportunityName'  VALUE rc.opportunity_name,
   'opportunityId'    VALUE rc.opportunity_id,
   'currencyCode'     VALUE rc.currency_code,
   'contractNumber'   VALUE rc.contract_number,
   'status'           VALUE rc.status,
   'versionNo'        VALUE rc.version_no,
   'effectiveStartDate' VALUE TO_CHAR(rc.effective_start_date, 'YYYY-MM-DD'),
   'effectiveEndDate'   VALUE TO_CHAR(rc.effective_end_date,   'YYYY-MM-DD'),
   'createdBy'        VALUE rc.created_by,
   'createdOn'        VALUE rc.created_on,
   'lines'            VALUE (
     SELECT JSON_ARRAYAGG(
       JSON_OBJECT(
         'lineId'             VALUE ln.line_id,
         'lineNo'             VALUE ln.line_no,
         'itemId'             VALUE ln.item_id,
         'itemName'           VALUE ln.item_name,
         'unitId'             VALUE ln.unit_id,
         'unitName'           VALUE ln.unit_name,
         'rateType'           VALUE ln.rate_type,
         'rate'               VALUE ln.rate,
         'fixedAmount'        VALUE ln.fixed_amount,
         'mbgApplicable'      VALUE ln.mbg_applicable,
         'mbgAmount'          VALUE ln.mbg_amount,
         'deadbandApplicable' VALUE ln.deadband_applicable,
         'deadbandType'       VALUE ln.deadband_type,
         'baselineVolume'     VALUE ln.baseline_volume,
         'upsidePct'          VALUE ln.upside_pct,
         'downsidePct'        VALUE ln.downside_pct,
         'arcUnitRate'        VALUE ln.arc_unit_rate,
         'rrcUnitRate'        VALUE ln.rrc_unit_rate,
         'revenueCalcFrom'    VALUE ln.revenue_calc_from,
         'quarterlyAdhoc'     VALUE ln.quarterly_adhoc,
         'effectiveStartDate' VALUE TO_CHAR(ln.effective_start_date, 'YYYY-MM-DD'),
         'effectiveEndDate'   VALUE TO_CHAR(ln.effective_end_date,   'YYYY-MM-DD'),
         'slabs' VALUE (
           SELECT JSON_ARRAYAGG(
             JSON_OBJECT(
               'slabNo'     VALUE s.slab_no,
               'volumeFrom' VALUE s.volume_from,
               'volumeTo'   VALUE s.volume_to,
               'slabRate'   VALUE s.slab_rate)
             ORDER BY s.slab_no RETURNING CLOB)
             FROM oc_rate_card_slab s
            WHERE s.line_id = ln.line_id),
         'tiers' VALUE (
           SELECT JSON_ARRAYAGG(
             JSON_OBJECT(
               'direction'         VALUE t.direction,
               'tierNo'            VALUE t.tier_no,
               'tierLabel'         VALUE t.tier_label,
               'unitRateChangePct' VALUE t.unit_rate_change_pct,
               'tierUnitRate'      VALUE t.tier_unit_rate,
               'tierAmount'        VALUE t.tier_amount,
               'volumeFrom'        VALUE t.volume_from,
               'volumeTo'          VALUE t.volume_to)
             ORDER BY t.direction, t.tier_no RETURNING CLOB)
             FROM oc_rate_card_tier t
            WHERE t.line_id = ln.line_id)
         RETURNING CLOB)
         ORDER BY ln.line_no RETURNING CLOB)
       FROM oc_rate_card_line ln
      WHERE ln.rate_card_id = rc.rate_card_id)
   RETURNING CLOB)
  FROM oc_rate_card rc
 WHERE rc.rate_card_id = :id
    ]');

  DBMS_OUTPUT.PUT_LINE('GET /oc/ratecards/:id handler updated.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT [2/4] Redeploy POST /oc/ratecards  (remove client_name from INSERT)
PROMPT ============================================================

-- NOTE: The full POST handler is in 12_deploy_ratecard_module.sql.
-- Only the INSERT statement changes here; all other logic is unchanged.
-- Re-deploying the full handler source to avoid partial patches.

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => 'ratecards',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_source       => '
DECLARE
  l_body   CLOB    := :body_text;
  l_user   VARCHAR2(255) := :current_user;
  l_status VARCHAR2(30)  := NVL(JSON_VALUE(l_body,''$.status''),''Draft'');
  l_rc_id  NUMBER;
  l_rc_num VARCHAR2(30);
  l_eff_start DATE;
  l_eff_end   DATE;
  l_eff_start_str VARCHAR2(20) := JSON_VALUE(l_body,''$.effectiveStartDate'');
  l_eff_end_str   VARCHAR2(20) := JSON_VALUE(l_body,''$.effectiveEndDate'');
BEGIN
  IF l_eff_start_str IS NOT NULL THEN
    l_eff_start := TO_DATE(SUBSTR(l_eff_start_str,1,10),''YYYY-MM-DD'');
  END IF;
  IF l_eff_end_str IS NOT NULL THEN
    l_eff_end := TO_DATE(SUBSTR(l_eff_end_str,1,10),''YYYY-MM-DD'');
  END IF;

  INSERT INTO oc_rate_card (
    client_id, opportunity_name, opportunity_id,
    currency_code, contract_number, status, version_no, created_by,
    effective_start_date, effective_end_date)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_body,''$.clientId'')),
    JSON_VALUE(l_body,''$.opportunityName''),
    JSON_VALUE(l_body,''$.opportunityId''),
    JSON_VALUE(l_body,''$.currencyCode''),
    JSON_VALUE(l_body,''$.contractNumber''),
    l_status, 1, l_user,
    l_eff_start, l_eff_end)
  RETURNING rate_card_id, rate_card_number INTO l_rc_id, l_rc_num;

  COMMIT;
  HTP.P(''{"rateCardId":'' || l_rc_id || '','' ||
          ''"rateCardNumber":"'' || l_rc_num || ''"}'');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  OWA_UTIL.STATUS_LINE(500,''Internal Server Error'');
  HTP.P(''{"error":"'' || REPLACE(SQLERRM,''"'',''\\"'') || ''"}'');
END;'
  );

  DBMS_OUTPUT.PUT_LINE('POST /oc/ratecards handler updated.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT [3/4] Redeploy PUT /oc/ratecards/:id  (remove client_name from UPDATE)
PROMPT ============================================================

-- Patch only the UPDATE SET statement in the existing handler.
-- client_name removed; client_id still updated so the FK stays correct.
-- The version history snapshot also reads client_name — replaced with subquery.

DECLARE
  l_handler_src CLOB;
BEGIN
  -- Fetch current handler source, strip client_name assignment from UPDATE SET
  SELECT source INTO l_handler_src
    FROM user_ords_handlers h
    JOIN user_ords_templates t ON t.id = h.template_id
    JOIN user_ords_modules   m ON m.id = t.module_id
   WHERE m.name = 'oc.ratecard'
     AND t.uri_template = ':id'
     AND h.method = 'PUT';

  -- Replace the client_name line in the snapshot JSON
  l_handler_src := REPLACE(l_handler_src,
    '''clientName''         VALUE rc.client_name,',
    '''clientName''         VALUE (SELECT customer_name FROM oc_customer WHERE customer_id = rc.client_id),');

  -- Remove client_name from UPDATE SET
  l_handler_src := REPLACE(l_handler_src,
    'client_name          = JSON_VALUE(l_body,''$.clientName''),',
    '');

  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard',
    p_pattern     => ':id',
    p_method      => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source      => l_handler_src);

  DBMS_OUTPUT.PUT_LINE('PUT /oc/ratecards/:id handler updated.');
  COMMIT;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('ERROR patching PUT handler: ' || SQLERRM);
  DBMS_OUTPUT.PUT_LINE('Run 20_oc_ratecard_update.sql manually with client_name lines removed.');
END;
/


PROMPT ============================================================
PROMPT [4/4] Drop CLIENT_NAME column from OC_RATE_CARD
PROMPT ============================================================

-- Audit: show any rows where stored name differs from master (for records only)
PROMPT Rows where stored client_name differed from oc_customer.customer_name:
SELECT rc.rate_card_id, rc.rate_card_number,
       rc.client_name            AS stored_name,
       c.customer_name           AS master_name
  FROM oc_rate_card rc
  JOIN oc_customer  c ON c.customer_id = rc.client_id
 WHERE rc.client_name != c.customer_name;

-- Drop the column
ALTER TABLE oc_rate_card DROP COLUMN client_name;

PROMPT >> Column CLIENT_NAME dropped from OC_RATE_CARD.
PROMPT >> All queries now resolve client name via FK to OC_CUSTOMER.
PROMPT >> 26_remove_client_name.sql complete.
