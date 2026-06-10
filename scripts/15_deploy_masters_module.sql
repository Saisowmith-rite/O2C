--==============================================================
-- 15_deploy_masters_module.sql
-- Standalone deployment of oc.masters ORDS module.
-- Includes ALL master CRUD (POST create + PUT update/toggle)
-- for: customer-groups, customers, countries, currencies,
--      conversion-factors, catalogue-items, catalogue-units,
--      in-use-items, in-use-units, customer-audit.
--
-- Run in SQL Developer as the ORDS-enabled schema.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT STEP 1: Drop old module and recreate
PROMPT ============================================================

BEGIN
  ORDS.DELETE_MODULE(p_module_name => 'oc.masters');
  DBMS_OUTPUT.PUT_LINE('Dropped existing oc.masters module.');
  COMMIT;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('No existing module to drop (OK).');
END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.masters',
    p_base_path      => '/oc/masters/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Master Data CRUD helpers.');
  DBMS_OUTPUT.PUT_LINE('Module oc.masters created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 2a: POST /oc/masters/customer-groups
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'customer-groups');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.masters',
    p_pattern      => 'customer-groups',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => q'[
DECLARE
  l_body  CLOB := :body_text;
  l_id    NUMBER;
BEGIN
  INSERT INTO oc_customer_group (group_name, status, created_by)
  VALUES (
    JSON_VALUE(l_body,'$.groupName'),
    NVL(JSON_VALUE(l_body,'$.status'),'Active'),
    JSON_VALUE(l_body,'$.createdBy'))
  RETURNING group_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"groupId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('POST /oc/masters/customer-groups created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 2b: PUT /oc/masters/customer-groups/:group_id
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'customer-groups/:group_id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'customer-groups/:group_id',
    p_method        => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'[
DECLARE
  l_body       CLOB := :body_text;
  l_status     VARCHAR2(20)  := JSON_VALUE(l_body,'$.status');
  l_grp_name   VARCHAR2(200) := JSON_VALUE(l_body,'$.groupName');
  l_updated_by VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_customer_group
     SET status     = NVL(l_status, status),
         group_name = NVL(l_grp_name, group_name),
         updated_by = l_updated_by,
         updated_on = SYSTIMESTAMP
   WHERE group_id   = :group_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Customer group not found"}');
  ELSE
    COMMIT;
    HTP.P('{"groupId":' || :group_id || ',"status":"' || NVL(l_status,'unchanged') || '"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('PUT /oc/masters/customer-groups/:group_id created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 3a: POST /oc/masters/customers
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'customers');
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
  DBMS_OUTPUT.PUT_LINE('POST /oc/masters/customers created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 3b: PUT /oc/masters/customers/:customer_id
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'customers/:customer_id');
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
  l_cust_code  VARCHAR2(20)  := JSON_VALUE(l_body,'$.customerCode');
  l_group_id   NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.groupId'));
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
  DBMS_OUTPUT.PUT_LINE('PUT /oc/masters/customers/:customer_id created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 4a: POST /oc/masters/countries
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'countries');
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
  DBMS_OUTPUT.PUT_LINE('POST /oc/masters/countries created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 4b: PUT /oc/masters/countries/:country_id
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'countries/:country_id');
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
    HTP.P('{"countryId":' || :country_id || ',"status":"' || NVL(l_status,'unchanged') || '"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('PUT /oc/masters/countries/:country_id created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 5a: POST /oc/masters/currencies
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'currencies');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.masters',
    p_pattern      => 'currencies',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => q'[
DECLARE
  l_body  CLOB := :body_text;
  l_id    NUMBER;
BEGIN
  INSERT INTO oc_currency (country_id, currency_code, status, created_by)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_body,'$.countryId')),
    JSON_VALUE(l_body,'$.currencyCode'),
    NVL(JSON_VALUE(l_body,'$.status'),'Active'),
    JSON_VALUE(l_body,'$.createdBy'))
  RETURNING currency_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"currencyId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('POST /oc/masters/currencies created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 5b: PUT /oc/masters/currencies/:currency_id
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'currencies/:currency_id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'currencies/:currency_id',
    p_method        => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'[
DECLARE
  l_body         CLOB := :body_text;
  l_status       VARCHAR2(20)  := JSON_VALUE(l_body,'$.status');
  l_currency_code VARCHAR2(10) := JSON_VALUE(l_body,'$.currencyCode');
  l_country_id   NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.countryId'));
  l_updated_by   VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_currency
     SET status        = NVL(l_status, status),
         currency_code = NVL(l_currency_code, currency_code),
         country_id    = NVL(l_country_id, country_id),
         updated_by    = l_updated_by,
         updated_on    = SYSTIMESTAMP
   WHERE currency_id   = :currency_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Currency not found"}');
  ELSE
    COMMIT;
    HTP.P('{"currencyId":' || :currency_id || ',"status":"' || NVL(l_status,'unchanged') || '"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('PUT /oc/masters/currencies/:currency_id created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 6a: POST /oc/masters/conversion-factors
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'conversion-factors');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.masters',
    p_pattern      => 'conversion-factors',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => q'[
