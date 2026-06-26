/* Copyright (c) 2025, Oracle and/or its affiliates */
/*
 * Script : 31_admin_sod_exemption.sql
 * Purpose: Let the Admin role perform the entire rate card workflow end-to-end
 *          (RC creation/submit, L1 approval, L2 approval) by exempting Admin
 *          from the Separation-of-Duties (SOD) checks.
 *
 *          Frontend already shows the New / Submit / Approve-L1 / Approve-L2
 *          buttons to Admin (main-rate-cards-page.html). The remaining blocker
 *          was the server-side SOD guard, which rejects the same person
 *          approving their own submission regardless of role:
 *            - L1 approver cannot equal submitter
 *            - L2 approver cannot equal L1 approver
 *          For Admin these checks are now skipped, so a single Admin can drive
 *          the whole chain. Non-Admin roles keep the SOD guard unchanged.
 *
 * Endpoints patched (re-defines handlers from 12_deploy_ratecard_module.sql):
 *   POST /oc/ratecards/:id/approve-l1
 *   POST /oc/ratecards/:id/approve-l2
 *
 * Deployment note:
 *   Each p_source is wrapped in REPLACE(..., 'BIND_', CHR(58)) so SQL*Plus /
 *   SQLcl never see a bare colon-variable (no SP2-0552 / ORA-17041). Oracle
 *   substitutes the CHR(58) prefix at runtime, storing the correct :varname
 *   in the ORDS handler metadata. This matches 23_oc_ownership_enforcement.sql.
 */
SET SERVEROUTPUT ON

-- ============================================================
-- 1. APPROVE-L1 handler  POST /oc/ratecards/:id/approve-l1
--    Admin is exempt from "L1 approver cannot equal submitter".
-- ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => CHR(58)||'id/approve-l1',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => REPLACE(q'~
DECLARE
  l_body       CLOB          := BIND_body_text;
  l_user       VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_comments   VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
  l_prev       VARCHAR2(20);
  l_allowed    VARCHAR2(200) := 'PendingL1';
  l_to         VARCHAR2(20)  := 'PendingL2';
  l_action     VARCHAR2(30)  := 'ApproveL1';
  l_actor_role VARCHAR2(50);
  l_sub        VARCHAR2(100);
BEGIN
  SELECT status INTO l_prev FROM oc_rate_card
    WHERE rate_card_id = BIND_id FOR UPDATE;

  IF INSTR(','||l_allowed||',' , ','||l_prev||',') = 0 THEN
    BIND_status_code := 409;
    HTP.P('{"error":"invalid transition from ' || l_prev ||
          ' via ' || l_action || '"}');
    RETURN;
  END IF;

  -- Resolve actor role for SOD exemption
  BEGIN
    SELECT role INTO l_actor_role
      FROM oc_users WHERE LOWER(email) = LOWER(l_user);
  EXCEPTION WHEN NO_DATA_FOUND THEN l_actor_role := NULL; END;

  -- SOD: L1 approver cannot equal submitter (Admin exempt)
  IF NVL(l_actor_role,'NONE') <> 'Admin' THEN
    SELECT submitted_by INTO l_sub FROM oc_rate_card WHERE rate_card_id = BIND_id;
    IF l_sub IS NOT NULL AND UPPER(l_sub) = UPPER(l_user) THEN
      BIND_status_code := 403;
      HTP.P('{"error":"SOD: L1 approver cannot equal submitter"}');
      RETURN;
    END IF;
  END IF;

  UPDATE oc_rate_card
     SET status         = l_to,
         updated_by     = l_user,
         updated_on     = SYSTIMESTAMP,
         l1_approved_by = l_user,
         l1_approved_on = SYSTIMESTAMP
   WHERE rate_card_id = BIND_id;

  INSERT INTO oc_rate_card_approval (
    rate_card_id, action, prev_status, new_status, performed_by, comments)
  VALUES (BIND_id, l_action, l_prev, l_to, l_user, l_comments);

  COMMIT;
  HTP.P('{"rateCardId":' || BIND_id || ',"prevStatus":"' || l_prev ||
        '","status":"' || l_to || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  BIND_status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
~', 'BIND_', CHR(58)));

  DBMS_OUTPUT.PUT_LINE('POST /oc/ratecards/:id/approve-l1 handler re-defined (Admin SOD exempt).');
  COMMIT;
END;
/

-- ============================================================
-- 2. APPROVE-L2 handler  POST /oc/ratecards/:id/approve-l2
--    Admin is exempt from "L2 approver cannot equal L1 approver".
-- ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => CHR(58)||'id/approve-l2',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => REPLACE(q'~
DECLARE
  l_body       CLOB          := BIND_body_text;
  l_user       VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_comments   VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
  l_prev       VARCHAR2(20);
  l_allowed    VARCHAR2(200) := 'PendingL2';
  l_to         VARCHAR2(20)  := 'Approved';
  l_action     VARCHAR2(30)  := 'ApproveL2';
  l_actor_role VARCHAR2(50);
  l_l1         VARCHAR2(100);
BEGIN
  SELECT status INTO l_prev FROM oc_rate_card
    WHERE rate_card_id = BIND_id FOR UPDATE;

  IF INSTR(','||l_allowed||',' , ','||l_prev||',') = 0 THEN
    BIND_status_code := 409;
    HTP.P('{"error":"invalid transition from ' || l_prev ||
          ' via ' || l_action || '"}');
    RETURN;
  END IF;

  -- Resolve actor role for SOD exemption
  BEGIN
    SELECT role INTO l_actor_role
      FROM oc_users WHERE LOWER(email) = LOWER(l_user);
  EXCEPTION WHEN NO_DATA_FOUND THEN l_actor_role := NULL; END;

  -- SOD: L2 approver cannot equal L1 approver (Admin exempt)
  IF NVL(l_actor_role,'NONE') <> 'Admin' THEN
    SELECT l1_approved_by INTO l_l1 FROM oc_rate_card WHERE rate_card_id = BIND_id;
    IF l_l1 IS NOT NULL AND UPPER(l_l1) = UPPER(l_user) THEN
      BIND_status_code := 403;
      HTP.P('{"error":"SOD: L2 approver cannot equal L1 approver"}');
      RETURN;
    END IF;
  END IF;

  UPDATE oc_rate_card
     SET status         = l_to,
         updated_by     = l_user,
         updated_on     = SYSTIMESTAMP,
         l2_approved_by = l_user,
         l2_approved_on = SYSTIMESTAMP
   WHERE rate_card_id = BIND_id;

  INSERT INTO oc_rate_card_approval (
    rate_card_id, action, prev_status, new_status, performed_by, comments)
  VALUES (BIND_id, l_action, l_prev, l_to, l_user, l_comments);

  COMMIT;
  HTP.P('{"rateCardId":' || BIND_id || ',"prevStatus":"' || l_prev ||
        '","status":"' || l_to || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  BIND_status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
~', 'BIND_', CHR(58)));

  DBMS_OUTPUT.PUT_LINE('POST /oc/ratecards/:id/approve-l2 handler re-defined (Admin SOD exempt).');
  COMMIT;
END;
/

PROMPT 31_admin_sod_exemption.sql applied. Admin may now create, submit, L1- and L2-approve the same rate card.
