  --==============================================================
  -- core/ords/03_ords_masters.sql
  -- O2C Platform — Masters CRUD ORDS Module (oc.masters)
  --
  -- Base path: /oc/masters/
  -- Endpoints: POST + PUT for all master entities
  --
  --   customer-groups          GET, POST, PUT /:group_id
  --   customers                GET, POST, PUT /:customer_id
  --   countries                GET, POST, PUT /:country_id
  --   currencies               GET, POST, PUT /:currency_id
  --   conversion-factors       GET, POST, PUT /:conversion_id
  --   catalogue-items          GET, POST, PUT /:item_id
  --   catalogue-units          GET, POST, PUT /:unit_id
  --   item-groupings           GET, POST, PUT /:grouping_id, DELETE /:grouping_id
  --   in-use-items             GET
  --   in-use-units             GET
  --   in-use-item-groupings    GET
  --   country-locations/:id    PUT   (migration 38)
  --   customer-audit           POST  (migration 55)
  --   opportunities            GET, POST
  --   opportunities/:id        PUT, DELETE
  --
  -- Depends on: core/ords/01_ords_enable.sql,
  --             migrations/38 (oc_country_location_map),
  --             migrations/55 (oc_customer_audit)
  --==============================================================
  SET DEFINE OFF
  SET SERVEROUTPUT ON

  BEGIN
    ORDS.DELETE_MODULE(p_module_name => 'oc.masters');
    COMMIT;
  EXCEPTION WHEN OTHERS THEN NULL;
  END;
  /

  BEGIN
    ORDS.DEFINE_MODULE(
      p_module_name    => 'oc.masters',
      p_base_path      => '/oc/masters/',
      p_items_per_page => 0,
      p_status         => 'PUBLISHED',
      p_comments       => 'OC Master Data CRUD helpers.');
    COMMIT;
  END;
  /


  PROMPT -- GET /oc/masters/customer-groups  (list — used by older deployed VBCS builds)
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'customer-groups');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'customer-groups', p_method=>'GET',
      p_source_type=>ORDS.source_type_collection_feed,
      p_source=>q'[
  SELECT group_id, group_name, status,
         TO_CHAR(created_on,'YYYY-MM-DD"T"HH24:MI:SS') AS created_on,
         created_by,
         TO_CHAR(updated_on,'YYYY-MM-DD"T"HH24:MI:SS') AS updated_on,
         updated_by
    FROM oc_customer_group
   ORDER BY created_on
      ]');
    COMMIT;
  END;
  /

  PROMPT -- POST /oc/masters/customer-groups
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'customer-groups');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'customer-groups', p_method=>'POST',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body CLOB := :body_text; l_id NUMBER;
  BEGIN
    INSERT INTO oc_customer_group (group_name, status, created_by)
    VALUES (JSON_VALUE(l_body,'$.groupName'),
            NVL(JSON_VALUE(l_body,'$.status'),'Active'),
            JSON_VALUE(l_body,'$.createdBy'))
    RETURNING group_id INTO l_id;
    COMMIT; :status_code := 201;
    HTP.P('{"groupId":' || l_id || '}');
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /

  PROMPT -- PUT /oc/masters/customer-groups/:group_id
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'customer-groups/:group_id');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'customer-groups/:group_id', p_method=>'PUT',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body       CLOB         := :body_text;
    l_status     VARCHAR2(20) := JSON_VALUE(l_body,'$.status');
    l_grp_name   VARCHAR2(200):= JSON_VALUE(l_body,'$.groupName');
    l_updated_by VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.updatedBy'),'VBCS_USER');
  BEGIN
    UPDATE oc_customer_group
      SET status = NVL(l_status, status), group_name = NVL(l_grp_name, group_name),
          updated_by = l_updated_by, updated_on = SYSTIMESTAMP
    WHERE group_id = :group_id;
    IF SQL%ROWCOUNT = 0 THEN :status_code := 404; HTP.P('{"error":"Not found"}');
    ELSE COMMIT; HTP.P('{"groupId":' || :group_id || '}'); END IF;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /


  PROMPT -- GET /oc/masters/customers  (list — used by older deployed VBCS builds)
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'customers');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'customers', p_method=>'GET',
      p_source_type=>ORDS.source_type_collection_feed,
      p_source=>q'[
  SELECT customer_id, group_id, customer_name, customer_code, status,
         TO_CHAR(effective_date,'YYYY-MM-DD')     AS effective_date,
         TO_CHAR(effective_end_date,'YYYY-MM-DD') AS effective_end_date,
         TO_CHAR(created_on,'YYYY-MM-DD"T"HH24:MI:SS') AS created_on,
         created_by,
         TO_CHAR(updated_on,'YYYY-MM-DD"T"HH24:MI:SS') AS updated_on,
         updated_by
    FROM oc_customer
   ORDER BY created_on
      ]');
    COMMIT;
  END;
  /

  PROMPT -- POST /oc/masters/customers
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'customers');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'customers', p_method=>'POST',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body CLOB := :body_text; l_id NUMBER;
  BEGIN
    INSERT INTO oc_customer (group_id, customer_name, customer_code,
                            effective_date, effective_end_date, status, created_by)
    VALUES (TO_NUMBER(JSON_VALUE(l_body,'$.groupId')),
            JSON_VALUE(l_body,'$.customerName'),
            JSON_VALUE(l_body,'$.customerCode'),
            TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),    'YYYY-MM-DD'),
            TO_DATE(JSON_VALUE(l_body,'$.effectiveEndDate'), 'YYYY-MM-DD'),
            NVL(JSON_VALUE(l_body,'$.status'),'Active'),
            JSON_VALUE(l_body,'$.createdBy'))
    RETURNING customer_id INTO l_id;
    COMMIT; :status_code := 201;
    HTP.P('{"customerId":' || l_id || '}');
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /

  PROMPT -- PUT /oc/masters/customers/:customer_id
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'customers/:customer_id');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'customers/:customer_id', p_method=>'PUT',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body       CLOB         := :body_text;
    l_status     VARCHAR2(20) := JSON_VALUE(l_body,'$.status');
    l_name       VARCHAR2(200):= JSON_VALUE(l_body,'$.customerName');
    l_code       VARCHAR2(20) := JSON_VALUE(l_body,'$.customerCode');
    l_group_id   NUMBER       := TO_NUMBER(JSON_VALUE(l_body,'$.groupId'));
    l_eff_date       DATE         := TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),    'YYYY-MM-DD');
    l_eff_end_date   DATE         := TO_DATE(JSON_VALUE(l_body,'$.effectiveEndDate'), 'YYYY-MM-DD');
    l_updated_by     VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.updatedBy'),'VBCS_USER');
  BEGIN
    UPDATE oc_customer
      SET status             = NVL(l_status, status),
          customer_name      = NVL(l_name, customer_name),
          customer_code      = NVL(l_code, customer_code),
          group_id           = NVL(l_group_id, group_id),
          effective_date     = l_eff_date,
          effective_end_date = l_eff_end_date,
          updated_by         = l_updated_by,
          updated_on         = SYSTIMESTAMP
    WHERE customer_id = :customer_id;
    IF SQL%ROWCOUNT = 0 THEN :status_code := 404; HTP.P('{"error":"Not found"}');
    ELSE COMMIT; HTP.P('{"customerId":' || :customer_id || '}'); END IF;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /


  PROMPT -- GET /oc/masters/countries  (full list — auto-REST /oc_countries/ pages at 25)
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'countries');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'countries', p_method=>'GET',
      p_source_type=>ORDS.source_type_collection_feed,
      p_items_per_page=>0,
      p_source=>q'[
  SELECT country_id, continent, country_name, country_code,
         TO_CHAR(effective_date,'YYYY-MM-DD')          AS effective_date,
         status,
         created_by,
         TO_CHAR(created_on,'YYYY-MM-DD"T"HH24:MI:SS') AS created_on,
         updated_by,
         TO_CHAR(updated_on,'YYYY-MM-DD"T"HH24:MI:SS') AS updated_on
    FROM oc_country
   ORDER BY created_on
      ]');
    COMMIT;
  END;
  /

  PROMPT -- POST /oc/masters/countries
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'countries');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'countries', p_method=>'POST',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body CLOB := :body_text; l_id NUMBER;
  BEGIN
    INSERT INTO oc_country (continent, country_name, country_code, effective_date, status, created_by)
    VALUES (JSON_VALUE(l_body,'$.continent'), JSON_VALUE(l_body,'$.countryName'),
            JSON_VALUE(l_body,'$.countryCode'),
            TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD'),
            NVL(JSON_VALUE(l_body,'$.status'),'Active'), JSON_VALUE(l_body,'$.createdBy'))
    RETURNING country_id INTO l_id;
    COMMIT; :status_code := 201;
    HTP.P('{"countryId":' || l_id || '}');
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /

  PROMPT -- PUT /oc/masters/countries/:country_id
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'countries/:country_id');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'countries/:country_id', p_method=>'PUT',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body       CLOB         := :body_text;
    l_status     VARCHAR2(20) := JSON_VALUE(l_body,'$.status');
    l_name       VARCHAR2(100):= JSON_VALUE(l_body,'$.countryName');
    l_code       VARCHAR2(10) := JSON_VALUE(l_body,'$.countryCode');
    l_continent  VARCHAR2(50) := JSON_VALUE(l_body,'$.continent');
    l_eff_date   DATE         := TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD');
    l_updated_by VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.updatedBy'),'VBCS_USER');
  BEGIN
    UPDATE oc_country
      SET status = NVL(l_status, status), country_name = NVL(l_name, country_name),
          country_code = NVL(l_code, country_code), continent = NVL(l_continent, continent),
          effective_date = l_eff_date, updated_by = l_updated_by, updated_on = SYSTIMESTAMP
    WHERE country_id = :country_id;
    IF SQL%ROWCOUNT = 0 THEN :status_code := 404; HTP.P('{"error":"Not found"}');
    ELSE COMMIT; HTP.P('{"countryId":' || :country_id || '}'); END IF;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /


  PROMPT -- GET /oc/masters/currencies  (full list — auto-REST /oc_currencies/ pages at 25)
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'currencies');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'currencies', p_method=>'GET',
      p_source_type=>ORDS.source_type_collection_feed,
      p_items_per_page=>0,
      p_source=>q'[
  SELECT currency_id, country_id, currency_code, status,
         created_by,
         TO_CHAR(created_on,'YYYY-MM-DD"T"HH24:MI:SS') AS created_on,
         updated_by,
         TO_CHAR(updated_on,'YYYY-MM-DD"T"HH24:MI:SS') AS updated_on
    FROM oc_currency
   ORDER BY created_on
      ]');
    COMMIT;
  END;
  /

  PROMPT -- POST /oc/masters/currencies
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'currencies');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'currencies', p_method=>'POST',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body CLOB := :body_text; l_id NUMBER;
  BEGIN
    INSERT INTO oc_currency (country_id, currency_code, status, created_by)
    VALUES (TO_NUMBER(JSON_VALUE(l_body,'$.countryId')),
            JSON_VALUE(l_body,'$.currencyCode'),
            NVL(JSON_VALUE(l_body,'$.status'),'Active'),
            JSON_VALUE(l_body,'$.createdBy'))
    RETURNING currency_id INTO l_id;
    COMMIT; :status_code := 201;
    HTP.P('{"currencyId":' || l_id || '}');
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /

  PROMPT -- PUT /oc/masters/currencies/:currency_id
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'currencies/:currency_id');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'currencies/:currency_id', p_method=>'PUT',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body         CLOB        := :body_text;
    l_status       VARCHAR2(20):= JSON_VALUE(l_body,'$.status');
    l_currency_code VARCHAR2(10):= JSON_VALUE(l_body,'$.currencyCode');
    l_country_id   NUMBER      := TO_NUMBER(JSON_VALUE(l_body,'$.countryId'));
    l_updated_by   VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.updatedBy'),'VBCS_USER');
  BEGIN
    UPDATE oc_currency
      SET status = NVL(l_status, status), currency_code = NVL(l_currency_code, currency_code),
          country_id = NVL(l_country_id, country_id), updated_by = l_updated_by, updated_on = SYSTIMESTAMP
    WHERE currency_id = :currency_id;
    IF SQL%ROWCOUNT = 0 THEN :status_code := 404; HTP.P('{"error":"Not found"}');
    ELSE COMMIT; HTP.P('{"currencyId":' || :currency_id || '}'); END IF;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /


  PROMPT -- GET /oc/masters/conversion-factors  (full list — auto-REST /oc_conversion_factors/ pages at 25)
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'conversion-factors');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'conversion-factors', p_method=>'GET',
      p_source_type=>ORDS.source_type_collection_feed,
      p_items_per_page=>0,
      p_source=>q'[
  SELECT conversion_id, currency_from, currency_to,
         TO_CHAR(effective_start_date,'YYYY-MM-DD')    AS effective_start_date,
         TO_CHAR(effective_end_date,'YYYY-MM-DD')      AS effective_end_date,
         multiplier_rate, divisor, status,
         created_by,
         TO_CHAR(created_on,'YYYY-MM-DD"T"HH24:MI:SS') AS created_on,
         updated_by,
         TO_CHAR(updated_on,'YYYY-MM-DD"T"HH24:MI:SS') AS updated_on
    FROM oc_conversion_factor
   ORDER BY created_on
      ]');
    COMMIT;
  END;
  /

  PROMPT -- POST /oc/masters/conversion-factors
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'conversion-factors');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'conversion-factors', p_method=>'POST',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body CLOB := :body_text; l_id NUMBER;
  BEGIN
    INSERT INTO oc_conversion_factor (
      currency_from, currency_to, effective_start_date, multiplier_rate, divisor, status, created_by)
    VALUES (JSON_VALUE(l_body,'$.currencyFrom'), JSON_VALUE(l_body,'$.currencyTo'),
            TO_DATE(JSON_VALUE(l_body,'$.effectiveStartDate'),'YYYY-MM-DD'),
            TO_NUMBER(JSON_VALUE(l_body,'$.multiplierRate')),
            TO_NUMBER(JSON_VALUE(l_body,'$.divisor')),
            NVL(JSON_VALUE(l_body,'$.status'),'Active'),
            JSON_VALUE(l_body,'$.createdBy'))
    RETURNING conversion_id INTO l_id;
    COMMIT; :status_code := 201;
    HTP.P('{"conversionId":' || l_id || '}');
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /

  PROMPT -- PUT /oc/masters/conversion-factors/:conversion_id
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'conversion-factors/:conversion_id');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'conversion-factors/:conversion_id', p_method=>'PUT',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body       CLOB        := :body_text;
    l_status     VARCHAR2(20):= JSON_VALUE(l_body,'$.status');
    l_cur_from   VARCHAR2(10):= JSON_VALUE(l_body,'$.currencyFrom');
    l_cur_to     VARCHAR2(10):= JSON_VALUE(l_body,'$.currencyTo');
    l_eff_date   DATE        := TO_DATE(JSON_VALUE(l_body,'$.effectiveStartDate'),'YYYY-MM-DD');
    l_mult_rate  NUMBER      := TO_NUMBER(JSON_VALUE(l_body,'$.multiplierRate'));
    l_divisor    NUMBER      := TO_NUMBER(JSON_VALUE(l_body,'$.divisor'));
    l_updated_by VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.updatedBy'),'VBCS_USER');
  BEGIN
    UPDATE oc_conversion_factor
      SET status = NVL(l_status, status), currency_from = NVL(l_cur_from, currency_from),
          currency_to = NVL(l_cur_to, currency_to), effective_start_date = NVL(l_eff_date, effective_start_date),
          multiplier_rate = NVL(l_mult_rate, multiplier_rate), divisor = NVL(l_divisor, divisor),
          updated_by = l_updated_by, updated_on = SYSTIMESTAMP
    WHERE conversion_id = :conversion_id;
    IF SQL%ROWCOUNT = 0 THEN :status_code := 404; HTP.P('{"error":"Not found"}');
    ELSE COMMIT; HTP.P('{"conversionId":' || :conversion_id || '}'); END IF;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /


  PROMPT -- GET /oc/masters/catalogue-items  (full list — auto-REST /oc_catalogue_items/ pages at 25)
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'catalogue-items');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'catalogue-items', p_method=>'GET',
      p_source_type=>ORDS.source_type_collection_feed,
      p_items_per_page=>0,
      p_source=>q'[
  SELECT item_id, item_name, description, item_grouping_id, unit_id,
         TO_CHAR(effective_date,'YYYY-MM-DD')          AS effective_date,
         status,
         created_by,
         TO_CHAR(created_on,'YYYY-MM-DD"T"HH24:MI:SS') AS created_on,
         updated_by,
         TO_CHAR(updated_on,'YYYY-MM-DD"T"HH24:MI:SS') AS updated_on
    FROM oc_catalogue_item
   ORDER BY created_on
      ]');
    COMMIT;
  END;
  /

  PROMPT -- POST /oc/masters/catalogue-items
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'catalogue-items');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'catalogue-items', p_method=>'POST',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body CLOB := :body_text; l_id NUMBER;
  BEGIN
    INSERT INTO oc_catalogue_item (item_name, description, item_grouping_id, unit_id, effective_date, status, created_by)
    VALUES (JSON_VALUE(l_body,'$.itemName'), JSON_VALUE(l_body,'$.description'),
            TO_NUMBER(JSON_VALUE(l_body,'$.itemGroupingId')),
            TO_NUMBER(JSON_VALUE(l_body,'$.unitId')),
            TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD'),
            NVL(JSON_VALUE(l_body,'$.status'),'Active'), JSON_VALUE(l_body,'$.createdBy'))
    RETURNING item_id INTO l_id;
    COMMIT; :status_code := 201;
    HTP.P('{"itemId":' || l_id || '}');
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /

  PROMPT -- PUT /oc/masters/catalogue-items/:item_id
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'catalogue-items/:item_id');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'catalogue-items/:item_id', p_method=>'PUT',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body        CLOB         := :body_text;
    l_status      VARCHAR2(20) := JSON_VALUE(l_body,'$.status');
    l_item_name   VARCHAR2(150):= JSON_VALUE(l_body,'$.itemName');
    l_desc        VARCHAR2(500):= JSON_VALUE(l_body,'$.description');
    l_grouping_id NUMBER       := TO_NUMBER(JSON_VALUE(l_body,'$.itemGroupingId'));
    l_unit_id     NUMBER       := TO_NUMBER(JSON_VALUE(l_body,'$.unitId'));
    l_has_group   VARCHAR2(1)  := CASE WHEN JSON_EXISTS(l_body,'$.itemGroupingId') THEN 'Y' ELSE 'N' END;
    l_has_unit    VARCHAR2(1)  := CASE WHEN JSON_EXISTS(l_body,'$.unitId') THEN 'Y' ELSE 'N' END;
    l_eff_date    DATE         := TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD');
    l_updated_by  VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.updatedBy'),'VBCS_USER');
  BEGIN
    UPDATE oc_catalogue_item
      SET status = NVL(l_status, status), item_name = NVL(l_item_name, item_name),
          description = NVL(l_desc, description),
          item_grouping_id = CASE WHEN l_has_group = 'Y' THEN l_grouping_id ELSE item_grouping_id END,
          unit_id          = CASE WHEN l_has_unit  = 'Y' THEN l_unit_id     ELSE unit_id END,
          effective_date = l_eff_date,
          updated_by = l_updated_by, updated_on = SYSTIMESTAMP
    WHERE item_id = :item_id;
    IF SQL%ROWCOUNT = 0 THEN :status_code := 404; HTP.P('{"error":"Not found"}');
    ELSE COMMIT; HTP.P('{"itemId":' || :item_id || '}'); END IF;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /


  PROMPT -- GET /oc/masters/catalogue-units  (full list — auto-REST /oc_catalogue_units/ pages at 25)
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'catalogue-units');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'catalogue-units', p_method=>'GET',
      p_source_type=>ORDS.source_type_collection_feed,
      p_items_per_page=>0,
      p_source=>q'[
  SELECT unit_id, unit_name, description,
         TO_CHAR(effective_date,'YYYY-MM-DD')          AS effective_date,
         status,
         created_by,
         TO_CHAR(created_on,'YYYY-MM-DD"T"HH24:MI:SS') AS created_on,
         updated_by,
         TO_CHAR(updated_on,'YYYY-MM-DD"T"HH24:MI:SS') AS updated_on
    FROM oc_catalogue_unit
   ORDER BY created_on
      ]');
    COMMIT;
  END;
  /

  PROMPT -- POST /oc/masters/catalogue-units
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'catalogue-units');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'catalogue-units', p_method=>'POST',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body CLOB := :body_text; l_id NUMBER;
  BEGIN
    INSERT INTO oc_catalogue_unit (unit_name, description, effective_date, status, created_by)
    VALUES (JSON_VALUE(l_body,'$.unitName'), JSON_VALUE(l_body,'$.description'),
            TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD'),
            NVL(JSON_VALUE(l_body,'$.status'),'Active'), JSON_VALUE(l_body,'$.createdBy'))
    RETURNING unit_id INTO l_id;
    COMMIT; :status_code := 201;
    HTP.P('{"unitId":' || l_id || '}');
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /

  PROMPT -- PUT /oc/masters/catalogue-units/:unit_id
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'catalogue-units/:unit_id');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'catalogue-units/:unit_id', p_method=>'PUT',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body       CLOB         := :body_text;
    l_status     VARCHAR2(20) := JSON_VALUE(l_body,'$.status');
    l_unit_name  VARCHAR2(100):= JSON_VALUE(l_body,'$.unitName');
    l_desc       VARCHAR2(500):= JSON_VALUE(l_body,'$.description');
    l_eff_date   DATE         := TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD');
    l_updated_by VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.updatedBy'),'VBCS_USER');
  BEGIN
    UPDATE oc_catalogue_unit
      SET status = NVL(l_status, status), unit_name = NVL(l_unit_name, unit_name),
          description = NVL(l_desc, description), effective_date = l_eff_date,
          updated_by = l_updated_by, updated_on = SYSTIMESTAMP
    WHERE unit_id = :unit_id;
    IF SQL%ROWCOUNT = 0 THEN :status_code := 404; HTP.P('{"error":"Not found"}');
    ELSE COMMIT; HTP.P('{"unitId":' || :unit_id || '}'); END IF;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /


  PROMPT -- GET /oc/masters/item-groupings  (full list — auto-REST /oc_item_groupings/ pages at 25)
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'item-groupings');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'item-groupings', p_method=>'GET',
      p_source_type=>ORDS.source_type_collection_feed,
      p_items_per_page=>0,
      p_source=>q'[
  SELECT grouping_id, grouping_name, description,
         TO_CHAR(effective_date,'YYYY-MM-DD')          AS effective_date,
         status,
         created_by,
         TO_CHAR(created_on,'YYYY-MM-DD"T"HH24:MI:SS') AS created_on,
         updated_by,
         TO_CHAR(updated_on,'YYYY-MM-DD"T"HH24:MI:SS') AS updated_on
    FROM oc_item_grouping
   ORDER BY created_on
      ]');
    COMMIT;
  END;
  /

  PROMPT -- POST /oc/masters/item-groupings
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'item-groupings');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'item-groupings', p_method=>'POST',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body CLOB := :body_text; l_id NUMBER;
  BEGIN
    INSERT INTO oc_item_grouping (grouping_name, description, effective_date, status, created_by)
    VALUES (JSON_VALUE(l_body,'$.groupingName'), JSON_VALUE(l_body,'$.description'),
            TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD'),
            NVL(JSON_VALUE(l_body,'$.status'),'Active'), JSON_VALUE(l_body,'$.createdBy'))
    RETURNING grouping_id INTO l_id;
    COMMIT; :status_code := 201;
    HTP.P('{"groupingId":' || l_id || '}');
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /

  PROMPT -- PUT + DELETE /oc/masters/item-groupings/:grouping_id
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'item-groupings/:grouping_id');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'item-groupings/:grouping_id', p_method=>'PUT',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
  DECLARE
    l_body       CLOB         := :body_text;
    l_status     VARCHAR2(20) := JSON_VALUE(l_body,'$.status');
    l_grp_name   VARCHAR2(150):= JSON_VALUE(l_body,'$.groupingName');
    l_desc       VARCHAR2(500):= JSON_VALUE(l_body,'$.description');
    l_eff_date   DATE         := TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD');
    l_updated_by VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.updatedBy'),'VBCS_USER');
  BEGIN
    UPDATE oc_item_grouping
      SET status = NVL(l_status, status), grouping_name = NVL(l_grp_name, grouping_name),
          description = NVL(l_desc, description), effective_date = l_eff_date,
          updated_by = l_updated_by, updated_on = SYSTIMESTAMP
    WHERE grouping_id = :grouping_id;
    IF SQL%ROWCOUNT = 0 THEN :status_code := 404; HTP.P('{"error":"Not found"}');
    ELSE COMMIT; HTP.P('{"groupingId":' || :grouping_id || '}'); END IF;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');

    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'item-groupings/:grouping_id', p_method=>'DELETE',
      p_source_type=>ORDS.source_type_plsql,
      p_source=>q'[
  DECLARE
    l_grp_name  VARCHAR2(150);
    l_item_cnt  NUMBER := 0;
  BEGIN
    BEGIN
      SELECT grouping_name INTO l_grp_name FROM oc_item_grouping WHERE grouping_id = :grouping_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      :status_code := 404; HTP.P('{"error":"Item grouping not found"}'); RETURN;
    END;

    SELECT COUNT(*) INTO l_item_cnt
      FROM oc_catalogue_item WHERE item_grouping_id = :grouping_id;

    IF l_item_cnt > 0 THEN
      :status_code := 409;
      HTP.P('{"error":"Cannot delete grouping ' || REPLACE(l_grp_name,'''','\''') ||
            ' — it is referenced by ' || l_item_cnt || ' item(s)."}');
      RETURN;
    END IF;

    DELETE FROM oc_item_grouping WHERE grouping_id = :grouping_id;
    IF SQL%ROWCOUNT = 0 THEN :status_code := 404; HTP.P('{"error":"Item grouping not found"}');
    ELSE COMMIT; :status_code := 204; END IF;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /

  PROMPT -- GET /oc/masters/in-use-item-groupings
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'in-use-item-groupings');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'in-use-item-groupings',
      p_method=>'GET', p_source_type=>ORDS.source_type_collection_feed,
      p_source=>q'[SELECT DISTINCT item_grouping_id AS "id" FROM oc_catalogue_item WHERE item_grouping_id IS NOT NULL]');
    COMMIT;
  END;
  /


  PROMPT -- GET /oc/masters/in-use-items and in-use-units
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'in-use-items');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'in-use-items',
      p_method=>'GET', p_source_type=>ORDS.source_type_collection_feed,
      p_source=>q'[SELECT DISTINCT item_id AS "id" FROM oc_rc_vol_line WHERE item_id IS NOT NULL]');

    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'in-use-units');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'in-use-units',
      p_method=>'GET', p_source_type=>ORDS.source_type_collection_feed,
      p_source=>q'[SELECT DISTINCT unit_id AS "id" FROM oc_rc_vol_line WHERE unit_id IS NOT NULL]');
    COMMIT;
  END;
  /


  -- ----------------------------------------------------------
  -- DELETE /oc/masters/countries/:country_id
  -- Blocks deletion if the country name is referenced in any
  -- active labor rate line or per-RC UOM billable hours config.
  -- ----------------------------------------------------------
  PROMPT -- DELETE /oc/masters/countries/:country_id
  BEGIN
    ORDS.DEFINE_HANDLER(
      p_module_name   => 'oc.masters',
      p_pattern       => 'countries/:country_id',
      p_method        => 'DELETE',
      p_source_type   => ORDS.source_type_plsql,
      p_source        => q'[
  DECLARE
    l_country_name  VARCHAR2(100);
    l_labor_count   NUMBER := 0;
    l_uom_count     NUMBER := 0;
  BEGIN
    -- Resolve the country name from the ID
    BEGIN
      SELECT country_name INTO l_country_name
        FROM oc_country WHERE country_id = :country_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        :status_code := 404;
        HTP.P('{"error":"Country not found"}');
        RETURN;
    END;

    -- Check usage in labor rate lines
    SELECT COUNT(*) INTO l_labor_count
      FROM oc_rc_labor_line
    WHERE UPPER(country) = UPPER(l_country_name);

    -- Check usage in per-RC UOM billable hours
    SELECT COUNT(*) INTO l_uom_count
      FROM oc_rc_uom_billable
    WHERE UPPER(country) = UPPER(l_country_name);

    IF l_labor_count > 0 OR l_uom_count > 0 THEN
      :status_code := 409;
      HTP.P('{"error":"Cannot delete country ' || REPLACE(l_country_name,'''','\''') ||
            ' — it is referenced in ' || l_labor_count || ' labor rate line(s) and ' ||
            l_uom_count || ' UOM billable hours config(s)."}');
      RETURN;
    END IF;

    DELETE FROM oc_country WHERE country_id = :country_id;

    IF SQL%ROWCOUNT = 0 THEN
      :status_code := 404;
      HTP.P('{"error":"Country not found"}');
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


  PROMPT -- GET + POST /oc/masters/opportunities
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'opportunities');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'opportunities', p_method=>'GET',
      p_source_type=>ORDS.source_type_collection_feed, p_items_per_page=>0,
      p_source=>q'[
  SELECT opportunity_id, opportunity_name, client_id, status, rate_card_id,
        created_by, created_on, updated_by, updated_on
    FROM oc_opportunities_master
  ORDER BY created_on DESC]');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'opportunities', p_method=>'POST',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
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
    COMMIT; :status_code := 201;
    HTP.P('{"opportunityId":' || l_id || '}');
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /

  PROMPT -- PUT + DELETE /oc/masters/opportunities/:opportunity_id
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'opportunities/:opportunity_id');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'opportunities/:opportunity_id', p_method=>'PUT',
      p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
      p_source=>q'[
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
    IF SQL%ROWCOUNT = 0 THEN :status_code := 404; HTP.P('{"error":"Not found"}');
    ELSE COMMIT; HTP.P('{"opportunityId":' || :opportunity_id || '}'); END IF;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'opportunities/:opportunity_id', p_method=>'DELETE',
      p_source_type=>ORDS.source_type_plsql,
      p_source=>q'[
  DECLARE
    l_rc_count  NUMBER := 0;
    l_est_count NUMBER := 0;
  BEGIN
    SELECT COUNT(*) INTO l_rc_count  FROM oc_rate_card  WHERE opportunity_id = :opportunity_id;
    SELECT COUNT(*) INTO l_est_count FROM oc_estimation WHERE opportunity_id = :opportunity_id;
    IF l_rc_count > 0 OR l_est_count > 0 THEN
      :status_code := 409;
      HTP.P('{"error":"Cannot delete — referenced by ' || l_rc_count ||
            ' rate card(s) and ' || l_est_count || ' estimation(s)."}');
      RETURN;
    END IF;
    DELETE FROM oc_opportunities_master WHERE opportunity_id = :opportunity_id;
    IF SQL%ROWCOUNT = 0 THEN :status_code := 404; HTP.P('{"error":"Not found"}');
    ELSE COMMIT; :status_code := 204; END IF;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
    COMMIT;
  END;
  /


  PROMPT -- PUT /oc/masters/country-locations/:country_id  (migration 38)
  BEGIN
    BEGIN
      ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'country-locations/:country_id');
    EXCEPTION WHEN OTHERS THEN NULL; END;
    ORDS.DEFINE_HANDLER(
      p_module_name   => 'oc.masters', p_pattern => 'country-locations/:country_id', p_method => 'PUT',
      p_source_type   => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
      p_source => q'[
DECLARE
  l_body   CLOB         := :body_text;
  l_type   VARCHAR2(20) := JSON_VALUE(l_body,'$.locationType');
  l_status VARCHAR2(20) := NVL(JSON_VALUE(l_body,'$.status'),'Active');
  l_by     VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.updatedBy'),'VBCS_USER');
BEGIN
  IF l_type NOT IN ('Onsite','Offshore') THEN
    :status_code := 400;
    HTP.P('{"error":"locationType must be Onsite or Offshore"}');
    RETURN;
  END IF;
  MERGE INTO oc_country_location_map m
  USING (SELECT :country_id AS country_id FROM dual) s
  ON (m.country_id = s.country_id)
  WHEN MATCHED THEN
    UPDATE SET m.location_type = l_type, m.status = l_status, m.updated_by = l_by
  WHEN NOT MATCHED THEN
    INSERT (country_id, location_type, status, created_by)
    VALUES (s.country_id, l_type, l_status, l_by);
  COMMIT;
  :status_code := 200;
  HTP.P('{"countryId":' || :country_id || ',"locationType":"' || l_type || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;]');
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('PUT /oc/masters/country-locations/:country_id defined.');
  END;
  /

  PROMPT -- GET /oc/masters/customer-audit  (full list, newest first — auto-REST /oc_customer_audit/ pages at 25)
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'customer-audit');
    ORDS.DEFINE_HANDLER(
      p_module_name=>'oc.masters', p_pattern=>'customer-audit', p_method=>'GET',
      p_source_type=>ORDS.source_type_collection_feed,
      p_items_per_page=>0,
      p_source=>q'[
  SELECT audit_id, entity_type, entity_id, entity_name, action,
         old_value, new_value, performed_by,
         TO_CHAR(action_timestamp,'YYYY-MM-DD"T"HH24:MI:SS') AS action_timestamp
    FROM oc_customer_audit
   ORDER BY action_timestamp DESC
      ]');
    COMMIT;
  END;
  /

  PROMPT -- POST /oc/masters/customer-audit  (migration 55)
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
    DBMS_OUTPUT.PUT_LINE('POST /oc/masters/customer-audit defined.');
  END;
  /

  PROMPT ============================================================
  PROMPT Verify
  PROMPT ============================================================

  -- verify query removed (user_ords_modules column names vary by ORDS version)

  PROMPT >> core/ords/03_ords_masters.sql complete.
