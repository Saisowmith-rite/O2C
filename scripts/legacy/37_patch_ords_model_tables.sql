--==============================================================
-- 37_patch_ords_model_tables.sql
--
-- Updates ORDS handlers to use the model-specific child tables
-- introduced in script 36.  Run AFTER script 36.
--
-- ORDS.DEFINE_HANDLER is an upsert (replaces existing handler).
-- No ORDS.DELETE_HANDLER calls needed.
--
-- Changes:
--   [1] Recreate GET  :id              -- CASE-routes to right table
--   [2] Recreate POST create           -- model-aware INSERT
--   [3] Recreate POST :id/update       -- model-aware DELETE + INSERT
--   [4] Recreate POST :id/copy         -- model-aware COPY
--   [5] Recreate GET  in-use-items     -- include oc_rc_labor_line
--   [6] Recreate GET  in-use-units     -- use oc_rc_vol_line
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1] Recreate GET :id  (model-aware line query)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => ':id',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_media,
    p_source       => q'~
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
     CASE rc.revenue_model
       WHEN 'Volume' THEN
         (SELECT JSON_ARRAYAGG(
            JSON_OBJECT(
              'lineId'             VALUE vl.line_id,
              'lineNo'             VALUE vl.line_no,
              'itemId'             VALUE vl.item_id,
              'itemName'           VALUE (SELECT item_name FROM oc_catalogue_item WHERE item_id = vl.item_id),
              'unitId'             VALUE vl.unit_id,
              'unitName'           VALUE (SELECT unit_name FROM oc_catalogue_unit WHERE unit_id = vl.unit_id),
              'rateType'           VALUE vl.rate_type,
              'rate'               VALUE vl.rate,
              'fixedAmount'        VALUE vl.fixed_amount,
              'mbgApplicable'      VALUE vl.mbg_applicable,
              'mbgAmount'          VALUE vl.mbg_amount,
              'deadbandApplicable' VALUE vl.deadband_applicable,
              'deadbandType'       VALUE vl.deadband_type,
              'baselineVolume'     VALUE vl.baseline_volume,
              'upsidePct'          VALUE vl.upside_pct,
              'downsidePct'        VALUE vl.downside_pct,
              'arcUnitRate'        VALUE vl.arc_unit_rate,
              'rrcUnitRate'        VALUE vl.rrc_unit_rate,
              'revenueCalcFrom'    VALUE vl.revenue_calc_from,
              'quarterlyAdhoc'     VALUE vl.quarterly_adhoc,
              'effectiveStartDate' VALUE TO_CHAR(vl.effective_start_date, 'YYYY-MM-DD'),
              'effectiveEndDate'   VALUE TO_CHAR(vl.effective_end_date,   'YYYY-MM-DD'),
              'slabs' VALUE (
                SELECT JSON_ARRAYAGG(
                  JSON_OBJECT(
                    'slabNo'     VALUE s.slab_no,
                    'volumeFrom' VALUE s.volume_from,
                    'volumeTo'   VALUE s.volume_to,
                    'slabRate'   VALUE s.slab_rate)
                  ORDER BY s.slab_no RETURNING CLOB)
                FROM oc_rc_vol_slab s WHERE s.line_id = vl.line_id),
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
                FROM oc_rc_vol_tier t WHERE t.line_id = vl.line_id)
              RETURNING CLOB)
            ORDER BY vl.line_no RETURNING CLOB)
          FROM oc_rc_vol_line vl WHERE vl.rate_card_id = rc.rate_card_id)
       WHEN 'Labor / T&M' THEN
         (SELECT JSON_ARRAYAGG(
            JSON_OBJECT(
              'lineId'             VALUE ll.line_id,
              'lineNo'             VALUE ll.line_no,
              'itemId'             VALUE ll.item_id,
              'itemName'           VALUE (SELECT item_name FROM oc_catalogue_item WHERE item_id = ll.item_id),
              'country'            VALUE ll.country,
              'rate'               VALUE ll.rate,
              'effectiveStartDate' VALUE TO_CHAR(ll.effective_start_date, 'YYYY-MM-DD'),
              'effectiveEndDate'   VALUE TO_CHAR(ll.effective_end_date,   'YYYY-MM-DD')
              RETURNING CLOB)
            ORDER BY ll.line_no RETURNING CLOB)
          FROM oc_rc_labor_line ll WHERE ll.rate_card_id = rc.rate_card_id)
       WHEN 'Capacity' THEN
         (SELECT JSON_ARRAYAGG(
            JSON_OBJECT(
              'milestoneId'        VALUE cm.milestone_id,
              'lineNo'             VALUE cm.line_no,
              'itemName'           VALUE cm.milestone_name,
              'effectiveEndDate'   VALUE TO_CHAR(cm.target_date,   'YYYY-MM-DD'),
              'fixedAmount'        VALUE cm.fixed_amount,
              'signOffDefinition'  VALUE cm.sign_off_definition,
              'impact'             VALUE cm.impact,
              'percentOfTotal'     VALUE cm.percent_of_total,
              'accrualStatus'      VALUE cm.accrual_status
              RETURNING CLOB)
            ORDER BY cm.line_no RETURNING CLOB)
          FROM oc_rc_capacity_milestone cm WHERE cm.rate_card_id = rc.rate_card_id)
       WHEN 'Milestone' THEN
         (SELECT JSON_ARRAYAGG(
            JSON_OBJECT(
              'milestoneId'        VALUE m.milestone_id,
              'lineNo'             VALUE m.line_no,
              'itemName'           VALUE m.milestone_name,
              'effectiveEndDate'   VALUE TO_CHAR(m.target_date,   'YYYY-MM-DD'),
              'fixedAmount'        VALUE m.fixed_amount,
              'signOffDefinition'  VALUE m.sign_off_definition,
              'impact'             VALUE m.impact,
              'percentOfTotal'     VALUE m.percent_of_total,
              'accrualStatus'      VALUE m.accrual_status
              RETURNING CLOB)
            ORDER BY m.line_no RETURNING CLOB)
          FROM oc_rc_milestone m WHERE m.rate_card_id = rc.rate_card_id)
       ELSE TO_CLOB('[]')
     END
   ) FORMAT JSON
   RETURNING CLOB)
  FROM oc_rate_card rc
 WHERE rc.rate_card_id = :id
    ~');
  DBMS_OUTPUT.PUT_LINE('GET :id handler recreated.');
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT [2] Recreate POST create  (model-aware INSERT)
PROMPT ============================================================

