--==============================================================
-- 29_remove_calc_line_names.sql
-- Removes denormalized name columns from OC_REVENUE_CALC_LINE:
--   ITEM_NAME  -> resolved via rate_card_line_id
--                  -> oc_rate_card_line.item_id
--                  -> oc_catalogue_item.item_name
--   UNIT_NAME  -> resolved via rate_card_line_id
--                  -> oc_rate_card_line.unit_id
--                  -> oc_catalogue_unit.unit_name
--
-- Depends on: 03, 13
-- Safe to re-run: YES
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] Redeploy GET /oc/revenue-calc/:id (item/unit via FK chain)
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
  DBMS_OUTPUT.PUT_LINE('GET /oc/revenue-calc/:id handler updated.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT [2/2] Drop ITEM_NAME and UNIT_NAME from OC_REVENUE_CALC_LINE
PROMPT ============================================================

ALTER TABLE oc_revenue_calc_line DROP COLUMN item_name;
ALTER TABLE oc_revenue_calc_line DROP COLUMN unit_name;

PROMPT >> ITEM_NAME and UNIT_NAME dropped from OC_REVENUE_CALC_LINE.
PROMPT >> Names now resolved via: rate_card_line_id -> oc_rate_card_line -> oc_catalogue_item/unit.
PROMPT >> 29_remove_calc_line_names.sql complete.
PROMPT >> Next: re-run 13_deploy_revenuecalc_module.sql to redeploy the CREATE seeding handler.
