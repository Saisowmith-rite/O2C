--==============================================================
-- 32_customer_audit_table_ords.sql
-- Creates OC_CUSTOMER_AUDIT table, enables auto-REST (GET),
-- and deploys POST /oc/masters/customer-audit handler.
--
-- Safe to re-run: table and index creation are wrapped in
-- existence checks. ORDS.DEFINE_HANDLER overwrites in place.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] Create OC_CUSTOMER_AUDIT table (if not exists)
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_customer_audit (
      audit_id         NUMBER         GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      entity_type      VARCHAR2(50)   NOT NULL,
      entity_id        NUMBER,
      entity_name      VARCHAR2(200),
      action           VARCHAR2(50)   NOT NULL,
      old_value        VARCHAR2(4000),
      new_value        VARCHAR2(4000),
      performed_by     VARCHAR2(100),
      action_timestamp TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OK: oc_customer_audit created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_customer_audit already exists (OK).');
  ELSE RAISE;
  END IF;
END;
/

PROMPT ============================================================
PROMPT [2/3] Enable auto-REST on OC_CUSTOMER_AUDIT (GET /oc_customer_audit/)
PROMPT ============================================================

BEGIN
  ORDS.ENABLE_OBJECT(
    p_enabled         => TRUE,
    p_schema          => SYS_CONTEXT('USERENV','CURRENT_SCHEMA'),
    p_object          => 'OC_CUSTOMER_AUDIT',
    p_object_type     => 'TABLE',
    p_object_alias    => 'oc_customer_audit',
    p_auto_rest_auth  => FALSE
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('OK: auto-REST enabled on oc_customer_audit.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('WARN: ' || SQLERRM);
END;
/

PROMPT ============================================================
PROMPT [3/3] POST /oc/masters/customer-audit handler
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'customer-audit');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.masters',
    p_pattern      => 'customer-audit',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => q'[
DECLARE
  l_body       CLOB    := :body_text;
  l_id         NUMBER;
BEGIN
  INSERT INTO oc_customer_audit (
    entity_type, entity_id, entity_name,
    action, old_value, new_value, performed_by
  ) VALUES (
    JSON_VALUE(l_body, '$.entityType'),
    TO_NUMBER(JSON_VALUE(l_body, '$.entityId')),
    JSON_VALUE(l_body, '$.entityName'),
    JSON_VALUE(l_body, '$.action'),
    JSON_VALUE(l_body, '$.oldValue'),
    JSON_VALUE(l_body, '$.newValue'),
    JSON_VALUE(l_body, '$.performedBy')
  ) RETURNING audit_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"auditId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('OK: POST /oc/masters/customer-audit deployed.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('WARN: ' || SQLERRM);
END;
/

PROMPT ============================================================
PROMPT DONE. Verify:
PROMPT   SELECT * FROM oc_customer_audit ORDER BY audit_id DESC FETCH FIRST 5 ROWS ONLY;
PROMPT   GET https://<host>/ords/<schema>/oc_customer_audit/
PROMPT ============================================================
