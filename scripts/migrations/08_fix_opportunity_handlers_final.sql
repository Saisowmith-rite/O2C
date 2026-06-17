--==============================================================
-- migrations/08_fix_opportunity_handlers_final.sql
-- O2C Platform — Definitive fix for opportunity POST/PUT handlers
--
-- Migrations 06/07 kept using JSON fields as PL/SQL bind variables
-- (e.g. :opportunityName).  ORDS counts every occurrence of
-- :status_code as a separate positional parameter, which makes
-- the JDBC column-index calculation go negative -> ORA-17003.
--
-- Fix: read the request body via the implicit :body_text parameter
-- and extract values with JSON_VALUE.  Only two implicit bind vars
-- (:body_text, :status_code) — no scanner ambiguity.
--
-- Idempotent.  Run as the ORDS-enabled schema in SQL Developer.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] Fix POST oc.masters / opportunities  (body_text)
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.masters',
    p_pattern     => 'opportunities',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source      =>
      'DECLARE ' ||
      '  v_body CLOB          := :body_text; ' ||
      '  v_name VARCHAR2(200) := TRIM(JSON_VALUE(v_body, ''$.opportunityName'')); ' ||
      '  v_cid  NUMBER        := TO_NUMBER(JSON_VALUE(v_body, ''$.clientId'')); ' ||
      '  v_st   VARCHAR2(20)  := NVL(JSON_VALUE(v_body, ''$.status''), ''Open''); ' ||
      '  v_by   VARCHAR2(100) := NVL(JSON_VALUE(v_body, ''$.createdBy''), ''SYSTEM''); ' ||
      '  v_id   NUMBER; ' ||
      'BEGIN ' ||
      '  IF v_name IS NULL THEN ' ||
      '    :status_code := 400; ' ||
      '    HTP.P(''{"error":"opportunityName is required"}''); ' ||
      '    RETURN; ' ||
      '  END IF; ' ||
      '  IF v_cid IS NULL THEN ' ||
      '    :status_code := 400; ' ||
      '    HTP.P(''{"error":"clientId is required"}''); ' ||
      '    RETURN; ' ||
      '  END IF; ' ||
      '  INSERT INTO oc_opportunities_master ' ||
      '    (opportunity_name, client_id, status, created_by, created_on) ' ||
      '  VALUES ' ||
      '    (v_name, v_cid, v_st, v_by, SYSTIMESTAMP) ' ||
      '  RETURNING opportunity_id INTO v_id; ' ||
      '  COMMIT; ' ||
      '  :status_code := 201; ' ||
      '  HTP.P(''{"opportunityId":'' || v_id || ''}''); ' ||
      'EXCEPTION ' ||
      '  WHEN DUP_VAL_ON_INDEX THEN ' ||
      '    ROLLBACK; ' ||
      '    :status_code := 409; ' ||
      '    HTP.P(''{"error":"Opportunity name already exists"}''); ' ||
      '  WHEN OTHERS THEN ' ||
      '    ROLLBACK; ' ||
      '    :status_code := 500; ' ||
      '    HTP.P(''{"error":"'' || REPLACE(SQLERRM, chr(34), chr(92)||chr(34)) || ''"}'' ); ' ||
      'END;',
    p_comments => 'Create an opportunity'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST opportunities handler fixed (final).');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('POST fix error: ' || SQLERRM);
END;
/

PROMPT
PROMPT ============================================================
PROMPT [2/2] Fix PUT oc.masters / opportunities/:opportunity_id
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.masters',
    p_pattern     => 'opportunities/:opportunity_id',
    p_method      => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source      =>
      'DECLARE ' ||
      '  v_body CLOB          := :body_text; ' ||
      '  v_id   NUMBER        := :opportunity_id; ' ||
      '  v_name VARCHAR2(200) := TRIM(JSON_VALUE(v_body, ''$.opportunityName'')); ' ||
      '  v_cid  NUMBER        := TO_NUMBER(JSON_VALUE(v_body, ''$.clientId'')); ' ||
      '  v_st   VARCHAR2(20)  := JSON_VALUE(v_body, ''$.status''); ' ||
      '  v_by   VARCHAR2(100) := NVL(JSON_VALUE(v_body, ''$.updatedBy''), ''SYSTEM''); ' ||
      '  v_rows NUMBER; ' ||
      'BEGIN ' ||
      '  UPDATE oc_opportunities_master ' ||
      '  SET    opportunity_name = NVL(v_name, opportunity_name), ' ||
      '         client_id        = NVL(v_cid,  client_id), ' ||
      '         status           = NVL(v_st,   status), ' ||
      '         updated_by       = v_by, ' ||
      '         updated_on       = SYSTIMESTAMP ' ||
      '  WHERE  opportunity_id   = v_id; ' ||
      '  v_rows := SQL%ROWCOUNT; ' ||
      '  IF v_rows = 0 THEN ' ||
      '    ROLLBACK; ' ||
      '    :status_code := 404; ' ||
      '    HTP.P(''{"error":"Opportunity not found"}''); ' ||
      '    RETURN; ' ||
      '  END IF; ' ||
      '  COMMIT; ' ||
      '  :status_code := 200; ' ||
      '  HTP.P(''{"opportunityId":'' || v_id || ''}''); ' ||
      'EXCEPTION ' ||
      '  WHEN DUP_VAL_ON_INDEX THEN ' ||
      '    ROLLBACK; ' ||
      '    :status_code := 409; ' ||
      '    HTP.P(''{"error":"Opportunity name already exists"}''); ' ||
      '  WHEN OTHERS THEN ' ||
      '    ROLLBACK; ' ||
      '    :status_code := 500; ' ||
      '    HTP.P(''{"error":"'' || REPLACE(SQLERRM, chr(34), chr(92)||chr(34)) || ''"}'' ); ' ||
      'END;',
    p_comments => 'Update an opportunity'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('PUT opportunities handler fixed (final).');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('PUT fix error: ' || SQLERRM);
END;
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 08 complete.
PROMPT  POST /oc/masters/opportunities     — body_text + JSON_VALUE
PROMPT  PUT  /oc/masters/opportunities/:id — body_text + JSON_VALUE
PROMPT ============================================================
