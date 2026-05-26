/* Copyright (c) 2025, Oracle and/or its affiliates */
/*
 * Script : 24_fix_submit_from_pending.sql
 * Purpose: Allow submit from PendingL1 status in addition to Draft.
 *
 * Why needed:
 *   saveAndSubmitChain (frontend) saves a non-Draft card first.
 *   The update handler resets PendingL1/PendingL2/Rejected to PendingL1.
 *   The subsequent submit call must therefore also accept PendingL1 as a
 *   valid source status — restoring the original script 12 behaviour that
 *   script 23 accidentally restricted to Draft only.
 *
 * Valid transitions after this patch:
 *   Draft     -> Submit -> PendingL1   (unchanged)
 *   PendingL1 -> Submit -> PendingL1   (re-submit, resets approval cycle)
 */
SET SERVEROUTPUT ON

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

  -- Accept Draft and PendingL1 as valid source statuses
  IF l_prev NOT IN ('Draft', 'PendingL1') THEN
    BIND_status_code := 409;
    HTP.P('{"error":"invalid transition from ' || l_prev || ' via Submit"}');
    RETURN;
  END IF;

  -- Ownership check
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
     SET status           = 'PendingL1',
         updated_by       = l_user,
         updated_on       = SYSTIMESTAMP,
         submitted_by     = l_user,
         submitted_on     = SYSTIMESTAMP,
         l1_approved_by   = NULL,
         l1_approved_on   = NULL,
         l2_approved_by   = NULL,
         l2_approved_on   = NULL,
         rejection_reason = NULL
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
  DBMS_OUTPUT.PUT_LINE('POST /oc/ratecards/' || CHR(58) || 'id/submit patched — now accepts Draft and PendingL1.');
  COMMIT;
END;
/

PROMPT
PROMPT ============================================================
PROMPT  Script 24 complete. Submit now accepts Draft + PendingL1.
PROMPT ============================================================