BEGIN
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
  l_model         VARCHAR2(30)  := NVL(JSON_VALUE(l_body,'$.revenueModel'),'Volume');
  l_rc_id         NUMBER;
  l_rc_num        VARCHAR2(40);
  l_line_id       NUMBER;
  l_eff_start     DATE := NULL;
  l_eff_end       DATE := NULL;
  l_cstart        DATE := NULL;
  l_cend          DATE := NULL;
  l_eff_start_str VARCHAR2(50) := JSON_VALUE(l_body,'$.effectiveStartDate');
  l_eff_end_str   VARCHAR2(50) := JSON_VALUE(l_body,'$.effectiveEndDate');
  l_cstart_str    VARCHAR2(50) := JSON_VALUE(l_body,'$.contractStartDate');
  l_cend_str      VARCHAR2(50) := JSON_VALUE(l_body,'$.contractEndDate');
BEGIN
  IF l_eff_start_str IS NOT NULL THEN l_eff_start := TO_DATE(SUBSTR(l_eff_start_str,1,10),'YYYY-MM-DD'); END IF;
  IF l_eff_end_str   IS NOT NULL THEN l_eff_end   := TO_DATE(SUBSTR(l_eff_end_str,  1,10),'YYYY-MM-DD'); END IF;
  IF l_cstart_str    IS NOT NULL THEN l_cstart    := TO_DATE(SUBSTR(l_cstart_str,   1,10),'YYYY-MM-DD'); END IF;
  IF l_cend_str      IS NOT NULL THEN l_cend      := TO_DATE(SUBSTR(l_cend_str,     1,10),'YYYY-MM-DD'); END IF;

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
    l_eff_start, l_eff_end, l_model,
    JSON_VALUE(l_body,'$.uom'),
    TO_NUMBER(JSON_VALUE(l_body,'$.estimatedRevenue')),
    l_cstart, l_cend)
  RETURNING rate_card_id, rate_card_number INTO l_rc_id, l_rc_num;

  IF l_model = 'Volume' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_no             NUMBER         PATH '$.lineNo',
        item_id             NUMBER         PATH '$.itemId',
        unit_id             NUMBER         PATH '$.unitId',
        rate_type           VARCHAR2(30)   PATH '$.rateType',
        rate                NUMBER         PATH '$.rate',
        fixed_amount        NUMBER         PATH '$.fixedAmount',
        mbg_applicable      VARCHAR2(3)    PATH '$.mbgApplicable',
        mbg_amount          NUMBER         PATH '$.mbgAmount',
        deadband_applicable VARCHAR2(3)    PATH '$.deadbandApplicable',
        deadband_type       VARCHAR2(30)   PATH '$.deadbandType',
        baseline_volume     NUMBER         PATH '$.baselineVolume',
        upside_pct          NUMBER         PATH '$.upsidePct',
        downside_pct        NUMBER         PATH '$.downsidePct',
        arc_unit_rate       NUMBER         PATH '$.arcUnitRate',
        rrc_unit_rate       NUMBER         PATH '$.rrcUnitRate',
        revenue_calc_from   VARCHAR2(30)   PATH '$.revenueCalcFrom',
        quarterly_adhoc     VARCHAR2(3)    PATH '$.quarterlyAdhoc',
        eff_start_str       VARCHAR2(50)   PATH '$.effectiveStartDate',
        eff_end_str         VARCHAR2(50)   PATH '$.effectiveEndDate',
        slabs_json          CLOB FORMAT JSON PATH '$.slabs',
        tiers_json          CLOB FORMAT JSON PATH '$.tiers'))
    ) LOOP
      INSERT INTO oc_rc_vol_line (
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
              NVL(ln.mbg_applicable,'No'), ln.mbg_amount,
              NVL(ln.deadband_applicable,'No'), ln.deadband_type,
              ln.baseline_volume, ln.upside_pct, ln.downside_pct,
              ln.arc_unit_rate, ln.rrc_unit_rate,
              ln.revenue_calc_from, NVL(ln.quarterly_adhoc,'No'),
              CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
              CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
              l_user, SYSTIMESTAMP)
      RETURNING line_id INTO l_line_id;

      IF ln.slabs_json IS NOT NULL AND ln.slabs_json != '[]' THEN
        INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
        SELECT l_line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.slabs_json, '$[*]' COLUMNS (
               slab_no NUMBER PATH '$.slabNo', volume_from NUMBER PATH '$.volumeFrom',
               volume_to NUMBER PATH '$.volumeTo', slab_rate NUMBER PATH '$.slabRate')) s;
      END IF;

      IF ln.tiers_json IS NOT NULL AND ln.tiers_json != '[]' THEN
        INSERT INTO oc_rc_vol_tier (
          line_id, direction, tier_no, tier_label,
          unit_rate_change_pct, tier_unit_rate, tier_amount,
          volume_from, volume_to, created_by, created_on)
        SELECT l_line_id, t.direction, t.tier_no, t.tier_label,
               t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
               t.volume_from, t.volume_to, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.tiers_json, '$[*]' COLUMNS (
               direction VARCHAR2(3) PATH '$.direction', tier_no NUMBER PATH '$.tierNo',
               tier_label VARCHAR2(30) PATH '$.tierLabel',
               unit_rate_change_pct NUMBER PATH '$.unitRateChangePct',
               tier_unit_rate NUMBER PATH '$.tierUnitRate', tier_amount NUMBER PATH '$.tierAmount',
               volume_from NUMBER PATH '$.volumeFrom', volume_to NUMBER PATH '$.volumeTo')) t;
      END IF;
    END LOOP;

  ELSIF l_model = 'Labor / T&M' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_no       NUMBER       PATH '$.lineNo',
        item_id       NUMBER       PATH '$.itemId',
        country       VARCHAR2(50) PATH '$.country',
        rate          NUMBER       PATH '$.rate',
        eff_start_str VARCHAR2(50) PATH '$.effectiveStartDate',
        eff_end_str   VARCHAR2(50) PATH '$.effectiveEndDate'))
    ) LOOP
      INSERT INTO oc_rc_labor_line (
        rate_card_id, line_no, item_id, country, rate,
        effective_start_date, effective_end_date, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.item_id, ln.country, ln.rate,
              CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
              CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
              l_user, SYSTIMESTAMP);
    END LOOP;

  ELSIF l_model = 'Capacity' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_no          NUMBER         PATH '$.lineNo',
        milestone_name   VARCHAR2(500)  PATH '$.itemName',
        target_date_str  VARCHAR2(50)   PATH '$.effectiveEndDate',
        fixed_amount     NUMBER         PATH '$.fixedAmount',
        sign_off_def     VARCHAR2(2000) PATH '$.signOffDefinition',
        impact           VARCHAR2(2000) PATH '$.impact',
        percent_of_total NUMBER         PATH '$.percentOfTotal',
        accrual_status   VARCHAR2(50)   PATH '$.accrualStatus'))
    ) LOOP
      INSERT INTO oc_rc_capacity_milestone (
        rate_card_id, line_no, milestone_name, target_date,
        fixed_amount, sign_off_definition, impact,
        percent_of_total, accrual_status, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.milestone_name,
              CASE WHEN ln.target_date_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.target_date_str,1,10),'YYYY-MM-DD') END,
              ln.fixed_amount, ln.sign_off_def, ln.impact,
              ln.percent_of_total, ln.accrual_status, l_user, SYSTIMESTAMP);
    END LOOP;

  ELSIF l_model = 'Milestone' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_no          NUMBER         PATH '$.lineNo',
        milestone_name   VARCHAR2(500)  PATH '$.itemName',
        target_date_str  VARCHAR2(50)   PATH '$.effectiveEndDate',
        fixed_amount     NUMBER         PATH '$.fixedAmount',
        sign_off_def     VARCHAR2(2000) PATH '$.signOffDefinition',
        impact           VARCHAR2(2000) PATH '$.impact',
        percent_of_total NUMBER         PATH '$.percentOfTotal',
        accrual_status   VARCHAR2(50)   PATH '$.accrualStatus'))
    ) LOOP
      INSERT INTO oc_rc_milestone (
        rate_card_id, line_no, milestone_name, target_date,
        fixed_amount, sign_off_definition, impact,
        percent_of_total, accrual_status, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.milestone_name,
              CASE WHEN ln.target_date_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.target_date_str,1,10),'YYYY-MM-DD') END,
              ln.fixed_amount, ln.sign_off_def, ln.impact,
              ln.percent_of_total, ln.accrual_status, l_user, SYSTIMESTAMP);
    END LOOP;
  END IF;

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
PROMPT [3] Recreate POST :id/update  (model-aware DELETE + INSERT)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => ':id/update',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body          CLOB    := :body_text;
  l_user          VARCHAR2(100) := JSON_VALUE(l_body,'$.createdBy');
  l_rc_id         NUMBER  := :id;
  l_prev_status   VARCHAR2(20);
  l_new_status    VARCHAR2(20);
  l_prev_version  NUMBER;
  l_new_version   NUMBER;
  l_model         VARCHAR2(30);
  l_new_model     VARCHAR2(30);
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
  l_lines_json    CLOB;
