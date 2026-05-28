/* Copyright (c) 2025, Oracle and/or its affiliates */
/*
 * Script: 20_oc_ratecard_update.sql
 * Purpose: Add POST /oc/ratecards/:id/update handler with version snapshotting
 *
 * Rules:
 *   - Current status = 'Cancelled'  -> 403 (not editable)
 *   - Current status = 'Draft'      -> stays 'Draft' (no snapshot, no reset)
 *   - Current status in ('PendingL1','PendingL2','Rejected')
 *       -> reset status = 'PendingL1', clear L1/L2 approval columns,
 *          insert audit row (action='Edit'); NO version snapshot
 *          (in-flight cards aren't yet a committed version)
 *   - Current status = 'Approved'
 *       -> snapshot current full record to oc_rate_card_history with the
 *          current version_no, bump version_no, reset status = 'PendingL1',
 *          clear L1/L2 approval columns, insert audit row (action='Edit')
 *
 * Auditability:
 *   - oc_rate_card_history.snapshot_json preserves every prior *approved*
 *     version (full header + lines + slabs + tiers as JSON)
 *   - oc_rate_card_approval records every transition (Submit/ApproveL1/
 *     ApproveL2/Reject/Cancel/Copy/Edit) with actor, timestamp, comments
 *
 * The body payload mirrors the /create endpoint; the handler wipes existing
 * lines/slabs/tiers and re-inserts from the payload.
 */
SET SERVEROUTPUT ON

-- Extend action check constraint to allow 'Edit' audit rows
DECLARE
  e_not_found EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_not_found, -2443);  -- constraint does not exist
BEGIN
  BEGIN
    EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card_approval DROP CONSTRAINT chk_oc_rca_action';
  EXCEPTION WHEN e_not_found THEN NULL;
  END;
  EXECUTE IMMEDIATE q'[ALTER TABLE oc_rate_card_approval ADD CONSTRAINT chk_oc_rca_action
    CHECK (action IN ('Submit','ApproveL1','ApproveL2','Reject','Cancel','Copy','Edit'))]';
  DBMS_OUTPUT.PUT_LINE('chk_oc_rca_action extended to include Edit.');
END;
/

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>':id/update');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => ':id/update',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => q'~
DECLARE
  l_body          CLOB := :body_text;
  l_user          VARCHAR2(100):= JSON_VALUE(l_body,'$.createdBy');
  l_rc_id         NUMBER := :id;
  l_prev_status   VARCHAR2(20);
  l_new_status    VARCHAR2(20);
  l_prev_version  NUMBER;
  l_new_version   NUMBER;
  l_line_id       NUMBER;
  l_eff_start_str VARCHAR2(50) := JSON_VALUE(l_body,'$.effectiveStartDate');
  l_eff_end_str   VARCHAR2(50) := JSON_VALUE(l_body,'$.effectiveEndDate');
  l_eff_start     DATE := NULL;
  l_eff_end       DATE := NULL;
  l_status_reset  VARCHAR2(1) := 'N';
  l_version_bump  VARCHAR2(1) := 'N';
  l_snapshot      CLOB;
