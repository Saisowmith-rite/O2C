--==============================================================
-- 34_patch_ords_capacity_additionalinfo.sql
--
-- Patches oc.ratecard ORDS module to support the new columns
-- added in script 33.  Run AFTER script 33.
--
-- Changes:
--   1. Recreate GET :id  — expose all new header + line fields
--   2. Recreate POST create — accept + store all new header fields
--   3. Recreate POST :id/update — accept + store all new header fields
--   4. Add GET  :id/additional-info   (new)
--   5. Add POST :id/save-additional-info (new)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1] Recreate GET :id handler (adds new header + line fields)
PROMPT ============================================================

BEGIN
  BEGIN
    ORDS.DELETE_HANDLER(p_module_name=>'oc.ratecard', p_pattern=>':id', p_method=>'GET');
    DBMS_OUTPUT.PUT_LINE('Dropped GET :id handler.');
  EXCEPTION WHEN OTHERS THEN NULL;
  END;
  COMMIT;

  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => ':id',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_media,
    p_source       => q'[
SELECT 'application/json',
 JSON_OBJECT(
   'rateCardId'         VALUE rc.rate_card_id,
   'rateCardNumber'     VALUE rc.rate_card_number,
   'clientId'           VALUE rc.client_id,
   'clientName'         VALUE (SELECT customer_name FROM oc_customer WHERE customer_id = rc.client_id),
   'opportunityName'    VALUE rc.opportunity_name,
   'opportunityId'      VALUE rc.opportunity_id,
   'currencyCode'       VALUE rc.currency_code,
   'contractNumber'     VALUE rc.contract_number,
   'status'             VALUE rc.status,
   'revenueModel'       VALUE rc.revenue_model,
   'versionNo'          VALUE rc.version_no,
   'effectiveStartDate' VALUE TO_CHAR(rc.effective_start_date, 'YYYY-MM-DD'),
   'effectiveEndDate'   VALUE TO_CHAR(rc.effective_end_date,   'YYYY-MM-DD'),
   'uom'                VALUE rc.uom,
   'estimatedRevenue'   VALUE rc.estimated_revenue,
   'contractStartDate'  VALUE TO_CHAR(rc.contract_start_date, 'YYYY-MM-DD'),
   'contractEndDate'    VALUE TO_CHAR(rc.contract_end_date,   'YYYY-MM-DD'),
   'createdBy'          VALUE rc.created_by,
   'createdOn'          VALUE rc.created_on,
   'lines'              VALUE (
     SELECT JSON_ARRAYAGG(
       JSON_OBJECT(
         'lineId'             VALUE ln.line_id,
         'lineNo'             VALUE ln.line_no,
         'itemId'             VALUE ln.item_id,
         'itemName'           VALUE (SELECT item_name FROM oc_catalogue_item WHERE item_id = ln.item_id),
         'unitId'             VALUE ln.unit_id,
         'unitName'           VALUE (SELECT unit_name FROM oc_catalogue_unit WHERE unit_id = ln.unit_id),
         'country'            VALUE ln.country,
         'signOffDefinition'  VALUE ln.sign_off_definition,
         'impact'             VALUE ln.impact,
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
               'direction'          VALUE t.direction,
               'tierNo'             VALUE t.tier_no,
               'tierLabel'          VALUE t.tier_label,
               'unitRateChangePct'  VALUE t.unit_rate_change_pct,
               'tierUnitRate'       VALUE t.tier_unit_rate,
               'tierAmount'         VALUE t.tier_amount,
               'volumeFrom'         VALUE t.volume_from,
               'volumeTo'           VALUE t.volume_to)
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

  DBMS_OUTPUT.PUT_LINE('GET :id handler recreated.');
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT [2] Recreate POST create handler (adds new header + line fields)
PROMPT ============================================================

BEGIN
  BEGIN
    ORDS.DELETE_HANDLER(p_module_name=>'oc.ratecard', p_pattern=>'create', p_method=>'POST');
    DBMS_OUTPUT.PUT_LINE('Dropped POST create handler.');
  EXCEPTION WHEN OTHERS THEN NULL;
  END;
  COMMIT;

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => 'create',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body          CLOB    := :body_text;
  l_user          VARCHAR2(100) := JSON_VALUE(l_body,'$.createdBy');
  l_rc_id         NUMBER;
  l_rc_num        VARCHAR2(40);
  l_line_id       NUMBER;
  l_eff_start     DATE   := NULL;
  l_eff_end       DATE   := NULL;
  l_cstart        DATE   := NULL;
  l_cend          DATE   := NULL;
  l_eff_start_str VARCHAR2(50) := JSON_VALUE(l_body,'$.effectiveStartDate');
  l_eff_end_str   VARCHAR2(50) := JSON_VALUE(l_body,'$.effectiveEndDate');
  l_cstart_str    VARCHAR2(50) := JSON_VALUE(l_body,'$.contractStartDate');
  l_cend_str      VARCHAR2(50) := JSON_VALUE(l_body,'$.contractEndDate');
BEGIN
  IF l_eff_start_str IS NOT NULL THEN
    l_eff_start := TO_DATE(SUBSTR(l_eff_start_str,1,10),'YYYY-MM-DD');
  END IF;
  IF l_eff_end_str IS NOT NULL THEN
    l_eff_end := TO_DATE(SUBSTR(l_eff_end_str,1,10),'YYYY-MM-DD');
  END IF;
  IF l_cstart_str IS NOT NULL THEN
    l_cstart := TO_DATE(SUBSTR(l_cstart_str,1,10),'YYYY-MM-DD');
  END IF;
  IF l_cend_str IS NOT NULL THEN
    l_cend := TO_DATE(SUBSTR(l_cend_str,1,10),'YYYY-MM-DD');
  END IF;

  INSERT INTO oc_rate_card (
    client_id, opportunity_name, opportunity_id,
    currency_code, contract_number, status, version_no, created_by,
    effective_start_date, effective_end_date, revenue_model,
    uom, estimated_revenue, contract_start_date, contract_end_date)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_body,'$.clientId')),
    JSON_VALUE(l_body,'$.opportunityName'),
    JSON_VALUE(l_body,'$.opportunityId'),
    JSON_VALUE(l_body,'$.currencyCode'),
    JSON_VALUE(l_body,'$.contractNumber'),
    'Draft', 1, l_user,
    l_eff_start, l_eff_end,
    NVL(JSON_VALUE(l_body,'$.revenueModel'),'Volume'),
    JSON_VALUE(l_body,'$.uom'),
    TO_NUMBER(JSON_VALUE(l_body,'$.estimatedRevenue')),
    l_cstart, l_cend)
  RETURNING rate_card_id, rate_card_number INTO l_rc_id, l_rc_num;

  FOR ln IN (
    SELECT *
      FROM JSON_TABLE(l_body, '$.lines[*]'
        COLUMNS (
          line_no              NUMBER         PATH '$.lineNo',
          item_id              NUMBER         PATH '$.itemId',
          unit_id              NUMBER         PATH '$.unitId',
          country              VARCHAR2(50)   PATH '$.country',
          sign_off_def         VARCHAR2(2000) PATH '$.signOffDefinition',
          impact               VARCHAR2(2000) PATH '$.impact',
          rate_type            VARCHAR2(30)   PATH '$.rateType',
          rate                 NUMBER         PATH '$.rate',
          fixed_amount         NUMBER         PATH '$.fixedAmount',
          mbg_applicable       VARCHAR2(3)    PATH '$.mbgApplicable',
          mbg_amount           NUMBER         PATH '$.mbgAmount',
          deadband_applicable  VARCHAR2(3)    PATH '$.deadbandApplicable',
          deadband_type        VARCHAR2(30)   PATH '$.deadbandType',
          baseline_volume      NUMBER         PATH '$.baselineVolume',
          upside_pct           NUMBER         PATH '$.upsidePct',
          downside_pct         NUMBER         PATH '$.downsidePct',
          arc_unit_rate        NUMBER         PATH '$.arcUnitRate',
          rrc_unit_rate        NUMBER         PATH '$.rrcUnitRate',
          revenue_calc_from    VARCHAR2(30)   PATH '$.revenueCalcFrom',
          quarterly_adhoc      VARCHAR2(3)    PATH '$.quarterlyAdhoc',
          eff_start_str        VARCHAR2(50)   PATH '$.effectiveStartDate',
          eff_end_str          VARCHAR2(50)   PATH '$.effectiveEndDate',
          slabs_json           CLOB FORMAT JSON PATH '$.slabs',
          tiers_json           CLOB FORMAT JSON PATH '$.tiers'))
  ) LOOP
    INSERT INTO oc_rate_card_line (
      rate_card_id, line_no, item_id, unit_id,
      country, sign_off_definition, impact,
      rate_type, rate, fixed_amount,
      mbg_applicable, mbg_amount,
      deadband_applicable, deadband_type,
      baseline_volume, upside_pct, downside_pct,
      arc_unit_rate, rrc_unit_rate,
      revenue_calc_from, quarterly_adhoc,
      effective_start_date, effective_end_date,
      created_by, created_on)
    VALUES (l_rc_id, ln.line_no, ln.item_id, ln.unit_id,
            ln.country, ln.sign_off_def, ln.impact,
            ln.rate_type, ln.rate, ln.fixed_amount,
            NVL(ln.mbg_applicable,'No'), ln.mbg_amount,
            NVL(ln.deadband_applicable,'No'), ln.deadband_type,
            ln.baseline_volume, ln.upside_pct, ln.downside_pct,
            ln.arc_unit_rate, ln.rrc_unit_rate,
            ln.revenue_calc_from, NVL(ln.quarterly_adhoc,'No'),
            CASE WHEN ln.eff_start_str IS NULL THEN NULL
                 ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
            CASE WHEN ln.eff_end_str   IS NULL THEN NULL
                 ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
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
             COLUMNS (direction            VARCHAR2(3)  PATH '$.direction',
                      tier_no              NUMBER       PATH '$.tierNo',
                      tier_label           VARCHAR2(30) PATH '$.tierLabel',
                      unit_rate_change_pct NUMBER       PATH '$.unitRateChangePct',
                      tier_unit_rate       NUMBER       PATH '$.tierUnitRate',
                      tier_amount          NUMBER       PATH '$.tierAmount',
                      volume_from          NUMBER       PATH '$.volumeFrom',
                      volume_to            NUMBER       PATH '$.volumeTo')) t;
    END IF;
  END LOOP;

  COMMIT;
  :status_code := 201;
  HTP.P('{"rateCardId":' || l_rc_id || ',"rateCardNumber":"' || l_rc_num || '","status":"Draft"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');

  DBMS_OUTPUT.PUT_LINE('POST create handler recreated.');
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT [3] Recreate POST :id/update handler (adds new header + line fields)
PROMPT ============================================================

