--==============================================================
-- core/ords/05_ords_milestone.sql
-- O2C Platform — Milestone ORDS Module (oc.milestone)
--
-- Base path: /oc/milestone/
-- Endpoints:
--   GET   :rc_id/milestones                    → list lines for a rate card
--   POST  :rc_id/milestones/create             → add milestone line (auto line_no)
--   PUT   :rc_id/milestones/:milestone_id      → partial update (404 if absent)
--   POST  :rc_id/milestones/:milestone_id/delete → delete line (404 if absent)
--
-- Shared by both Milestone (FPP) and Capacity (FCP) revenue models.
-- Full rebuild (DELETE_MODULE first).
-- Depends on: models/milestone/01_tables.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.milestone'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.milestone',
    p_base_path      => '/oc/milestone/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Milestone/Capacity model — milestone line items.'
  );
  COMMIT;
END;
/


-- ── GET /oc/milestone/:rc_id/milestones ──────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.milestone', p_pattern => ':rc_id/milestones');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.milestone', p_pattern => ':rc_id/milestones', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT m.milestone_id,
             m.rate_card_id,
             m.line_no,
             m.milestone_name,
             TO_CHAR(m.target_date, 'YYYY-MM-DD') AS target_date,
             m.fixed_amount,
             m.percent_of_total,
             m.sign_off_definition,
             m.impact,
             m.accrual_status,
             m.created_by,
             TO_CHAR(m.created_on, 'YYYY-MM-DD"T"HH24:MI:SS') AS created_on,
             m.updated_by,
             TO_CHAR(m.updated_on, 'YYYY-MM-DD"T"HH24:MI:SS') AS updated_on
        FROM oc_rc_milestone m
       WHERE m.rate_card_id = :rc_id
       ORDER BY m.line_no
    ]');
  COMMIT;
END;
/


-- ── POST /oc/milestone/:rc_id/milestones/create ──────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.milestone', p_pattern => ':rc_id/milestones/create');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.milestone', p_pattern => ':rc_id/milestones/create', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body        CLOB   := :body_text;
  l_id          NUMBER;
  l_next_no     NUMBER;
BEGIN
  SELECT NVL(MAX(line_no), 0) + 1 INTO l_next_no
    FROM oc_rc_milestone WHERE rate_card_id = :rc_id;

  INSERT INTO oc_rc_milestone (
    rate_card_id, line_no, milestone_name, target_date,
    fixed_amount, percent_of_total,
    sign_off_definition, impact,
    accrual_status, created_by)
  VALUES (
    :rc_id,
    l_next_no,
    JSON_VALUE(l_body, '$.milestoneName'),
    CASE WHEN JSON_VALUE(l_body, '$.targetDate') IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body, '$.targetDate'), 1, 10), 'YYYY-MM-DD') END,
    TO_NUMBER(JSON_VALUE(l_body, '$.fixedAmount')),
    TO_NUMBER(JSON_VALUE(l_body, '$.percentOfTotal')),
    JSON_VALUE(l_body, '$.signOffDefinition'),
    JSON_VALUE(l_body, '$.impact'),
    NVL(JSON_VALUE(l_body, '$.accrualStatus'), 'Pending'),
    NVL(JSON_VALUE(l_body, '$.createdBy'), 'VBCS_USER'))
  RETURNING milestone_id INTO l_id;

  COMMIT;
  :status_code := 201;
  HTP.P('{"milestoneId":' || l_id || ',"lineNo":' || l_next_no || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── PUT /oc/milestone/:rc_id/milestones/:milestone_id ────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.milestone', p_pattern => ':rc_id/milestones/:milestone_id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.milestone', p_pattern => ':rc_id/milestones/:milestone_id', p_method => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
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
         updated_by          = NVL(JSON_VALUE(l_body, '$.updatedBy'),         'VBCS_USER'),
         updated_on          = SYSTIMESTAMP
   WHERE milestone_id = :milestone_id
     AND rate_card_id = :rc_id;

  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Milestone not found"}');
  ELSE
    COMMIT;
    HTP.P('{"milestoneId":' || :milestone_id || ',"status":"updated"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── POST /oc/milestone/:rc_id/milestones/:milestone_id/delete ─
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.milestone',
                       p_pattern     => ':rc_id/milestones/:milestone_id/delete');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.milestone',
    p_pattern     => ':rc_id/milestones/:milestone_id/delete',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
BEGIN
  DELETE FROM oc_rc_milestone
   WHERE milestone_id = :milestone_id
     AND rate_card_id = :rc_id;

  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Milestone not found"}');
  ELSE
    COMMIT;
    HTP.P('{"status":"deleted"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ]');
  COMMIT;
END;
/


PROMPT >> core/ords/05_ords_milestone.sql complete.
PROMPT >> Module: oc.milestone  Base path: /oc/milestone/
PROMPT >> Endpoints: GET/POST milestones, PUT milestone, POST milestone/delete
