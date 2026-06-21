--==============================================================
-- scripts/migrations/20_ords_opportunities.sql
-- Add RATE_CARD_ID to OC_OPPORTUNITIES_MASTER
-- Deploy ORDS handlers for oc.masters / opportunities
--
--   GET    /oc/masters/opportunities
--   POST   /oc/masters/opportunities
--   PUT    /oc/masters/opportunities/:opportunity_id
--   DELETE /oc/masters/opportunities/:opportunity_id
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT -- Step 1: Add RATE_CARD_ID column (idempotent)
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_opportunities_master ADD (rate_card_id NUMBER)';
  DBMS_OUTPUT.PUT_LINE('  rate_card_id column added.');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1430 THEN
      DBMS_OUTPUT.PUT_LINE('  rate_card_id column already exists — skipped.');
    ELSE
      RAISE;
    END IF;
END;
/
COMMIT;
/


PROMPT -- Step 2: ORDS templates + handlers for opportunities

BEGIN
  -- Template: opportunities (collection)
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'opportunities');
  EXCEPTION WHEN OTHERS THEN NULL; END;

  -- GET /oc/masters/opportunities
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'opportunities',
    p_method        => 'GET',
    p_source_type   => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source        => q'[
SELECT opportunity_id, opportunity_name, client_id, status, rate_card_id,
       created_by, created_on, updated_by, updated_on
  FROM oc_opportunities_master
 ORDER BY created_on DESC]');

  -- POST /oc/masters/opportunities
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'opportunities',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'[
DECLARE
  l_body   CLOB   := :body_text;
  l_id     NUMBER;
  l_rc_id  NUMBER := TO_NUMBER(JSON_VALUE(l_body,'$.rateCardId'));
BEGIN
  INSERT INTO oc_opportunities_master
    (opportunity_name, client_id, status, rate_card_id, created_by, created_on)
  VALUES (
    JSON_VALUE(l_body,'$.opportunityName'),
    TO_NUMBER(JSON_VALUE(l_body,'$.clientId')),
    NVL(JSON_VALUE(l_body,'$.status'),'Open'),
    l_rc_id,
    JSON_VALUE(l_body,'$.createdBy'),
    SYSTIMESTAMP)
  RETURNING opportunity_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"opportunityId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;]');
  COMMIT;
END;
/


BEGIN
  -- Template: opportunities/:opportunity_id (single record)
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'opportunities/:opportunity_id');
  EXCEPTION WHEN OTHERS THEN NULL; END;

  -- PUT /oc/masters/opportunities/:opportunity_id
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'opportunities/:opportunity_id',
    p_method        => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'[
DECLARE
  l_body   CLOB         := :body_text;
  l_name   VARCHAR2(800):= JSON_VALUE(l_body,'$.opportunityName');
  l_cid    NUMBER       := TO_NUMBER(JSON_VALUE(l_body,'$.clientId'));
  l_status VARCHAR2(20) := JSON_VALUE(l_body,'$.status');
  l_rc_id  NUMBER       := TO_NUMBER(JSON_VALUE(l_body,'$.rateCardId'));
  l_upd_by VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.updatedBy'),'VBCS_USER');
BEGIN
  UPDATE oc_opportunities_master
     SET opportunity_name = NVL(l_name,   opportunity_name),
         client_id        = NVL(l_cid,    client_id),
         status           = NVL(l_status, status),
         rate_card_id     = NVL(l_rc_id,  rate_card_id),
         updated_by       = l_upd_by,
         updated_on       = SYSTIMESTAMP
   WHERE opportunity_id   = :opportunity_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Not found"}');
  ELSE
    COMMIT;
    HTP.P('{"opportunityId":' || :opportunity_id || '}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;]');

  -- DELETE /oc/masters/opportunities/:opportunity_id
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'opportunities/:opportunity_id',
    p_method        => 'DELETE',
    p_source_type   => ORDS.source_type_plsql,
    p_source        => q'[
DECLARE
  l_rc_count  NUMBER := 0;
  l_est_count NUMBER := 0;
BEGIN
  SELECT COUNT(*) INTO l_rc_count
    FROM oc_rate_card
   WHERE opportunity_id = :opportunity_id;

  SELECT COUNT(*) INTO l_est_count
    FROM oc_estimation
   WHERE opportunity_id = :opportunity_id;

  IF l_rc_count > 0 OR l_est_count > 0 THEN
    :status_code := 409;
    HTP.P('{"error":"Cannot delete — referenced by ' || l_rc_count ||
          ' rate card(s) and ' || l_est_count || ' estimation(s)."}');
    RETURN;
  END IF;

  DELETE FROM oc_opportunities_master WHERE opportunity_id = :opportunity_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Not found"}');
  ELSE
    COMMIT;
    :status_code := 204;
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;]');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT Verify
PROMPT ============================================================

SELECT t.uri_template, h.method
  FROM user_ords_templates t
  JOIN user_ords_handlers  h ON h.template_id = t.id
  JOIN user_ords_modules   m ON m.id = t.module_id
 WHERE m.name = 'oc.masters'
   AND t.uri_template LIKE '%opportunit%'
 ORDER BY t.uri_template, h.method;

PROMPT >> 20_ords_opportunities.sql complete.