DECLARE
  l_body  CLOB := :body_text;
  l_id    NUMBER;
BEGIN
  INSERT INTO oc_conversion_factor (
    currency_from, currency_to, effective_start_date,
    multiplier_rate, divisor, status, created_by)
  VALUES (
    JSON_VALUE(l_body,'$.currencyFrom'),
    JSON_VALUE(l_body,'$.currencyTo'),
    TO_DATE(JSON_VALUE(l_body,'$.effectiveStartDate'),'YYYY-MM-DD'),
    TO_NUMBER(JSON_VALUE(l_body,'$.multiplierRate')),
    NVL(TO_NUMBER(JSON_VALUE(l_body,'$.divisor')), 1),
    NVL(JSON_VALUE(l_body,'$.status'),'Active'),
    JSON_VALUE(l_body,'$.createdBy'))
  RETURNING conversion_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"conversionId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('POST /oc/masters/conversion-factors created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 6b: PUT /oc/masters/conversion-factors/:conversion_id
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'conversion-factors/:conversion_id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'conversion-factors/:conversion_id',
    p_method        => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'[
DECLARE
  l_body       CLOB := :body_text;
  l_status     VARCHAR2(20)  := JSON_VALUE(l_body,'$.status');
  l_cur_from   VARCHAR2(10)  := JSON_VALUE(l_body,'$.currencyFrom');
  l_cur_to     VARCHAR2(10)  := JSON_VALUE(l_body,'$.currencyTo');
  l_eff_date   DATE          := TO_DATE(JSON_VALUE(l_body,'$.effectiveStartDate'),'YYYY-MM-DD');
  l_mult_rate  NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.multiplierRate'));
  l_divisor    NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.divisor'));
  l_updated_by VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_conversion_factor
     SET status               = NVL(l_status, status),
         currency_from        = NVL(l_cur_from, currency_from),
         currency_to          = NVL(l_cur_to, currency_to),
         effective_start_date = NVL(l_eff_date, effective_start_date),
         multiplier_rate      = NVL(l_mult_rate, multiplier_rate),
         divisor              = NVL(l_divisor, divisor),
         updated_by           = l_updated_by,
         updated_on           = SYSTIMESTAMP
   WHERE conversion_id        = :conversion_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Conversion factor not found"}');
  ELSE
    COMMIT;
    HTP.P('{"conversionId":' || :conversion_id || ',"status":"' || NVL(l_status,'unchanged') || '"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('PUT /oc/masters/conversion-factors/:conversion_id created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 7a: POST /oc/masters/catalogue-items
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'catalogue-items');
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
  DBMS_OUTPUT.PUT_LINE('POST /oc/masters/catalogue-items created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 7b: PUT /oc/masters/catalogue-items/:item_id
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'catalogue-items/:item_id');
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
    HTP.P('{"itemId":' || :item_id || ',"status":"' || NVL(l_status,'unchanged') || '"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('PUT /oc/masters/catalogue-items/:item_id created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 8a: POST /oc/masters/catalogue-units
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'catalogue-units');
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
  DBMS_OUTPUT.PUT_LINE('POST /oc/masters/catalogue-units created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 8b: PUT /oc/masters/catalogue-units/:unit_id
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'catalogue-units/:unit_id');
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
    HTP.P('{"unitId":' || :unit_id || ',"status":"' || NVL(l_status,'unchanged') || '"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  DBMS_OUTPUT.PUT_LINE('PUT /oc/masters/catalogue-units/:unit_id created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 9: GET /oc/masters/in-use-items and in-use-units
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'in-use-items');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'in-use-items',
    p_method        => 'GET',
    p_source_type   => ORDS.source_type_collection_feed,
    p_source        => q'[
SELECT DISTINCT item_id AS "id"
  FROM oc_rate_card_line
 WHERE item_id IS NOT NULL
    ]');

  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'in-use-units');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'in-use-units',
    p_method        => 'GET',
    p_source_type   => ORDS.source_type_collection_feed,
    p_source        => q'[
SELECT DISTINCT unit_id AS "id"
  FROM oc_rate_card_line
 WHERE unit_id IS NOT NULL
    ]');

  DBMS_OUTPUT.PUT_LINE('GET /oc/masters/in-use-items and in-use-units created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 10: POST /oc/masters/customer-audit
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
  DBMS_OUTPUT.PUT_LINE('POST /oc/masters/customer-audit created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT STEP 11: Verify module is registered
PROMPT ============================================================

SELECT module_name, uri_prefix, status
  FROM user_ords_modules
 WHERE module_name = 'oc.masters';

PROMPT ============================================================
PROMPT DONE. Test with:
PROMPT   curl http://129.153.17.160:8080/ords/cleanserite/oc/masters/currencies
PROMPT ============================================================
