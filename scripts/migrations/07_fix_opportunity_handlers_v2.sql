--==============================================================
-- migrations/07_fix_opportunity_handlers_v2.sql
-- O2C Platform — Fix opportunity handlers (corrected quoting)
--
-- 06 used doubled single-quotes inside q'[...]' which caused
-- ORA-17003 (invalid column index) because bind variable
-- scanning mis-counted positions.  Single quotes inside a
-- q-quoted literal are already literal — no doubling needed.
--
-- Idempotent — ORDS.DEFINE_HANDLER replaces existing handler.
-- Run as the ORDS-enabled schema in SQL Developer.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] Fix POST oc.masters / opportunities
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.masters',
    p_pattern     => 'opportunities',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source      => q'[
      DECLARE
        v_id   NUMBER;
        v_name VARCHAR2(200) := :opportunityName;
        v_cid  NUMBER        := :clientId;
        v_st   VARCHAR2(20)  := NVL(:status,    'Open');
        v_by   VARCHAR2(100) := NVL(:createdBy, 'SYSTEM');
      BEGIN
        IF v_name IS NULL THEN
          :status_code := 400;
          HTP.P('{"error":"opportunityName is required"}');
          RETURN;
        END IF;
        IF v_cid IS NULL THEN
          :status_code := 400;
          HTP.P('{"error":"clientId is required"}');
          RETURN;
        END IF;
        INSERT INTO oc_opportunities_master
          (opportunity_name, client_id, status, created_by, created_on)
        VALUES
          (v_name, v_cid, v_st, v_by, SYSTIMESTAMP)
        RETURNING opportunity_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"opportunityId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK;
          :status_code := 400;
          HTP.P('{"error":"Opportunity name already exists"}');
        WHEN OTHERS THEN
          ROLLBACK;
          :status_code := 500;
          HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
      END;
    ]',
    p_comments => 'Create an opportunity'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST opportunities handler fixed (v2).');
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
    p_source      => q'[
      DECLARE
        v_id   NUMBER        := :opportunity_id;
        v_name VARCHAR2(200) := :opportunityName;
        v_cid  NUMBER        := :clientId;
        v_st   VARCHAR2(20)  := :status;
        v_by   VARCHAR2(100) := NVL(:updatedBy, 'SYSTEM');
        v_rows NUMBER;
      BEGIN
        UPDATE oc_opportunities_master
        SET
          opportunity_name = NVL(v_name, opportunity_name),
          client_id        = NVL(v_cid,  client_id),
          status           = NVL(v_st,   status),
          updated_by       = v_by,
          updated_on       = SYSTIMESTAMP
        WHERE opportunity_id = v_id;
        v_rows := SQL%ROWCOUNT;
        IF v_rows = 0 THEN
          ROLLBACK;
          :status_code := 404;
          HTP.P('{"error":"Opportunity not found"}');
          RETURN;
        END IF;
        COMMIT;
        :status_code := 200;
        HTP.P('{"opportunityId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK;
          :status_code := 400;
          HTP.P('{"error":"Opportunity name already exists"}');
        WHEN OTHERS THEN
          ROLLBACK;
          :status_code := 500;
          HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
      END;
    ]',
    p_comments => 'Update an opportunity'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('PUT opportunities handler fixed (v2).');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('PUT fix error: ' || SQLERRM);
END;
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 07 complete.
PROMPT  POST /oc/masters/opportunities     — corrected quoting
PROMPT  PUT  /oc/masters/opportunities/:id — corrected quoting
PROMPT ============================================================
