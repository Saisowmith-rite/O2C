--==============================================================
-- 11_oc_patch_period_ords.sql
-- Patch ORDS oc.revenuecalc handlers for period_from / period_to
-- Run AFTER 10_oc_period_from_to.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN

  ----------------------------------------------------------------
  -- PATCH 1: POST /oc/revenue-calc  (create draft)
  --   JSON payload now sends: periodFrom, periodTo (ISO dates)
  ----------------------------------------------------------------
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.revenuecalc',
    p_pattern     => '',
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
  -- Format: MMM-YYYY e.g. Apr-2026
  l_ccy      VARCHAR2(10);
  l_cust_id  NUMBER;
  l_cust_nm  VARCHAR2(200);
  l_proj_num VARCHAR2(40);
  l_proj_nm  VARCHAR2(200);
BEGIN
  -- Parse MMM-YYYY (e.g. Apr-2026) → first day of month
  l_date_from := TO_DATE('01-' || l_pfrom, 'DD-MON-YYYY');
  l_date_to   := LAST_DAY(TO_DATE('01-' || l_pto, 'DD-MON-YYYY'));

  SELECT v.approved_rate_card_id, v.currency_code,
         v.customer_id, v.customer_name,
         v.project_number, v.project_name
    INTO l_rc_id, l_ccy, l_cust_id, l_cust_nm, l_proj_num, l_proj_nm
    FROM v_oc_project_with_rc v
   WHERE v.project_id = l_project;

  INSERT INTO oc_revenue_calc (
    customer_id, customer_name, project_id, project_number, project_name,
    rate_card_id, period_from, period_to,
    period_label, period_year, period_month,
    currency_code, status, created_by)
  VALUES (l_cust_id, l_cust_nm, l_project, l_proj_num, l_proj_nm,
          l_rc_id, l_date_from, l_date_to,
          TO_CHAR(l_date_from,'Mon-YYYY'),
          EXTRACT(YEAR FROM l_date_from),
          EXTRACT(MONTH FROM l_date_from),
          l_ccy, 'Draft', l_user)
  RETURNING calc_id, calc_number INTO l_calc_id, l_calc_num;

  -- seed lines from rate card
  INSERT INTO oc_revenue_calc_line (
    calc_id, rate_card_line_id, line_no, item_name, unit_name,
    rate_type, baseline_volume, upper_boundary, lower_boundary, accrued_volume)
  SELECT l_calc_id, rcl.line_id, rcl.line_no, rcl.item_name, rcl.unit_name,
         rcl.rate_type, rcl.baseline_volume,
         CASE WHEN rcl.upside_pct   IS NULL THEN NULL
              ELSE rcl.baseline_volume * (1 + rcl.upside_pct/100) END,
         CASE WHEN rcl.downside_pct IS NULL THEN NULL
              ELSE rcl.baseline_volume * (1 - rcl.downside_pct/100) END,
         0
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


  ----------------------------------------------------------------
  -- PATCH 2: GET /oc/revenue-calc/:id  (detail with nested lines)
  --   Return periodFrom / periodTo as ISO dates
  ----------------------------------------------------------------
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
   'customerName'       VALUE rc.customer_name,
   'projectId'          VALUE rc.project_id,
   'projectNumber'      VALUE rc.project_number,
   'projectName'        VALUE rc.project_name,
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
         'itemName'           VALUE ln.item_name,
         'unitName'           VALUE ln.unit_name,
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


  ----------------------------------------------------------------
  -- PATCH 3: GET /oc/revenue-calc/list  (list view)
  --   Return periodFrom / periodTo instead of period_label
  ----------------------------------------------------------------
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.revenuecalc',
    p_pattern      => 'list',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT calc_id, calc_number, customer_name, project_number,
             project_name,
             TO_CHAR(period_from, 'Mon-YYYY') AS period_from,
             TO_CHAR(period_to,   'Mon-YYYY') AS period_to,
             currency_code,
             total_calc_revenue, total_final_billing, status,
             created_by, created_on
        FROM oc_revenue_calc
       WHERE (:status IS NULL OR status = :status)
         AND (:customer_name IS NULL OR UPPER(customer_name) LIKE '%' || UPPER(:customer_name) || '%')
         AND (:project_number IS NULL OR project_number = :project_number)
       ORDER BY created_on DESC
    ]');


  COMMIT;
  DBMS_OUTPUT.PUT_LINE('ORDS handlers patched for period_from / period_to.');

END;
/

PROMPT >> 11_oc_patch_period_ords.sql complete.
