--==============================================================
-- 13_deploy_revenuecalc_module.sql
-- Standalone deployment of oc.revenuecalc ORDS module.
-- Includes period_from / period_to support.
-- Run in SQL Developer as the ORDS-enabled schema.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT STEP 1: Check prerequisites
PROMPT ============================================================

DECLARE
  l_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_cnt FROM user_tables WHERE table_name = 'OC_REVENUE_CALC';
  IF l_cnt = 0 THEN
    DBMS_OUTPUT.PUT_LINE('ERROR: OC_REVENUE_CALC table missing. Run 03_oc_revenue_tables.sql first.');
    RAISE_APPLICATION_ERROR(-20001, 'Missing OC_REVENUE_CALC table');
  ELSE
    DBMS_OUTPUT.PUT_LINE('OK: OC_REVENUE_CALC exists.');
  END IF;

  SELECT COUNT(*) INTO l_cnt FROM user_views WHERE view_name = 'V_OC_PROJECT_WITH_RC';
  IF l_cnt = 0 THEN
    DBMS_OUTPUT.PUT_LINE('ERROR: V_OC_PROJECT_WITH_RC view missing. Run 04_oc_views.sql first.');
    RAISE_APPLICATION_ERROR(-20002, 'Missing V_OC_PROJECT_WITH_RC view');
  ELSE
    DBMS_OUTPUT.PUT_LINE('OK: V_OC_PROJECT_WITH_RC exists.');
  END IF;

  SELECT COUNT(*) INTO l_cnt FROM user_objects WHERE object_name = 'PKG_OC_CALC' AND object_type = 'PACKAGE';
  IF l_cnt = 0 THEN
    DBMS_OUTPUT.PUT_LINE('WARNING: PKG_OC_CALC package not found. Compute endpoint will fail.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('OK: PKG_OC_CALC exists.');
  END IF;
END;
/


PROMPT ============================================================
PROMPT STEP 2: Drop old module and recreate
PROMPT ============================================================

BEGIN
  ORDS.DELETE_MODULE(p_module_name => 'oc.revenuecalc');
  DBMS_OUTPUT.PUT_LINE('Dropped existing oc.revenuecalc module.');
  COMMIT;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('No existing module to drop (OK).');
END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.revenuecalc',
    p_base_path      => '/oc/revenue-calc/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Volume Billing Revenue Calculation (T2).');
  DBMS_OUTPUT.PUT_LINE('Module oc.revenuecalc created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 3: POST /oc/revenue-calc  (create draft)
PROMPT   Accepts periodFrom, periodTo as YYYY-MM-DD (ISO)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc', p_pattern=>'/');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.revenuecalc',
    p_pattern     => '/',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source      => q'[
DECLARE
  l_body     CLOB := :body_text;
  l_project  NUMBER      := TO_NUMBER(JSON_VALUE(l_body,'$.projectId'));
  l_pfrom    VARCHAR2(30):= JSON_VALUE(l_body,'$.periodFrom');
  l_pto      VARCHAR2(30):= JSON_VALUE(l_body,'$.periodTo');
  l_user     VARCHAR2(100):= JSON_VALUE(l_body,'$.createdBy');
  l_calc_id  NUMBER;
  l_calc_num VARCHAR2(40);
  l_date_from DATE;
  l_date_to   DATE;
  l_rc_id    NUMBER;
  l_ccy      VARCHAR2(10);
  l_cust_id  NUMBER;
BEGIN
  -- Parse ISO YYYY-MM-DD dates
  l_date_from := TO_DATE(l_pfrom, 'YYYY-MM-DD');
  l_date_to   := TO_DATE(l_pto, 'YYYY-MM-DD');

  SELECT v.approved_rate_card_id, v.currency_code,
         v.customer_id
    INTO l_rc_id, l_ccy, l_cust_id
    FROM v_oc_project_with_rc v
   WHERE v.project_id = l_project;

  INSERT INTO oc_revenue_calc (
    customer_id, project_id,
    rate_card_id, period_from, period_to,
    period_label, period_year, period_month,
    currency_code, status, created_by)
  VALUES (l_cust_id, l_project,
          l_rc_id, l_date_from, l_date_to,
          TO_CHAR(l_date_from,'Mon-YYYY'),
          EXTRACT(YEAR FROM l_date_from),
          EXTRACT(MONTH FROM l_date_from),
          l_ccy, 'Draft', l_user)
  RETURNING calc_id, calc_number INTO l_calc_id, l_calc_num;

  -- seed lines from rate card
  INSERT INTO oc_revenue_calc_line (
    calc_id, rate_card_line_id, line_no,
    rate_type, baseline_volume, upper_boundary, lower_boundary, accrued_volume,
    created_by, created_on)
  SELECT l_calc_id, rcl.line_id, rcl.line_no,
         rcl.rate_type, rcl.baseline_volume,
         CASE WHEN rcl.upside_pct   IS NULL THEN NULL
              ELSE rcl.baseline_volume * (1 + rcl.upside_pct/100) END,
         CASE WHEN rcl.downside_pct IS NULL THEN NULL
              ELSE rcl.baseline_volume * (1 - rcl.downside_pct/100) END,
         0,
         l_user, SYSTIMESTAMP
    FROM oc_rate_card_line rcl
   WHERE rcl.rate_card_id = l_rc_id;

  COMMIT;
  :status_code := 201;
  HTP.P('{"calcId":' || l_calc_id ||
        ',"calcNumber":"' || l_calc_num ||
        '","status":"Draft"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('POST /oc/revenue-calc/ handler created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 4: GET /oc/revenue-calc/:id  (detail with nested lines)
PROMPT   Returns periodFrom, periodTo as ISO dates
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc', p_pattern=>':id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.revenuecalc',
    p_pattern     => ':id',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_media,
    p_source      => q'[
SELECT 'application/json',
 JSON_OBJECT(
   'calcId'             VALUE rc.calc_id,
   'calcNumber'         VALUE rc.calc_number,
   'customerId'         VALUE rc.customer_id,
   'customerName'       VALUE (SELECT customer_name FROM oc_customer WHERE customer_id = rc.customer_id),
   'projectId'          VALUE rc.project_id,
   'projectNumber'      VALUE (SELECT project_number FROM oc_project WHERE project_id = rc.project_id),
   'projectName'        VALUE (SELECT project_name  FROM oc_project WHERE project_id = rc.project_id),
   'rateCardId'         VALUE rc.rate_card_id,
   'periodFrom'         VALUE TO_CHAR(rc.period_from, 'YYYY-MM-DD'),
   'periodTo'           VALUE TO_CHAR(rc.period_to,   'YYYY-MM-DD'),
   'currencyCode'       VALUE rc.currency_code,
   'totalCalcRevenue'   VALUE rc.total_calc_revenue,
   'totalFinalBilling'  VALUE rc.total_final_billing,
   'status'             VALUE rc.status,
   'rejectionReason'    VALUE rc.rejection_reason,
   'createdBy'          VALUE rc.created_by,
   'createdOn'          VALUE TO_CHAR(rc.created_on, 'YYYY-MM-DD"T"HH24:MI:SS'),
   'lines' VALUE (
     SELECT JSON_ARRAYAGG(
       JSON_OBJECT(
         'lineId'             VALUE ln.line_id,
         'rateCardLineId'     VALUE ln.rate_card_line_id,
         'lineNo'             VALUE ln.line_no,
         'itemName'           VALUE (SELECT ci.item_name FROM oc_rate_card_line rcl JOIN oc_catalogue_item ci ON ci.item_id = rcl.item_id WHERE rcl.line_id = ln.rate_card_line_id),
         'unitName'           VALUE (SELECT cu.unit_name FROM oc_rate_card_line rcl JOIN oc_catalogue_unit cu ON cu.unit_id = rcl.unit_id WHERE rcl.line_id = ln.rate_card_line_id),
         'rateType'           VALUE ln.rate_type,
         'baselineVolume'     VALUE ln.baseline_volume,
         'upperBoundary'      VALUE ln.upper_boundary,
         'lowerBoundary'      VALUE ln.lower_boundary,
         'accruedVolume'      VALUE ln.accrued_volume,
         'calculatedRevenue'  VALUE ln.calculated_revenue,
         'finalBillingAmount' VALUE ln.final_billing_amount,
         'mbgOverrideFlag'    VALUE ln.mbg_override_flag,
         'zoneLabel'          VALUE ln.zone_label,
         'correctionAmount'   VALUE ln.correction_amount,
         'holdFlag'           VALUE ln.hold_flag,
         'breakdown'          VALUE ln.breakdown_json FORMAT JSON
         RETURNING CLOB)
       ORDER BY ln.line_no RETURNING CLOB)
       FROM oc_revenue_calc_line ln
      WHERE ln.calc_id = rc.calc_id)
   RETURNING CLOB)
  FROM oc_revenue_calc rc
 WHERE rc.calc_id = :id
    ]');
  DBMS_OUTPUT.PUT_LINE('GET /oc/revenue-calc/:id handler created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 5: GET /oc/revenue-calc/list
PROMPT   Returns period_from, period_to as DD-Mon-YYYY
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc', p_pattern=>'list');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.revenuecalc',
    p_pattern      => 'list',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT rc.calc_id, rc.calc_number,
             c.customer_name, p.project_number, p.project_name,
             TO_CHAR(rc.period_from, 'DD-Mon-YYYY') AS period_from,
             TO_CHAR(rc.period_to,   'DD-Mon-YYYY') AS period_to,
             rc.currency_code,
             rc.total_calc_revenue, rc.total_final_billing, rc.status,
             rc.created_by, rc.created_on
        FROM oc_revenue_calc rc
        JOIN oc_customer     c  ON c.customer_id = rc.customer_id
        JOIN oc_project      p  ON p.project_id  = rc.project_id
       WHERE (:status IS NULL OR rc.status = :status)
         AND (:customer_name IS NULL OR UPPER(c.customer_name) LIKE '%' || UPPER(:customer_name) || '%')
         AND (:project_number IS NULL OR p.project_number = :project_number)
       ORDER BY rc.created_on DESC
    ]');
  DBMS_OUTPUT.PUT_LINE('GET /oc/revenue-calc/list handler created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 6: POST /oc/revenue-calc/:id/volumes
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc', p_pattern=>':id/volumes');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.revenuecalc',
    p_pattern     => ':id/volumes',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source      => q'[
DECLARE
  l_body CLOB := :body_text;
  l_cnt  NUMBER := 0;
BEGIN
  FOR v IN (
    SELECT line_id, accrued_volume
      FROM JSON_TABLE(l_body, '$.volumes[*]'
        COLUMNS (line_id        NUMBER PATH '$.lineId',
                 accrued_volume NUMBER PATH '$.accruedVolume'))) LOOP
    UPDATE oc_revenue_calc_line
       SET accrued_volume = v.accrued_volume
     WHERE line_id = v.line_id
       AND calc_id = :id;
    l_cnt := l_cnt + SQL%ROWCOUNT;
  END LOOP;
  COMMIT;
  HTP.P('{"updated":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('POST /oc/revenue-calc/:id/volumes handler created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 7: POST /oc/revenue-calc/:id/compute
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc', p_pattern=>':id/compute');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.revenuecalc',
    p_pattern     => ':id/compute',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source      => q'[
DECLARE
  l_total  NUMBER;
  l_final  NUMBER;
BEGIN
  pkg_oc_calc.compute_calc(p_calc_id => :id);

  SELECT SUM(calculated_revenue), SUM(final_billing_amount)
    INTO l_total, l_final
    FROM oc_revenue_calc_line WHERE calc_id = :id;

  UPDATE oc_revenue_calc
     SET total_calc_revenue  = l_total,
         total_final_billing = l_final,
         updated_on          = SYSTIMESTAMP
   WHERE calc_id = :id;

  COMMIT;
  HTP.P('{"calcId":' || :id ||
        ',"totalCalcRevenue":' || NVL(TO_CHAR(l_total),'null') ||
        ',"totalFinalBilling":' || NVL(TO_CHAR(l_final),'null') || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('POST /oc/revenue-calc/:id/compute handler created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 8: State transitions (submit/approve/reject)
PROMPT ============================================================

BEGIN
  FOR a IN (
    SELECT 'submit'          pattern, 'Submit'       action, 'Draft'                  from_st, 'PendingL1' to_st FROM dual UNION ALL
    SELECT 'approve-l1',     'ApproveL1',    'PendingL1',            'PendingL2'      FROM dual UNION ALL
    SELECT 'final-approve',  'FinalApprove', 'PendingL2',            'Posted'         FROM dual UNION ALL
    SELECT 'reject',         'Reject',       'PendingL1,PendingL2',  'Rejected'       FROM dual
  ) LOOP
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc',
      p_pattern => ':id/' || a.pattern);
    ORDS.DEFINE_HANDLER(
      p_module_name => 'oc.revenuecalc',
      p_pattern     => ':id/' || a.pattern,
      p_method      => 'POST',
      p_source_type => ORDS.source_type_plsql,
      p_mimes_allowed=> 'application/json',
      p_source      => q'[
DECLARE
  l_body     CLOB := :body_text;
  l_user     VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_comments VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
  l_erp      VARCHAR2(80)  := JSON_VALUE(l_body,'$.postedReference');
  l_prev     VARCHAR2(20);
  l_allowed  VARCHAR2(200) := ']' || a.from_st || q'[';
  l_to       VARCHAR2(20)  := ']' || a.to_st   || q'[';
  l_action   VARCHAR2(30)  := ']' || a.action  || q'[';
BEGIN
  SELECT status INTO l_prev FROM oc_revenue_calc
    WHERE calc_id = :id FOR UPDATE;

  IF INSTR(','||l_allowed||',' , ','||l_prev||',') = 0 THEN
    :status_code := 409;
    HTP.P('{"error":"invalid transition from ' || l_prev || ' via ' || l_action || '"}');
    RETURN;
  END IF;

  IF l_action = 'ApproveL1' THEN
    DECLARE l_sub VARCHAR2(100);
    BEGIN
      SELECT submitted_by INTO l_sub FROM oc_revenue_calc WHERE calc_id = :id;
      IF l_sub IS NOT NULL AND UPPER(l_sub) = UPPER(l_user) THEN
        :status_code := 403;
        HTP.P('{"error":"SOD: L1 approver cannot equal submitter"}');
        RETURN;
      END IF;
    END;
  ELSIF l_action = 'FinalApprove' THEN
    DECLARE l_l1 VARCHAR2(100);
    BEGIN
      SELECT l1_approved_by INTO l_l1 FROM oc_revenue_calc WHERE calc_id = :id;
      IF l_l1 IS NOT NULL AND UPPER(l_l1) = UPPER(l_user) THEN
        :status_code := 403;
        HTP.P('{"error":"SOD: L2 approver cannot equal L1 approver"}');
        RETURN;
      END IF;
    END;
  END IF;

  UPDATE oc_revenue_calc
     SET status           = l_to,
         updated_by       = l_user,
         updated_on       = SYSTIMESTAMP,
         submitted_by     = CASE WHEN l_action='Submit'       THEN l_user ELSE submitted_by     END,
         submitted_on     = CASE WHEN l_action='Submit'       THEN SYSTIMESTAMP ELSE submitted_on END,
         l1_approved_by   = CASE WHEN l_action='ApproveL1'    THEN l_user ELSE l1_approved_by   END,
         l1_approved_on   = CASE WHEN l_action='ApproveL1'    THEN SYSTIMESTAMP ELSE l1_approved_on END,
         l2_approved_by   = CASE WHEN l_action='FinalApprove' THEN l_user ELSE l2_approved_by   END,
         l2_approved_on   = CASE WHEN l_action='FinalApprove' THEN SYSTIMESTAMP ELSE l2_approved_on END,
         posted_on        = CASE WHEN l_action='FinalApprove' THEN SYSTIMESTAMP ELSE posted_on  END,
         posted_reference = CASE WHEN l_action='FinalApprove' THEN l_erp ELSE posted_reference  END,
         rejection_reason = CASE WHEN l_action='Reject'       THEN l_comments ELSE rejection_reason END
   WHERE calc_id = :id;

  INSERT INTO oc_revenue_calc_approval (
    calc_id, action, prev_status, new_status, performed_by, comments)
  VALUES (:id, l_action, l_prev, l_to, l_user, l_comments);

  COMMIT;
  HTP.P('{"calcId":' || :id || ',"prevStatus":"' || l_prev ||
        '","status":"' || l_to || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
      ]');
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('State transition handlers created (submit/approve-l1/final-approve/reject).');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 9: POST /oc/revenue-calc/:id/lines/:line_id/correct
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc',
    p_pattern=>':id/lines/:line_id/correct');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.revenuecalc',
    p_pattern     => ':id/lines/:line_id/correct',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source      => q'[
DECLARE
  l_body   CLOB := :body_text;
  l_user   VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_amt    NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.correctionAmount'));
  l_cmt    VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
BEGIN
  UPDATE oc_revenue_calc_line
     SET correction_amount = l_amt,
         final_billing_amount = NVL(calculated_revenue,0) + NVL(l_amt,0),
         updated_by = l_user,
         updated_on = SYSTIMESTAMP
   WHERE calc_id = :id AND line_id = :line_id;

  INSERT INTO oc_revenue_calc_approval (calc_id, action, prev_status, new_status, performed_by, comments)
    VALUES (:id, 'Correct', NULL, NULL, l_user,
            'line_id=' || :line_id || ' correction=' || l_amt ||
            CASE WHEN l_cmt IS NOT NULL THEN ' / ' || l_cmt END);

  COMMIT;
  HTP.P('{"lineId":' || :line_id || ',"correctionAmount":' || NVL(TO_CHAR(l_amt),'null') || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('POST correct handler created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 10: POST /oc/revenue-calc/:id/lines/:line_id/hold
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc',
    p_pattern=>':id/lines/:line_id/hold');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.revenuecalc',
    p_pattern     => ':id/lines/:line_id/hold',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source      => q'[
DECLARE
  l_body CLOB := :body_text;
  l_flag VARCHAR2(1) := NVL(JSON_VALUE(l_body,'$.holdFlag'),'Y');
  l_user VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
BEGIN
  UPDATE oc_revenue_calc_line
     SET hold_flag = l_flag,
         updated_by = l_user,
         updated_on = SYSTIMESTAMP
   WHERE calc_id = :id AND line_id = :line_id;

  INSERT INTO oc_revenue_calc_approval (calc_id, action, prev_status, new_status, performed_by, comments)
    VALUES (:id, CASE WHEN l_flag='Y' THEN 'Hold' ELSE 'ReleaseHold' END,
            NULL, NULL, l_user, 'line_id=' || :line_id);

  COMMIT;
  HTP.P('{"lineId":' || :line_id || ',"holdFlag":"' || l_flag || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('POST hold handler created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 11: Verify
PROMPT ============================================================

SELECT module_name, uri_prefix, status
  FROM user_ords_modules
 WHERE module_name = 'oc.revenuecalc';

SELECT module_name, uri_template, method
  FROM user_ords_templates t
  JOIN user_ords_modules m USING (module_id)
 WHERE m.module_name = 'oc.revenuecalc';

PROMPT ============================================================
PROMPT DONE. Test with:
PROMPT   curl http://129.153.17.160:8080/ords/cleanserite/oc/revenue-calc/list
PROMPT ============================================================
