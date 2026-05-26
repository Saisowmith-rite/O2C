/* Copyright (c) 2025, Oracle and/or its affiliates */
/*
 * Script : 23_oc_ownership_enforcement.sql
 * Purpose: Add server-side ownership enforcement to rate card mutating endpoints.
 *          Only the creator or an Admin can update, submit, or cancel a rate card.
 *          Frontend restrictions (hide buttons) are UX only — this is the real guard.
 *
 * Endpoints patched:
 *   POST /oc/ratecards/:id/update  (re-defines handler from 20_oc_ratecard_update.sql)
 *   POST /oc/ratecards/:id/submit  (re-defines handler from 12_deploy_ratecard_module.sql)
 *   POST /oc/ratecards/:id/cancel  (re-defines handler from 12_deploy_ratecard_module.sql)
 *
 * Rules enforced:
 *   - LOWER(oc_rate_card.created_by) = LOWER(acting user)  -> allowed
 *   - oc_users.role = 'Admin' for acting user              -> allowed
 *   - Everything else                                       -> HTTP 403
 *
 * Approve-L1, Approve-L2, Reject handlers are NOT touched here; those are
 * role-based (Rate Card Approver / Finance) and governed by SOD checks already
 * present in the original script.
 *
 * Deployment note:
 *   Each p_source is wrapped in REPLACE(..., 'BIND_', CHR(58)).
 *   This means :id / :body_text / :status_code are written as
 *   BIND_id / BIND_body_text / BIND_status_code in the source text,
 *   so SQL*Plus and SQLcl never see a bare colon-variable and do not
 *   raise SP2-0552 or ORA-17041. Oracle replaces the prefix at runtime,
 *   storing the correct :varname in the ORDS handler metadata.
 */
SET SERVEROUTPUT ON

