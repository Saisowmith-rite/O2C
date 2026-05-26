--==============================================================
-- 09_oc_patch_handlers.sql
-- Partial-update (PATCH-like) handlers for master data
-- Run as: CLEANSERITE
--
-- Adds PUT handlers to the existing oc.masters module:
--   PUT /oc/masters/customers/:customer_id      -- partial update
--   PUT /oc/masters/customer-groups/:group_id   -- partial update
--   PUT /oc/masters/countries/:country_id       -- partial update
--
-- These differ from auto-REST PUT (which replaces the entire row).
-- Only the fields present in the JSON body are updated; others
-- are left untouched via NVL.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN

  ----------------------------------------------------------------
  -- PUT /oc/masters/customers/:customer_id  -- partial update
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.masters',
    p_pattern     => 'customers/:customer_id');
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
  l_updated_by VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_customer
     SET status        = NVL(l_status, status),
         customer_name = NVL(l_cust_name, customer_name),
         group_id      = NVL(l_group_id, group_id),
         updated_by    = l_updated_by,
         updated_on    = SYSTIMESTAMP
   WHERE customer_id   = :customer_id;

  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Customer not found"}');
  ELSE
    COMMIT;
    HTP.P('{"customerId":' || :customer_id ||
          ',"status":"' || NVL(l_status,'unchanged') || '"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  ----------------------------------------------------------------
  -- PUT /oc/masters/customer-groups/:group_id  -- partial update
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.masters',
    p_pattern     => 'customer-groups/:group_id');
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
    HTP.P('{"groupId":' || :group_id ||
          ',"status":"' || NVL(l_status,'unchanged') || '"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  ----------------------------------------------------------------
  -- PUT /oc/masters/countries/:country_id  -- partial update
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.masters',
    p_pattern     => 'countries/:country_id');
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
  l_updated_by VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_country
     SET status       = NVL(l_status, status),
         country_name = NVL(l_name, country_name),
         country_code = NVL(l_code, country_code),
         continent    = NVL(l_continent, continent),
         updated_by   = l_updated_by,
         updated_on   = SYSTIMESTAMP
   WHERE country_id   = :country_id;

  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Country not found"}');
  ELSE
    COMMIT;
    HTP.P('{"countryId":' || :country_id ||
          ',"status":"' || NVL(l_status,'unchanged') || '"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  ----------------------------------------------------------------
  -- PUT /oc/masters/conversion-factors/:conversion_id -- partial update
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.masters',
    p_pattern     => 'conversion-factors/:conversion_id');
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
    HTP.P('{"conversionId":' || :conversion_id ||
          ',"status":"' || NVL(l_status,'unchanged') || '"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  ----------------------------------------------------------------
  -- PUT /oc/masters/currencies/:currency_id  -- partial update
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.masters',
    p_pattern     => 'currencies/:currency_id');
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
    HTP.P('{"currencyId":' || :currency_id ||
          ',"status":"' || NVL(l_status,'unchanged') || '"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  ----------------------------------------------------------------
  -- PUT /oc/masters/catalogue-items/:item_id  -- partial update
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.masters',
    p_pattern     => 'catalogue-items/:item_id');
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
  l_updated_by VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_catalogue_item
     SET status      = NVL(l_status, status),
         item_name   = NVL(l_item_name, item_name),
         description = NVL(l_desc, description),
         updated_by  = l_updated_by,
         updated_on  = SYSTIMESTAMP
   WHERE item_id     = :item_id;

  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Catalogue item not found"}');
  ELSE
    COMMIT;
    HTP.P('{"itemId":' || :item_id ||
          ',"status":"' || NVL(l_status,'unchanged') || '"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  ----------------------------------------------------------------
  -- PUT /oc/masters/catalogue-units/:unit_id  -- partial update
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.masters',
    p_pattern     => 'catalogue-units/:unit_id');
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
  l_updated_by VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_catalogue_unit
     SET status      = NVL(l_status, status),
         unit_name   = NVL(l_unit_name, unit_name),
         description = NVL(l_desc, description),
         updated_by  = l_updated_by,
         updated_on  = SYSTIMESTAMP
   WHERE unit_id     = :unit_id;

  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Catalogue unit not found"}');
  ELSE
    COMMIT;
    HTP.P('{"unitId":' || :unit_id ||
          ',"status":"' || NVL(l_status,'unchanged') || '"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  ----------------------------------------------------------------
  -- GET /oc/masters/in-use-items  -- distinct item_ids from rate card lines
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.masters',
    p_pattern     => 'in-use-items');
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

  ----------------------------------------------------------------
  -- GET /oc/masters/in-use-units  -- distinct unit_ids from rate card lines
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.masters',
    p_pattern     => 'in-use-units');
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

  COMMIT;
END;
/


PROMPT ============================================================
PROMPT Verify new handlers
PROMPT ============================================================

SELECT t.uri_template, h.method
  FROM user_ords_modules  m
  JOIN user_ords_templates t ON t.module_id = m.id
  JOIN user_ords_handlers  h ON h.template_id = t.id
 WHERE m.name = 'oc.masters'
 ORDER BY t.uri_template, h.method;

PROMPT >> 09_oc_patch_handlers.sql complete.
