--==============================================================
-- 22_add_effective_date_masters.sql
-- Adds EFFECTIVE_DATE column to OC_CUSTOMER, OC_COUNTRY,
-- OC_CATALOGUE_ITEM, OC_CATALOGUE_UNIT tables and redeploys
-- the affected ORDS handlers to persist the field.
--
-- Run in SQL Developer as the ORDS-enabled schema.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON


PROMPT ============================================================
PROMPT STEP 1: Add EFFECTIVE_DATE column to master tables
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_customer ADD (EFFECTIVE_DATE DATE)';
  DBMS_OUTPUT.PUT_LINE('OK: oc_customer.effective_date added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN DBMS_OUTPUT.PUT_LINE('oc_customer.effective_date already exists (OK).');
  ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_country ADD (EFFECTIVE_DATE DATE)';
  DBMS_OUTPUT.PUT_LINE('OK: oc_country.effective_date added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN DBMS_OUTPUT.PUT_LINE('oc_country.effective_date already exists (OK).');
  ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_catalogue_item ADD (EFFECTIVE_DATE DATE)';
  DBMS_OUTPUT.PUT_LINE('OK: oc_catalogue_item.effective_date added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN DBMS_OUTPUT.PUT_LINE('oc_catalogue_item.effective_date already exists (OK).');
  ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_catalogue_unit ADD (EFFECTIVE_DATE DATE)';
  DBMS_OUTPUT.PUT_LINE('OK: oc_catalogue_unit.effective_date added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN DBMS_OUTPUT.PUT_LINE('oc_catalogue_unit.effective_date already exists (OK).');
  ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT STEP 2: POST /oc/masters/customers  (with effectiveDate)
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
  INSERT INTO oc_customer (group_id, customer_name, effective_date, status, created_by)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_body,'$.groupId')),
    JSON_VALUE(l_body,'$.customerName'),
    TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD'),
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
  DBMS_OUTPUT.PUT_LINE('POST /oc/masters/customers updated.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 3: PUT /oc/masters/customers/:customer_id  (with effectiveDate)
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
  l_body       CLOB := :body_text;
  l_status     VARCHAR2(20)  := JSON_VALUE(l_body,'$.status');
  l_cust_name  VARCHAR2(200) := JSON_VALUE(l_body,'$.customerName');
  l_group_id   NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.groupId'));
  l_eff_date   DATE          := TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD');
  l_updated_by VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_customer
     SET status         = NVL(l_status, status),
         customer_name  = NVL(l_cust_name, customer_name),
         group_id       = NVL(l_group_id, group_id),
         effective_date = l_eff_date,
         updated_by     = l_updated_by,
         updated_on     = SYSTIMESTAMP
   WHERE customer_id    = :customer_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Customer not found"}');
  ELSE
    COMMIT;
    HTP.P('{"customerId":' || :customer_id || '}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('PUT /oc/masters/customers/:customer_id updated.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 4: POST /oc/masters/countries  (with effectiveDate)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.masters',
    p_pattern      => 'countries',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => q'[
DECLARE
  l_body  CLOB := :body_text;
  l_id    NUMBER;
BEGIN
  INSERT INTO oc_country (continent, country_name, country_code, effective_date, status, created_by)
  VALUES (
    JSON_VALUE(l_body,'$.continent'),
    JSON_VALUE(l_body,'$.countryName'),
    JSON_VALUE(l_body,'$.countryCode'),
    TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD'),
    NVL(JSON_VALUE(l_body,'$.status'),'Active'),
    JSON_VALUE(l_body,'$.createdBy'))
  RETURNING country_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"countryId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('POST /oc/masters/countries updated.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 5: PUT /oc/masters/countries/:country_id  (with effectiveDate)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'countries/:country_id',
    p_method        => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'[
DECLARE
  l_body       CLOB := :body_text;
  l_status     VARCHAR2(20)  := JSON_VALUE(l_body,'$.status');
  l_name       VARCHAR2(100) := JSON_VALUE(l_body,'$.countryName');
  l_code       VARCHAR2(10)  := JSON_VALUE(l_body,'$.countryCode');
  l_continent  VARCHAR2(50)  := JSON_VALUE(l_body,'$.continent');
  l_eff_date   DATE          := TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD');
  l_updated_by VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_country
     SET status         = NVL(l_status, status),
         country_name   = NVL(l_name, country_name),
         country_code   = NVL(l_code, country_code),
         continent      = NVL(l_continent, continent),
         effective_date = l_eff_date,
         updated_by     = l_updated_by,
         updated_on     = SYSTIMESTAMP
   WHERE country_id     = :country_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Country not found"}');
  ELSE
    COMMIT;
    HTP.P('{"countryId":' || :country_id || '}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('PUT /oc/masters/countries/:country_id updated.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 6: POST /oc/masters/catalogue-items  (with effectiveDate)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.masters',
    p_pattern      => 'catalogue-items',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => q'[
DECLARE
  l_body  CLOB := :body_text;
  l_id    NUMBER;
BEGIN
  INSERT INTO oc_catalogue_item (item_name, description, effective_date, status, created_by)
  VALUES (
    JSON_VALUE(l_body,'$.itemName'),
    JSON_VALUE(l_body,'$.description'),
    TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD'),
    NVL(JSON_VALUE(l_body,'$.status'),'Active'),
    JSON_VALUE(l_body,'$.createdBy'))
  RETURNING item_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"itemId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('POST /oc/masters/catalogue-items updated.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 7: PUT /oc/masters/catalogue-items/:item_id  (with effectiveDate)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'catalogue-items/:item_id',
    p_method        => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'[
DECLARE
  l_body       CLOB := :body_text;
  l_status     VARCHAR2(20)  := JSON_VALUE(l_body,'$.status');
  l_item_name  VARCHAR2(150) := JSON_VALUE(l_body,'$.itemName');
  l_desc       VARCHAR2(500) := JSON_VALUE(l_body,'$.description');
  l_eff_date   DATE          := TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD');
  l_updated_by VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_catalogue_item
     SET status         = NVL(l_status, status),
         item_name      = NVL(l_item_name, item_name),
         description    = NVL(l_desc, description),
         effective_date = l_eff_date,
         updated_by     = l_updated_by,
         updated_on     = SYSTIMESTAMP
   WHERE item_id        = :item_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Catalogue item not found"}');
  ELSE
    COMMIT;
    HTP.P('{"itemId":' || :item_id || '}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('PUT /oc/masters/catalogue-items/:item_id updated.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 8: POST /oc/masters/catalogue-units  (with effectiveDate)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.masters',
    p_pattern      => 'catalogue-units',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => q'[
DECLARE
  l_body  CLOB := :body_text;
  l_id    NUMBER;
BEGIN
  INSERT INTO oc_catalogue_unit (unit_name, description, effective_date, status, created_by)
  VALUES (
    JSON_VALUE(l_body,'$.unitName'),
    JSON_VALUE(l_body,'$.description'),
    TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD'),
    NVL(JSON_VALUE(l_body,'$.status'),'Active'),
    JSON_VALUE(l_body,'$.createdBy'))
  RETURNING unit_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"unitId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('POST /oc/masters/catalogue-units updated.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 9: PUT /oc/masters/catalogue-units/:unit_id  (with effectiveDate)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'catalogue-units/:unit_id',
    p_method        => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'[
DECLARE
  l_body       CLOB := :body_text;
  l_status     VARCHAR2(20)  := JSON_VALUE(l_body,'$.status');
  l_unit_name  VARCHAR2(100) := JSON_VALUE(l_body,'$.unitName');
  l_desc       VARCHAR2(500) := JSON_VALUE(l_body,'$.description');
  l_eff_date   DATE          := TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD');
  l_updated_by VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_catalogue_unit
     SET status         = NVL(l_status, status),
         unit_name      = NVL(l_unit_name, unit_name),
         description    = NVL(l_desc, description),
         effective_date = l_eff_date,
         updated_by     = l_updated_by,
         updated_on     = SYSTIMESTAMP
   WHERE unit_id        = :unit_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Catalogue unit not found"}');
  ELSE
    COMMIT;
    HTP.P('{"unitId":' || :unit_id || '}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('PUT /oc/masters/catalogue-units/:unit_id updated.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 10: Verify columns exist
PROMPT ============================================================

SELECT table_name, column_name, data_type
  FROM user_tab_columns
 WHERE table_name IN ('OC_CUSTOMER','OC_COUNTRY','OC_CATALOGUE_ITEM','OC_CATALOGUE_UNIT')
   AND column_name = 'EFFECTIVE_DATE'
 ORDER BY table_name;

PROMPT ============================================================
PROMPT DONE. Run 15_deploy_masters_module.sql afterward to keep
PROMPT it in sync, or use this script as the canonical patch.
PROMPT ============================================================
