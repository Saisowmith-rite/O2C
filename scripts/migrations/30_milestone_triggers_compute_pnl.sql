--==============================================================
-- migrations/30_milestone_triggers_compute_pnl.sql
-- O2C Platform — Recompute PNL after milestone edit/delete
--
-- Bug: Editing or deleting a milestone in the RC detail page
--      updates oc_rc_milestone but never calls compute_pnl for
--      linked estimations. The estimation gross revenue KPI
--      stays stale until the user manually saves the estimation.
--
-- Fix: Redefine PUT and DELETE milestone ORDS handlers to call
--      pkg_oc_estimation.compute_pnl for all active estimations
--      that reference this rate_card_id.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- ── PUT /oc/milestone/:rc_id/milestones/:milestone_id ────────
BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.milestone',
    p_pattern     => ':rc_id/milestones/:milestone_id'
  );
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.milestone',
    p_pattern       => ':rc_id/milestones/:milestone_id',
    p_method        => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body, '$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_rc_milestone
     SET milestone_name      = NVL(JSON_VALUE(l_body, '$.milestoneName'),    milestone_name),
         target_date         = CASE WHEN JSON_VALUE(l_body, '$.targetDate') IS NULL
                                    THEN target_date
                                    ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body, '$.targetDate'), 1, 10), 'YYYY-MM-DD')
                               END,
         fixed_amount        = NVL(TO_NUMBER(JSON_VALUE(l_body, '$.fixedAmount')),      fixed_amount),
         percent_of_total    = NVL(TO_NUMBER(JSON_VALUE(l_body, '$.percentOfTotal')),   percent_of_total),
         sign_off_definition = NVL(JSON_VALUE(l_body, '$.signOffDefinition'), sign_off_definition),
         impact              = NVL(JSON_VALUE(l_body, '$.impact'),            impact),
         accrual_status      = NVL(JSON_VALUE(l_body, '$.accrualStatus'),     accrual_status),
         updated_by          = l_user,
         updated_on          = SYSTIMESTAMP
   WHERE milestone_id = :milestone_id
     AND rate_card_id = :rc_id;

  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Milestone not found"}');
    RETURN;
  END IF;

  -- Recompute PNL for all active estimations linked to this rate card
  FOR est IN (
    SELECT estimation_id
      FROM oc_estimation
     WHERE rate_card_id = TO_NUMBER(:rc_id)
       AND status       IN ('Draft', 'PendingL1', 'PendingL2')
       AND is_latest    = 'Y'
  ) LOOP
    pkg_oc_estimation.compute_pnl(est.estimation_id, l_user);
  END LOOP;

  COMMIT;
  HTP.P('{"milestoneId":' || :milestone_id || ',"status":"updated"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~'
  );
  COMMIT;
END;
/

-- ── POST /oc/milestone/:rc_id/milestones/:milestone_id/delete ─
BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.milestone',
    p_pattern     => ':rc_id/milestones/:milestone_id/delete'
  );
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.milestone',
    p_pattern     => ':rc_id/milestones/:milestone_id/delete',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body, '$.updatedBy'), 'VBCS_USER');
BEGIN
  DELETE FROM oc_rc_milestone
   WHERE milestone_id = :milestone_id
     AND rate_card_id = :rc_id;

  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Milestone not found"}');
    RETURN;
  END IF;

  -- Recompute PNL for all active estimations linked to this rate card
  FOR est IN (
    SELECT estimation_id
      FROM oc_estimation
     WHERE rate_card_id = TO_NUMBER(:rc_id)
       AND status       IN ('Draft', 'PendingL1', 'PendingL2')
       AND is_latest    = 'Y'
  ) LOOP
    pkg_oc_estimation.compute_pnl(est.estimation_id, l_user);
  END LOOP;

  COMMIT;
  HTP.P('{"status":"deleted"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~'
  );
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT Migration 30 complete.
PROMPT Milestone PUT and DELETE handlers now call compute_pnl
PROMPT for all active estimations linked to the rate card.
PROMPT ============================================================
