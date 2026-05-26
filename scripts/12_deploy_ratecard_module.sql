--==============================================================
-- 12_deploy_ratecard_module.sql
-- Standalone deployment of oc.ratecard ORDS module.
-- Run this in SQL Developer as the ORDS-enabled schema.
--
-- STEP 1: Check prerequisites exist
-- STEP 2: Drop old module (if any) and recreate
-- STEP 3: Verify
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT STEP 1: Check prerequisite objects exist
PROMPT ============================================================

DECLARE
  l_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_cnt FROM user_tables WHERE table_name = 'OC_RATE_CARD';
  IF l_cnt = 0 THEN
    DBMS_OUTPUT.PUT_LINE('ERROR: OC_RATE_CARD table does not exist. Run 02_oc_ratecard_tables.sql first.');
    RAISE_APPLICATION_ERROR(-20001, 'Missing OC_RATE_CARD table');
  ELSE
    DBMS_OUTPUT.PUT_LINE('OK: OC_RATE_CARD table exists.');
  END IF;

  SELECT COUNT(*) INTO l_cnt FROM user_views WHERE view_name = 'V_OC_RATE_CARD_SUMMARY';
  IF l_cnt = 0 THEN
    DBMS_OUTPUT.PUT_LINE('ERROR: V_OC_RATE_CARD_SUMMARY view does not exist. Run 04_oc_views.sql first.');
    RAISE_APPLICATION_ERROR(-20002, 'Missing V_OC_RATE_CARD_SUMMARY view');
  ELSE
    DBMS_OUTPUT.PUT_LINE('OK: V_OC_RATE_CARD_SUMMARY view exists.');
  END IF;
END;
/


PROMPT ============================================================
PROMPT STEP 2: Drop old module and recreate
PROMPT ============================================================

-- Drop existing module first to start clean
BEGIN
  ORDS.DELETE_MODULE(p_module_name => 'oc.ratecard');
  DBMS_OUTPUT.PUT_LINE('Dropped existing oc.ratecard module.');
  COMMIT;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('No existing module to drop (OK).');
END;
/

-- Now define the module fresh
BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.ratecard',
    p_base_path      => '/oc/ratecards/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Volume Billing Rate Card (T1).');

  DBMS_OUTPUT.PUT_LINE('Module oc.ratecard created.');
  COMMIT;
END;
/

-- REVENUE MODELS lookup endpoint
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>'models');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => 'models',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT model_code, display_name, sort_order
        FROM oc_revenue_model
       WHERE is_active = 'Yes'
       ORDER BY sort_order
    ]');

  DBMS_OUTPUT.PUT_LINE('GET /oc/ratecards/models handler created.');
  COMMIT;
END;
/

-- LIST endpoint
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>'list');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => 'list',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT rate_card_id, rate_card_number, client_name,
             opportunity_name, currency_code, contract_number,
             status, revenue_model, created_by, created_on,
             effective_start_date, effective_end_date,
             line_count
        FROM v_oc_rate_card_summary
       WHERE (:status IS NULL OR status = :status)
         AND (:client_name IS NULL OR UPPER(client_name) LIKE '%' || UPPER(:client_name) || '%')
       ORDER BY created_on DESC
    ]');

  DBMS_OUTPUT.PUT_LINE('GET /oc/ratecards/list handler created.');
  COMMIT;
END;
/

