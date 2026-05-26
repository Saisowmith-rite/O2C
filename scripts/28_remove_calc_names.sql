--==============================================================
-- 28_remove_calc_names.sql
-- Removes denormalized name columns from OC_REVENUE_CALC:
--   CUSTOMER_NAME  -> resolved via customer_id -> oc_customer
--   PROJECT_NAME   -> resolved via project_id  -> oc_project
--   PROJECT_NUMBER -> resolved via project_id  -> oc_project
--
-- Depends on: 03, 13
-- Safe to re-run: YES
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] Redeploy GET /oc/revenue-calc/:id
PROMPT ============================================================

BEGIN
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
  DBMS_OUTPUT.PUT_LINE('GET /oc/revenue-calc/:id handler updated.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT [2/3] Redeploy GET /oc/revenue-calc/list
PROMPT ============================================================

BEGIN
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
  DBMS_OUTPUT.PUT_LINE('GET /oc/revenue-calc/list handler updated.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT [3/3] Audit then drop CUSTOMER_NAME, PROJECT_NAME, PROJECT_NUMBER
PROMPT ============================================================

-- Audit: rows where stored customer_name diverged from master
PROMPT Rows where customer_name diverged from oc_customer:
SELECT rc.calc_id, rc.calc_number,
       rc.customer_name        AS stored_name,
       c.customer_name         AS master_name
  FROM oc_revenue_calc rc
  JOIN oc_customer     c ON c.customer_id = rc.customer_id
 WHERE rc.customer_name != c.customer_name;

-- Audit: rows where project_name diverged from master
PROMPT Rows where project_name diverged from oc_project:
SELECT rc.calc_id, rc.calc_number,
       rc.project_name         AS stored_name,
       p.project_name          AS master_name
  FROM oc_revenue_calc rc
  JOIN oc_project      p ON p.project_id = rc.project_id
 WHERE rc.project_name != p.project_name;

-- Drop columns
ALTER TABLE oc_revenue_calc DROP COLUMN customer_name;
ALTER TABLE oc_revenue_calc DROP COLUMN project_name;
ALTER TABLE oc_revenue_calc DROP COLUMN project_number;

PROMPT >> CUSTOMER_NAME, PROJECT_NAME, PROJECT_NUMBER dropped from OC_REVENUE_CALC.
PROMPT >> Names now resolved live via FK to OC_CUSTOMER / OC_PROJECT.
PROMPT >> 28_remove_calc_names.sql complete.
PROMPT >> Next: re-run 13_deploy_revenuecalc_module.sql to redeploy the CREATE handler.
