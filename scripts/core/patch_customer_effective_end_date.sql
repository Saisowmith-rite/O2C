--==============================================================
-- core/patch_customer_effective_end_date.sql
-- O2C Platform — Add EFFECTIVE_END_DATE to OC_CUSTOMER
--
-- Changes:
--   1. ALTER TABLE oc_customer — add EFFECTIVE_END_DATE DATE
--   2. Patch POST /oc/masters/customers
--   3. Patch PUT  /oc/masters/customers/:customer_id
--
-- Idempotent. Run once against the target schema.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON


PROMPT ============================================================
PROMPT [1/3] Add EFFECTIVE_END_DATE column to OC_CUSTOMER
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_customer ADD (EFFECTIVE_END_DATE DATE)';
  DBMS_OUTPUT.PUT_LINE('Column EFFECTIVE_END_DATE added to OC_CUSTOMER.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('EFFECTIVE_END_DATE already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/3] Patch POST /oc/masters/customers
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.masters',
    p_pattern      => 'customers',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => q'[
DECLARE
  l_body  CLOB := :body_text;
  l_id    NUMBER;
BEGIN
  INSERT INTO oc_customer (group_id, customer_name, customer_code,
                           effective_date, effective_end_date, status, created_by)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_body,'$.groupId')),
    JSON_VALUE(l_body,'$.customerName'),
    JSON_VALUE(l_body,'$.customerCode'),
    TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),    'YYYY-MM-DD'),
    TO_DATE(JSON_VALUE(l_body,'$.effectiveEndDate'), 'YYYY-MM-DD'),
    NVL(JSON_VALUE(l_body,'$.status'),'Active'),
    JSON_VALUE(l_body,'$.createdBy'))
  RETURNING customer_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"customerId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Patched POST /oc/masters/customers.');
END;
/


PROMPT ============================================================
PROMPT [3/3] Patch PUT /oc/masters/customers/:customer_id
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'customers/:customer_id',
    p_method        => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'[
DECLARE
  l_body           CLOB := :body_text;
  l_status         VARCHAR2(20)  := JSON_VALUE(l_body,'$.status');
  l_cust_name      VARCHAR2(200) := JSON_VALUE(l_body,'$.customerName');
  l_cust_code      VARCHAR2(20)  := JSON_VALUE(l_body,'$.customerCode');
  l_group_id       NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.groupId'));
  l_eff_date       DATE          := TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),    'YYYY-MM-DD');
  l_eff_end_date   DATE          := TO_DATE(JSON_VALUE(l_body,'$.effectiveEndDate'), 'YYYY-MM-DD');
  l_updated_by     VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_customer
     SET status              = NVL(l_status, status),
         customer_name       = NVL(l_cust_name, customer_name),
         customer_code       = NVL(l_cust_code, customer_code),
         group_id            = NVL(l_group_id, group_id),
         effective_date      = l_eff_date,
         effective_end_date  = l_eff_end_date,
         updated_by          = l_updated_by,
         updated_on          = SYSTIMESTAMP
   WHERE customer_id         = :customer_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Customer not found"}');
  ELSE
    COMMIT;
    HTP.P('{"customerId":' || :customer_id || ',"status":"' || NVL(l_status,'unchanged') || '"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Patched PUT /oc/masters/customers/:customer_id.');
END;
/

COMMIT;

PROMPT >> patch_customer_effective_end_date.sql complete.
