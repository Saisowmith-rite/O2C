--==============================================================
-- 27_remove_line_names.sql
-- Removes redundant ITEM_NAME and UNIT_NAME columns from
-- OC_RATE_CARD_LINE. Both are resolvable via FK:
--   ITEM_ID -> OC_CATALOGUE_ITEM.ITEM_NAME
--   UNIT_ID -> OC_CATALOGUE_UNIT.UNIT_NAME
--
-- Depends on: 02, 12, 13, 20
-- Safe to re-run: YES
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] Redeploy GET /oc/ratecards/:id  (item_name/unit_name via FK)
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
PROMPT [2/3] Redeploy POST /oc/ratecards/create and re-run update handler
PROMPT ============================================================
PROMPT Run 12_deploy_ratecard_module.sql and 20_oc_ratecard_update.sql
PROMPT after this script to redeploy POST create and PUT update handlers.
PROMPT (They are fully updated in their source files already.)
PROMPT


PROMPT ============================================================
PROMPT [3/3] Audit then drop ITEM_NAME and UNIT_NAME from OC_RATE_CARD_LINE
PROMPT ============================================================

-- Verify all lines have valid FK references before dropping
PROMPT Lines with missing item FK reference:
SELECT line_id, rate_card_id, item_id
  FROM oc_rate_card_line
 WHERE item_id NOT IN (SELECT item_id FROM oc_catalogue_item);

PROMPT Lines with missing unit FK reference:
SELECT line_id, rate_card_id, unit_id
  FROM oc_rate_card_line
 WHERE unit_id NOT IN (SELECT unit_id FROM oc_catalogue_unit);

-- Drop columns
ALTER TABLE oc_rate_card_line DROP COLUMN item_name;
ALTER TABLE oc_rate_card_line DROP COLUMN unit_name;

PROMPT >> ITEM_NAME and UNIT_NAME dropped from OC_RATE_CARD_LINE.
PROMPT >> Names now resolved live via FK to OC_CATALOGUE_ITEM / OC_CATALOGUE_UNIT.
PROMPT >> 27_remove_line_names.sql complete.
PROMPT >> Next: run 12_deploy_ratecard_module.sql and 20_oc_ratecard_update.sql.
