--==============================================================
-- migrations/55_customer_audit.sql
-- O2C Platform — Customer / Master Data Audit Log
--
-- Records every Create / Update / Delete action on master-data
-- entities (Customers, Conversion Factors, Countries, Currencies,
-- Catalogue Items, etc.) as performed via the VBCS front-end.
--
-- [1] Creates OC_CUSTOMER_AUDIT table (idempotent).
-- [2] Enables ORDS auto-REST on the table so VBCS can GET the
--     collection via /oc_customer_audit/ (operationId getCustomerAudit).
-- [3] Defines POST /oc/masters/customer-audit handler — appends one
--     audit row per save/delete event (fire-and-forget; non-blocking).
--
-- Idempotent. Depends on: core/ords/01_ords_enable.sql, oc.masters module.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] OC_CUSTOMER_AUDIT — table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_customer_audit (
      AUDIT_ID         NUMBER          GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ENTITY_TYPE      VARCHAR2(100)   NOT NULL,
      ENTITY_ID        NUMBER,
      ENTITY_NAME      VARCHAR2(200),
      ACTION           VARCHAR2(50)    NOT NULL,
      OLD_VALUE        VARCHAR2(4000),
      NEW_VALUE        VARCHAR2(4000),
      PERFORMED_BY     VARCHAR2(100),
      ACTION_TIMESTAMP TIMESTAMP       DEFAULT SYSTIMESTAMP NOT NULL
    )]';
  DBMS_OUTPUT.PUT_LINE('OC_CUSTOMER_AUDIT created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_CUSTOMER_AUDIT already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [2/3] Enable ORDS auto-REST on OC_CUSTOMER_AUDIT
PROMPT         (GET /oc_customer_audit/ — used by audit log page)
PROMPT ============================================================

BEGIN
  ORDS.ENABLE_OBJECT(
    p_enabled        => TRUE,
    p_schema         => SYS_CONTEXT('USERENV','CURRENT_SCHEMA'),
    p_object         => 'OC_CUSTOMER_AUDIT',
    p_object_type    => 'TABLE',
    p_object_alias   => 'oc_customer_audit',
    p_auto_rest_auth => FALSE
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('ORDS auto-REST enabled on OC_CUSTOMER_AUDIT.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('ORDS.ENABLE_OBJECT note: ' || SQLERRM);
END;
/

PROMPT ============================================================
PROMPT [3/3] POST /oc/masters/customer-audit handler
PROMPT ============================================================

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'customer-audit');
  EXCEPTION WHEN OTHERS THEN NULL; END;

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'customer-audit',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  v_body   CLOB          := :body_text;
  v_etype  VARCHAR2(100) := JSON_VALUE(v_body, '$.entityType');
  v_eid    NUMBER        := TO_NUMBER(JSON_VALUE(v_body, '$.entityId'));
  v_ename  VARCHAR2(200) := JSON_VALUE(v_body, '$.entityName');
  v_action VARCHAR2(50)  := JSON_VALUE(v_body, '$.action');
  v_old    VARCHAR2(4000):= JSON_VALUE(v_body, '$.oldValue');
  v_new    VARCHAR2(4000):= JSON_VALUE(v_body, '$.newValue');
  v_by     VARCHAR2(100) := NVL(JSON_VALUE(v_body, '$.performedBy'), 'VBCS_USER');
  v_id     NUMBER;
BEGIN
  INSERT INTO oc_customer_audit
    (entity_type, entity_id, entity_name, action, old_value, new_value, performed_by)
  VALUES
    (v_etype, v_eid, v_ename, v_action, v_old, v_new, v_by)
  RETURNING audit_id INTO v_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"auditId":' || v_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, CHR(34), CHR(92)||CHR(34)) || '"}');
END;]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST /oc/masters/customer-audit handler defined.');
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/55_customer_audit.sql complete.
PROMPT   [1] OC_CUSTOMER_AUDIT table
PROMPT   [2] ORDS auto-REST GET /oc_customer_audit/
PROMPT   [3] POST /oc/masters/customer-audit
PROMPT ============================================================