-- GET by ID endpoint
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>':id');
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
   'revenueModel'     VALUE rc.revenue_model,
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
         'itemName'           VALUE (SELECT item_name FROM oc_catalogue_item WHERE item_id = ln.item_id),
         'unitId'             VALUE ln.unit_id,
         'unitName'           VALUE (SELECT unit_name FROM oc_catalogue_unit WHERE unit_id = ln.unit_id),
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
               'slabNo' VALUE s.slab_no,
               'volumeFrom' VALUE s.volume_from,
               'volumeTo'   VALUE s.volume_to,
               'slabRate'   VALUE s.slab_rate)
             ORDER BY s.slab_no RETURNING CLOB)
             FROM oc_rate_card_slab s
            WHERE s.line_id = ln.line_id),
         'tiers' VALUE (
           SELECT JSON_ARRAYAGG(
             JSON_OBJECT(
               'direction'          VALUE t.direction,
               'tierNo'             VALUE t.tier_no,
               'tierLabel'          VALUE t.tier_label,
               'unitRateChangePct'  VALUE t.unit_rate_change_pct,
               'tierUnitRate'       VALUE t.tier_unit_rate,
               'tierAmount'         VALUE t.tier_amount,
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

  DBMS_OUTPUT.PUT_LINE('GET /oc/ratecards/:id handler created.');
  COMMIT;
END;
/

-- CREATE endpoint (POST /oc/ratecards/create)
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>'create');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => 'create',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => q'~
DECLARE
  l_body    CLOB := :body_text;
  l_user    VARCHAR2(100):= JSON_VALUE(l_body,'$.createdBy');
  l_rc_id   NUMBER;
  l_rc_num  VARCHAR2(40);
  l_line_id NUMBER;
  l_status  VARCHAR2(20) := 'Draft';
  l_eff_start DATE := NULL;
  l_eff_end   DATE := NULL;
  l_eff_start_str VARCHAR2(50) := JSON_VALUE(l_body,'$.effectiveStartDate');
  l_eff_end_str   VARCHAR2(50) := JSON_VALUE(l_body,'$.effectiveEndDate');
BEGIN
  IF l_eff_start_str IS NOT NULL THEN
    l_eff_start := TO_DATE(SUBSTR(l_eff_start_str, 1, 10), 'YYYY-MM-DD');
  END IF;
  IF l_eff_end_str IS NOT NULL THEN
    l_eff_end := TO_DATE(SUBSTR(l_eff_end_str, 1, 10), 'YYYY-MM-DD');
  END IF;

  INSERT INTO oc_rate_card (
    client_id, opportunity_name, opportunity_id,
    currency_code, contract_number, status, version_no, created_by,
    effective_start_date, effective_end_date, revenue_model)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_body,'$.clientId')),
    JSON_VALUE(l_body,'$.opportunityName'),
    JSON_VALUE(l_body,'$.opportunityId'),
    JSON_VALUE(l_body,'$.currencyCode'),
    JSON_VALUE(l_body,'$.contractNumber'),
    l_status, 1, l_user,
    l_eff_start, l_eff_end,
    NVL(JSON_VALUE(l_body,'$.revenueModel'), 'Volume'))
  RETURNING rate_card_id, rate_card_number INTO l_rc_id, l_rc_num;

  FOR ln IN (
    SELECT *
      FROM JSON_TABLE(l_body, '$.lines[*]'
        COLUMNS (
          line_no            NUMBER         PATH '$.lineNo',
          item_id            NUMBER         PATH '$.itemId',
          unit_id            NUMBER         PATH '$.unitId',
          rate_type          VARCHAR2(30)   PATH '$.rateType',
          rate               NUMBER         PATH '$.rate',
          fixed_amount       NUMBER         PATH '$.fixedAmount',
          mbg_applicable     VARCHAR2(3)    PATH '$.mbgApplicable',
          mbg_amount         NUMBER         PATH '$.mbgAmount',
          deadband_applicable VARCHAR2(3)   PATH '$.deadbandApplicable',
          deadband_type      VARCHAR2(30)   PATH '$.deadbandType',
          baseline_volume    NUMBER         PATH '$.baselineVolume',
          upside_pct         NUMBER         PATH '$.upsidePct',
          downside_pct       NUMBER         PATH '$.downsidePct',
          arc_unit_rate      NUMBER         PATH '$.arcUnitRate',
          rrc_unit_rate      NUMBER         PATH '$.rrcUnitRate',
          revenue_calc_from  VARCHAR2(30)   PATH '$.revenueCalcFrom',
          quarterly_adhoc    VARCHAR2(3)    PATH '$.quarterlyAdhoc',
          eff_start_str      VARCHAR2(50)   PATH '$.effectiveStartDate',
          eff_end_str        VARCHAR2(50)   PATH '$.effectiveEndDate',
          slabs_json         CLOB FORMAT JSON PATH '$.slabs',
          tiers_json         CLOB FORMAT JSON PATH '$.tiers'))
  ) LOOP
    INSERT INTO oc_rate_card_line (
      rate_card_id, line_no, item_id, unit_id,
      rate_type, rate, fixed_amount,
      mbg_applicable, mbg_amount,
      deadband_applicable, deadband_type,
      baseline_volume, upside_pct, downside_pct,
      arc_unit_rate, rrc_unit_rate,
      revenue_calc_from, quarterly_adhoc,
      effective_start_date, effective_end_date,
      created_by, created_on)
    VALUES (l_rc_id, ln.line_no, ln.item_id, ln.unit_id,
            ln.rate_type, ln.rate, ln.fixed_amount,
            ln.mbg_applicable, ln.mbg_amount,
            ln.deadband_applicable, ln.deadband_type,
            ln.baseline_volume, ln.upside_pct, ln.downside_pct,
            ln.arc_unit_rate, ln.rrc_unit_rate,
            ln.revenue_calc_from, ln.quarterly_adhoc,
            CASE WHEN ln.eff_start_str IS NULL THEN NULL
                 ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10), 'YYYY-MM-DD') END,
            CASE WHEN ln.eff_end_str   IS NULL THEN NULL
                 ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10), 'YYYY-MM-DD') END,
            l_user, SYSTIMESTAMP)
    RETURNING line_id INTO l_line_id;

    IF ln.slabs_json IS NOT NULL AND ln.slabs_json != '[]' THEN
      INSERT INTO oc_rate_card_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
      SELECT l_line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
        FROM JSON_TABLE(ln.slabs_json, '$[*]'
             COLUMNS (slab_no     NUMBER PATH '$.slabNo',
                      volume_from NUMBER PATH '$.volumeFrom',
                      volume_to   NUMBER PATH '$.volumeTo',
                      slab_rate   NUMBER PATH '$.slabRate')) s;
    END IF;

    IF ln.tiers_json IS NOT NULL AND ln.tiers_json != '[]' THEN
      INSERT INTO oc_rate_card_tier (
        line_id, direction, tier_no, tier_label,
        unit_rate_change_pct, tier_unit_rate, tier_amount,
        volume_from, volume_to, created_by, created_on)
      SELECT l_line_id, t.direction, t.tier_no, t.tier_label,
             t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
             t.volume_from, t.volume_to, l_user, SYSTIMESTAMP
        FROM JSON_TABLE(ln.tiers_json, '$[*]'
             COLUMNS (direction           VARCHAR2(3)   PATH '$.direction',
                      tier_no             NUMBER        PATH '$.tierNo',
                      tier_label          VARCHAR2(30)  PATH '$.tierLabel',
                      unit_rate_change_pct NUMBER       PATH '$.unitRateChangePct',
                      tier_unit_rate      NUMBER        PATH '$.tierUnitRate',
                      tier_amount         NUMBER        PATH '$.tierAmount',
                      volume_from         NUMBER        PATH '$.volumeFrom',
                      volume_to           NUMBER        PATH '$.volumeTo')) t;
    END IF;
  END LOOP;

  :status_code := 201;
  HTP.P('{"rateCardId":' || l_rc_id ||
        ',"rateCardNumber":"' || l_rc_num ||
        '","status":"' || l_status || '"}');
  COMMIT;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');

  DBMS_OUTPUT.PUT_LINE('POST /oc/ratecards/create handler created.');
  COMMIT;