BEGIN
  BEGIN
    ORDS.DELETE_HANDLER(p_module_name=>'oc.ratecard', p_pattern=>':id/update', p_method=>'POST');
    DBMS_OUTPUT.PUT_LINE('Dropped POST :id/update handler.');
  EXCEPTION WHEN OTHERS THEN NULL;
  END;
  COMMIT;

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => ':id/update',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body          CLOB    := :body_text;
  l_user          VARCHAR2(100):= JSON_VALUE(l_body,'$.createdBy');
  l_rc_id         NUMBER  := :id;
  l_prev_status   VARCHAR2(20);
  l_new_status    VARCHAR2(20);
  l_prev_version  NUMBER;
  l_new_version   NUMBER;
  l_line_id       NUMBER;
  l_eff_start_str VARCHAR2(50) := JSON_VALUE(l_body,'$.effectiveStartDate');
  l_eff_end_str   VARCHAR2(50) := JSON_VALUE(l_body,'$.effectiveEndDate');
  l_cstart_str    VARCHAR2(50) := JSON_VALUE(l_body,'$.contractStartDate');
  l_cend_str      VARCHAR2(50) := JSON_VALUE(l_body,'$.contractEndDate');
  l_eff_start     DATE := NULL;
  l_eff_end       DATE := NULL;
  l_cstart        DATE := NULL;
  l_cend          DATE := NULL;
  l_status_reset  VARCHAR2(1) := 'N';
  l_version_bump  VARCHAR2(1) := 'N';
  l_snapshot      CLOB;
