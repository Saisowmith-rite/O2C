--==============================================================
-- migrations/59_opportunity_dates.sql
-- O2C Platform — Opportunity Start/End Date on the Opportunity Master
--
-- Adds OPPORTUNITY_START_DATE / OPPORTUNITY_END_DATE to
-- oc_opportunities_master and threads them through the oc.masters
-- opportunities GET / POST / PUT handlers (APEX-free, HTP.P).
--
-- Idempotent. Depends on: migrations/32 (opportunity handlers, opportunity_code).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT -- [1] add date columns (ignore if they already exist)
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_opportunities_master ADD (opportunity_start_date DATE, opportunity_end_date DATE)';
  DBMS_OUTPUT.PUT_LINE('  opportunity_start_date / opportunity_end_date added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN DBMS_OUTPUT.PUT_LINE('  date columns already exist — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT -- [2] GET /oc/masters/opportunities — include the dates
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'opportunities'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'opportunities',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source         => q'[
SELECT opportunity_id, opportunity_code, opportunity_name, client_id, status, rate_card_id,
       TO_CHAR(opportunity_start_date,'YYYY-MM-DD') AS opportunity_start_date,
       TO_CHAR(opportunity_end_date,'YYYY-MM-DD')   AS opportunity_end_date,
       created_by, created_on, updated_by, updated_on
  FROM oc_opportunities_master
 ORDER BY created_on DESC]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('  GET oc.masters/opportunities updated (dates).');
END;
/

PROMPT -- [3] POST /oc/masters/opportunities — accept the dates
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.masters', p_pattern => 'opportunities', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  v_body  CLOB          := :body_text;
  v_name  VARCHAR2(200) := TRIM(JSON_VALUE(v_body, '$.opportunityName'));
  v_cid   NUMBER        := TO_NUMBER(JSON_VALUE(v_body, '$.clientId'));
  v_st    VARCHAR2(20)  := NVL(JSON_VALUE(v_body, '$.status'), 'Open');
  v_by    VARCHAR2(100) := NVL(JSON_VALUE(v_body, '$.createdBy'), 'SYSTEM');
  v_start DATE          := TO_DATE(JSON_VALUE(v_body, '$.opportunityStartDate'), 'YYYY-MM-DD');
  v_end   DATE          := TO_DATE(JSON_VALUE(v_body, '$.opportunityEndDate'),   'YYYY-MM-DD');
  v_id    NUMBER;
BEGIN
  IF v_name IS NULL THEN
    :status_code := 400; HTP.P('{"error":"opportunityName is required"}'); RETURN;
  END IF;
  IF v_cid IS NULL THEN
    :status_code := 400; HTP.P('{"error":"clientId is required"}'); RETURN;
  END IF;
  INSERT INTO oc_opportunities_master
    (opportunity_name, client_id, status, opportunity_start_date, opportunity_end_date, created_by, created_on)
  VALUES (v_name, v_cid, v_st, v_start, v_end, v_by, SYSTIMESTAMP)
  RETURNING opportunity_id INTO v_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"opportunityId":' || v_id || '}');
EXCEPTION
  WHEN DUP_VAL_ON_INDEX THEN
    ROLLBACK; :status_code := 409; HTP.P('{"error":"Opportunity name already exists"}');
  WHEN OTHERS THEN
    ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM, CHR(34), CHR(92)||CHR(34)) || '"}');
END;]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('  POST oc.masters/opportunities updated (dates).');
END;
/

PROMPT -- [4] PUT /oc/masters/opportunities/:id — accept the dates
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'opportunities/:opportunity_id'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.masters', p_pattern => 'opportunities/:opportunity_id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  v_body  CLOB          := :body_text;
  v_id    NUMBER        := :opportunity_id;
  v_name  VARCHAR2(200) := TRIM(JSON_VALUE(v_body, '$.opportunityName'));
  v_cid   NUMBER        := TO_NUMBER(JSON_VALUE(v_body, '$.clientId'));
  v_st    VARCHAR2(20)  := JSON_VALUE(v_body, '$.status');
  v_by    VARCHAR2(100) := NVL(JSON_VALUE(v_body, '$.updatedBy'), 'SYSTEM');
  v_start DATE          := TO_DATE(JSON_VALUE(v_body, '$.opportunityStartDate'), 'YYYY-MM-DD');
  v_end   DATE          := TO_DATE(JSON_VALUE(v_body, '$.opportunityEndDate'),   'YYYY-MM-DD');
BEGIN
  UPDATE oc_opportunities_master
     SET opportunity_name       = NVL(v_name, opportunity_name),
         client_id              = NVL(v_cid,  client_id),
         status                 = NVL(v_st,   status),
         opportunity_start_date = NVL(v_start, opportunity_start_date),
         opportunity_end_date   = NVL(v_end,   opportunity_end_date),
         updated_by             = v_by,
         updated_on             = SYSTIMESTAMP
   WHERE opportunity_id         = v_id;
  IF SQL%ROWCOUNT = 0 THEN
    ROLLBACK; :status_code := 404; HTP.P('{"error":"Opportunity not found"}'); RETURN;
  END IF;
  COMMIT;
  :status_code := 200;
  HTP.P('{"opportunityId":' || v_id || '}');
EXCEPTION
  WHEN DUP_VAL_ON_INDEX THEN
    ROLLBACK; :status_code := 409; HTP.P('{"error":"Opportunity name already exists"}');
  WHEN OTHERS THEN
    ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM, CHR(34), CHR(92)||CHR(34)) || '"}');
END;]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('  PUT oc.masters/opportunities/:id updated (dates).');
END;
/

PROMPT >> 59_opportunity_dates.sql complete.