END;
/

-- State transition endpoints (submit, approve, reject, cancel)
BEGIN
  FOR a IN (
    SELECT 'submit'      pattern, 'Submit'      action, 'Draft,PendingL1' from_st, 'PendingL1' to_st FROM dual UNION ALL
    SELECT 'approve-l1', 'ApproveL1', 'PendingL1', 'PendingL2' FROM dual UNION ALL
    SELECT 'approve-l2', 'ApproveL2', 'PendingL2', 'Approved'  FROM dual UNION ALL
    SELECT 'reject',     'Reject',    'PendingL1,PendingL2', 'Rejected'  FROM dual UNION ALL
    SELECT 'cancel',     'Cancel',    'Draft,PendingL1,PendingL2,Approved,Rejected', 'Cancelled' FROM dual
  ) LOOP
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard',
      p_pattern => ':id/' || a.pattern);
    ORDS.DEFINE_HANDLER(
      p_module_name => 'oc.ratecard',
      p_pattern     => ':id/' || a.pattern,
      p_method      => 'POST',
      p_source_type => ORDS.source_type_plsql,
      p_mimes_allowed=> 'application/json',
      p_source      => q'[
DECLARE
  l_body     CLOB := :body_text;
  l_user     VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_comments VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
  l_prev     VARCHAR2(20);
  l_allowed  VARCHAR2(200) := ']' || a.from_st || q'[';
  l_to       VARCHAR2(20)  := ']' || a.to_st   || q'[';
  l_action   VARCHAR2(30)  := ']' || a.action  || q'[';
BEGIN
  SELECT status INTO l_prev FROM oc_rate_card
    WHERE rate_card_id = :id FOR UPDATE;

  IF INSTR(','||l_allowed||',' , ','||l_prev||',') = 0 THEN
    :status_code := 409;
    HTP.P('{"error":"invalid transition from ' || l_prev ||
          ' via ' || l_action || '"}');
    RETURN;
  END IF;

  IF l_action = 'ApproveL1' THEN
    DECLARE l_sub VARCHAR2(100);
    BEGIN
      SELECT submitted_by INTO l_sub FROM oc_rate_card WHERE rate_card_id = :id;
      IF l_sub IS NOT NULL AND UPPER(l_sub) = UPPER(l_user) THEN
        :status_code := 403;
        HTP.P('{"error":"SOD: L1 approver cannot equal submitter"}');
        RETURN;
      END IF;
    END;
  ELSIF l_action = 'ApproveL2' THEN
    DECLARE l_l1 VARCHAR2(100);
    BEGIN
      SELECT l1_approved_by INTO l_l1 FROM oc_rate_card WHERE rate_card_id = :id;
      IF l_l1 IS NOT NULL AND UPPER(l_l1) = UPPER(l_user) THEN
        :status_code := 403;
        HTP.P('{"error":"SOD: L2 approver cannot equal L1 approver"}');
        RETURN;
      END IF;
    END;
  END IF;

  UPDATE oc_rate_card
     SET status           = l_to,
         updated_by       = l_user,
         updated_on       = SYSTIMESTAMP,
         submitted_by     = CASE WHEN l_action='Submit'     THEN l_user ELSE submitted_by     END,
         submitted_on     = CASE WHEN l_action='Submit'     THEN SYSTIMESTAMP ELSE submitted_on END,
         l1_approved_by   = CASE WHEN l_action='ApproveL1'  THEN l_user ELSE l1_approved_by   END,
         l1_approved_on   = CASE WHEN l_action='ApproveL1'  THEN SYSTIMESTAMP ELSE l1_approved_on END,
         l2_approved_by   = CASE WHEN l_action='ApproveL2'  THEN l_user ELSE l2_approved_by   END,
         l2_approved_on   = CASE WHEN l_action='ApproveL2'  THEN SYSTIMESTAMP ELSE l2_approved_on END,
         cancelled_by     = CASE WHEN l_action='Cancel'     THEN l_user ELSE cancelled_by     END,
         cancelled_on     = CASE WHEN l_action='Cancel'     THEN SYSTIMESTAMP ELSE cancelled_on END,
         rejection_reason = CASE WHEN l_action='Reject'     THEN l_comments ELSE rejection_reason END
   WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card_approval (
    rate_card_id, action, prev_status, new_status, performed_by, comments)
  VALUES (:id, l_action, l_prev, l_to, l_user, l_comments);

  COMMIT;
  HTP.P('{"rateCardId":' || :id || ',"prevStatus":"' || l_prev ||
        '","status":"' || l_to || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
      ]');
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('State transition handlers created (submit/approve/reject/cancel).');
  COMMIT;
END;
/

-- COPY endpoint
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>':id/copy');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard',
    p_pattern     => ':id/copy',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source      => q'[