BEGIN
  SELECT status, NVL(version_no,1) INTO l_prev_status, l_prev_version
    FROM oc_rate_card
   WHERE rate_card_id = l_rc_id
     FOR UPDATE;

  IF l_prev_status = 'Cancelled' THEN
    :status_code := 403;
    HTP.P('{"error":"Rate card in status Cancelled cannot be edited."}');
    RETURN;
  END IF;

  IF l_prev_status IN ('PendingL1','PendingL2','Rejected','Approved') THEN
    l_new_status   := 'PendingL1';
    l_status_reset := 'Y';
  ELSE
    l_new_status := l_prev_status;
  END IF;

  IF l_prev_status = 'Approved' THEN
    l_version_bump := 'Y';
    l_new_version  := l_prev_version + 1;
  ELSE
    l_new_version  := l_prev_version;
  END IF;

  -- Snapshot approved version before mutating
  IF l_version_bump = 'Y' THEN
    SELECT JSON_OBJECT(
             'rateCardId'         VALUE rc.rate_card_id,
             'rateCardNumber'     VALUE rc.rate_card_number,
             'versionNo'          VALUE rc.version_no,
             'status'             VALUE rc.status,
             'clientId'           VALUE rc.client_id,
             'clientName'         VALUE (SELECT customer_name FROM oc_customer WHERE customer_id = rc.client_id),
             'opportunityName'    VALUE rc.opportunity_name,
             'opportunityId'      VALUE rc.opportunity_id,
             'currencyCode'       VALUE rc.currency_code,
             'contractNumber'     VALUE rc.contract_number,
             'revenueModel'       VALUE rc.revenue_model,
             'effectiveStartDate' VALUE TO_CHAR(rc.effective_start_date,'YYYY-MM-DD'),
             'effectiveEndDate'   VALUE TO_CHAR(rc.effective_end_date,  'YYYY-MM-DD'),
             'uom'                VALUE rc.uom,
             'estimatedRevenue'   VALUE rc.estimated_revenue,
             'contractStartDate'  VALUE TO_CHAR(rc.contract_start_date,'YYYY-MM-DD'),
             'contractEndDate'    VALUE TO_CHAR(rc.contract_end_date,  'YYYY-MM-DD'),
             'createdBy'          VALUE rc.created_by,
             'createdOn'          VALUE TO_CHAR(rc.created_on,'YYYY-MM-DD"T"HH24:MI:SS'),
             'submittedBy'        VALUE rc.submitted_by,
             'submittedOn'        VALUE TO_CHAR(rc.submitted_on,'YYYY-MM-DD"T"HH24:MI:SS'),
             'l1ApprovedBy'       VALUE rc.l1_approved_by,
             'l1ApprovedOn'       VALUE TO_CHAR(rc.l1_approved_on,'YYYY-MM-DD"T"HH24:MI:SS'),
             'l2ApprovedBy'       VALUE rc.l2_approved_by,
             'l2ApprovedOn'       VALUE TO_CHAR(rc.l2_approved_on,'YYYY-MM-DD"T"HH24:MI:SS'),
             'rejectionReason'    VALUE rc.rejection_reason,
             'lines'              VALUE (
               SELECT JSON_ARRAYAGG(JSON_OBJECT(
                 'lineNo'             VALUE ln.line_no,
                 'itemId'             VALUE ln.item_id,
                 'itemName'           VALUE (SELECT item_name FROM oc_catalogue_item WHERE item_id = ln.item_id),
                 'unitId'             VALUE ln.unit_id,
                 'unitName'           VALUE (SELECT unit_name FROM oc_catalogue_unit WHERE unit_id = ln.unit_id),
                 'country'            VALUE ln.country,
                 'signOffDefinition'  VALUE ln.sign_off_definition,
                 'impact'             VALUE ln.impact,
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
                 'effectiveStartDate' VALUE TO_CHAR(ln.effective_start_date,'YYYY-MM-DD'),
                 'effectiveEndDate'   VALUE TO_CHAR(ln.effective_end_date,  'YYYY-MM-DD'),
                 'slabs'              VALUE (
                   SELECT JSON_ARRAYAGG(JSON_OBJECT(
                     'slabNo'     VALUE s.slab_no,
                     'volumeFrom' VALUE s.volume_from,
                     'volumeTo'   VALUE s.volume_to,
                     'slabRate'   VALUE s.slab_rate)
                     ORDER BY s.slab_no RETURNING CLOB)
                   FROM oc_rate_card_slab s WHERE s.line_id = ln.line_id),
                 'tiers'              VALUE (
                   SELECT JSON_ARRAYAGG(JSON_OBJECT(
                     'direction'         VALUE t.direction,
                     'tierNo'            VALUE t.tier_no,
                     'tierLabel'         VALUE t.tier_label,
                     'unitRateChangePct' VALUE t.unit_rate_change_pct,
                     'tierUnitRate'      VALUE t.tier_unit_rate,
                     'tierAmount'        VALUE t.tier_amount,
                     'volumeFrom'        VALUE t.volume_from,
                     'volumeTo'          VALUE t.volume_to)
                     ORDER BY t.direction, t.tier_no RETURNING CLOB)
                   FROM oc_rate_card_tier t WHERE t.line_id = ln.line_id))
                 ORDER BY ln.line_no RETURNING CLOB)
               FROM oc_rate_card_line ln WHERE ln.rate_card_id = rc.rate_card_id)
             RETURNING CLOB)
      INTO l_snapshot
      FROM oc_rate_card rc
     WHERE rc.rate_card_id = l_rc_id;

    INSERT INTO oc_rate_card_history (rate_card_id, version_no, snapshot_json, created_by)
    VALUES (l_rc_id, l_prev_version, l_snapshot, l_user);
  END IF;

  IF l_eff_start_str IS NOT NULL THEN l_eff_start := TO_DATE(SUBSTR(l_eff_start_str,1,10),'YYYY-MM-DD'); END IF;
  IF l_eff_end_str   IS NOT NULL THEN l_eff_end   := TO_DATE(SUBSTR(l_eff_end_str,  1,10),'YYYY-MM-DD'); END IF;
  IF l_cstart_str    IS NOT NULL THEN l_cstart    := TO_DATE(SUBSTR(l_cstart_str,   1,10),'YYYY-MM-DD'); END IF;
  IF l_cend_str      IS NOT NULL THEN l_cend      := TO_DATE(SUBSTR(l_cend_str,     1,10),'YYYY-MM-DD'); END IF;

  UPDATE oc_rate_card
     SET client_id            = TO_NUMBER(JSON_VALUE(l_body,'$.clientId')),
         opportunity_name     = JSON_VALUE(l_body,'$.opportunityName'),
         opportunity_id       = JSON_VALUE(l_body,'$.opportunityId'),
         currency_code        = JSON_VALUE(l_body,'$.currencyCode'),
         contract_number      = JSON_VALUE(l_body,'$.contractNumber'),
         revenue_model        = NVL(JSON_VALUE(l_body,'$.revenueModel'), revenue_model),
         effective_start_date = l_eff_start,
         effective_end_date   = l_eff_end,
         uom                  = JSON_VALUE(l_body,'$.uom'),
         estimated_revenue    = TO_NUMBER(JSON_VALUE(l_body,'$.estimatedRevenue')),
         contract_start_date  = l_cstart,
         contract_end_date    = l_cend,
         status               = l_new_status,
         version_no           = l_new_version,
         updated_by           = l_user,
         updated_on           = SYSTIMESTAMP,
         l1_approved_by       = CASE WHEN l_status_reset='Y' THEN NULL ELSE l1_approved_by END,
         l1_approved_on       = CASE WHEN l_status_reset='Y' THEN NULL ELSE l1_approved_on END,
         l2_approved_by       = CASE WHEN l_status_reset='Y' THEN NULL ELSE l2_approved_by END,
         l2_approved_on       = CASE WHEN l_status_reset='Y' THEN NULL ELSE l2_approved_on END,
         rejection_reason     = CASE WHEN l_status_reset='Y' THEN NULL ELSE rejection_reason END
   WHERE rate_card_id = l_rc_id;

  DELETE FROM oc_rate_card_tier
   WHERE line_id IN (SELECT line_id FROM oc_rate_card_line WHERE rate_card_id = l_rc_id);
  DELETE FROM oc_rate_card_slab
   WHERE line_id IN (SELECT line_id FROM oc_rate_card_line WHERE rate_card_id = l_rc_id);
  DELETE FROM oc_rate_card_line WHERE rate_card_id = l_rc_id;

  FOR ln IN (
    SELECT *
      FROM JSON_TABLE(l_body, '$.lines[*]'
        COLUMNS (
          line_no              NUMBER         PATH '$.lineNo',
          item_id              NUMBER         PATH '$.itemId',
          unit_id              NUMBER         PATH '$.unitId',
          country              VARCHAR2(50)   PATH '$.country',
          sign_off_def         VARCHAR2(2000) PATH '$.signOffDefinition',
          impact               VARCHAR2(2000) PATH '$.impact',
          rate_type            VARCHAR2(30)   PATH '$.rateType',
          rate                 NUMBER         PATH '$.rate',
          fixed_amount         NUMBER         PATH '$.fixedAmount',
          mbg_applicable       VARCHAR2(3)    PATH '$.mbgApplicable',
          mbg_amount           NUMBER         PATH '$.mbgAmount',
          deadband_applicable  VARCHAR2(3)    PATH '$.deadbandApplicable',
          deadband_type        VARCHAR2(30)   PATH '$.deadbandType',
          baseline_volume      NUMBER         PATH '$.baselineVolume',
          upside_pct           NUMBER         PATH '$.upsidePct',
          downside_pct         NUMBER         PATH '$.downsidePct',
          arc_unit_rate        NUMBER         PATH '$.arcUnitRate',
          rrc_unit_rate        NUMBER         PATH '$.rrcUnitRate',
          revenue_calc_from    VARCHAR2(30)   PATH '$.revenueCalcFrom',
          quarterly_adhoc      VARCHAR2(3)    PATH '$.quarterlyAdhoc',
          eff_start_str        VARCHAR2(50)   PATH '$.effectiveStartDate',
          eff_end_str          VARCHAR2(50)   PATH '$.effectiveEndDate',
          slabs_json           CLOB FORMAT JSON PATH '$.slabs',
          tiers_json           CLOB FORMAT JSON PATH '$.tiers'))
  ) LOOP
    INSERT INTO oc_rate_card_line (
      rate_card_id, line_no, item_id, unit_id,
      country, sign_off_definition, impact,
      rate_type, rate, fixed_amount,
      mbg_applicable, mbg_amount,
      deadband_applicable, deadband_type,
      baseline_volume, upside_pct, downside_pct,
      arc_unit_rate, rrc_unit_rate,
      revenue_calc_from, quarterly_adhoc,
      effective_start_date, effective_end_date,
      created_by, created_on)
    VALUES (l_rc_id, ln.line_no, ln.item_id, ln.unit_id,
            ln.country, ln.sign_off_def, ln.impact,
            ln.rate_type, ln.rate, ln.fixed_amount,
            NVL(ln.mbg_applicable,'No'), ln.mbg_amount,
            NVL(ln.deadband_applicable,'No'), ln.deadband_type,
            ln.baseline_volume, ln.upside_pct, ln.downside_pct,
            ln.arc_unit_rate, ln.rrc_unit_rate,
            ln.revenue_calc_from, NVL(ln.quarterly_adhoc,'No'),
            CASE WHEN ln.eff_start_str IS NULL THEN NULL
                 ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
            CASE WHEN ln.eff_end_str   IS NULL THEN NULL
                 ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
            l_user, SYSTIMESTAMP)
    RETURNING line_id INTO l_line_id;

    IF ln.slabs_json IS NOT NULL AND ln.slabs_json != '[]' THEN
      INSERT INTO oc_rate_card_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
      SELECT l_line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
        FROM JSON_TABLE(ln.slabs_json,'$[*]'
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
        FROM JSON_TABLE(ln.tiers_json,'$[*]'
             COLUMNS (direction            VARCHAR2(3)  PATH '$.direction',
                      tier_no              NUMBER       PATH '$.tierNo',
                      tier_label           VARCHAR2(30) PATH '$.tierLabel',
                      unit_rate_change_pct NUMBER       PATH '$.unitRateChangePct',
                      tier_unit_rate       NUMBER       PATH '$.tierUnitRate',
                      tier_amount          NUMBER       PATH '$.tierAmount',
                      volume_from          NUMBER       PATH '$.volumeFrom',
                      volume_to            NUMBER       PATH '$.volumeTo')) t;
    END IF;
  END LOOP;

  IF l_status_reset = 'Y' THEN
    INSERT INTO oc_rate_card_approval (
      rate_card_id, action, prev_status, new_status, performed_by, comments)
    VALUES (l_rc_id, 'Edit', l_prev_status, l_new_status, l_user,
            CASE WHEN l_version_bump = 'Y' THEN
              'Edited by ' || l_user || '. Saved as v' || l_new_version ||
              ' (approved v' || l_prev_version || ' preserved in history). Approval flow restarted at PendingL1.'
            ELSE
              'Edited by ' || l_user || ' while in ' || l_prev_status ||
              ' (v' || l_prev_version || '). Approval flow reset to PendingL1.'
            END);
  END IF;

  COMMIT;
  :status_code := 200;
  HTP.P('{"rateCardId":' || l_rc_id ||
        ',"prevStatus":"' || l_prev_status ||
        '","status":"' || l_new_status ||
        '","resetApproval":' || CASE WHEN l_status_reset='Y' THEN 'true' ELSE 'false' END || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');

  DBMS_OUTPUT.PUT_LINE('POST :id/update handler recreated.');
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT [4] Add GET :id/additional-info  (new endpoint)
PROMPT ============================================================

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>':id/additional-info');
    DBMS_OUTPUT.PUT_LINE('Template :id/additional-info created.');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Template :id/additional-info may already exist — continuing.');
  END;
  COMMIT;

  BEGIN
    ORDS.DELETE_HANDLER(p_module_name=>'oc.ratecard', p_pattern=>':id/additional-info', p_method=>'GET');
  EXCEPTION WHEN OTHERS THEN NULL;
  END;
  COMMIT;

  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => ':id/additional-info',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_media,
    p_source       => q'[
SELECT 'application/json',
  JSON_OBJECT(
    'rateCardId'            VALUE rc.rate_card_id,
    'flatDiscountOnsite'    VALUE rc.flat_discount_onsite,
    'flatDiscountOffshore'  VALUE rc.flat_discount_offshore,
    'volDiscountType'       VALUE NVL(rc.vol_discount_type,'Flat Rate'),
    'volFlatDiscount'       VALUE rc.vol_flat_discount,
    'volSlabEntries'        VALUE JSON_QUERY(rc.vol_slab_entries,'$'),
    'cappedHoursOnsite'     VALUE rc.capped_hours_onsite,
    'cappedHoursOffshore'   VALUE rc.capped_hours_offshore,
    'colaEntries'           VALUE JSON_QUERY(rc.cola_entries,'$'),
    'billingCapPeriod'      VALUE NVL(rc.billing_cap_period,'Month'),
    'billingCapDayAmt'      VALUE rc.billing_cap_day_amt,
    'billingCapWeekAmt'     VALUE rc.billing_cap_week_amt,
    'billingCapFortnightAmt' VALUE rc.billing_cap_fortnight_amt,
    'billingCapMonthAmt'    VALUE rc.billing_cap_month_amt,
    'billingCapYearAmt'     VALUE rc.billing_cap_year_amt,
    'overtimeApplicable'    VALUE NVL(rc.overtime_applicable,'No'),
    'shiftApplicable'       VALUE NVL(rc.shift_applicable,'No')
    RETURNING CLOB)
  FROM oc_rate_card rc
 WHERE rc.rate_card_id = :id
    ]');

  DBMS_OUTPUT.PUT_LINE('GET :id/additional-info handler created.');
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT [5] Add POST :id/save-additional-info  (new endpoint)
PROMPT ============================================================