BEGIN
  -- Lock the row and read the current status + version
  SELECT status, NVL(version_no,1) INTO l_prev_status, l_prev_version
    FROM oc_rate_card
   WHERE rate_card_id = l_rc_id
     FOR UPDATE;

  -- Cancelled is terminal, no edits
  IF l_prev_status = 'Cancelled' THEN
    :status_code := 403;
    HTP.P('{"error":"Rate card in status Cancelled cannot be edited."}');
    RETURN;
  END IF;

  -- Decide new status: non-Draft edits reset the approval flow
  IF l_prev_status IN ('PendingL1','PendingL2','Rejected','Approved') THEN
    l_new_status := 'PendingL1';
    l_status_reset := 'Y';
  ELSE
    l_new_status := l_prev_status;  -- Draft stays Draft
  END IF;

  -- Only Approved edits create a new version (snapshot + bump).
  -- In-flight edits (PendingL1/L2/Rejected) reset status but keep version_no.
  IF l_prev_status = 'Approved' THEN
    l_version_bump := 'Y';
    l_new_version  := l_prev_version + 1;
  ELSE
    l_new_version  := l_prev_version;
  END IF;

  -- ── Snapshot current record to history BEFORE any mutation ──
  -- (only when editing an Approved card — in-flight edits don't snapshot)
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
             'effectiveEndDate'   VALUE TO_CHAR(rc.effective_end_date,'YYYY-MM-DD'),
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

  IF l_eff_start_str IS NOT NULL THEN
    l_eff_start := TO_DATE(SUBSTR(l_eff_start_str, 1, 10), 'YYYY-MM-DD');
  END IF;
  IF l_eff_end_str IS NOT NULL THEN
    l_eff_end := TO_DATE(SUBSTR(l_eff_end_str, 1, 10), 'YYYY-MM-DD');
  END IF;

  -- Update header; bump version and clear approvals if resetting
  UPDATE oc_rate_card
     SET client_id            = TO_NUMBER(JSON_VALUE(l_body,'$.clientId')),
         opportunity_name     = JSON_VALUE(l_body,'$.opportunityName'),
         opportunity_id       = JSON_VALUE(l_body,'$.opportunityId'),
         currency_code        = JSON_VALUE(l_body,'$.currencyCode'),
         contract_number      = JSON_VALUE(l_body,'$.contractNumber'),
         revenue_model        = NVL(JSON_VALUE(l_body,'$.revenueModel'), revenue_model),
         effective_start_date = l_eff_start,
         effective_end_date   = l_eff_end,
         status               = l_new_status,
         version_no           = l_new_version,
         updated_by           = l_user,
         updated_on           = SYSTIMESTAMP,
         submitted_by         = CASE WHEN l_status_reset = 'Y' THEN l_user ELSE submitted_by END,
         submitted_on         = CASE WHEN l_status_reset = 'Y' THEN SYSTIMESTAMP ELSE submitted_on END,
         l1_approved_by       = CASE WHEN l_status_reset = 'Y' THEN NULL ELSE l1_approved_by END,
         l1_approved_on       = CASE WHEN l_status_reset = 'Y' THEN NULL ELSE l1_approved_on END,
         l2_approved_by       = CASE WHEN l_status_reset = 'Y' THEN NULL ELSE l2_approved_by END,
         l2_approved_on       = CASE WHEN l_status_reset = 'Y' THEN NULL ELSE l2_approved_on END,
         rejection_reason     = CASE WHEN l_status_reset = 'Y' THEN NULL ELSE rejection_reason END
   WHERE rate_card_id = l_rc_id;

  -- Wipe child rows (cascade order: tiers -> slabs -> lines)
  DELETE FROM oc_rate_card_tier
   WHERE line_id IN (SELECT line_id FROM oc_rate_card_line WHERE rate_card_id = l_rc_id);

  DELETE FROM oc_rate_card_slab
   WHERE line_id IN (SELECT line_id FROM oc_rate_card_line WHERE rate_card_id = l_rc_id);

  DELETE FROM oc_rate_card_line WHERE rate_card_id = l_rc_id;

  -- Re-insert lines/slabs/tiers from payload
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

  -- Audit row when approval flow was reset
  IF l_status_reset = 'Y' THEN
    INSERT INTO oc_rate_card_approval (
      rate_card_id, action, prev_status, new_status, performed_by, comments)
    VALUES (l_rc_id, 'Edit', l_prev_status, l_new_status, l_user,
            CASE WHEN l_version_bump = 'Y' THEN
              'Edited by ' || l_user || '. Saved as v' || l_new_version ||
              ' (approved v' || l_prev_version ||
              ' preserved in version history). Approval flow restarted at PendingL1.'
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
        '","prevVersion":' || l_prev_version ||
        ',"versionNo":' || l_new_version ||
        ',"resetApproval":' || CASE WHEN l_status_reset = 'Y' THEN 'true' ELSE 'false' END ||
        '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');

  DBMS_OUTPUT.PUT_LINE('POST /oc/ratecards/:id/update handler created.');
  COMMIT;
END;
/