DECLARE
  l_body  CLOB := :body_text;
  l_user  VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_new   NUMBER;
  l_src   oc_rate_card%ROWTYPE;
BEGIN
  SELECT * INTO l_src FROM oc_rate_card WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card (
    client_id, opportunity_name, opportunity_id,
    currency_code, contract_number, status, version_no, created_by,
    effective_start_date, effective_end_date, revenue_model)
  VALUES (
    l_src.client_id, l_src.opportunity_name, l_src.opportunity_id,
    l_src.currency_code, l_src.contract_number, 'Draft', NVL(l_src.version_no,1) + 1, l_user,
    l_src.effective_start_date, l_src.effective_end_date, l_src.revenue_model)
  RETURNING rate_card_id INTO l_new;

  INSERT INTO oc_rate_card_line (
    rate_card_id, line_no, item_id, unit_id,
    rate_type, rate, fixed_amount,
    mbg_applicable, mbg_amount,
    deadband_applicable, deadband_type,
    baseline_volume, upside_pct, downside_pct,
    arc_unit_rate, rrc_unit_rate,
    revenue_calc_from, quarterly_adhoc,
    effective_start_date, effective_end_date,
    created_by, created_on)
  SELECT l_new, line_no, item_id, unit_id,
         rate_type, rate, fixed_amount,
         mbg_applicable, mbg_amount,
         deadband_applicable, deadband_type,
         baseline_volume, upside_pct, downside_pct,
         arc_unit_rate, rrc_unit_rate,
         revenue_calc_from, quarterly_adhoc,
         effective_start_date, effective_end_date,
         l_user, SYSTIMESTAMP
    FROM oc_rate_card_line WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
  SELECT nl.line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
    FROM oc_rate_card_line ol
    JOIN oc_rate_card_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
    JOIN oc_rate_card_slab  s  ON s.line_id = ol.line_id
   WHERE ol.rate_card_id = :id;

  INSERT INTO oc_rate_card_tier (
    line_id, direction, tier_no, tier_label,
    unit_rate_change_pct, tier_unit_rate, tier_amount,
    volume_from, volume_to, created_by, created_on)
  SELECT nl.line_id, t.direction, t.tier_no, t.tier_label,
         t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
         t.volume_from, t.volume_to, l_user, SYSTIMESTAMP
    FROM oc_rate_card_line ol
    JOIN oc_rate_card_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
    JOIN oc_rate_card_tier  t  ON t.line_id = ol.line_id
   WHERE ol.rate_card_id = :id;

  INSERT INTO oc_rate_card_approval (rate_card_id, action, prev_status, new_status, performed_by, comments)
    VALUES (l_new, 'Copy', NULL, 'Draft', l_user, 'Copied from rate_card_id=' || :id);

  COMMIT;
  :status_code := 201;
  HTP.P('{"rateCardId":' || l_new || ',"status":"Draft"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  DBMS_OUTPUT.PUT_LINE('POST /oc/ratecards/:id/copy handler created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 3: Verify module is registered
PROMPT ============================================================

SELECT *
  FROM user_ords_modules
 WHERE name = 'oc.ratecard' OR uri_prefix = '/oc/ratecards/';

SELECT t.uri_template, h.source_type, h.method
  FROM user_ords_templates t
  JOIN user_ords_handlers h ON h.template_id = t.id
 WHERE t.module_id = (SELECT id FROM user_ords_modules WHERE name = 'oc.ratecard');

PROMPT ============================================================
PROMPT DONE. Verify the POST create handler appears above.
PROMPT Test with:
PROMPT   curl -X POST http://129.153.17.160:8080/ords/cleanserite/oc/ratecards/create -H "Content-Type: application/json" -d "{}"
PROMPT ============================================================