BEGIN
  BEGIN
    ORDS.DELETE_HANDLER(p_module_name=>'oc.ratecard', p_pattern=>':id/additional-info', p_method=>'POST');
  EXCEPTION WHEN OTHERS THEN NULL;
  END;
  COMMIT;

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => ':id/additional-info',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body   CLOB   := :body_text;
  l_rc_id  NUMBER := :id;
  l_rows   NUMBER := 0;

  FUNCTION to_num(p_val VARCHAR2) RETURN NUMBER IS
  BEGIN
    RETURN TO_NUMBER(p_val);
  EXCEPTION WHEN OTHERS THEN RETURN NULL;
  END;
BEGIN
  UPDATE oc_rate_card
     SET flat_discount_onsite    = to_num(JSON_VALUE(l_body,'$.flatDiscountOnsite')),
         flat_discount_offshore  = to_num(JSON_VALUE(l_body,'$.flatDiscountOffshore')),
         vol_discount_type       = NVL(JSON_VALUE(l_body,'$.volDiscountType'),'Flat Rate'),
         vol_flat_discount       = to_num(JSON_VALUE(l_body,'$.volFlatDiscount')),
         vol_slab_entries        = JSON_QUERY(l_body,'$.volSlabEntries'),
         capped_hours_onsite     = to_num(JSON_VALUE(l_body,'$.cappedHoursOnsite')),
         capped_hours_offshore   = to_num(JSON_VALUE(l_body,'$.cappedHoursOffshore')),
         cola_entries            = JSON_QUERY(l_body,'$.colaEntries'),
         billing_cap_period      = NVL(JSON_VALUE(l_body,'$.billingCapPeriod'),'Month'),
         billing_cap_day_amt     = to_num(JSON_VALUE(l_body,'$.billingCapDayAmt')),
         billing_cap_week_amt    = to_num(JSON_VALUE(l_body,'$.billingCapWeekAmt')),
         billing_cap_fortnight_amt = to_num(JSON_VALUE(l_body,'$.billingCapFortnightAmt')),
         billing_cap_month_amt   = to_num(JSON_VALUE(l_body,'$.billingCapMonthAmt')),
         billing_cap_year_amt    = to_num(JSON_VALUE(l_body,'$.billingCapYearAmt')),
         overtime_applicable     = NVL(JSON_VALUE(l_body,'$.overtimeApplicable'),'No'),
         shift_applicable        = NVL(JSON_VALUE(l_body,'$.shiftApplicable'),'No'),
         updated_on              = SYSTIMESTAMP
   WHERE rate_card_id = l_rc_id
     AND status NOT IN ('Cancelled');

  l_rows := SQL%ROWCOUNT;

  IF l_rows = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Rate card not found or is Cancelled."}');
    RETURN;
  END IF;

  COMMIT;
  :status_code := 200;
  HTP.P('{"rateCardId":' || l_rc_id || ',"saved":true}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');

  DBMS_OUTPUT.PUT_LINE('POST :id/additional-info handler created.');
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT DONE. Verify endpoints with:
PROMPT   SELECT module_name, pattern, method
PROMPT     FROM user_ords_handlers
PROMPT    WHERE module_name = 'oc.ratecard'
PROMPT    ORDER BY pattern, method;
PROMPT ============================================================