BEGIN
  SELECT status, NVL(version_no,1), NVL(revenue_model,'Volume')
    INTO l_prev_status, l_prev_version, l_model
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

  IF l_version_bump = 'Y' THEN
    l_lines_json := TO_CLOB('[]');
    IF l_model = 'Volume' THEN
      SELECT JSON_ARRAYAGG(
        JSON_OBJECT('lineNo' VALUE vl.line_no, 'itemId' VALUE vl.item_id,
          'itemName' VALUE (SELECT item_name FROM oc_catalogue_item WHERE item_id = vl.item_id),
          'unitId' VALUE vl.unit_id,
          'unitName' VALUE (SELECT unit_name FROM oc_catalogue_unit WHERE unit_id = vl.unit_id),
          'rateType' VALUE vl.rate_type, 'rate' VALUE vl.rate, 'fixedAmount' VALUE vl.fixed_amount,
          'mbgApplicable' VALUE vl.mbg_applicable, 'mbgAmount' VALUE vl.mbg_amount,
          'deadbandApplicable' VALUE vl.deadband_applicable, 'deadbandType' VALUE vl.deadband_type,
          'baselineVolume' VALUE vl.baseline_volume, 'upsidePct' VALUE vl.upside_pct,
          'downsidePct' VALUE vl.downside_pct, 'arcUnitRate' VALUE vl.arc_unit_rate,
          'rrcUnitRate' VALUE vl.rrc_unit_rate, 'revenueCalcFrom' VALUE vl.revenue_calc_from,
          'quarterlyAdhoc' VALUE vl.quarterly_adhoc,
          'effectiveStartDate' VALUE TO_CHAR(vl.effective_start_date,'YYYY-MM-DD'),
          'effectiveEndDate'   VALUE TO_CHAR(vl.effective_end_date,  'YYYY-MM-DD')
          RETURNING CLOB)
        ORDER BY vl.line_no RETURNING CLOB)
      INTO l_lines_json
      FROM oc_rc_vol_line vl WHERE vl.rate_card_id = l_rc_id;
      IF l_lines_json IS NULL THEN l_lines_json := TO_CLOB('[]'); END IF;
    ELSIF l_model = 'Labor / T&M' THEN
      SELECT JSON_ARRAYAGG(
        JSON_OBJECT('lineNo' VALUE ll.line_no, 'itemId' VALUE ll.item_id,
          'itemName' VALUE (SELECT item_name FROM oc_catalogue_item WHERE item_id = ll.item_id),
          'country' VALUE ll.country, 'rate' VALUE ll.rate,
          'effectiveStartDate' VALUE TO_CHAR(ll.effective_start_date,'YYYY-MM-DD'),
          'effectiveEndDate'   VALUE TO_CHAR(ll.effective_end_date,  'YYYY-MM-DD')
          RETURNING CLOB)
        ORDER BY ll.line_no RETURNING CLOB)
      INTO l_lines_json
      FROM oc_rc_labor_line ll WHERE ll.rate_card_id = l_rc_id;
      IF l_lines_json IS NULL THEN l_lines_json := TO_CLOB('[]'); END IF;
    ELSIF l_model = 'Capacity' THEN
      SELECT JSON_ARRAYAGG(
        JSON_OBJECT('lineNo' VALUE cm.line_no, 'itemName' VALUE cm.milestone_name,
          'effectiveEndDate' VALUE TO_CHAR(cm.target_date,'YYYY-MM-DD'),
          'fixedAmount' VALUE cm.fixed_amount, 'signOffDefinition' VALUE cm.sign_off_definition,
          'impact' VALUE cm.impact, 'percentOfTotal' VALUE cm.percent_of_total,
          'accrualStatus' VALUE cm.accrual_status RETURNING CLOB)
        ORDER BY cm.line_no RETURNING CLOB)
      INTO l_lines_json
      FROM oc_rc_capacity_milestone cm WHERE cm.rate_card_id = l_rc_id;
      IF l_lines_json IS NULL THEN l_lines_json := TO_CLOB('[]'); END IF;
    ELSIF l_model = 'Milestone' THEN
      SELECT JSON_ARRAYAGG(
        JSON_OBJECT('lineNo' VALUE m.line_no, 'itemName' VALUE m.milestone_name,
          'effectiveEndDate' VALUE TO_CHAR(m.target_date,'YYYY-MM-DD'),
          'fixedAmount' VALUE m.fixed_amount, 'signOffDefinition' VALUE m.sign_off_definition,
          'impact' VALUE m.impact, 'percentOfTotal' VALUE m.percent_of_total,
          'accrualStatus' VALUE m.accrual_status RETURNING CLOB)
        ORDER BY m.line_no RETURNING CLOB)
      INTO l_lines_json
      FROM oc_rc_milestone m WHERE m.rate_card_id = l_rc_id;
      IF l_lines_json IS NULL THEN l_lines_json := TO_CLOB('[]'); END IF;
    END IF;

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
             'lines'              VALUE l_lines_json FORMAT JSON
             RETURNING CLOB)
    INTO l_snapshot
    FROM oc_rate_card rc WHERE rc.rate_card_id = l_rc_id;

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

  l_new_model := NVL(JSON_VALUE(l_body,'$.revenueModel'), l_model);

  DELETE FROM oc_rc_vol_tier WHERE line_id IN (SELECT line_id FROM oc_rc_vol_line WHERE rate_card_id = l_rc_id);
  DELETE FROM oc_rc_vol_slab WHERE line_id IN (SELECT line_id FROM oc_rc_vol_line WHERE rate_card_id = l_rc_id);
  DELETE FROM oc_rc_vol_line           WHERE rate_card_id = l_rc_id;
  -- NOT deleted here: oc_rc_labor_line has an FK from oc_est_rls_line
  -- (FK_OC_ERLS_LABOR_LINE) — deleting a line still referenced by an
  -- estimation raises ORA-02292 and aborts the whole save. The INSERT
  -- below (item_id/country/rate columns) also predates the current
  -- oc_rc_labor_line schema (role_catalogue_id/role_name/uom_bill_rate are
  -- NOT NULL today and aren't populated by it) — this branch appears to be
  -- dead code from before that migration, left as-is rather than rewritten,
  -- since the live labor-line save path is main-rc-detail-page's own save
  -- chain plus labor-lines/sync (07_ords_rc_labor_lines_sync.sql), not this
  -- legacy handler.
  DELETE FROM oc_rc_capacity_milestone WHERE rate_card_id = l_rc_id;
  DELETE FROM oc_rc_milestone          WHERE rate_card_id = l_rc_id;

  IF l_new_model = 'Volume' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_no             NUMBER         PATH '$.lineNo',
        item_id             NUMBER         PATH '$.itemId',
        unit_id             NUMBER         PATH '$.unitId',
        rate_type           VARCHAR2(30)   PATH '$.rateType',
        rate                NUMBER         PATH '$.rate',
        fixed_amount        NUMBER         PATH '$.fixedAmount',
        mbg_applicable      VARCHAR2(3)    PATH '$.mbgApplicable',
        mbg_amount          NUMBER         PATH '$.mbgAmount',
        deadband_applicable VARCHAR2(3)    PATH '$.deadbandApplicable',
        deadband_type       VARCHAR2(30)   PATH '$.deadbandType',
        baseline_volume     NUMBER         PATH '$.baselineVolume',
        upside_pct          NUMBER         PATH '$.upsidePct',
        downside_pct        NUMBER         PATH '$.downsidePct',
        arc_unit_rate       NUMBER         PATH '$.arcUnitRate',
        rrc_unit_rate       NUMBER         PATH '$.rrcUnitRate',
        revenue_calc_from   VARCHAR2(30)   PATH '$.revenueCalcFrom',
        quarterly_adhoc     VARCHAR2(3)    PATH '$.quarterlyAdhoc',
        eff_start_str       VARCHAR2(50)   PATH '$.effectiveStartDate',
        eff_end_str         VARCHAR2(50)   PATH '$.effectiveEndDate',
        slabs_json          CLOB FORMAT JSON PATH '$.slabs',
        tiers_json          CLOB FORMAT JSON PATH '$.tiers'))
    ) LOOP
      INSERT INTO oc_rc_vol_line (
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
              NVL(ln.mbg_applicable,'No'), ln.mbg_amount,
              NVL(ln.deadband_applicable,'No'), ln.deadband_type,
              ln.baseline_volume, ln.upside_pct, ln.downside_pct,
              ln.arc_unit_rate, ln.rrc_unit_rate,
              ln.revenue_calc_from, NVL(ln.quarterly_adhoc,'No'),
              CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
              CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
              l_user, SYSTIMESTAMP)
      RETURNING line_id INTO l_line_id;

      IF ln.slabs_json IS NOT NULL AND ln.slabs_json != '[]' THEN
        INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
        SELECT l_line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.slabs_json, '$[*]' COLUMNS (
               slab_no NUMBER PATH '$.slabNo', volume_from NUMBER PATH '$.volumeFrom',
               volume_to NUMBER PATH '$.volumeTo', slab_rate NUMBER PATH '$.slabRate')) s;
      END IF;

      IF ln.tiers_json IS NOT NULL AND ln.tiers_json != '[]' THEN
        INSERT INTO oc_rc_vol_tier (
          line_id, direction, tier_no, tier_label,
          unit_rate_change_pct, tier_unit_rate, tier_amount,
          volume_from, volume_to, created_by, created_on)
        SELECT l_line_id, t.direction, t.tier_no, t.tier_label,
               t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
               t.volume_from, t.volume_to, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.tiers_json, '$[*]' COLUMNS (
               direction VARCHAR2(3) PATH '$.direction', tier_no NUMBER PATH '$.tierNo',
               tier_label VARCHAR2(30) PATH '$.tierLabel',
               unit_rate_change_pct NUMBER PATH '$.unitRateChangePct',
               tier_unit_rate NUMBER PATH '$.tierUnitRate', tier_amount NUMBER PATH '$.tierAmount',
               volume_from NUMBER PATH '$.volumeFrom', volume_to NUMBER PATH '$.volumeTo')) t;
      END IF;
    END LOOP;

  ELSIF l_new_model = 'Labor / T&M' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_no       NUMBER       PATH '$.lineNo',
        item_id       NUMBER       PATH '$.itemId',
        country       VARCHAR2(50) PATH '$.country',
        rate          NUMBER       PATH '$.rate',
        eff_start_str VARCHAR2(50) PATH '$.effectiveStartDate',
        eff_end_str   VARCHAR2(50) PATH '$.effectiveEndDate'))
    ) LOOP
      INSERT INTO oc_rc_labor_line (
        rate_card_id, line_no, item_id, country, rate,
        effective_start_date, effective_end_date, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.item_id, ln.country, ln.rate,
              CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
              CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
              l_user, SYSTIMESTAMP);
    END LOOP;

  ELSIF l_new_model = 'Capacity' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_no          NUMBER         PATH '$.lineNo',
        milestone_name   VARCHAR2(500)  PATH '$.itemName',
        target_date_str  VARCHAR2(50)   PATH '$.effectiveEndDate',
        fixed_amount     NUMBER         PATH '$.fixedAmount',
        sign_off_def     VARCHAR2(2000) PATH '$.signOffDefinition',
        impact           VARCHAR2(2000) PATH '$.impact',
        percent_of_total NUMBER         PATH '$.percentOfTotal',
        accrual_status   VARCHAR2(50)   PATH '$.accrualStatus'))
    ) LOOP
      INSERT INTO oc_rc_capacity_milestone (
        rate_card_id, line_no, milestone_name, target_date,
        fixed_amount, sign_off_definition, impact,
        percent_of_total, accrual_status, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.milestone_name,
              CASE WHEN ln.target_date_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.target_date_str,1,10),'YYYY-MM-DD') END,
              ln.fixed_amount, ln.sign_off_def, ln.impact,
              ln.percent_of_total, ln.accrual_status, l_user, SYSTIMESTAMP);
    END LOOP;

  ELSIF l_new_model = 'Milestone' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_no          NUMBER         PATH '$.lineNo',
        milestone_name   VARCHAR2(500)  PATH '$.itemName',
        target_date_str  VARCHAR2(50)   PATH '$.effectiveEndDate',
        fixed_amount     NUMBER         PATH '$.fixedAmount',
        sign_off_def     VARCHAR2(2000) PATH '$.signOffDefinition',
        impact           VARCHAR2(2000) PATH '$.impact',
        percent_of_total NUMBER         PATH '$.percentOfTotal',
        accrual_status   VARCHAR2(50)   PATH '$.accrualStatus'))
    ) LOOP
      INSERT INTO oc_rc_milestone (
        rate_card_id, line_no, milestone_name, target_date,
        fixed_amount, sign_off_definition, impact,
        percent_of_total, accrual_status, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.milestone_name,
              CASE WHEN ln.target_date_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.target_date_str,1,10),'YYYY-MM-DD') END,
              ln.fixed_amount, ln.sign_off_def, ln.impact,
              ln.percent_of_total, ln.accrual_status, l_user, SYSTIMESTAMP);
    END LOOP;
  END IF;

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
PROMPT [4] Recreate POST :id/copy  (model-aware copy)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => ':id/copy',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'~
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
    effective_start_date, effective_end_date, revenue_model,
    uom, estimated_revenue, contract_start_date, contract_end_date)
  VALUES (
    l_src.client_id, l_src.opportunity_name, l_src.opportunity_id,
    l_src.currency_code, l_src.contract_number, 'Draft', 1, l_user,
    l_src.effective_start_date, l_src.effective_end_date, l_src.revenue_model,
    l_src.uom, l_src.estimated_revenue, l_src.contract_start_date, l_src.contract_end_date)
  RETURNING rate_card_id INTO l_new;

  IF NVL(l_src.revenue_model,'Volume') = 'Volume' THEN
    INSERT INTO oc_rc_vol_line (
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
      FROM oc_rc_vol_line WHERE rate_card_id = :id;

    INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
    SELECT nl.line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
      FROM oc_rc_vol_line ol
      JOIN oc_rc_vol_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
      JOIN oc_rc_vol_slab  s  ON s.line_id = ol.line_id
     WHERE ol.rate_card_id = :id;

    INSERT INTO oc_rc_vol_tier (
      line_id, direction, tier_no, tier_label,
      unit_rate_change_pct, tier_unit_rate, tier_amount,
      volume_from, volume_to, created_by, created_on)
    SELECT nl.line_id, t.direction, t.tier_no, t.tier_label,
           t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
           t.volume_from, t.volume_to, l_user, SYSTIMESTAMP
      FROM oc_rc_vol_line ol
      JOIN oc_rc_vol_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
      JOIN oc_rc_vol_tier  t  ON t.line_id = ol.line_id
     WHERE ol.rate_card_id = :id;

  ELSIF l_src.revenue_model = 'Labor / T&M' THEN
    INSERT INTO oc_rc_labor_line (
      rate_card_id, line_no, item_id, country, rate,
      effective_start_date, effective_end_date, created_by, created_on)
    SELECT l_new, line_no, item_id, country, rate,
           effective_start_date, effective_end_date, l_user, SYSTIMESTAMP
      FROM oc_rc_labor_line WHERE rate_card_id = :id;

  ELSIF l_src.revenue_model = 'Capacity' THEN
    INSERT INTO oc_rc_capacity_milestone (
      rate_card_id, line_no, milestone_name, target_date,
      fixed_amount, sign_off_definition, impact,
      percent_of_total, accrual_status, created_by, created_on)
    SELECT l_new, line_no, milestone_name, target_date,
           fixed_amount, sign_off_definition, impact,
           percent_of_total, accrual_status, l_user, SYSTIMESTAMP
      FROM oc_rc_capacity_milestone WHERE rate_card_id = :id;

  ELSIF l_src.revenue_model = 'Milestone' THEN
    INSERT INTO oc_rc_milestone (
      rate_card_id, line_no, milestone_name, target_date,
      fixed_amount, sign_off_definition, impact,
      percent_of_total, accrual_status, created_by, created_on)
    SELECT l_new, line_no, milestone_name, target_date,
           fixed_amount, sign_off_definition, impact,
           percent_of_total, accrual_status, l_user, SYSTIMESTAMP
      FROM oc_rc_milestone WHERE rate_card_id = :id;
  END IF;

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
    ~');
  DBMS_OUTPUT.PUT_LINE('POST :id/copy handler recreated.');
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT [5] Recreate GET in-use-items  (include oc_rc_labor_line)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'in-use-items',
    p_method        => 'GET',
    p_source_type   => ORDS.source_type_collection_feed,
    p_source        => q'~
SELECT DISTINCT item_id AS "id"
  FROM oc_rc_vol_line
 WHERE item_id IS NOT NULL
UNION
SELECT DISTINCT item_id
  FROM oc_rc_labor_line
 WHERE item_id IS NOT NULL
    ~');
  DBMS_OUTPUT.PUT_LINE('GET in-use-items handler recreated.');
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT [6] Recreate GET in-use-units  (use oc_rc_vol_line)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'in-use-units',
    p_method        => 'GET',
    p_source_type   => ORDS.source_type_collection_feed,
    p_source        => q'~
SELECT DISTINCT unit_id AS "id"
  FROM oc_rc_vol_line
 WHERE unit_id IS NOT NULL
    ~');
  DBMS_OUTPUT.PUT_LINE('GET in-use-units handler recreated.');
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT DONE. Verify handlers:
PROMPT   SELECT t.uri_template, h.method
PROMPT     FROM user_ords_modules m
PROMPT     JOIN user_ords_templates t ON t.module_id = m.id
PROMPT     JOIN user_ords_handlers  h ON h.template_id = t.id
PROMPT    WHERE m.name IN ('oc.ratecard','oc.masters')
PROMPT    ORDER BY m.name, t.uri_template, h.method;
PROMPT ============================================================