-- ============================================================
-- 1. UPDATE handler  POST /oc/ratecards/:id/update
-- ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => CHR(58)||'id/update',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => REPLACE(q'~
DECLARE
  l_body          CLOB    := BIND_body_text;
  l_user          VARCHAR2(100) := JSON_VALUE(l_body,'$.createdBy');
  l_rc_id         NUMBER  := BIND_id;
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
  l_owner         VARCHAR2(100);
  l_actor_role    VARCHAR2(50);
BEGIN
  -- Lock the row; read current status, version, and creator
  SELECT status, NVL(version_no,1), created_by
    INTO l_prev_status, l_prev_version, l_owner
    FROM oc_rate_card
   WHERE rate_card_id = l_rc_id
     FOR UPDATE;

  -- Ownership check: only creator or Admin may edit
  BEGIN
    SELECT role INTO l_actor_role
      FROM oc_users WHERE LOWER(email) = LOWER(l_user);
  EXCEPTION WHEN NO_DATA_FOUND THEN l_actor_role := NULL; END;

  IF (l_owner IS NULL OR l_user IS NULL OR LOWER(l_owner) <> LOWER(l_user))
     AND NVL(l_actor_role,'NONE') <> 'Admin' THEN
    BIND_status_code := 403;
    HTP.P('{"error":"You do not have permission to modify this rate card."}');
    RETURN;
  END IF;

  -- Cancelled is terminal
  IF l_prev_status = 'Cancelled' THEN
    BIND_status_code := 403;
    HTP.P('{"error":"Rate card in status Cancelled cannot be edited."}');
    RETURN;
  END IF;

  -- Decide new status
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

  -- Snapshot current record to history (Approved edits only)
  IF l_version_bump = 'Y' THEN
    SELECT JSON_OBJECT(
             'rateCardId'         VALUE rc.rate_card_id,
             'rateCardNumber'     VALUE rc.rate_card_number,
             'versionNo'          VALUE rc.version_no,
             'status'             VALUE rc.status,
             'clientId'           VALUE rc.client_id,
             'clientName'         VALUE rc.client_name,
             'opportunityName'    VALUE rc.opportunity_name,
             'opportunityId'      VALUE rc.opportunity_id,
             'currencyCode'       VALUE rc.currency_code,
             'contractNumber'     VALUE rc.contract_number,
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
                 'effectiveStartDate' VALUE TO_CHAR(ln.effective_start_date,'YYYY-MM-DD'),
                 'effectiveEndDate'   VALUE TO_CHAR(ln.effective_end_date,  'YYYY-MM-DD'),
                 'slabs' VALUE (
                   SELECT JSON_ARRAYAGG(JSON_OBJECT(
                     'slabNo'     VALUE s.slab_no,
                     'volumeFrom' VALUE s.volume_from,
                     'volumeTo'   VALUE s.volume_to,
                     'slabRate'   VALUE s.slab_rate)
                     ORDER BY s.slab_no RETURNING CLOB)
                   FROM oc_rate_card_slab s WHERE s.line_id = ln.line_id),
                 'tiers' VALUE (
                   SELECT JSON_ARRAYAGG(JSON_OBJECT(
                     'direction'          VALUE t.direction,
                     'tierNo'             VALUE t.tier_no,
                     'tierLabel'          VALUE t.tier_label,
                     'unitRateChangePct'  VALUE t.unit_rate_change_pct,
                     'tierUnitRate'       VALUE t.tier_unit_rate,
                     'tierAmount'         VALUE t.tier_amount,
                     'volumeFrom'         VALUE t.volume_from,
                     'volumeTo'           VALUE t.volume_to)
                     ORDER BY t.direction, t.tier_no RETURNING CLOB)
                   FROM oc_rate_card_tier t WHERE t.line_id = ln.line_id))
                 ORDER BY ln.line_no RETURNING CLOB)
               FROM oc_rate_card_line ln WHERE ln.rate_card_id = rc.rate_card_id)
             RETURNING CLOB)
      INTO l_snapshot
      FROM oc_rate_card rc WHERE rc.rate_card_id = l_rc_id;

    INSERT INTO oc_rate_card_history (rate_card_id, version_no, snapshot_json, created_by)
    VALUES (l_rc_id, l_prev_version, l_snapshot, l_user);
  END IF;

  IF l_eff_start_str IS NOT NULL THEN
    l_eff_start := TO_DATE(SUBSTR(l_eff_start_str,1,10),'YYYY-MM-DD');
  END IF;
  IF l_eff_end_str IS NOT NULL THEN
    l_eff_end := TO_DATE(SUBSTR(l_eff_end_str,1,10),'YYYY-MM-DD');
  END IF;

  UPDATE oc_rate_card
     SET client_id            = TO_NUMBER(JSON_VALUE(l_body,'$.clientId')),
         client_name          = JSON_VALUE(l_body,'$.clientName'),
         opportunity_name     = JSON_VALUE(l_body,'$.opportunityName'),
         opportunity_id       = JSON_VALUE(l_body,'$.opportunityId'),
         currency_code        = JSON_VALUE(l_body,'$.currencyCode'),
         contract_number      = JSON_VALUE(l_body,'$.contractNumber'),
         effective_start_date = l_eff_start,
         effective_end_date   = l_eff_end,
         status               = l_new_status,
         version_no           = l_new_version,
         updated_by           = l_user,
         updated_on           = SYSTIMESTAMP,
         l1_approved_by   = CASE WHEN l_status_reset='Y' THEN NULL ELSE l1_approved_by   END,
         l1_approved_on   = CASE WHEN l_status_reset='Y' THEN NULL ELSE l1_approved_on   END,
         l2_approved_by   = CASE WHEN l_status_reset='Y' THEN NULL ELSE l2_approved_by   END,
         l2_approved_on   = CASE WHEN l_status_reset='Y' THEN NULL ELSE l2_approved_on   END,
         rejection_reason = CASE WHEN l_status_reset='Y' THEN NULL ELSE rejection_reason END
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
          line_no             NUMBER        PATH '$.lineNo',
          item_id             NUMBER        PATH '$.itemId',
          item_name           VARCHAR2(150) PATH '$.itemName',
          unit_id             NUMBER        PATH '$.unitId',
          unit_name           VARCHAR2(100) PATH '$.unitName',
          rate_type           VARCHAR2(30)  PATH '$.rateType',
          rate                NUMBER        PATH '$.rate',
          fixed_amount        NUMBER        PATH '$.fixedAmount',
          mbg_applicable      VARCHAR2(3)   PATH '$.mbgApplicable',
          mbg_amount          NUMBER        PATH '$.mbgAmount',
          deadband_applicable VARCHAR2(3)   PATH '$.deadbandApplicable',
          deadband_type       VARCHAR2(30)  PATH '$.deadbandType',
          baseline_volume     NUMBER        PATH '$.baselineVolume',
          upside_pct          NUMBER        PATH '$.upsidePct',
          downside_pct        NUMBER        PATH '$.downsidePct',
          arc_unit_rate       NUMBER        PATH '$.arcUnitRate',
          rrc_unit_rate       NUMBER        PATH '$.rrcUnitRate',
          revenue_calc_from   VARCHAR2(30)  PATH '$.revenueCalcFrom',
          quarterly_adhoc     VARCHAR2(3)   PATH '$.quarterlyAdhoc',
          eff_start_str       VARCHAR2(50)  PATH '$.effectiveStartDate',
          eff_end_str         VARCHAR2(50)  PATH '$.effectiveEndDate',
          slabs_json          CLOB FORMAT JSON PATH '$.slabs',
          tiers_json          CLOB FORMAT JSON PATH '$.tiers'))
  ) LOOP
    INSERT INTO oc_rate_card_line (
      rate_card_id, line_no, item_id, item_name, unit_id, unit_name,
      rate_type, rate, fixed_amount,
      mbg_applicable, mbg_amount,
      deadband_applicable, deadband_type,
      baseline_volume, upside_pct, downside_pct,
      arc_unit_rate, rrc_unit_rate,
      revenue_calc_from, quarterly_adhoc,
      effective_start_date, effective_end_date)
    VALUES (l_rc_id, ln.line_no, ln.item_id, ln.item_name, ln.unit_id, ln.unit_name,
            ln.rate_type, ln.rate, ln.fixed_amount,
            ln.mbg_applicable, ln.mbg_amount,
            ln.deadband_applicable, ln.deadband_type,
            ln.baseline_volume, ln.upside_pct, ln.downside_pct,
            ln.arc_unit_rate, ln.rrc_unit_rate,
            ln.revenue_calc_from, ln.quarterly_adhoc,
            CASE WHEN ln.eff_start_str IS NULL THEN NULL
                 ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
            CASE WHEN ln.eff_end_str   IS NULL THEN NULL
                 ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END)
    RETURNING line_id INTO l_line_id;

    IF ln.slabs_json IS NOT NULL AND ln.slabs_json != '[]' THEN
      INSERT INTO oc_rate_card_slab (line_id, slab_no, volume_from, volume_to, slab_rate)
      SELECT l_line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate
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
        volume_from, volume_to)
      SELECT l_line_id, t.direction, t.tier_no, t.tier_label,
             t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
             t.volume_from, t.volume_to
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
  BIND_status_code := 200;
  HTP.P('{"rateCardId":' || l_rc_id ||
        ',"prevStatus":"' || l_prev_status ||
        '","status":"' || l_new_status ||
        '","prevVersion":' || l_prev_version ||
        ',"versionNo":' || l_new_version ||
        ',"resetApproval":' || CASE WHEN l_status_reset='Y' THEN 'true' ELSE 'false' END ||
        '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  BIND_status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
~', 'BIND_', CHR(58)));
  DBMS_OUTPUT.PUT_LINE('POST /oc/ratecards/' || CHR(58) || 'id/update patched with ownership check.');
  COMMIT;
END;
/

-- ============================================================
-- 2. SUBMIT handler  POST /oc/ratecards/:id/submit
-- ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => CHR(58)||'id/submit',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => REPLACE(q'~
DECLARE
  l_id         NUMBER        := BIND_id;
  l_body       CLOB          := BIND_body_text;
  l_user       VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_comments   VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
  l_prev       VARCHAR2(20);
  l_owner      VARCHAR2(100);
  l_actor_role VARCHAR2(50);
BEGIN
  SELECT status, created_by INTO l_prev, l_owner
    FROM oc_rate_card WHERE rate_card_id = l_id FOR UPDATE;

  IF l_prev != 'Draft' THEN
    BIND_status_code := 409;
    HTP.P('{"error":"invalid transition from ' || l_prev || ' via Submit"}');
    RETURN;
  END IF;

  BEGIN
    SELECT role INTO l_actor_role
      FROM oc_users WHERE LOWER(email) = LOWER(l_user);
  EXCEPTION WHEN NO_DATA_FOUND THEN l_actor_role := NULL; END;

  IF (l_owner IS NULL OR l_user IS NULL OR LOWER(l_owner) <> LOWER(l_user))
     AND NVL(l_actor_role,'NONE') <> 'Admin' THEN
    BIND_status_code := 403;
    HTP.P('{"error":"You do not have permission to submit this rate card."}');
    RETURN;
  END IF;

  UPDATE oc_rate_card
     SET status       = 'PendingL1',
         updated_by   = l_user,
         updated_on   = SYSTIMESTAMP,
         submitted_by = l_user,
         submitted_on = SYSTIMESTAMP
   WHERE rate_card_id = l_id;

  INSERT INTO oc_rate_card_approval (
    rate_card_id, action, prev_status, new_status, performed_by, comments)
  VALUES (l_id, 'Submit', l_prev, 'PendingL1', l_user, l_comments);

  COMMIT;
  HTP.P('{"rateCardId":' || l_id ||
        ',"prevStatus":"' || l_prev ||
        '","status":"PendingL1"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  BIND_status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
~', 'BIND_', CHR(58)));
  DBMS_OUTPUT.PUT_LINE('POST /oc/ratecards/' || CHR(58) || 'id/submit patched with ownership check.');
  COMMIT;
END;
/

-- ============================================================
-- 3. CANCEL handler  POST /oc/ratecards/:id/cancel
-- ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => CHR(58)||'id/cancel',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => REPLACE(q'~
DECLARE
  l_id         NUMBER        := BIND_id;
  l_body       CLOB          := BIND_body_text;
  l_user       VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_comments   VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
  l_prev       VARCHAR2(20);
  l_owner      VARCHAR2(100);
  l_actor_role VARCHAR2(50);
  l_allowed    CONSTANT VARCHAR2(200) := 'Draft,PendingL1,PendingL2,Approved,Rejected';
BEGIN
  SELECT status, created_by INTO l_prev, l_owner
    FROM oc_rate_card WHERE rate_card_id = l_id FOR UPDATE;

  IF INSTR(','||l_allowed||',',','||l_prev||',') = 0 THEN
    BIND_status_code := 409;
    HTP.P('{"error":"invalid transition from ' || l_prev || ' via Cancel"}');
    RETURN;
  END IF;

  BEGIN
    SELECT role INTO l_actor_role
      FROM oc_users WHERE LOWER(email) = LOWER(l_user);
  EXCEPTION WHEN NO_DATA_FOUND THEN l_actor_role := NULL; END;

  IF (l_owner IS NULL OR l_user IS NULL OR LOWER(l_owner) <> LOWER(l_user))
     AND NVL(l_actor_role,'NONE') <> 'Admin' THEN
    BIND_status_code := 403;
    HTP.P('{"error":"You do not have permission to cancel this rate card."}');
    RETURN;
  END IF;

  UPDATE oc_rate_card
     SET status       = 'Cancelled',
         updated_by   = l_user,
         updated_on   = SYSTIMESTAMP,
         cancelled_by = l_user,
         cancelled_on = SYSTIMESTAMP
   WHERE rate_card_id = l_id;

  INSERT INTO oc_rate_card_approval (
    rate_card_id, action, prev_status, new_status, performed_by, comments)
  VALUES (l_id, 'Cancel', l_prev, 'Cancelled', l_user, l_comments);

  COMMIT;
  HTP.P('{"rateCardId":' || l_id ||
        ',"prevStatus":"' || l_prev ||
        '","status":"Cancelled"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  BIND_status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
~', 'BIND_', CHR(58)));
  DBMS_OUTPUT.PUT_LINE('POST /oc/ratecards/' || CHR(58) || 'id/cancel patched with ownership check.');
  COMMIT;
END;
/

PROMPT
PROMPT ============================================================
PROMPT  Script 23 complete.
PROMPT  Ownership enforcement active on: update, submit, cancel
PROMPT  Approve-L1, Approve-L2, Reject: unchanged (role-based)
PROMPT ============================================================
