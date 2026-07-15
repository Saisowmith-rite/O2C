-- ============================================================
-- O2C Platform — CUMULATIVE ORDS DEFINITIONS  (cumulative_scripts/05_ords.sql)
-- ============================================================
-- This is the cumulative ORDS definitions file. It consolidates every
-- ORDS module definition and subsequent patch migration into a single,
-- ordered, runnable script (Level 1 consolidation).
--
-- ORDER OF APPLICATION:
--   1. Base module definitions are defined first (core ORDS modules,
--      then per-model ORDS modules).
--   2. Patch migrations are then applied IN ORDER below.
--
-- LAST-DEFINITION-WINS:
--   Many migrations re-define (patch) handlers that were defined earlier.
--   ORDS.DEFINE_HANDLER replaces a handler in place, so where a handler is
--   redefined more than once the LAST definition in this file is the one
--   that takes effect. This is intentional and safe — handlers are NOT
--   merged or de-duplicated; the ordering below guarantees the correct
--   FINAL state.
--
-- The original SQL text of each source is preserved EXACTLY (verbatim).
-- For "split" sources, only the ORDS-related statements are included;
-- table/view/package/DML statements from those files are excluded and
-- noted in the per-source banner.
--
-- Superseded ORDS migrations that are intentionally NOT included are
-- documented in the trailing comment block at the end of this file.
-- ============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- ============================================================
-- SOURCE: core/ords/01_ords_enable.sql
-- ============================================================
--==============================================================
-- core/ords/01_ords_enable.sql
-- O2C Platform — Enable ORDS auto-REST on core tables/views
--
-- Enables all core tables and views for auto-REST access.
-- Model-specific tables (oc_rc_vol_line, oc_rc_labor_line etc.)
-- are ORDS-enabled in their respective model scripts.
--
-- Depends on: core/01-07 (all core tables must exist)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Enable ORDS on schema
PROMPT ============================================================

-- Replace 'CLEANSERITE' with your actual schema name if different
BEGIN
  ORDS.ENABLE_SCHEMA(
    p_enabled     => TRUE,
    p_schema      => SYS_CONTEXT('USERENV','CURRENT_USER'),
    p_url_mapping_type => 'BASE_PATH',
    p_url_mapping_pattern => LOWER(SYS_CONTEXT('USERENV','CURRENT_USER')),
    p_auto_rest_auth => FALSE
  );
  DBMS_OUTPUT.PUT_LINE('Schema ORDS-enabled: ' || SYS_CONTEXT('USERENV','CURRENT_USER'));
  COMMIT;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Schema already enabled or error: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT Enable auto-REST on core tables and views
PROMPT ============================================================

DECLARE
  PROCEDURE enable_obj(p_object VARCHAR2, p_alias VARCHAR2, p_type VARCHAR2 DEFAULT 'TABLE') IS
  BEGIN
    ORDS.ENABLE_OBJECT(
      p_enabled        => TRUE,
      p_schema         => SYS_CONTEXT('USERENV','CURRENT_USER'),
      p_object         => p_object,
      p_object_type    => p_type,
      p_object_alias   => p_alias,
      p_auto_rest_auth => FALSE
    );
    DBMS_OUTPUT.PUT_LINE('  enabled ' || p_type || '  ' || p_object || ' -> ' || p_alias);
  END;
BEGIN
  -- Master Data
  enable_obj('OC_CUSTOMER_GROUP',        'oc_customer_groups');
  enable_obj('OC_CUSTOMER',              'oc_customers');
  enable_obj('OC_COUNTRY',              'oc_countries');
  enable_obj('OC_CURRENCY',             'oc_currencies');
  enable_obj('OC_CONVERSION_FACTOR',    'oc_conversion_factors');
  enable_obj('OC_CATALOGUE_ITEM',       'oc_catalogue_items');
  enable_obj('OC_CATALOGUE_UNIT',       'oc_catalogue_units');
  enable_obj('OC_ITEM_GROUPING',        'oc_item_groupings');

  -- Rate Card Header + Approval/History
  enable_obj('OC_RATE_CARD',            'oc_rate_cards');
  enable_obj('OC_RATE_CARD_APPROVAL',   'oc_rate_card_approvals');
  enable_obj('OC_RATE_CARD_HISTORY',    'oc_rate_card_history');

  -- Revenue Calc + Project
  enable_obj('OC_PROJECT',              'oc_projects');
  enable_obj('OC_REVENUE_CALC',         'oc_revenue_calcs');
  enable_obj('OC_REVENUE_CALC_LINE',    'oc_revenue_calc_lines');
  enable_obj('OC_REVENUE_CALC_APPROVAL','oc_revenue_calc_approvals');

  -- Auth
  enable_obj('OC_USERS',    'oc_users');
  enable_obj('OC_SESSIONS', 'oc_sessions');

  -- Views (read-only)
  enable_obj('V_OC_PROJECT_WITH_RC',   'oc_projects_with_approved_rc', 'VIEW');
  enable_obj('V_OC_RATE_CARD_SUMMARY', 'oc_rate_card_summary',         'VIEW');

  COMMIT;
END;
/


PROMPT ============================================================
PROMPT Verify
PROMPT ============================================================

-- verify query removed (user_ords_enabled_objects column names vary by ORDS version)

PROMPT >> core/ords/01_ords_enable.sql complete.

-- ============================================================
-- SOURCE: core/ords/02_ords_lov.sql
-- ============================================================
--==============================================================
-- core/ords/02_ords_lov.sql
-- O2C Platform — LOV ORDS Module (oc.lov)
--
-- Base path: /oc/lov/
-- All endpoints return active rows only for dropdown/LOV use.
--
-- Endpoints:
--   active-customer-groups       → lovActiveCustomerGroups
--   active-customers             → lovActiveCustomers
--   active-countries             → lovActiveCountries
--   active-currencies            → lovActiveCurrencies
--   active-items                 → lovActiveItems
--   active-units                 → lovActiveUnits
--   active-item-groupings        → lovActiveItemGroupings
--   assignable-units             → lovAssignableUnits (active, not tagged to another item)
--   items-with-lock              → lovItemsWithLock
--   units-with-lock              → lovUnitsWithLock
--   conversion-factors           → lovConversionFactors
--   projects-with-approved-ratecard → lovProjectsWithApprovedRatecard
--   opportunities                → lovOpportunities (active opps; JOIN customer for client_name)
--
-- Depends on: core/ords/01_ords_enable.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  ORDS.DELETE_MODULE(p_module_name => 'oc.lov');
  COMMIT;
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.lov',
    p_base_path      => '/oc/lov/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC lookup/LOV endpoints — active rows only.');
  COMMIT;
END;
/


PROMPT -- active-customer-groups
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-customer-groups');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-customer-groups',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT group_id, group_name
        FROM oc_customer_group
       WHERE status = 'Active'
       ORDER BY UPPER(group_name)
    ]');
  COMMIT;
END;
/

PROMPT -- active-customers
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-customers');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-customers',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT c.customer_id, c.customer_name, c.customer_code,
             c.group_id, g.group_name
        FROM oc_customer c
        JOIN oc_customer_group g ON g.group_id = c.group_id
       WHERE c.status = 'Active'
         AND (:group_id IS NULL OR c.group_id = :group_id)
       ORDER BY UPPER(c.customer_name)
    ]');
  COMMIT;
END;
/

PROMPT -- active-countries
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-countries');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-countries',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT country_id, continent, country_name, country_code
        FROM oc_country
       WHERE status = 'Active'
       ORDER BY UPPER(country_name)
    ]');
  COMMIT;
END;
/

PROMPT -- active-currencies
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-currencies');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-currencies',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT cu.currency_id, cu.currency_code,
             ct.country_name, ct.country_code
        FROM oc_currency cu
        JOIN oc_country  ct ON ct.country_id = cu.country_id
       WHERE cu.status = 'Active'
         AND (:country_id IS NULL OR cu.country_id = :country_id)
       ORDER BY cu.currency_code
    ]');
  COMMIT;
END;
/

PROMPT -- active-items
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-items');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-items',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT i.item_id, i.item_name, i.description,
             i.unit_id, u.unit_name
        FROM oc_catalogue_item i
        LEFT JOIN oc_catalogue_unit u ON u.unit_id = i.unit_id
       WHERE i.status = 'Active'
       ORDER BY UPPER(i.item_name)
    ]');
  COMMIT;
END;
/

PROMPT -- active-units
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-units');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-units',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT unit_id, unit_name, description
        FROM oc_catalogue_unit
       WHERE status = 'Active'
       ORDER BY UPPER(unit_name)
    ]');
  COMMIT;
END;
/

PROMPT -- active-item-groupings
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-item-groupings');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-item-groupings',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT grouping_id, grouping_name, description
        FROM oc_item_grouping
       WHERE status = 'Active'
       ORDER BY UPPER(grouping_name)
    ]');
  COMMIT;
END;
/

PROMPT -- assignable-units (active units NOT tagged to another item)
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'assignable-units');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'assignable-units',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT u.unit_id, u.unit_name, u.description
        FROM oc_catalogue_unit u
       WHERE u.status = 'Active'
         AND u.unit_id NOT IN (
               SELECT ci.unit_id
                 FROM oc_catalogue_item ci
                WHERE ci.unit_id IS NOT NULL
                  AND (:item_id IS NULL OR ci.item_id <> :item_id)
             )
       ORDER BY UPPER(u.unit_name)
    ]');
  COMMIT;
END;
/

PROMPT -- items-with-lock
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'items-with-lock');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'items-with-lock',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT item_id, item_name, description, status, is_locked
        FROM v_oc_catalogue_item_lock
       ORDER BY UPPER(item_name)
    ]');
  COMMIT;
END;
/

PROMPT -- units-with-lock
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'units-with-lock');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'units-with-lock',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT unit_id, unit_name, description, status, is_locked
        FROM v_oc_catalogue_unit_lock
       ORDER BY UPPER(unit_name)
    ]');
  COMMIT;
END;
/

PROMPT -- conversion-factors
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'conversion-factors');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'conversion-factors',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT conversion_id, currency_from, currency_to,
             effective_start_date, multiplier_rate, divisor, status
        FROM oc_conversion_factor
       WHERE (:currency_from IS NULL OR currency_from = :currency_from)
         AND (:currency_to   IS NULL OR currency_to   = :currency_to)
       ORDER BY effective_start_date DESC
    ]');
  COMMIT;
END;
/

PROMPT -- projects-with-approved-ratecard
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'projects-with-approved-ratecard');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'projects-with-approved-ratecard',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT project_id, project_number, project_name,
             customer_id, customer_name,
             approved_rate_card_id, approved_rate_card_number,
             currency_code
        FROM v_oc_project_with_rc
       WHERE (:customer_id IS NULL OR customer_id = :customer_id)
       ORDER BY project_number
    ]');
  COMMIT;
END;
/

PROMPT -- opportunities  (active opportunities for LOV; JOINs customer for client_name)
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'opportunities');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'opportunities',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT o.opportunity_id,
             o.opportunity_name,
             o.client_id,
             c.customer_name AS client_name,
             o.status
        FROM oc_opportunities_master o
        JOIN oc_customer c ON c.customer_id = o.client_id
       WHERE o.status NOT IN ('Cancelled', 'Lost')
       ORDER BY UPPER(o.opportunity_name)
    ]');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT Verify
PROMPT ============================================================

-- verify query removed (user_ords_modules column names vary by ORDS version)

PROMPT >> core/ords/02_ords_lov.sql complete.

-- ============================================================
-- SOURCE: core/ords/03_ords_masters.sql
-- ============================================================
  --==============================================================
  -- core/ords/03_ords_masters.sql
  -- O2C Platform — Masters CRUD ORDS Module (oc.masters)
  --
  -- Base path: /oc/masters/
  -- Endpoints: POST + PUT for all master entities
  --
  --   customer-groups        POST, PUT /:group_id
  --   customers              POST, PUT /:customer_id
  --   countries              POST, PUT /:country_id
  --   currencies             POST, PUT /:currency_id
  --   conversion-factors     POST, PUT /:conversion_id
  --   catalogue-items        POST, PUT /:item_id
  --   catalogue-units        POST, PUT /:unit_id
  --   item-groupings         POST, PUT /:grouping_id, DELETE /:grouping_id
  --   in-use-items           GET
  --   in-use-units           GET
  --   in-use-item-groupings  GET
  --
  -- Depends on: core/ords/01_ords_enable.sql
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


  PROMPT ============================================================
  PROMPT Verify
  PROMPT ============================================================

  -- verify query removed (user_ords_modules column names vary by ORDS version)

  PROMPT >> core/ords/03_ords_masters.sql complete.

-- ============================================================
-- SOURCE: core/ords/04_ords_auth.sql
-- ============================================================
--==============================================================
-- core/ords/04_ords_auth.sql
-- O2C Platform — Auth ORDS Module (oc.auth)
--
-- Base path: /oc/auth/
-- Endpoints:
--   POST  login             → authenticate, return session token
--   POST  logout            → invalidate session token
--   GET   session           → validate token, return user info
--   GET   users             → list all users
--   POST  users             → invite new user (Admin only)
--   PUT   users/:user_id    → update role/status/name
--   POST  set-password      → activate invited user via token
--   POST  resend-invite     → resend invite token
--   POST  reset-password    → Admin resets a user's password
--
-- Full rebuild on each run (DELETE_MODULE first).
-- Depends on: core/06_auth.sql (oc_users, oc_sessions, oc_invites)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.auth'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.auth',
    p_base_path      => '/oc/auth/',
    p_status         => 'PUBLISHED',
    p_items_per_page => 0
  );

  -- ── POST /oc/auth/login ──────────────────────────────────────
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'login');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'login', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
DECLARE
  v_uid   NUMBER; v_name VARCHAR2(200); v_role VARCHAR2(50);
  v_st    VARCHAR2(20); v_hash VARCHAR2(128); v_tok VARCHAR2(64);
  v_email VARCHAR2(255) := LOWER(:email);
  v_pw    VARCHAR2(255) := :password;
BEGIN
  BEGIN
    SELECT user_id, full_name, role, status, password_hash
      INTO v_uid, v_name, v_role, v_st, v_hash
      FROM oc_users WHERE LOWER(email) = v_email;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    OWA_UTIL.STATUS_LINE(401,''Unauthorized'');
    HTP.P(''{"error":"Invalid email or password"}''); RETURN;
  END;
  IF v_st = ''Invited'' THEN
    OWA_UTIL.STATUS_LINE(403,''Forbidden'');
    HTP.P(''{"error":"Please set your password first using the invite link."}''); RETURN;
  END IF;
  IF v_st != ''Active'' THEN
    OWA_UTIL.STATUS_LINE(403,''Forbidden'');
    HTP.P(''{"error":"Account is inactive. Contact admin."}''); RETURN;
  END IF;
  IF v_hash != oc_hash_password(v_email, v_pw) THEN
    OWA_UTIL.STATUS_LINE(401,''Unauthorized'');
    HTP.P(''{"error":"Invalid email or password"}''); RETURN;
  END IF;
  v_tok := RAWTOHEX(DBMS_CRYPTO.RANDOMBYTES(32));
  DELETE FROM oc_sessions WHERE user_id = v_uid AND expires_on < SYSTIMESTAMP;
  INSERT INTO oc_sessions (user_id, token, expires_on)
    VALUES (v_uid, v_tok, SYSTIMESTAMP + INTERVAL ''24'' HOUR);
  COMMIT;
  HTP.P(''{"token":"'' || v_tok || ''","userId":'' || v_uid
    || '',"fullName":"'' || v_name || ''","email":"'' || v_email
    || ''","role":"'' || v_role || ''"}'');
END;'
  );

  -- ── POST /oc/auth/logout ─────────────────────────────────────
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'logout');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'logout', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
BEGIN
  DELETE FROM oc_sessions WHERE token = :token; COMMIT;
  HTP.P(''{"status":"logged_out"}'');
END;'
  );

  -- ── GET /oc/auth/session ─────────────────────────────────────
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'session');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'session', p_method => 'GET',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
DECLARE
  v_tok VARCHAR2(64) := :token;
  v_uid NUMBER; v_name VARCHAR2(200); v_email VARCHAR2(255); v_role VARCHAR2(50);
BEGIN
  BEGIN
    SELECT u.user_id, u.full_name, u.email, u.role
      INTO v_uid, v_name, v_email, v_role
      FROM oc_sessions s JOIN oc_users u ON u.user_id = s.user_id
     WHERE s.token = v_tok AND s.expires_on > SYSTIMESTAMP AND u.status = ''Active'';
  EXCEPTION WHEN NO_DATA_FOUND THEN
    OWA_UTIL.STATUS_LINE(401,''Unauthorized'');
    HTP.P(''{"error":"Session expired or invalid"}''); RETURN;
  END;
  HTP.P(''{"userId":'' || v_uid || '',"fullName":"'' || v_name
    || ''","email":"'' || v_email || ''","role":"'' || v_role || ''"}'');
END;'
  );

  -- ── GET /oc/auth/users ───────────────────────────────────────
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'users');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'users', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[SELECT user_id, email, full_name, role, status,
                          TO_CHAR(created_on,'YYYY-MM-DD HH24:MI:SS') AS created_on
                     FROM oc_users ORDER BY user_id]'
  );

  -- ── POST /oc/auth/users  (invite) ────────────────────────────
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'users', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
DECLARE
  v_email  VARCHAR2(255) := LOWER(:email);
  v_name   VARCHAR2(200) := :full_name;
  v_role   VARCHAR2(50)  := NVL(:role, ''PM'');
  v_exists NUMBER; v_uid NUMBER; v_tok VARCHAR2(64);
BEGIN
  SELECT COUNT(*) INTO v_exists FROM oc_users WHERE LOWER(email) = v_email;
  IF v_exists > 0 THEN
    OWA_UTIL.STATUS_LINE(409,''Conflict'');
    HTP.P(''{"error":"Email already registered"}''); RETURN;
  END IF;
  INSERT INTO oc_users (email, password_hash, full_name, role, status)
    VALUES (v_email, NULL, v_name, v_role, ''Invited'')
    RETURNING user_id INTO v_uid;
  v_tok := RAWTOHEX(DBMS_CRYPTO.RANDOMBYTES(32));
  INSERT INTO oc_invites (user_id, invite_token, expires_on)
    VALUES (v_uid, v_tok, SYSTIMESTAMP + INTERVAL ''7'' DAY);
  COMMIT;
  HTP.P(''{"status":"invited","email":"'' || v_email
    || ''","inviteToken":"'' || v_tok || ''","userId":'' || v_uid || ''}'');
END;'
  );

  -- ── PUT /oc/auth/users/:user_id ──────────────────────────────
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'users/:user_id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'users/:user_id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
DECLARE v_id NUMBER := :user_id;
BEGIN
  UPDATE oc_users
     SET role      = NVL(:role,      role),
         status    = NVL(:status,    status),
         full_name = NVL(:full_name, full_name)
   WHERE user_id = v_id;
  IF SQL%ROWCOUNT = 0 THEN
    OWA_UTIL.STATUS_LINE(404,''Not Found'');
    HTP.P(''{"error":"User not found"}'');
  ELSE COMMIT; HTP.P(''{"status":"updated"}''); END IF;
END;'
  );

  -- ── POST /oc/auth/set-password ───────────────────────────────
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'set-password');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'set-password', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
DECLARE
  v_tok    VARCHAR2(64)  := :invite_token;
  v_pw     VARCHAR2(255) := :password;
  v_uid    NUMBER; v_email VARCHAR2(255);
BEGIN
  BEGIN
    SELECT i.user_id, u.email INTO v_uid, v_email
      FROM oc_invites i JOIN oc_users u ON u.user_id = i.user_id
     WHERE i.invite_token = v_tok AND i.used = ''N'' AND i.expires_on > SYSTIMESTAMP;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    OWA_UTIL.STATUS_LINE(400,''Bad Request'');
    HTP.P(''{"error":"Invalid or expired invite token"}''); RETURN;
  END;
  IF v_pw IS NULL OR LENGTH(v_pw) < 6 THEN
    OWA_UTIL.STATUS_LINE(400,''Bad Request'');
    HTP.P(''{"error":"Password must be at least 6 characters"}''); RETURN;
  END IF;
  UPDATE oc_users SET password_hash = oc_hash_password(v_email, v_pw), status = ''Active''
   WHERE user_id = v_uid;
  UPDATE oc_invites SET used = ''Y'' WHERE invite_token = v_tok;
  COMMIT;
  HTP.P(''{"status":"activated","email":"'' || v_email || ''"}'');
END;'
  );

  -- ── POST /oc/auth/resend-invite ──────────────────────────────
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'resend-invite');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'resend-invite', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
DECLARE
  v_uid NUMBER := :user_id; v_tok VARCHAR2(64); v_email VARCHAR2(255);
BEGIN
  SELECT email INTO v_email FROM oc_users WHERE user_id = v_uid AND status = ''Invited'';
  UPDATE oc_invites SET used = ''Y'' WHERE user_id = v_uid AND used = ''N'';
  v_tok := RAWTOHEX(DBMS_CRYPTO.RANDOMBYTES(32));
  INSERT INTO oc_invites (user_id, invite_token, expires_on)
    VALUES (v_uid, v_tok, SYSTIMESTAMP + INTERVAL ''7'' DAY);
  COMMIT;
  HTP.P(''{"status":"resent","inviteToken":"'' || v_tok || ''","email":"'' || v_email || ''"}'');
EXCEPTION WHEN NO_DATA_FOUND THEN
  OWA_UTIL.STATUS_LINE(400,''Bad Request'');
  HTP.P(''{"error":"User not found or not in Invited status"}'');
END;'
  );

  -- ── POST /oc/auth/reset-password ─────────────────────────────
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'reset-password');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'reset-password', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
DECLARE
  v_uid   NUMBER       := :user_id;
  v_tok   VARCHAR2(64);
  v_email VARCHAR2(255);
BEGIN
  BEGIN
    SELECT email INTO v_email FROM oc_users WHERE user_id = v_uid AND status = ''Active'';
  EXCEPTION WHEN NO_DATA_FOUND THEN
    OWA_UTIL.STATUS_LINE(400,''Bad Request'');
    HTP.P(''{"error":"User not found or not Active"}''); RETURN;
  END;
  UPDATE oc_invites SET used = ''Y'' WHERE user_id = v_uid AND used = ''N'';
  v_tok := RAWTOHEX(DBMS_CRYPTO.RANDOMBYTES(32));
  INSERT INTO oc_invites (user_id, invite_token, expires_on)
    VALUES (v_uid, v_tok, SYSTIMESTAMP + INTERVAL ''24'' HOUR);
  UPDATE oc_users SET password_hash = NULL WHERE user_id = v_uid;
  COMMIT;
  HTP.P(''{"status":"reset","inviteToken":"'' || v_tok || ''","email":"'' || v_email || ''"}'');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  OWA_UTIL.STATUS_LINE(500,''Internal Server Error'');
  HTP.P(''{"error":"'' || REPLACE(SQLERRM,''"'',''\\"'') || ''"}'');
END;'
  );

  COMMIT;
END;
/

PROMPT >> core/ords/04_ords_auth.sql complete.

-- ============================================================
-- SOURCE: core/ords/05_ords_milestone.sql
-- ============================================================
--==============================================================
-- core/ords/05_ords_milestone.sql
-- O2C Platform — Milestone ORDS Module (oc.milestone)
--
-- Base path: /oc/milestone/
-- Endpoints:
--   GET   :rc_id/milestones                    → list lines for a rate card
--   POST  :rc_id/milestones/create             → add milestone line (auto line_no)
--   PUT   :rc_id/milestones/:milestone_id      → partial update (404 if absent)
--   POST  :rc_id/milestones/:milestone_id/delete → delete line (404 if absent)
--
-- Shared by both Milestone (FPP) and Capacity (FCP) revenue models.
-- Full rebuild (DELETE_MODULE first).
-- Depends on: models/milestone/01_tables.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.milestone'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.milestone',
    p_base_path      => '/oc/milestone/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Milestone/Capacity model — milestone line items.'
  );
  COMMIT;
END;
/


-- ── GET /oc/milestone/:rc_id/milestones ──────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.milestone', p_pattern => ':rc_id/milestones');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.milestone', p_pattern => ':rc_id/milestones', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT m.milestone_id,
             m.rate_card_id,
             m.line_no,
             m.milestone_name,
             TO_CHAR(m.target_date, 'YYYY-MM-DD') AS target_date,
             m.fixed_amount,
             m.percent_of_total,
             m.sign_off_definition,
             m.impact,
             m.accrual_status,
             m.created_by,
             TO_CHAR(m.created_on, 'YYYY-MM-DD"T"HH24:MI:SS') AS created_on,
             m.updated_by,
             TO_CHAR(m.updated_on, 'YYYY-MM-DD"T"HH24:MI:SS') AS updated_on
        FROM oc_rc_milestone m
       WHERE m.rate_card_id = :rc_id
       ORDER BY m.line_no
    ]');
  COMMIT;
END;
/


-- ── POST /oc/milestone/:rc_id/milestones/create ──────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.milestone', p_pattern => ':rc_id/milestones/create');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.milestone', p_pattern => ':rc_id/milestones/create', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body        CLOB   := :body_text;
  l_id          NUMBER;
  l_next_no     NUMBER;
BEGIN
  SELECT NVL(MAX(line_no), 0) + 1 INTO l_next_no
    FROM oc_rc_milestone WHERE rate_card_id = :rc_id;

  INSERT INTO oc_rc_milestone (
    rate_card_id, line_no, milestone_name, target_date,
    fixed_amount, percent_of_total,
    sign_off_definition, impact,
    accrual_status, created_by)
  VALUES (
    :rc_id,
    l_next_no,
    JSON_VALUE(l_body, '$.milestoneName'),
    CASE WHEN JSON_VALUE(l_body, '$.targetDate') IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body, '$.targetDate'), 1, 10), 'YYYY-MM-DD') END,
    TO_NUMBER(JSON_VALUE(l_body, '$.fixedAmount')),
    TO_NUMBER(JSON_VALUE(l_body, '$.percentOfTotal')),
    JSON_VALUE(l_body, '$.signOffDefinition'),
    JSON_VALUE(l_body, '$.impact'),
    NVL(JSON_VALUE(l_body, '$.accrualStatus'), 'Pending'),
    NVL(JSON_VALUE(l_body, '$.createdBy'), 'VBCS_USER'))
  RETURNING milestone_id INTO l_id;

  COMMIT;
  :status_code := 201;
  HTP.P('{"milestoneId":' || l_id || ',"lineNo":' || l_next_no || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── PUT /oc/milestone/:rc_id/milestones/:milestone_id ────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.milestone', p_pattern => ':rc_id/milestones/:milestone_id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.milestone', p_pattern => ':rc_id/milestones/:milestone_id', p_method => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
BEGIN
  UPDATE oc_rc_milestone
     SET milestone_name      = NVL(JSON_VALUE(l_body, '$.milestoneName'),    milestone_name),
         target_date         = CASE WHEN JSON_VALUE(l_body, '$.targetDate') IS NULL
                                    THEN target_date
                                    ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body, '$.targetDate'), 1, 10), 'YYYY-MM-DD')
                               END,
         fixed_amount        = NVL(TO_NUMBER(JSON_VALUE(l_body, '$.fixedAmount')),      fixed_amount),
         percent_of_total    = NVL(TO_NUMBER(JSON_VALUE(l_body, '$.percentOfTotal')),   percent_of_total),
         sign_off_definition = NVL(JSON_VALUE(l_body, '$.signOffDefinition'), sign_off_definition),
         impact              = NVL(JSON_VALUE(l_body, '$.impact'),            impact),
         accrual_status      = NVL(JSON_VALUE(l_body, '$.accrualStatus'),     accrual_status),
         updated_by          = NVL(JSON_VALUE(l_body, '$.updatedBy'),         'VBCS_USER'),
         updated_on          = SYSTIMESTAMP
   WHERE milestone_id = :milestone_id
     AND rate_card_id = :rc_id;

  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Milestone not found"}');
  ELSE
    COMMIT;
    HTP.P('{"milestoneId":' || :milestone_id || ',"status":"updated"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── POST /oc/milestone/:rc_id/milestones/:milestone_id/delete ─
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.milestone',
                       p_pattern     => ':rc_id/milestones/:milestone_id/delete');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.milestone',
    p_pattern     => ':rc_id/milestones/:milestone_id/delete',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
BEGIN
  DELETE FROM oc_rc_milestone
   WHERE milestone_id = :milestone_id
     AND rate_card_id = :rc_id;

  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Milestone not found"}');
  ELSE
    COMMIT;
    HTP.P('{"status":"deleted"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ]');
  COMMIT;
END;
/


PROMPT >> core/ords/05_ords_milestone.sql complete.
PROMPT >> Module: oc.milestone  Base path: /oc/milestone/
PROMPT >> Endpoints: GET/POST milestones, PUT milestone, POST milestone/delete

-- ============================================================
-- SOURCE: core/ords/06_ords_date_format.sql
-- ============================================================
--==============================================================
-- core/ords/06_ords_date_format.sql
-- O2C Platform — Date Format ORDS Module (oc.date-format)
--
-- Base path: /oc/date-format/
-- Endpoints:
--   GET  list                   → all date formats
--   GET  active                 → currently active format
--   PUT  :format_id/activate    → set active (deactivates others)
--
-- Depends on: core/08_date_format.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.date-format'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.date-format',
    p_base_path      => '/oc/date-format/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Date Format configuration.'
  );
  COMMIT;
END;
/


-- ── GET /oc/date-format/list ─────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.date-format', p_pattern => 'list');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.date-format', p_pattern => 'list', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT format_id, format_key, format_label, format_display, is_active
        FROM oc_date_format
       ORDER BY format_id
    ]');
  COMMIT;
END;
/


-- ── GET /oc/date-format/active ───────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.date-format', p_pattern => 'active');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.date-format', p_pattern => 'active', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT format_id, format_key, format_label, format_display, is_active
        FROM oc_date_format
       WHERE is_active = 'Y'
    ]');
  COMMIT;
END;
/


-- ── PUT /oc/date-format/:format_id/activate ──────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.date-format', p_pattern => ':format_id/activate');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.date-format',
    p_pattern       => ':format_id/activate',
    p_method        => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body       CLOB   := :body_text;
  l_updated_by VARCHAR2(100);
  l_cnt        NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_cnt FROM oc_date_format WHERE format_id = :format_id;
  IF l_cnt = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Date format not found"}');
    RETURN;
  END IF;

  l_updated_by := NVL(JSON_VALUE(l_body, '$.updated_by'), 'VBCS_USER');

  UPDATE oc_date_format SET is_active = 'N' WHERE is_active = 'Y';
  UPDATE oc_date_format SET is_active = 'Y' WHERE format_id = :format_id;
  COMMIT;

  HTP.P('{"formatId":' || :format_id || ',"status":"activated"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


PROMPT >> core/ords/06_ords_date_format.sql complete.
PROMPT >> Module: oc.date-format  Base path: /oc/date-format/
PROMPT >> Endpoints: GET list, GET active, PUT :format_id/activate

-- ============================================================
-- SOURCE: models/volume/02_ords.sql
-- ============================================================
--==============================================================
-- models/volume/02_ords.sql
-- O2C Platform — Rate Card ORDS Module (oc.ratecard)
--
-- Base path: /oc/ratecards/
-- Endpoints:
--   GET   list                        → rate card summary list (filterable)
--   GET   :id                         → full RC + model-aware lines JSON
--   POST  create                      → new Draft RC (all models)
--   POST  :id/update                  → replace header + lines
--   POST  :id/copy                    → clone to new Draft
--   POST  :id/submit                  → Draft → PendingL1
--   POST  :id/approve-l1              → PendingL1 → PendingL2  (SOD)
--   POST  :id/approve-l2              → PendingL2 → Approved   (SOD)
--   POST  :id/reject                  → PendingL1|L2 → Rejected
--   POST  :id/cancel                  → any → Cancelled
--   GET   :id/history                 → version snapshots (desc)
--   GET   :id/additional-info         → T&M additional info + COLA + discounts
--   POST  :id/additional-info         → save/replace T&M additional info
--   GET   roles                       → role catalogue (filterable by client)
--   POST  roles/create                → add role
--   PUT   roles/:role_id              → update role
--   DELETE roles/:role_id             → delete role
--   GET   :id/billable-hours          → per-RC UOM billable hours config
--   POST  :id/billable-hours          → replace per-RC billable hours
--
-- Full rebuild (DELETE_MODULE first).
-- Final state: legacy 12 + 37 + new T&M/Milestone/Capacity structure.
-- Depends on: core/02, core/04_views, models/volume/01, models/tm/03,
--             models/milestone/01, models/tm/06_uom_billable_per_rc
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.ratecard'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.ratecard',
    p_base_path      => '/oc/ratecards/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Rate Card — model-aware (Volume / Labor T&M / Capacity / Milestone).'
  );
  COMMIT;
END;
/


-- ── GET /oc/ratecards/list ───────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => 'list');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => 'list', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT rate_card_id, rate_card_number, client_name,
             opportunity_name, currency_code, contract_number,
             status, revenue_model, version_no,
             effective_start_date, effective_end_date,
             line_count, created_by, created_on
        FROM v_oc_rate_card_summary
       WHERE (:status IS NULL OR status = :status)
         AND (:client_name IS NULL OR UPPER(client_name) LIKE '%' || UPPER(:client_name) || '%')
         AND (:revenue_model IS NULL OR revenue_model = :revenue_model)
       ORDER BY created_on DESC
    ]');
  COMMIT;
END;
/


-- ── GET /oc/ratecards/:id ────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => ':id', p_method => 'GET',
    p_source_type => ORDS.source_type_media,
    p_source => q'~
SELECT 'application/json',
 JSON_OBJECT(
   'rateCardId'         VALUE rc.rate_card_id,
   'rateCardNumber'     VALUE rc.rate_card_number,
   'clientId'           VALUE rc.client_id,
   'clientName'         VALUE (SELECT customer_name FROM oc_customer WHERE customer_id = rc.client_id),
   'opportunityName'    VALUE rc.opportunity_name,
   'opportunityId'      VALUE rc.opportunity_id,
   'currencyCode'       VALUE rc.currency_code,
   'contractNumber'     VALUE rc.contract_number,
   'revenueModel'       VALUE rc.revenue_model,
   'status'             VALUE rc.status,
   'versionNo'          VALUE rc.version_no,
   'uom'                VALUE rc.uom,
   'estimatedRevenue'   VALUE rc.estimated_revenue,
   'effectiveStartDate' VALUE TO_CHAR(rc.effective_start_date, 'YYYY-MM-DD'),
   'effectiveEndDate'   VALUE TO_CHAR(rc.effective_end_date,   'YYYY-MM-DD'),
   'contractStartDate'  VALUE TO_CHAR(rc.contract_start_date,  'YYYY-MM-DD'),
   'contractEndDate'    VALUE TO_CHAR(rc.contract_end_date,    'YYYY-MM-DD'),
   'submittedBy'        VALUE rc.submitted_by,
   'submittedOn'        VALUE TO_CHAR(rc.submitted_on,   'YYYY-MM-DD"T"HH24:MI:SS'),
   'l1ApprovedBy'       VALUE rc.l1_approved_by,
   'l1ApprovedOn'       VALUE TO_CHAR(rc.l1_approved_on, 'YYYY-MM-DD"T"HH24:MI:SS'),
   'l2ApprovedBy'       VALUE rc.l2_approved_by,
   'l2ApprovedOn'       VALUE TO_CHAR(rc.l2_approved_on, 'YYYY-MM-DD"T"HH24:MI:SS'),
   'cancelledBy'        VALUE rc.cancelled_by,
   'rejectionReason'    VALUE rc.rejection_reason,
   'createdBy'          VALUE rc.created_by,
   'createdOn'          VALUE TO_CHAR(rc.created_on, 'YYYY-MM-DD"T"HH24:MI:SS'),
   'lines'              VALUE (
     CASE rc.revenue_model
       WHEN 'Volume' THEN
         (SELECT JSON_ARRAYAGG(
            JSON_OBJECT(
              'lineId'             VALUE vl.line_id,
              'lineNo'             VALUE vl.line_no,
              'itemId'             VALUE vl.item_id,
              'itemName'           VALUE (SELECT item_name FROM oc_catalogue_item WHERE item_id = vl.item_id),
              'unitId'             VALUE vl.unit_id,
              'unitName'           VALUE (SELECT unit_name FROM oc_catalogue_unit WHERE unit_id = vl.unit_id),
              'rateType'           VALUE vl.rate_type,
              'rate'               VALUE vl.rate,
              'fixedAmount'        VALUE vl.fixed_amount,
              'mbgApplicable'      VALUE vl.mbg_applicable,
              'mbgAmount'          VALUE vl.mbg_amount,
              'deadbandApplicable' VALUE vl.deadband_applicable,
              'deadbandType'       VALUE vl.deadband_type,
              'baselineVolume'     VALUE vl.baseline_volume,
              'upsidePct'          VALUE vl.upside_pct,
              'downsidePct'        VALUE vl.downside_pct,
              'arcUnitRate'        VALUE vl.arc_unit_rate,
              'rrcUnitRate'        VALUE vl.rrc_unit_rate,
              'revenueCalcFrom'    VALUE vl.revenue_calc_from,
              'quarterlyAdhoc'     VALUE vl.quarterly_adhoc,
              'location'           VALUE vl.location,
              'effectiveStartDate' VALUE TO_CHAR(vl.effective_start_date, 'YYYY-MM-DD'),
              'effectiveEndDate'   VALUE TO_CHAR(vl.effective_end_date,   'YYYY-MM-DD'),
              'slabs' VALUE (
                SELECT JSON_ARRAYAGG(
                  JSON_OBJECT(
                    'slabNo'     VALUE s.slab_no,
                    'volumeFrom' VALUE s.volume_from,
                    'volumeTo'   VALUE s.volume_to,
                    'slabRate'   VALUE s.slab_rate)
                  ORDER BY s.slab_no RETURNING CLOB)
                FROM oc_rc_vol_slab s WHERE s.line_id = vl.line_id),
              'tiers' VALUE (
                SELECT JSON_ARRAYAGG(
                  JSON_OBJECT(
                    'direction'         VALUE t.direction,
                    'tierNo'            VALUE t.tier_no,
                    'tierLabel'         VALUE t.tier_label,
                    'unitRateChangePct' VALUE t.unit_rate_change_pct,
                    'tierUnitRate'      VALUE t.tier_unit_rate,
                    'tierAmount'        VALUE t.tier_amount,
                    'volumeFrom'        VALUE t.volume_from,
                    'volumeTo'          VALUE t.volume_to)
                  ORDER BY t.direction, t.tier_no RETURNING CLOB)
                FROM oc_rc_vol_tier t WHERE t.line_id = vl.line_id),
              'locations' VALUE (
                SELECT JSON_ARRAYAGG(
                  JSON_OBJECT(
                    'countryId'   VALUE loc.country_id,
                    'countryName' VALUE (SELECT country_name FROM oc_country WHERE country_id = loc.country_id),
                    'countryCode' VALUE (SELECT country_code FROM oc_country WHERE country_id = loc.country_id))
                  ORDER BY loc.country_id RETURNING CLOB)
                FROM oc_rc_vol_line_location loc WHERE loc.line_id = vl.line_id)
              RETURNING CLOB)
            ORDER BY vl.line_no RETURNING CLOB)
          FROM oc_rc_vol_line vl WHERE vl.rate_card_id = rc.rate_card_id)
       WHEN 'Labor / T&M' THEN
         (SELECT JSON_ARRAYAGG(
            JSON_OBJECT(
              'lineId'             VALUE ll.line_id,
              'lineNo'             VALUE ll.line_no,
              'roleCatalogueId'    VALUE ll.role_catalogue_id,
              'roleName'           VALUE ll.role_name,
              'bandGrade'          VALUE ll.band_grade,
              'country'            VALUE ll.country,
              'uom'                VALUE ll.uom,
              'uomBillRate'        VALUE ll.uom_bill_rate,
              'billRatePerHour'    VALUE ll.bill_rate_per_hour,
              'effectiveStartDate' VALUE TO_CHAR(ll.effective_start_date, 'YYYY-MM-DD'),
              'effectiveEndDate'   VALUE TO_CHAR(ll.effective_end_date,   'YYYY-MM-DD')
              RETURNING CLOB)
            ORDER BY ll.line_no RETURNING CLOB)
          FROM oc_rc_labor_line ll WHERE ll.rate_card_id = rc.rate_card_id)
       WHEN 'Capacity' THEN
         (SELECT JSON_ARRAYAGG(
            JSON_OBJECT(
              'milestoneId'   VALUE m.milestone_id,
              'lineNo'        VALUE m.line_no,
              'milestoneName' VALUE m.milestone_name,
              'targetDate'    VALUE TO_CHAR(m.target_date, 'YYYY-MM-DD'),
              'fixedAmount'   VALUE m.fixed_amount
              RETURNING CLOB)
            ORDER BY m.line_no RETURNING CLOB)
          FROM oc_rc_milestone m WHERE m.rate_card_id = rc.rate_card_id)
       WHEN 'Milestone' THEN
         (SELECT JSON_ARRAYAGG(
            JSON_OBJECT(
              'milestoneId'       VALUE m.milestone_id,
              'lineNo'            VALUE m.line_no,
              'milestoneName'     VALUE m.milestone_name,
              'targetDate'        VALUE TO_CHAR(m.target_date, 'YYYY-MM-DD'),
              'fixedAmount'       VALUE m.fixed_amount,
              'signOffDefinition' VALUE m.sign_off_definition,
              'impact'            VALUE m.impact,
              'percentOfTotal'    VALUE m.percent_of_total,
              'accrualStatus'     VALUE m.accrual_status
              RETURNING CLOB)
            ORDER BY m.line_no RETURNING CLOB)
          FROM oc_rc_milestone m WHERE m.rate_card_id = rc.rate_card_id)
       ELSE TO_CLOB('[]')
     END
   ) FORMAT JSON
   RETURNING CLOB)
  FROM oc_rate_card rc
 WHERE rc.rate_card_id = :id
    ~');
  COMMIT;
END;
/


-- ── POST /oc/ratecards/create ────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => 'create');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => 'create', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body  CLOB          := :body_text;
  l_user  VARCHAR2(100) := JSON_VALUE(l_body,'$.createdBy');
  l_model VARCHAR2(30)  := NVL(JSON_VALUE(l_body,'$.revenueModel'),'Volume');
  l_rc_id NUMBER;
  l_rc_num VARCHAR2(40);
  l_line_id NUMBER;
  l_bph     NUMBER;
  l_hours   NUMBER;
BEGIN
  INSERT INTO oc_rate_card (
    client_id, opportunity_name, opportunity_id,
    currency_code, contract_number, status, version_no, created_by,
    revenue_model, uom, estimated_revenue,
    effective_start_date, effective_end_date,
    contract_start_date,  contract_end_date)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_body,'$.clientId')),
    JSON_VALUE(l_body,'$.opportunityName'),
    JSON_VALUE(l_body,'$.opportunityId'),
    JSON_VALUE(l_body,'$.currencyCode'),
    JSON_VALUE(l_body,'$.contractNumber'),
    'Draft', 1, l_user, l_model,
    JSON_VALUE(l_body,'$.uom'),
    TO_NUMBER(JSON_VALUE(l_body,'$.estimatedRevenue')),
    CASE WHEN JSON_VALUE(l_body,'$.effectiveStartDate') IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveStartDate'),1,10),'YYYY-MM-DD') END,
    CASE WHEN JSON_VALUE(l_body,'$.effectiveEndDate')   IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveEndDate'),  1,10),'YYYY-MM-DD') END,
    CASE WHEN JSON_VALUE(l_body,'$.contractStartDate')  IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.contractStartDate'), 1,10),'YYYY-MM-DD') END,
    CASE WHEN JSON_VALUE(l_body,'$.contractEndDate')    IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.contractEndDate'),   1,10),'YYYY-MM-DD') END)
  RETURNING rate_card_id, rate_card_number INTO l_rc_id, l_rc_num;

  IF l_model = 'Volume' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no             NUMBER       PATH '$.lineNo',
        item_id             NUMBER       PATH '$.itemId',
        unit_id             NUMBER       PATH '$.unitId',
        rate_type           VARCHAR2(30) PATH '$.rateType',
        rate                NUMBER       PATH '$.rate',
        fixed_amount        NUMBER       PATH '$.fixedAmount',
        mbg_applicable      VARCHAR2(3)  PATH '$.mbgApplicable',
        mbg_amount          NUMBER       PATH '$.mbgAmount',
        deadband_applicable VARCHAR2(3)  PATH '$.deadbandApplicable',
        deadband_type       VARCHAR2(30) PATH '$.deadbandType',
        baseline_volume     NUMBER       PATH '$.baselineVolume',
        upside_pct          NUMBER       PATH '$.upsidePct',
        downside_pct        NUMBER       PATH '$.downsidePct',
        arc_unit_rate       NUMBER       PATH '$.arcUnitRate',
        rrc_unit_rate       NUMBER       PATH '$.rrcUnitRate',
        revenue_calc_from   VARCHAR2(30) PATH '$.revenueCalcFrom',
        quarterly_adhoc     VARCHAR2(3)  PATH '$.quarterlyAdhoc',
        eff_start_str       VARCHAR2(50) PATH '$.effectiveStartDate',
        eff_end_str         VARCHAR2(50) PATH '$.effectiveEndDate',
        location            VARCHAR2(1000) PATH '$.location',
        slabs_json          CLOB FORMAT JSON PATH '$.slabs',
        tiers_json          CLOB FORMAT JSON PATH '$.tiers',
        locations_json      CLOB FORMAT JSON PATH '$.locations'))
    ) LOOP
      INSERT INTO oc_rc_vol_line (
        rate_card_id, line_no, item_id, unit_id,
        rate_type, rate, fixed_amount,
        mbg_applicable, mbg_amount,
        deadband_applicable, deadband_type,
        baseline_volume, upside_pct, downside_pct,
        arc_unit_rate, rrc_unit_rate,
        revenue_calc_from, quarterly_adhoc,
        effective_start_date, effective_end_date,
        location,
        created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.item_id, ln.unit_id,
              ln.rate_type, ln.rate, ln.fixed_amount,
              NVL(ln.mbg_applicable,'No'), ln.mbg_amount,
              NVL(ln.deadband_applicable,'No'), ln.deadband_type,
              ln.baseline_volume, ln.upside_pct, ln.downside_pct,
              ln.arc_unit_rate, ln.rrc_unit_rate,
              ln.revenue_calc_from, NVL(ln.quarterly_adhoc,'No'),
              CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
              CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
              ln.location,
              l_user, SYSTIMESTAMP)
      RETURNING line_id INTO l_line_id;

      IF ln.slabs_json IS NOT NULL AND ln.slabs_json != '[]' THEN
        INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
        SELECT l_line_id, s.slab_no, GREATEST(NVL(s.volume_from,1),1), s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.slabs_json,'$[*]' COLUMNS (
               slab_no     NUMBER PATH '$.slabNo',
               volume_from NUMBER PATH '$.volumeFrom',
               volume_to   NUMBER PATH '$.volumeTo',
               slab_rate   NUMBER PATH '$.slabRate')) s;
      END IF;

      IF ln.tiers_json IS NOT NULL AND ln.tiers_json != '[]' THEN
        INSERT INTO oc_rc_vol_tier (
          line_id, direction, tier_no, tier_label,
          unit_rate_change_pct, tier_unit_rate, tier_amount,
          volume_from, volume_to, created_by, created_on)
        SELECT l_line_id, t.direction, t.tier_no, t.tier_label,
               t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
               t.volume_from, t.volume_to, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.tiers_json,'$[*]' COLUMNS (
               direction            VARCHAR2(3)  PATH '$.direction',
               tier_no              NUMBER       PATH '$.tierNo',
               tier_label           VARCHAR2(30) PATH '$.tierLabel',
               unit_rate_change_pct NUMBER       PATH '$.unitRateChangePct',
               tier_unit_rate       NUMBER       PATH '$.tierUnitRate',
               tier_amount          NUMBER       PATH '$.tierAmount',
               volume_from          NUMBER       PATH '$.volumeFrom',
               volume_to            NUMBER       PATH '$.volumeTo')) t;
      END IF;

      IF ln.locations_json IS NOT NULL AND ln.locations_json != '[]' THEN
        INSERT INTO oc_rc_vol_line_location (line_id, country_id, created_by, created_on)
        SELECT l_line_id, loc.country_id, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.locations_json,'$[*]' COLUMNS (
               country_id NUMBER PATH '$.countryId')) loc
         WHERE loc.country_id IS NOT NULL;
      END IF;
    END LOOP;

  ELSIF l_model = 'Labor / T&M' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no            NUMBER        PATH '$.lineNo',
        role_catalogue_id  NUMBER        PATH '$.roleCatalogueId',
        role_name          VARCHAR2(200) PATH '$.roleName',
        band_grade         VARCHAR2(100) PATH '$.bandGrade',
        country            VARCHAR2(50)  PATH '$.country',
        uom                VARCHAR2(30)  PATH '$.uom',
        uom_bill_rate      NUMBER        PATH '$.uomBillRate',
        eff_start_str      VARCHAR2(50)  PATH '$.effectiveStartDate',
        eff_end_str        VARCHAR2(50)  PATH '$.effectiveEndDate'))
    ) LOOP
      l_bph := NULL; l_hours := NULL;
      IF ln.uom_bill_rate IS NOT NULL THEN
        IF    LOWER(ln.uom) = 'hourly'  THEN l_bph := ROUND(ln.uom_bill_rate, 2);
        ELSIF LOWER(ln.uom) = 'daily'   THEN l_bph := ROUND(ln.uom_bill_rate / 8, 2);
        ELSIF LOWER(ln.uom) = 'weekly'  THEN l_bph := ROUND(ln.uom_bill_rate / 40, 2);
        ELSE
          BEGIN
            SELECT billable_hours INTO l_hours
              FROM oc_rc_uom_billable
             WHERE rate_card_id = l_rc_id
               AND LOWER(country) = LOWER(ln.country)
               AND ROWNUM = 1;
          EXCEPTION WHEN NO_DATA_FOUND THEN l_hours := NULL; END;
          IF l_hours IS NULL THEN
            BEGIN
              SELECT billable_hours INTO l_hours
                FROM oc_billable_hours
               WHERE LOWER(country) = LOWER(ln.country)
                 AND LOWER(uom)     = LOWER(ln.uom)
                 AND status         = 'Active'
                 AND effective_from = (
                       SELECT MAX(effective_from) FROM oc_billable_hours
                        WHERE LOWER(country) = LOWER(ln.country)
                          AND LOWER(uom)     = LOWER(ln.uom)
                          AND status         = 'Active');
            EXCEPTION WHEN NO_DATA_FOUND THEN l_hours := NULL; END;
          END IF;
          IF l_hours IS NOT NULL AND l_hours > 0 THEN
            l_bph := ROUND(ln.uom_bill_rate / l_hours, 2);
          END IF;
        END IF;
      END IF;
      INSERT INTO oc_rc_labor_line (
        rate_card_id, line_no, role_catalogue_id, role_name, band_grade,
        country, uom, uom_bill_rate, bill_rate_per_hour,
        effective_start_date, effective_end_date, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.role_catalogue_id, ln.role_name, ln.band_grade,
              ln.country, ln.uom, ln.uom_bill_rate, l_bph,
              CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
              CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
              l_user, SYSTIMESTAMP);
    END LOOP;

  ELSIF l_model = 'Capacity' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no         NUMBER        PATH '$.lineNo',
        milestone_name  VARCHAR2(500) PATH '$.milestoneName',
        target_date_str VARCHAR2(50)  PATH '$.targetDate',
        fixed_amount    NUMBER        PATH '$.fixedAmount'))
    ) LOOP
      INSERT INTO oc_rc_milestone (
        rate_card_id, line_no, milestone_name, target_date,
        fixed_amount, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.milestone_name,
              CASE WHEN ln.target_date_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.target_date_str,1,10),'YYYY-MM-DD') END,
              ln.fixed_amount, l_user, SYSTIMESTAMP);
    END LOOP;

  ELSIF l_model = 'Milestone' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no          NUMBER         PATH '$.lineNo',
        milestone_name   VARCHAR2(500)  PATH '$.milestoneName',
        target_date_str  VARCHAR2(50)   PATH '$.targetDate',
        fixed_amount     NUMBER         PATH '$.fixedAmount',
        sign_off_def     VARCHAR2(2000) PATH '$.signOffDefinition',
        impact           VARCHAR2(2000) PATH '$.impact',
        percent_of_total NUMBER         PATH '$.percentOfTotal',
        accrual_status   VARCHAR2(50)   PATH '$.accrualStatus'))
    ) LOOP
      INSERT INTO oc_rc_milestone (
        rate_card_id, line_no, milestone_name, target_date,
        fixed_amount, sign_off_definition, impact,
        percent_of_total, accrual_status, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.milestone_name,
              CASE WHEN ln.target_date_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.target_date_str,1,10),'YYYY-MM-DD') END,
              ln.fixed_amount, ln.sign_off_def, ln.impact,
              ln.percent_of_total, ln.accrual_status, l_user, SYSTIMESTAMP);
    END LOOP;
  END IF;

  COMMIT;
  :status_code := 201;
  HTP.P('{"rateCardId":' || l_rc_id || ',"rateCardNumber":"' || l_rc_num || '","status":"Draft"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── POST /oc/ratecards/:id/update ───────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/update');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => ':id/update', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body        CLOB          := :body_text;
  l_user        VARCHAR2(100) := JSON_VALUE(l_body,'$.createdBy');
  l_rc_id       NUMBER        := :id;
  l_prev_status VARCHAR2(20);
  l_new_status  VARCHAR2(20);
  l_prev_ver    NUMBER;
  l_new_ver     NUMBER;
  l_model       VARCHAR2(30);
  l_new_model   VARCHAR2(30);
  l_line_id     NUMBER;
  l_reset       VARCHAR2(1) := 'N';
  l_bump        VARCHAR2(1) := 'N';
  l_snapshot    CLOB;
  l_lines_json  CLOB;
  l_bph             NUMBER;
  l_hours           NUMBER;
  l_processed_lines SYS.ODCINUMBERLIST := SYS.ODCINUMBERLIST();
  l_processed_labor_lines SYS.ODCINUMBERLIST := SYS.ODCINUMBERLIST();
BEGIN
  SELECT status, NVL(version_no,1), NVL(revenue_model,'Volume')
    INTO l_prev_status, l_prev_ver, l_model
    FROM oc_rate_card WHERE rate_card_id = l_rc_id FOR UPDATE;

  IF l_prev_status = 'Cancelled' THEN
    :status_code := 403;
    HTP.P('{"error":"Rate card in status Cancelled cannot be edited."}');
    RETURN;
  END IF;

  IF l_prev_status IN ('PendingL1','PendingL2','Rejected','Approved') THEN
    l_new_status := 'PendingL1'; l_reset := 'Y';
  ELSE
    l_new_status := l_prev_status;
  END IF;

  IF l_prev_status = 'Approved' THEN
    l_bump := 'Y'; l_new_ver := l_prev_ver + 1;
  ELSE
    l_new_ver := l_prev_ver;
  END IF;

  IF l_bump = 'Y' THEN
    l_lines_json := TO_CLOB('[]');
    IF l_model = 'Volume' THEN
      SELECT JSON_ARRAYAGG(
               JSON_OBJECT('lineNo' VALUE vl.line_no,'itemId' VALUE vl.item_id,
                 'itemName' VALUE (SELECT item_name FROM oc_catalogue_item WHERE item_id=vl.item_id),
                 'unitId' VALUE vl.unit_id,
                 'unitName' VALUE (SELECT unit_name FROM oc_catalogue_unit WHERE unit_id=vl.unit_id),
                 'rateType' VALUE vl.rate_type,'rate' VALUE vl.rate,
                 'fixedAmount' VALUE vl.fixed_amount,
                 'mbgApplicable' VALUE vl.mbg_applicable,'mbgAmount' VALUE vl.mbg_amount,
                 'deadbandApplicable' VALUE vl.deadband_applicable,
                 'deadbandType' VALUE vl.deadband_type,
                 'baselineVolume' VALUE vl.baseline_volume,'upsidePct' VALUE vl.upside_pct,
                 'downsidePct' VALUE vl.downside_pct,'arcUnitRate' VALUE vl.arc_unit_rate,
                 'rrcUnitRate' VALUE vl.rrc_unit_rate,'revenueCalcFrom' VALUE vl.revenue_calc_from,
                 'quarterlyAdhoc' VALUE vl.quarterly_adhoc,
                 'effectiveStartDate' VALUE TO_CHAR(vl.effective_start_date,'YYYY-MM-DD'),
                 'effectiveEndDate'   VALUE TO_CHAR(vl.effective_end_date,  'YYYY-MM-DD'),
                 'locations' VALUE (
                   SELECT JSON_ARRAYAGG(
                     JSON_OBJECT('countryId' VALUE loc.country_id,
                       'countryName' VALUE (SELECT country_name FROM oc_country WHERE country_id = loc.country_id))
                     ORDER BY loc.country_id RETURNING CLOB)
                   FROM oc_rc_vol_line_location loc WHERE loc.line_id = vl.line_id)
                 RETURNING CLOB) ORDER BY vl.line_no RETURNING CLOB)
      INTO l_lines_json FROM oc_rc_vol_line vl WHERE vl.rate_card_id = l_rc_id;
    ELSIF l_model = 'Labor / T&M' THEN
      SELECT JSON_ARRAYAGG(
               JSON_OBJECT('lineNo' VALUE ll.line_no,
                 'roleCatalogueId' VALUE ll.role_catalogue_id,
                 'roleName' VALUE ll.role_name,'bandGrade' VALUE ll.band_grade,
                 'country' VALUE ll.country,'uom' VALUE ll.uom,
                 'uomBillRate' VALUE ll.uom_bill_rate,'billRatePerHour' VALUE ll.bill_rate_per_hour,
                 'effectiveStartDate' VALUE TO_CHAR(ll.effective_start_date,'YYYY-MM-DD'),
                 'effectiveEndDate'   VALUE TO_CHAR(ll.effective_end_date,  'YYYY-MM-DD')
                 RETURNING CLOB) ORDER BY ll.line_no RETURNING CLOB)
      INTO l_lines_json FROM oc_rc_labor_line ll WHERE ll.rate_card_id = l_rc_id;
    END IF;
    IF l_lines_json IS NULL THEN l_lines_json := TO_CLOB('[]'); END IF;

    SELECT JSON_OBJECT(
             'rateCardId' VALUE rc.rate_card_id,'rateCardNumber' VALUE rc.rate_card_number,
             'versionNo' VALUE rc.version_no,'status' VALUE rc.status,
             'revenueModel' VALUE rc.revenue_model,'clientId' VALUE rc.client_id,
             'clientName' VALUE (SELECT customer_name FROM oc_customer WHERE customer_id = rc.client_id),
             'opportunityName' VALUE rc.opportunity_name,'currencyCode' VALUE rc.currency_code,
             'lines' VALUE l_lines_json FORMAT JSON RETURNING CLOB)
    INTO l_snapshot FROM oc_rate_card rc WHERE rc.rate_card_id = l_rc_id;

    INSERT INTO oc_rate_card_history (rate_card_id, version_no, snapshot_json, created_by)
    VALUES (l_rc_id, l_prev_ver, l_snapshot, l_user);
  END IF;

  UPDATE oc_rate_card
     SET client_id            = TO_NUMBER(JSON_VALUE(l_body,'$.clientId')),
         opportunity_name     = JSON_VALUE(l_body,'$.opportunityName'),
         opportunity_id       = JSON_VALUE(l_body,'$.opportunityId'),
         currency_code        = JSON_VALUE(l_body,'$.currencyCode'),
         contract_number      = JSON_VALUE(l_body,'$.contractNumber'),
         revenue_model        = NVL(JSON_VALUE(l_body,'$.revenueModel'), revenue_model),
         uom                  = JSON_VALUE(l_body,'$.uom'),
         estimated_revenue    = TO_NUMBER(JSON_VALUE(l_body,'$.estimatedRevenue')),
         effective_start_date = CASE WHEN JSON_VALUE(l_body,'$.effectiveStartDate') IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveStartDate'),1,10),'YYYY-MM-DD') END,
         effective_end_date   = CASE WHEN JSON_VALUE(l_body,'$.effectiveEndDate')   IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveEndDate'),  1,10),'YYYY-MM-DD') END,
         contract_start_date  = CASE WHEN JSON_VALUE(l_body,'$.contractStartDate')  IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.contractStartDate'), 1,10),'YYYY-MM-DD') END,
         contract_end_date    = CASE WHEN JSON_VALUE(l_body,'$.contractEndDate')    IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.contractEndDate'),   1,10),'YYYY-MM-DD') END,
         status               = l_new_status,
         version_no           = l_new_ver,
         updated_by           = l_user,
         updated_on           = SYSTIMESTAMP,
         submitted_by         = CASE WHEN l_reset='Y' THEN l_user ELSE submitted_by END,
         submitted_on         = CASE WHEN l_reset='Y' THEN SYSTIMESTAMP ELSE submitted_on END,
         l1_approved_by       = CASE WHEN l_reset='Y' THEN NULL ELSE l1_approved_by END,
         l1_approved_on       = CASE WHEN l_reset='Y' THEN NULL ELSE l1_approved_on END,
         l2_approved_by       = CASE WHEN l_reset='Y' THEN NULL ELSE l2_approved_by END,
         l2_approved_on       = CASE WHEN l_reset='Y' THEN NULL ELSE l2_approved_on END,
         rejection_reason     = CASE WHEN l_reset='Y' THEN NULL ELSE rejection_reason END
   WHERE rate_card_id = l_rc_id;

  -- Cascade opportunity name and effective dates to all estimations linked to this RC
  UPDATE oc_estimation
     SET opportunity_name = CASE WHEN JSON_VALUE(l_body,'$.opportunityName') IS NOT NULL
                                 THEN JSON_VALUE(l_body,'$.opportunityName')
                                 ELSE opportunity_name END,
         start_date       = CASE WHEN JSON_VALUE(l_body,'$.effectiveStartDate') IS NOT NULL
                                 THEN TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveStartDate'),1,10),'YYYY-MM-DD')
                                 ELSE start_date END,
         end_date         = CASE WHEN JSON_VALUE(l_body,'$.effectiveEndDate') IS NOT NULL
                                 THEN TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveEndDate'),1,10),'YYYY-MM-DD')
                                 ELSE end_date END,
         updated_on       = SYSTIMESTAMP
   WHERE rate_card_id = l_rc_id;

  l_new_model := NVL(JSON_VALUE(l_body,'$.revenueModel'), l_model);

  -- Milestone lines have no FK references from estimations — safe to delete/re-insert.
  -- Labor lines DO have an FK (FK_OC_ERLS_LABOR_LINE, oc_est_rls_line) and are
  -- exclusively managed within the 'Labor / T&M' branch below via UPSERT (same
  -- technique already used for Volume lines above) — never blanket-deleted
  -- here, since a deleted-then-reinserted line_id would invalidate that FK
  -- (and raise ORA-02292 whenever an estimation still references the line).
  DELETE FROM oc_rc_milestone  WHERE rate_card_id = l_rc_id;

  IF l_new_model = 'Volume' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no             NUMBER       PATH '$.lineNo',
        item_id             NUMBER       PATH '$.itemId',
        unit_id             NUMBER       PATH '$.unitId',
        rate_type           VARCHAR2(30) PATH '$.rateType',
        rate                NUMBER       PATH '$.rate',
        fixed_amount        NUMBER       PATH '$.fixedAmount',
        mbg_applicable      VARCHAR2(3)  PATH '$.mbgApplicable',
        mbg_amount          NUMBER       PATH '$.mbgAmount',
        deadband_applicable VARCHAR2(3)  PATH '$.deadbandApplicable',
        deadband_type       VARCHAR2(30) PATH '$.deadbandType',
        baseline_volume     NUMBER       PATH '$.baselineVolume',
        upside_pct          NUMBER       PATH '$.upsidePct',
        downside_pct        NUMBER       PATH '$.downsidePct',
        arc_unit_rate       NUMBER       PATH '$.arcUnitRate',
        rrc_unit_rate       NUMBER       PATH '$.rrcUnitRate',
        revenue_calc_from   VARCHAR2(30) PATH '$.revenueCalcFrom',
        quarterly_adhoc     VARCHAR2(3)  PATH '$.quarterlyAdhoc',
        eff_start_str       VARCHAR2(50) PATH '$.effectiveStartDate',
        eff_end_str         VARCHAR2(50) PATH '$.effectiveEndDate',
        location            VARCHAR2(1000) PATH '$.location',
        slabs_json          CLOB FORMAT JSON PATH '$.slabs',
        tiers_json          CLOB FORMAT JSON PATH '$.tiers',
        locations_json      CLOB FORMAT JSON PATH '$.locations'))
    ) LOOP
      -- UPSERT: update existing line (preserves line_id so FK from estimations stays valid);
      -- insert only when line_no is new on this rate card.
      UPDATE oc_rc_vol_line
         SET item_id              = ln.item_id,
             unit_id              = ln.unit_id,
             rate_type            = ln.rate_type,
             rate                 = ln.rate,
             fixed_amount         = ln.fixed_amount,
             mbg_applicable       = NVL(ln.mbg_applicable,'No'),
             mbg_amount           = ln.mbg_amount,
             deadband_applicable  = NVL(ln.deadband_applicable,'No'),
             deadband_type        = ln.deadband_type,
             baseline_volume      = ln.baseline_volume,
             upside_pct           = ln.upside_pct,
             downside_pct         = ln.downside_pct,
             arc_unit_rate        = ln.arc_unit_rate,
             rrc_unit_rate        = ln.rrc_unit_rate,
             revenue_calc_from    = ln.revenue_calc_from,
             quarterly_adhoc      = NVL(ln.quarterly_adhoc,'No'),
             effective_start_date = CASE WHEN ln.eff_start_str IS NULL THEN NULL
                                         ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
             effective_end_date   = CASE WHEN ln.eff_end_str   IS NULL THEN NULL
                                         ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
             location             = ln.location,
             updated_by           = l_user,
             updated_on           = SYSTIMESTAMP
       WHERE rate_card_id = l_rc_id AND line_no = ln.line_no;

      IF SQL%ROWCOUNT = 0 THEN
        INSERT INTO oc_rc_vol_line (
          rate_card_id, line_no, item_id, unit_id,
          rate_type, rate, fixed_amount,
          mbg_applicable, mbg_amount,
          deadband_applicable, deadband_type,
          baseline_volume, upside_pct, downside_pct,
          arc_unit_rate, rrc_unit_rate,
          revenue_calc_from, quarterly_adhoc,
          effective_start_date, effective_end_date,
          location,
          created_by, created_on)
        VALUES (l_rc_id, ln.line_no, ln.item_id, ln.unit_id,
                ln.rate_type, ln.rate, ln.fixed_amount,
                NVL(ln.mbg_applicable,'No'), ln.mbg_amount,
                NVL(ln.deadband_applicable,'No'), ln.deadband_type,
                ln.baseline_volume, ln.upside_pct, ln.downside_pct,
                ln.arc_unit_rate, ln.rrc_unit_rate,
                ln.revenue_calc_from, NVL(ln.quarterly_adhoc,'No'),
                CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
                CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
                ln.location,
                l_user, SYSTIMESTAMP)
        RETURNING line_id INTO l_line_id;
      ELSE
        SELECT line_id INTO l_line_id
          FROM oc_rc_vol_line
         WHERE rate_card_id = l_rc_id AND line_no = ln.line_no;
      END IF;

      l_processed_lines.EXTEND;
      l_processed_lines(l_processed_lines.LAST) := ln.line_no;

      -- Slabs: delete+insert is safe (nothing FKs to oc_rc_vol_slab).
      -- GREATEST guard ensures volume_from is never stored as 0.
      DELETE FROM oc_rc_vol_slab WHERE line_id = l_line_id;
      IF ln.slabs_json IS NOT NULL AND ln.slabs_json != '[]' THEN
        INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
        SELECT l_line_id, s.slab_no, GREATEST(NVL(s.volume_from,1),1), s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.slabs_json,'$[*]' COLUMNS (
               slab_no NUMBER PATH '$.slabNo', volume_from NUMBER PATH '$.volumeFrom',
               volume_to NUMBER PATH '$.volumeTo', slab_rate NUMBER PATH '$.slabRate')) s;
      END IF;

      -- Tiers: delete+insert is safe (nothing FKs to oc_rc_vol_tier).
      DELETE FROM oc_rc_vol_tier WHERE line_id = l_line_id;
      IF ln.tiers_json IS NOT NULL AND ln.tiers_json != '[]' THEN
        INSERT INTO oc_rc_vol_tier (
          line_id, direction, tier_no, tier_label,
          unit_rate_change_pct, tier_unit_rate, tier_amount,
          volume_from, volume_to, created_by, created_on)
        SELECT l_line_id, t.direction, t.tier_no, t.tier_label,
               t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
               t.volume_from, t.volume_to, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.tiers_json,'$[*]' COLUMNS (
               direction VARCHAR2(3) PATH '$.direction', tier_no NUMBER PATH '$.tierNo',
               tier_label VARCHAR2(30) PATH '$.tierLabel',
               unit_rate_change_pct NUMBER PATH '$.unitRateChangePct',
               tier_unit_rate NUMBER PATH '$.tierUnitRate', tier_amount NUMBER PATH '$.tierAmount',
               volume_from NUMBER PATH '$.volumeFrom', volume_to NUMBER PATH '$.volumeTo')) t;
      END IF;

      -- Locations: delete+insert is safe (nothing FKs to oc_rc_vol_line_location).
      DELETE FROM oc_rc_vol_line_location WHERE line_id = l_line_id;
      IF ln.locations_json IS NOT NULL AND ln.locations_json != '[]' THEN
        INSERT INTO oc_rc_vol_line_location (line_id, country_id, created_by, created_on)
        SELECT l_line_id, loc.country_id, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.locations_json,'$[*]' COLUMNS (
               country_id NUMBER PATH '$.countryId')) loc
         WHERE loc.country_id IS NOT NULL;
      END IF;
    END LOOP;

    -- Drop vol lines removed from the payload only when they are not referenced by any estimation.
    -- Lines still linked to an estimation are intentionally left in place.
    DELETE FROM oc_rc_vol_line vl
     WHERE vl.rate_card_id = l_rc_id
       AND vl.line_no NOT IN (SELECT COLUMN_VALUE FROM TABLE(l_processed_lines))
       AND NOT EXISTS (SELECT 1 FROM oc_est_vol_line ev WHERE ev.rate_card_line_id = vl.line_id);

  ELSIF l_new_model = 'Labor / T&M' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no            NUMBER        PATH '$.lineNo',
        role_catalogue_id  NUMBER        PATH '$.roleCatalogueId',
        role_name          VARCHAR2(200) PATH '$.roleName',
        band_grade         VARCHAR2(100) PATH '$.bandGrade',
        country            VARCHAR2(50)  PATH '$.country',
        uom                VARCHAR2(30)  PATH '$.uom',
        uom_bill_rate      NUMBER        PATH '$.uomBillRate',
        eff_start_str      VARCHAR2(50)  PATH '$.effectiveStartDate',
        eff_end_str        VARCHAR2(50)  PATH '$.effectiveEndDate'))
    ) LOOP
      -- Recalculate bill_rate_per_hour server-side using rate-card-specific
      -- billable hours first, then falling back to global defaults.
      l_bph := NULL; l_hours := NULL;
      IF ln.uom_bill_rate IS NOT NULL THEN
        IF    LOWER(ln.uom) = 'hourly'  THEN l_bph := ROUND(ln.uom_bill_rate, 2);
        ELSIF LOWER(ln.uom) = 'daily'   THEN l_bph := ROUND(ln.uom_bill_rate / 8, 2);
        ELSIF LOWER(ln.uom) = 'weekly'  THEN l_bph := ROUND(ln.uom_bill_rate / 40, 2);
        ELSE
          BEGIN
            SELECT billable_hours INTO l_hours
              FROM oc_rc_uom_billable
             WHERE rate_card_id = l_rc_id
               AND LOWER(country) = LOWER(ln.country)
               AND ROWNUM = 1;
          EXCEPTION WHEN NO_DATA_FOUND THEN l_hours := NULL; END;
          IF l_hours IS NULL THEN
            BEGIN
              SELECT billable_hours INTO l_hours
                FROM oc_billable_hours
               WHERE LOWER(country) = LOWER(ln.country)
                 AND LOWER(uom)     = LOWER(ln.uom)
                 AND status         = 'Active'
                 AND effective_from = (
                       SELECT MAX(effective_from) FROM oc_billable_hours
                        WHERE LOWER(country) = LOWER(ln.country)
                          AND LOWER(uom)     = LOWER(ln.uom)
                          AND status         = 'Active');
            EXCEPTION WHEN NO_DATA_FOUND THEN l_hours := NULL; END;
          END IF;
          IF l_hours IS NOT NULL AND l_hours > 0 THEN
            l_bph := ROUND(ln.uom_bill_rate / l_hours, 2);
          END IF;
        END IF;
      END IF;
      -- UPSERT: update existing line (preserves line_id so FK_OC_ERLS_LABOR_LINE
      -- from estimations stays valid); insert only when line_no is new on this RC.
      UPDATE oc_rc_labor_line
         SET role_catalogue_id    = ln.role_catalogue_id,
             role_name            = ln.role_name,
             band_grade           = ln.band_grade,
             country              = ln.country,
             uom                  = ln.uom,
             uom_bill_rate        = ln.uom_bill_rate,
             bill_rate_per_hour   = l_bph,
             effective_start_date = CASE WHEN ln.eff_start_str IS NULL THEN NULL
                                         ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
             effective_end_date   = CASE WHEN ln.eff_end_str   IS NULL THEN NULL
                                         ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
             updated_by           = l_user,
             updated_on           = SYSTIMESTAMP
       WHERE rate_card_id = l_rc_id AND line_no = ln.line_no;

      IF SQL%ROWCOUNT = 0 THEN
        INSERT INTO oc_rc_labor_line (
          rate_card_id, line_no, role_catalogue_id, role_name, band_grade,
          country, uom, uom_bill_rate, bill_rate_per_hour,
          effective_start_date, effective_end_date, created_by, created_on)
        VALUES (l_rc_id, ln.line_no, ln.role_catalogue_id, ln.role_name, ln.band_grade,
                ln.country, ln.uom, ln.uom_bill_rate, l_bph,
                CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
                CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
                l_user, SYSTIMESTAMP);
      END IF;

      l_processed_labor_lines.EXTEND;
      l_processed_labor_lines(l_processed_labor_lines.LAST) := ln.line_no;
    END LOOP;

    -- Drop labor lines removed from the payload only when they are not
    -- referenced by any estimation's Resource Loading (FK_OC_ERLS_LABOR_LINE).
    DELETE FROM oc_rc_labor_line ll
     WHERE ll.rate_card_id = l_rc_id
       AND ll.line_no NOT IN (SELECT COLUMN_VALUE FROM TABLE(l_processed_labor_lines))
       AND NOT EXISTS (SELECT 1 FROM oc_est_rls_line rls WHERE rls.rc_labor_line_id = ll.line_id);

  ELSIF l_new_model = 'Capacity' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no         NUMBER        PATH '$.lineNo',
        milestone_name  VARCHAR2(500) PATH '$.milestoneName',
        target_date_str VARCHAR2(50)  PATH '$.targetDate',
        fixed_amount    NUMBER        PATH '$.fixedAmount'))
    ) LOOP
      INSERT INTO oc_rc_milestone (
        rate_card_id, line_no, milestone_name, target_date,
        fixed_amount, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.milestone_name,
              CASE WHEN ln.target_date_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.target_date_str,1,10),'YYYY-MM-DD') END,
              ln.fixed_amount, l_user, SYSTIMESTAMP);
    END LOOP;

  ELSIF l_new_model = 'Milestone' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no          NUMBER         PATH '$.lineNo',
        milestone_name   VARCHAR2(500)  PATH '$.milestoneName',
        target_date_str  VARCHAR2(50)   PATH '$.targetDate',
        fixed_amount     NUMBER         PATH '$.fixedAmount',
        sign_off_def     VARCHAR2(2000) PATH '$.signOffDefinition',
        impact           VARCHAR2(2000) PATH '$.impact',
        percent_of_total NUMBER         PATH '$.percentOfTotal',
        accrual_status   VARCHAR2(50)   PATH '$.accrualStatus'))
    ) LOOP
      INSERT INTO oc_rc_milestone (
        rate_card_id, line_no, milestone_name, target_date,
        fixed_amount, sign_off_definition, impact,
        percent_of_total, accrual_status, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.milestone_name,
              CASE WHEN ln.target_date_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.target_date_str,1,10),'YYYY-MM-DD') END,
              ln.fixed_amount, ln.sign_off_def, ln.impact,
              ln.percent_of_total, ln.accrual_status, l_user, SYSTIMESTAMP);
    END LOOP;
  END IF;

  IF l_reset = 'Y' THEN
    INSERT INTO oc_rate_card_approval (
      rate_card_id, action, prev_status, new_status, performed_by, comments)
    VALUES (l_rc_id, 'Edit', l_prev_status, l_new_status, l_user,
            CASE WHEN l_bump='Y'
              THEN 'Edited by ' || l_user || '. v' || l_prev_ver || ' preserved in history. Approval reset.'
              ELSE 'Edited by ' || l_user || ' in ' || l_prev_status || '. Approval reset to PendingL1.'
            END);
  END IF;

  -- Recalculate stored revenues for all estimations whose vol lines reference this rate card
  FOR v_est IN (
    SELECT DISTINCT evl.estimation_id
      FROM oc_est_vol_line evl
      JOIN oc_rc_vol_line  rcl ON rcl.line_id = evl.rate_card_line_id
     WHERE rcl.rate_card_id = l_rc_id AND evl.is_active = 'Y'
  ) LOOP
    BEGIN
      pkg_oc_estimation.save_estimation(v_est.estimation_id, l_user);
    EXCEPTION WHEN OTHERS THEN NULL; END;
  END LOOP;

  COMMIT;
  :status_code := 200;
  HTP.P('{"rateCardId":' || l_rc_id ||
        ',"prevStatus":"' || l_prev_status ||
        '","status":"' || l_new_status ||
        '","resetApproval":' || CASE WHEN l_reset='Y' THEN 'true' ELSE 'false' END || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── POST /oc/ratecards/:id/copy ──────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/copy');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => ':id/copy', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
  l_user VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_new  NUMBER;
  l_src  oc_rate_card%ROWTYPE;
BEGIN
  SELECT * INTO l_src FROM oc_rate_card WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card (
    client_id, opportunity_name, opportunity_id,
    currency_code, contract_number, status, version_no, created_by,
    revenue_model, uom, estimated_revenue,
    effective_start_date, effective_end_date,
    contract_start_date,  contract_end_date)
  VALUES (
    l_src.client_id, l_src.opportunity_name, l_src.opportunity_id,
    l_src.currency_code, l_src.contract_number,
    'Draft', 1, l_user,
    l_src.revenue_model, l_src.uom, l_src.estimated_revenue,
    l_src.effective_start_date, l_src.effective_end_date,
    l_src.contract_start_date,  l_src.contract_end_date)
  RETURNING rate_card_id INTO l_new;

  IF NVL(l_src.revenue_model,'Volume') = 'Volume' THEN
    INSERT INTO oc_rc_vol_line (
      rate_card_id, line_no, item_id, unit_id,
      rate_type, rate, fixed_amount,
      mbg_applicable, mbg_amount,
      deadband_applicable, deadband_type,
      baseline_volume, upside_pct, downside_pct,
      arc_unit_rate, rrc_unit_rate,
      revenue_calc_from, quarterly_adhoc,
      effective_start_date, effective_end_date,
      location,
      created_by, created_on)
    SELECT l_new, line_no, item_id, unit_id,
           rate_type, rate, fixed_amount,
           mbg_applicable, mbg_amount,
           deadband_applicable, deadband_type,
           baseline_volume, upside_pct, downside_pct,
           arc_unit_rate, rrc_unit_rate,
           revenue_calc_from, quarterly_adhoc,
           effective_start_date, effective_end_date,
           location,
           l_user, SYSTIMESTAMP
      FROM oc_rc_vol_line WHERE rate_card_id = :id;

    INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
    SELECT nl.line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
      FROM oc_rc_vol_line ol
      JOIN oc_rc_vol_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
      JOIN oc_rc_vol_slab  s ON s.line_id = ol.line_id
     WHERE ol.rate_card_id = :id;

    INSERT INTO oc_rc_vol_tier (
      line_id, direction, tier_no, tier_label,
      unit_rate_change_pct, tier_unit_rate, tier_amount,
      volume_from, volume_to, created_by, created_on)
    SELECT nl.line_id, t.direction, t.tier_no, t.tier_label,
           t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
           t.volume_from, t.volume_to, l_user, SYSTIMESTAMP
      FROM oc_rc_vol_line ol
      JOIN oc_rc_vol_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
      JOIN oc_rc_vol_tier  t ON t.line_id = ol.line_id
     WHERE ol.rate_card_id = :id;

    INSERT INTO oc_rc_vol_line_location (line_id, country_id, created_by, created_on)
    SELECT nl.line_id, loc.country_id, l_user, SYSTIMESTAMP
      FROM oc_rc_vol_line ol
      JOIN oc_rc_vol_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
      JOIN oc_rc_vol_line_location loc ON loc.line_id = ol.line_id
     WHERE ol.rate_card_id = :id;

  ELSIF l_src.revenue_model = 'Capacity' THEN
    INSERT INTO oc_rc_milestone (
      rate_card_id, line_no, milestone_name, target_date,
      fixed_amount, created_by, created_on)
    SELECT l_new, line_no, milestone_name, target_date,
           fixed_amount, l_user, SYSTIMESTAMP
      FROM oc_rc_milestone WHERE rate_card_id = :id;

  ELSIF l_src.revenue_model = 'Milestone' THEN
    INSERT INTO oc_rc_milestone (
      rate_card_id, line_no, milestone_name, target_date,
      fixed_amount, sign_off_definition, impact,
      percent_of_total, accrual_status, created_by, created_on)
    SELECT l_new, line_no, milestone_name, target_date,
           fixed_amount, sign_off_definition, impact,
           percent_of_total, accrual_status, l_user, SYSTIMESTAMP
      FROM oc_rc_milestone WHERE rate_card_id = :id;
  END IF;

  -- Labour rates exist on every model: primary lines on Labor / T&M cards,
  -- Labour Rates tab on Volume / Capacity / Milestone cards — copy them
  -- regardless of revenue model.
  INSERT INTO oc_rc_labor_line (
    rate_card_id, line_no, role_catalogue_id, role_name, band_grade,
    country, uom, uom_bill_rate, bill_rate_per_hour,
    effective_start_date, effective_end_date, created_by, created_on)
  SELECT l_new, line_no, role_catalogue_id, role_name, band_grade,
         country, uom, uom_bill_rate, bill_rate_per_hour,
         effective_start_date, effective_end_date, l_user, SYSTIMESTAMP
    FROM oc_rc_labor_line WHERE rate_card_id = :id;

  -- Per-rate-card UOM billable-hours overrides feed the bill_rate_per_hour
  -- derivation when labour lines are edited later — copy them with the card.
  INSERT INTO oc_rc_uom_billable (rate_card_id, country, billable_hours, created_by, created_on)
  SELECT l_new, country, billable_hours, l_user, SYSTIMESTAMP
    FROM oc_rc_uom_billable WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card_approval (rate_card_id, action, prev_status, new_status, performed_by, comments)
  VALUES (l_new, 'Copy', NULL, 'Draft', l_user, 'Copied from rate_card_id=' || :id);

  COMMIT;
  :status_code := 201;
  HTP.P('{"rateCardId":' || l_new || ',"status":"Draft"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── State transitions: submit / approve-l1 / approve-l2 / reject / cancel ──
-- Variable injection pattern: ']' closes first q-string, var is concatenated,
-- q'[' opens next q-string so the loop variable value is baked into the source.
BEGIN
  FOR a IN (
    SELECT 'submit'     pat, 'Submit'    act, 'Draft'                              from_st, 'PendingL1' to_st FROM dual UNION ALL
    SELECT 'approve-l1','ApproveL1','PendingL1',                                  'PendingL2' FROM dual UNION ALL
    SELECT 'approve-l2','ApproveL2','PendingL2',                                  'Approved'  FROM dual UNION ALL
    SELECT 'reject',    'Reject',   'PendingL1,PendingL2',                        'Rejected'  FROM dual UNION ALL
    SELECT 'cancel',    'Cancel',   'Draft,PendingL1,PendingL2,Approved,Rejected','Cancelled' FROM dual
  ) LOOP
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/' || a.pat);
    ORDS.DEFINE_HANDLER(
      p_module_name   => 'oc.ratecard',
      p_pattern       => ':id/' || a.pat,
      p_method        => 'POST',
      p_source_type   => ORDS.source_type_plsql,
      p_mimes_allowed => 'application/json',
      p_source        => q'[
DECLARE
  l_body     CLOB          := :body_text;
  l_user     VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_comments VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
  l_prev     VARCHAR2(20);
  l_allowed  VARCHAR2(200) := ']' || a.from_st || q'[';
  l_to       VARCHAR2(20)  := ']' || a.to_st   || q'[';
  l_action   VARCHAR2(30)  := ']' || a.act     || q'[';
BEGIN
  SELECT status INTO l_prev FROM oc_rate_card WHERE rate_card_id = :id FOR UPDATE;

  IF INSTR(','||l_allowed||',' , ','||l_prev||',') = 0 THEN
    :status_code := 409;
    HTP.P('{"error":"invalid transition from ' || l_prev || ' via ' || l_action || '"}');
    RETURN;
  END IF;

  IF l_action = 'ApproveL1' THEN
    DECLARE l_sub VARCHAR2(100); BEGIN
      SELECT submitted_by INTO l_sub FROM oc_rate_card WHERE rate_card_id = :id;
      IF l_sub IS NOT NULL AND UPPER(l_sub) = UPPER(l_user) THEN
        :status_code := 403;
        HTP.P('{"error":"SOD: L1 approver cannot equal submitter"}'); RETURN;
      END IF;
    END;
  ELSIF l_action = 'ApproveL2' THEN
    DECLARE l_l1 VARCHAR2(100); BEGIN
      SELECT l1_approved_by INTO l_l1 FROM oc_rate_card WHERE rate_card_id = :id;
      IF l_l1 IS NOT NULL AND UPPER(l_l1) = UPPER(l_user) THEN
        :status_code := 403;
        HTP.P('{"error":"SOD: L2 approver cannot equal L1 approver"}'); RETURN;
      END IF;
    END;
  END IF;

  UPDATE oc_rate_card
     SET status           = l_to,
         updated_by       = l_user,
         updated_on       = SYSTIMESTAMP,
         submitted_by     = CASE WHEN l_action='Submit'    THEN l_user ELSE submitted_by     END,
         submitted_on     = CASE WHEN l_action='Submit'    THEN SYSTIMESTAMP ELSE submitted_on END,
         l1_approved_by   = CASE WHEN l_action='ApproveL1' THEN l_user ELSE l1_approved_by   END,
         l1_approved_on   = CASE WHEN l_action='ApproveL1' THEN SYSTIMESTAMP ELSE l1_approved_on END,
         l2_approved_by   = CASE WHEN l_action='ApproveL2' THEN l_user ELSE l2_approved_by   END,
         l2_approved_on   = CASE WHEN l_action='ApproveL2' THEN SYSTIMESTAMP ELSE l2_approved_on END,
         cancelled_by     = CASE WHEN l_action='Cancel'    THEN l_user ELSE cancelled_by     END,
         cancelled_on     = CASE WHEN l_action='Cancel'    THEN SYSTIMESTAMP ELSE cancelled_on END,
         rejection_reason = CASE WHEN l_action='Reject'    THEN l_comments ELSE rejection_reason END
   WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card_approval (
    rate_card_id, action, prev_status, new_status, performed_by, comments)
  VALUES (:id, l_action, l_prev, l_to, l_user, l_comments);

  COMMIT;
  HTP.P('{"rateCardId":' || :id ||
        ',"prevStatus":"' || l_prev || '","status":"' || l_to || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
      ]');
  END LOOP;
  COMMIT;
END;
/

-- ── GET /oc/ratecards/roles ──────────────────────────────────
-- listRoleCatalogue: list client roles (filter by client_id, status)
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => 'roles');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => 'roles', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT r.role_id, r.customer_id, c.customer_name AS client_name,
             r.role_name, r.band_grade, r.country, r.skill_tags,
             r.description, r.status
        FROM oc_role_catalogue r
        JOIN oc_customer c ON c.customer_id = r.customer_id
       WHERE (:client_id IS NULL OR r.customer_id = TO_NUMBER(:client_id))
         AND (:status    IS NULL OR r.status = :status)
       ORDER BY c.customer_name, UPPER(r.role_name), r.band_grade
    ]');
  COMMIT;
END;
/

-- ── POST /oc/ratecards/roles/create ──────────────────────────
-- createRole: add a role to the catalogue
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => 'roles/create');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => 'roles/create', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
  l_id   NUMBER;
BEGIN
  INSERT INTO oc_role_catalogue
    (customer_id, role_name, band_grade, country, skill_tags, description, status, created_by)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_body,'$.client_id')),
    JSON_VALUE(l_body,'$.role_name'),
    JSON_VALUE(l_body,'$.band_grade'),
    JSON_VALUE(l_body,'$.country'),
    JSON_VALUE(l_body,'$.skill_tags'),
    JSON_VALUE(l_body,'$.description'),
    NVL(JSON_VALUE(l_body,'$.status'),'Active'),
    NVL(JSON_VALUE(l_body,'$.created_by'),'VBCS')
  ) RETURNING role_id INTO l_id;
  COMMIT;
  HTP.P('{"roleId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ── PUT /oc/ratecards/roles/:role_id ─────────────────────────
-- updateRole: update a role in the catalogue
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => 'roles/:role_id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => 'roles/:role_id', p_method => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
BEGIN
  UPDATE oc_role_catalogue
     SET role_name  = NVL(JSON_VALUE(l_body,'$.role_name'),  role_name),
         band_grade = NVL(JSON_VALUE(l_body,'$.band_grade'), band_grade),
         country    = NVL(JSON_VALUE(l_body,'$.country'),    country),
         skill_tags = JSON_VALUE(l_body,'$.skill_tags'),
         status     = NVL(JSON_VALUE(l_body,'$.status'),     status),
         updated_by = NVL(JSON_VALUE(l_body,'$.updated_by'),'VBCS'),
         updated_on = SYSTIMESTAMP
   WHERE role_id = :role_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Role not found"}');
  ELSE COMMIT; HTP.P('{"roleId":' || :role_id || ',"status":"updated"}'); END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ── DELETE /oc/ratecards/roles/:role_id ──────────────────────
-- deleteRole: remove a role from the catalogue
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => 'roles/:role_id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
BEGIN
  DELETE FROM oc_role_catalogue WHERE role_id = :role_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Role not found"}');
  ELSE COMMIT; HTP.P('{"status":"deleted"}'); END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  COMMIT;
END;
/

-- ── GET /oc/ratecards/:id/history ────────────────────────────
-- getRateCardHistory: version snapshots for a rate card (desc order)
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/history');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => ':id/history', p_method => 'GET',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
DECLARE
  l_items CLOB;
  l_count NUMBER;
BEGIN
  SELECT NVL(
           JSON_ARRAYAGG(
             JSON_OBJECT(
               'history_id'    VALUE h.history_id,
               'rate_card_id'  VALUE h.rate_card_id,
               'version_no'    VALUE h.version_no,
               'snapshot_json' VALUE h.snapshot_json FORMAT JSON,
               'created_by'    VALUE h.created_by,
               'created_on'    VALUE TO_CHAR(h.created_on, 'YYYY-MM-DD"T"HH24:MI:SS')
               RETURNING CLOB) ORDER BY h.version_no DESC RETURNING CLOB),
           TO_CLOB('[]'))
    INTO l_items
    FROM oc_rate_card_history h
   WHERE h.rate_card_id = :id;

  SELECT COUNT(*) INTO l_count FROM oc_rate_card_history WHERE rate_card_id = :id;

  OWA_UTIL.MIME_HEADER('application/json', TRUE);
  :status_code := 200;
  HTP.P('{"items":' || l_items || ',"hasMore":false,"count":' || l_count || '}');
EXCEPTION WHEN OTHERS THEN
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── GET /oc/ratecards/:id/additional-info ────────────────────
-- getAdditionalInfo: build JSON response from structured tables
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/additional-info');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => ':id/additional-info', p_method => 'GET',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
DECLARE
  l_info  oc_rc_info%ROWTYPE;
  l_cola  CLOB := '[';
  l_slabs CLOB := '[';
  l_json  CLOB;
  l_cnt   NUMBER;
  l_first BOOLEAN;
BEGIN
  SELECT COUNT(*) INTO l_cnt FROM oc_rc_info WHERE rate_card_id = :id;
  IF l_cnt = 0 THEN
    OWA_UTIL.MIME_HEADER('application/json', TRUE);
    :status_code := 200;
    HTP.P('{"flatDiscountOnsite":null,"flatDiscountOffshore":null,"volDiscountApplicable":"No","discountFrequency":null,"volDiscountType":"Flat Rate","volFlatDiscount":null,"volSlabEntries":[],"cappedHoursOnsite":null,"cappedHoursOffshore":null,"colaEntries":[],"billingCapPeriod":null,"billingCapDayAmt":null,"billingCapWeekAmt":null,"billingCapFortnightAmt":null,"billingCapMonthAmt":null,"billingCapYearAmt":null,"overtimeApplicable":"No","shiftApplicable":"No","leaveLossCoverage":"No"}');
    RETURN;
  END IF;
  SELECT * INTO l_info FROM oc_rc_info WHERE rate_card_id = :id;

  -- Build colaEntries array
  l_first := TRUE;
  FOR r IN (
    SELECT country, cola_pct, description,
           TO_CHAR(from_date,'YYYY-MM-DD') AS from_dt,
           TO_CHAR(to_date,  'YYYY-MM-DD') AS to_dt
    FROM oc_rc_cola WHERE rate_card_id = :id ORDER BY from_date, country
  ) LOOP
    IF NOT l_first THEN l_cola := l_cola || ','; END IF;
    l_cola := l_cola ||
      '{"country":"'     || REPLACE(r.country,'"','\"')     || '"' ||
      ',"colaPercent":'  || r.cola_pct ||
      ',"description":'  || CASE WHEN r.description IS NULL THEN 'null' ELSE '"' || REPLACE(r.description,'"','\"') || '"' END ||
      ',"fromDate":"'    || r.from_dt  || '"' ||
      ',"toDate":'       || CASE WHEN r.to_dt IS NULL THEN 'null' ELSE '"' || r.to_dt || '"' END || '}';
    l_first := FALSE;
  END LOOP;
  l_cola := l_cola || ']';

  -- Build volSlabEntries array
  l_first := TRUE;
  FOR r IN (
    SELECT slab_no, revenue_from, revenue_to, discount_pct
    FROM oc_rc_discount WHERE rate_card_id = :id ORDER BY slab_no
  ) LOOP
    IF NOT l_first THEN l_slabs := l_slabs || ','; END IF;
    l_slabs := l_slabs ||
      '{"entryNo":'     || r.slab_no ||
      ',"revenueFrom":' || r.revenue_from ||
      ',"revenueTo":'   || NVL(TO_CHAR(r.revenue_to), 'null') ||
      ',"discountPct":' || r.discount_pct || '}';
    l_first := FALSE;
  END LOOP;
  l_slabs := l_slabs || ']';

  -- Assemble final JSON
  l_json :=
    '{"flatDiscountOnsite":'      || NVL(TO_CHAR(l_info.flat_discount_onsite),      'null') ||
    ',"flatDiscountOffshore":'    || NVL(TO_CHAR(l_info.flat_discount_offshore),    'null') ||
    ',"volDiscountApplicable":"'  || NVL(l_info.vol_discount_applicable,  'No')     || '"'  ||
    ',"discountFrequency":'       || CASE WHEN l_info.discount_frequency IS NULL THEN 'null' ELSE '"' || l_info.discount_frequency || '"' END ||
    ',"volDiscountType":"'        || NVL(l_info.vol_discount_type,        'Flat Rate') || '"' ||
    ',"volFlatDiscount":'         || NVL(TO_CHAR(l_info.vol_flat_discount),         'null') ||
    ',"volSlabEntries":'          || l_slabs ||
    ',"cappedHoursOnsite":'       || NVL(TO_CHAR(l_info.capped_hours_onsite),       'null') ||
    ',"cappedHoursOffshore":'     || NVL(TO_CHAR(l_info.capped_hours_offshore),     'null') ||
    ',"colaEntries":'             || l_cola ||
    ',"billingCapPeriod":'        || CASE WHEN l_info.billing_cap_period IS NULL THEN 'null' ELSE '"' || l_info.billing_cap_period || '"' END ||
    ',"billingCapDayAmt":'        || NVL(TO_CHAR(l_info.billing_cap_day_amt),       'null') ||
    ',"billingCapWeekAmt":'       || NVL(TO_CHAR(l_info.billing_cap_week_amt),      'null') ||
    ',"billingCapFortnightAmt":'  || NVL(TO_CHAR(l_info.billing_cap_fortnight_amt), 'null') ||
    ',"billingCapMonthAmt":'      || NVL(TO_CHAR(l_info.billing_cap_month_amt),     'null') ||
    ',"billingCapYearAmt":'       || NVL(TO_CHAR(l_info.billing_cap_year_amt),      'null') ||
    ',"overtimeApplicable":"'     || NVL(l_info.overtime_applicable,      'No')     || '"'  ||
    ',"shiftApplicable":"'        || NVL(l_info.shift_applicable,         'No')     || '"'  ||
    ',"leaveLossCoverage":"'      || NVL(l_info.leave_loss_coverage,      'No')     || '"}';

  OWA_UTIL.MIME_HEADER('application/json', TRUE);
  :status_code := 200;
  HTP.P(l_json);
END;
    ~');
  COMMIT;
END;
/

-- ── POST /oc/ratecards/:id/additional-info ────────────────────
-- saveAdditionalInfo: UPSERT into structured tables
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => ':id/additional-info', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB          := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body, '$.createdBy'), 'system');
  l_cnt  NUMBER;
BEGIN
  -- UPSERT oc_rc_info
  SELECT COUNT(*) INTO l_cnt FROM oc_rc_info WHERE rate_card_id = :id;
  IF l_cnt > 0 THEN
    UPDATE oc_rc_info SET
      flat_discount_onsite      = TO_NUMBER(JSON_VALUE(l_body, '$.flatDiscountOnsite')),
      flat_discount_offshore    = TO_NUMBER(JSON_VALUE(l_body, '$.flatDiscountOffshore')),
      vol_discount_applicable   = NVL(JSON_VALUE(l_body, '$.volDiscountApplicable'),  'No'),
      discount_frequency        = JSON_VALUE(l_body, '$.discountFrequency'),
      vol_discount_type         = NVL(JSON_VALUE(l_body, '$.volDiscountType'),        'Flat Rate'),
      vol_flat_discount         = TO_NUMBER(JSON_VALUE(l_body, '$.volFlatDiscount')),
      capped_hours_onsite       = TO_NUMBER(JSON_VALUE(l_body, '$.cappedHoursOnsite')),
      capped_hours_offshore     = TO_NUMBER(JSON_VALUE(l_body, '$.cappedHoursOffshore')),
      billing_cap_period        = JSON_VALUE(l_body, '$.billingCapPeriod'),
      billing_cap_day_amt       = TO_NUMBER(JSON_VALUE(l_body, '$.billingCapDayAmt')),
      billing_cap_week_amt      = TO_NUMBER(JSON_VALUE(l_body, '$.billingCapWeekAmt')),
      billing_cap_fortnight_amt = TO_NUMBER(JSON_VALUE(l_body, '$.billingCapFortnightAmt')),
      billing_cap_month_amt     = TO_NUMBER(JSON_VALUE(l_body, '$.billingCapMonthAmt')),
      billing_cap_year_amt      = TO_NUMBER(JSON_VALUE(l_body, '$.billingCapYearAmt')),
      overtime_applicable       = NVL(JSON_VALUE(l_body, '$.overtimeApplicable'),     'No'),
      shift_applicable          = NVL(JSON_VALUE(l_body, '$.shiftApplicable'),         'No'),
      leave_loss_coverage       = NVL(JSON_VALUE(l_body, '$.leaveLossCoverage'),       'No'),
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHERE rate_card_id = :id;
  ELSE
    INSERT INTO oc_rc_info (
      rate_card_id, flat_discount_onsite, flat_discount_offshore,
      vol_discount_applicable, discount_frequency, vol_discount_type, vol_flat_discount,
      capped_hours_onsite, capped_hours_offshore,
      billing_cap_period, billing_cap_day_amt, billing_cap_week_amt,
      billing_cap_fortnight_amt, billing_cap_month_amt, billing_cap_year_amt,
      overtime_applicable, shift_applicable, leave_loss_coverage, created_by
    ) VALUES (
      :id,
      TO_NUMBER(JSON_VALUE(l_body, '$.flatDiscountOnsite')),
      TO_NUMBER(JSON_VALUE(l_body, '$.flatDiscountOffshore')),
      NVL(JSON_VALUE(l_body, '$.volDiscountApplicable'),  'No'),
      JSON_VALUE(l_body, '$.discountFrequency'),
      NVL(JSON_VALUE(l_body, '$.volDiscountType'),        'Flat Rate'),
      TO_NUMBER(JSON_VALUE(l_body, '$.volFlatDiscount')),
      TO_NUMBER(JSON_VALUE(l_body, '$.cappedHoursOnsite')),
      TO_NUMBER(JSON_VALUE(l_body, '$.cappedHoursOffshore')),
      JSON_VALUE(l_body, '$.billingCapPeriod'),
      TO_NUMBER(JSON_VALUE(l_body, '$.billingCapDayAmt')),
      TO_NUMBER(JSON_VALUE(l_body, '$.billingCapWeekAmt')),
      TO_NUMBER(JSON_VALUE(l_body, '$.billingCapFortnightAmt')),
      TO_NUMBER(JSON_VALUE(l_body, '$.billingCapMonthAmt')),
      TO_NUMBER(JSON_VALUE(l_body, '$.billingCapYearAmt')),
      NVL(JSON_VALUE(l_body, '$.overtimeApplicable'),     'No'),
      NVL(JSON_VALUE(l_body, '$.shiftApplicable'),        'No'),
      NVL(JSON_VALUE(l_body, '$.leaveLossCoverage'),      'No'),
      l_user
    );
  END IF;

  -- Replace COLA entries
  DELETE FROM oc_rc_cola WHERE rate_card_id = :id;
  INSERT INTO oc_rc_cola (rate_card_id, country, cola_pct, description, from_date, to_date, created_by)
  SELECT :id, country, cola_pct, description,
         TO_DATE(from_date, 'YYYY-MM-DD'),
         CASE WHEN to_date IS NOT NULL THEN TO_DATE(to_date, 'YYYY-MM-DD') END,
         l_user
  FROM JSON_TABLE(l_body, '$.colaEntries[*]' COLUMNS (
    country     VARCHAR2(50)  PATH '$.country',
    cola_pct    NUMBER        PATH '$.colaPercent',
    description VARCHAR2(500) PATH '$.description',
    from_date   VARCHAR2(20)  PATH '$.fromDate',
    to_date     VARCHAR2(20)  PATH '$.toDate'
  ))
  WHERE country IS NOT NULL AND cola_pct IS NOT NULL AND from_date IS NOT NULL;

  -- Replace discount slabs
  DELETE FROM oc_rc_discount WHERE rate_card_id = :id;
  INSERT INTO oc_rc_discount (rate_card_id, slab_no, revenue_from, revenue_to, discount_pct, created_by)
  SELECT :id, ROW_NUMBER() OVER (ORDER BY revenue_from), revenue_from, revenue_to, discount_pct, l_user
  FROM JSON_TABLE(l_body, '$.volSlabEntries[*]' COLUMNS (
    revenue_from NUMBER PATH '$.revenueFrom',
    revenue_to   NUMBER PATH '$.revenueTo',
    discount_pct NUMBER PATH '$.discountPct'
  ))
  WHERE revenue_from IS NOT NULL AND discount_pct IS NOT NULL;

  COMMIT;
  OWA_UTIL.MIME_HEADER('application/json', TRUE);
  :status_code := 200;
  HTP.P('{"status":"saved"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── GET /oc/ratecards/:id/billable-hours ─────────────────────
-- getUomBillableHours: per-RC billable hours (oc_rc_uom_billable)
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/billable-hours');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => ':id/billable-hours', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT country, billable_hours
        FROM oc_rc_uom_billable
       WHERE rate_card_id = :id
       ORDER BY country
    ]');
  COMMIT;
END;
/

-- ── POST /oc/ratecards/:id/billable-hours ─────────────────────
-- saveUomBillableHours: replace per-RC billable hours (oc_rc_uom_billable)
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => ':id/billable-hours', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body VARCHAR2(32767) := :body_text;
  l_user VARCHAR2(100)  := NVL(JSON_VALUE(l_body, '$.createdBy'), 'VBCS_USER');
BEGIN
  DELETE FROM oc_rc_uom_billable WHERE rate_card_id = :id;

  INSERT INTO oc_rc_uom_billable (rate_card_id, country, billable_hours, created_by)
  SELECT :id, j.country, j.billable_hours, l_user
    FROM JSON_TABLE(l_body, '$.entries[*]' COLUMNS (
      country        VARCHAR2(50) PATH '$.country',
      billable_hours NUMBER       PATH '$.billableHours'
    )) j
   WHERE j.country IS NOT NULL AND j.billable_hours > 0;

  COMMIT;
  HTP.P('{"status":"ok"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
~');
  COMMIT;
END;
/

PROMPT >> models/volume/02_ords.sql complete.

-- ============================================================
-- SOURCE: models/tm/05_ords.sql
-- ============================================================
--==============================================================
-- models/tm/05_ords.sql
-- O2C Platform — T&M ORDS Module (oc.tm)
--
-- Base path: /oc/tm/
-- Endpoints:
--   GET   roles                        → list roles (LOV, filterable by customer_id)
--   POST  roles/create                 → create role
--   PUT   roles/:role_id               → update role
--   GET   billable-hours               → billable hours LOV (filter: country, uom)
--   GET   :rc_id/labor-lines           → all labor lines for a rate card
--   POST  :rc_id/labor-lines/create    → add labor line
--   PUT   :rc_id/labor-lines/:line_id  → update labor line
--   POST  :rc_id/labor-lines/:line_id/delete → delete labor line
--   GET   :rc_id/tm-info               → get T&M additional info
--   POST  :rc_id/tm-info               → create or replace T&M additional info
--   GET   :rc_id/cola                  → list COLA entries
--   POST  :rc_id/cola/create           → add COLA entry
--   POST  :rc_id/cola/:cola_id/delete  → delete COLA entry
--   GET   :rc_id/discounts             → list discount slabs
--   POST  :rc_id/discounts             → replace all discount slabs
--
-- Full rebuild (DELETE_MODULE first).
-- Depends on: models/tm/01-04.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.tm'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.tm',
    p_base_path      => '/oc/tm/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC T&M model — roles, billable hours, labor lines, additional info.'
  );
  COMMIT;
END;
/


-- ── GET /oc/tm/roles ─────────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => 'roles');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => 'roles', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT r.role_id, r.customer_id, c.customer_name,
             r.role_name, r.band_grade, r.description, r.status
        FROM oc_role_catalogue r
        JOIN oc_customer c ON c.customer_id = r.customer_id
       WHERE (:customer_id IS NULL OR r.customer_id = :customer_id)
         AND (:status IS NULL OR r.status = :status)
       ORDER BY c.customer_name, UPPER(r.role_name), r.band_grade
    ]');
  COMMIT;
END;
/

-- ── POST /oc/tm/roles/create ──────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => 'roles/create');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.tm', p_pattern => 'roles/create', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
  l_id   NUMBER;
BEGIN
  INSERT INTO oc_role_catalogue
    (customer_id, role_name, band_grade, description, status, created_by)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_body,'$.customerId')),
    JSON_VALUE(l_body,'$.roleName'),
    JSON_VALUE(l_body,'$.bandGrade'),
    JSON_VALUE(l_body,'$.description'),
    NVL(JSON_VALUE(l_body,'$.status'),'Active'),
    JSON_VALUE(l_body,'$.createdBy'))
  RETURNING role_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"roleId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ── PUT /oc/tm/roles/:role_id ─────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => 'roles/:role_id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.tm', p_pattern => 'roles/:role_id', p_method => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
BEGIN
  UPDATE oc_role_catalogue
     SET role_name   = NVL(JSON_VALUE(l_body,'$.roleName'),   role_name),
         band_grade  = NVL(JSON_VALUE(l_body,'$.bandGrade'),  band_grade),
         description = NVL(JSON_VALUE(l_body,'$.description'),description),
         status      = NVL(JSON_VALUE(l_body,'$.status'),     status),
         updated_by  = JSON_VALUE(l_body,'$.updatedBy'),
         updated_on  = SYSTIMESTAMP
   WHERE role_id = :role_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Role not found"}');
  ELSE COMMIT; HTP.P('{"status":"updated"}'); END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── GET /oc/tm/billable-hours ─────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => 'billable-hours');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => 'billable-hours', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT bh_id, country, uom, billable_hours,
             effective_from, effective_to, status
        FROM oc_billable_hours
       WHERE status = 'Active'
         AND (:country IS NULL OR country = :country)
         AND (:uom     IS NULL OR uom     = :uom)
       ORDER BY country, uom
    ]');
  COMMIT;
END;
/


-- ── GET /oc/tm/:rc_id/labor-lines ────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/labor-lines');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => ':rc_id/labor-lines', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ll.line_id, ll.line_no, ll.role_catalogue_id,
             ll.role_name, ll.band_grade, ll.country,
             ll.uom, ll.uom_bill_rate, ll.bill_rate_per_hour,
             TO_CHAR(ll.effective_start_date,'YYYY-MM-DD') AS effective_start_date,
             TO_CHAR(ll.effective_end_date,  'YYYY-MM-DD') AS effective_end_date,
             ll.created_by, ll.created_on
        FROM oc_rc_labor_line ll
       WHERE ll.rate_card_id = :rc_id
       ORDER BY ll.line_no
    ]');
  COMMIT;
END;
/

-- ── POST /oc/tm/:rc_id/labor-lines/create ────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/labor-lines/create');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.tm', p_pattern => ':rc_id/labor-lines/create', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body    CLOB   := :body_text;
  l_line_id NUMBER;
  l_bph     NUMBER;
  l_country VARCHAR2(50)  := JSON_VALUE(l_body,'$.country');
  l_uom     VARCHAR2(30)  := JSON_VALUE(l_body,'$.uom');
  l_rate    NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.uomBillRate'));
  l_next_no NUMBER;
BEGIN
  SELECT NVL(MAX(line_no),0) + 1 INTO l_next_no
    FROM oc_rc_labor_line WHERE rate_card_id = :rc_id;

  SELECT billable_hours INTO l_bph
    FROM oc_billable_hours
   WHERE country = l_country AND uom = l_uom AND status = 'Active'
     AND effective_from = (SELECT MAX(effective_from) FROM oc_billable_hours
                            WHERE country = l_country AND uom = l_uom AND status = 'Active');
  l_bph := l_rate / l_bph;

  INSERT INTO oc_rc_labor_line (
    rate_card_id, line_no, role_catalogue_id, role_name, band_grade,
    country, uom, uom_bill_rate, bill_rate_per_hour,
    effective_start_date, effective_end_date, created_by, created_on)
  VALUES (
    :rc_id,
    NVL(TO_NUMBER(JSON_VALUE(l_body,'$.lineNo')), l_next_no),
    TO_NUMBER(JSON_VALUE(l_body,'$.roleCatalogueId')),
    JSON_VALUE(l_body,'$.roleName'),
    JSON_VALUE(l_body,'$.bandGrade'),
    l_country, l_uom, l_rate, l_bph,
    CASE WHEN JSON_VALUE(l_body,'$.effectiveStartDate') IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveStartDate'),1,10),'YYYY-MM-DD') END,
    CASE WHEN JSON_VALUE(l_body,'$.effectiveEndDate')   IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveEndDate'),  1,10),'YYYY-MM-DD') END,
    JSON_VALUE(l_body,'$.createdBy'), SYSTIMESTAMP)
  RETURNING line_id INTO l_line_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"lineId":' || l_line_id || ',"billRatePerHour":' || l_bph || '}');
EXCEPTION WHEN NO_DATA_FOUND THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"Billable hours not found for country=' || l_country || ' uom=' || l_uom || '"}');
WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ── PUT /oc/tm/:rc_id/labor-lines/:line_id ───────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/labor-lines/:line_id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.tm', p_pattern => ':rc_id/labor-lines/:line_id', p_method => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body    CLOB   := :body_text;
  l_user    VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.updatedBy'), 'system');
  l_bph     NUMBER;
  l_country VARCHAR2(50) := JSON_VALUE(l_body,'$.country');
  l_uom     VARCHAR2(30) := JSON_VALUE(l_body,'$.uom');
  l_rate    NUMBER;
BEGIN
  SELECT NVL(uom_bill_rate, 0) INTO l_rate FROM oc_rc_labor_line
   WHERE line_id = :line_id AND rate_card_id = :rc_id;
  l_rate := NVL(TO_NUMBER(JSON_VALUE(l_body,'$.uomBillRate')), l_rate);

  IF l_country IS NOT NULL AND l_uom IS NOT NULL THEN
    SELECT billable_hours INTO l_bph FROM oc_billable_hours
     WHERE country = l_country AND uom = l_uom AND status = 'Active'
       AND effective_from = (SELECT MAX(effective_from) FROM oc_billable_hours
                              WHERE country = l_country AND uom = l_uom AND status = 'Active');
    l_bph := l_rate / l_bph;
  END IF;

  UPDATE oc_rc_labor_line
     SET role_catalogue_id  = NVL(TO_NUMBER(JSON_VALUE(l_body,'$.roleCatalogueId')), role_catalogue_id),
         role_name          = NVL(JSON_VALUE(l_body,'$.roleName'),   role_name),
         band_grade         = NVL(JSON_VALUE(l_body,'$.bandGrade'),  band_grade),
         country            = NVL(l_country,  country),
         uom                = NVL(l_uom,      uom),
         uom_bill_rate      = l_rate,
         bill_rate_per_hour = NVL(l_bph, bill_rate_per_hour),
         effective_start_date = CASE WHEN JSON_VALUE(l_body,'$.effectiveStartDate') IS NULL THEN effective_start_date
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveStartDate'),1,10),'YYYY-MM-DD') END,
         effective_end_date   = CASE WHEN JSON_VALUE(l_body,'$.effectiveEndDate')   IS NULL THEN effective_end_date
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveEndDate'),  1,10),'YYYY-MM-DD') END,
         updated_by         = l_user,
         updated_on         = SYSTIMESTAMP
   WHERE line_id = :line_id AND rate_card_id = :rc_id;

  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Labor line not found"}');
    RETURN;
  END IF;

  -- Cascade: refresh bill_rate_per_hr on every estimation RLS line pinned to this
  -- labor line, then recompute P&L for each affected estimation.
  UPDATE oc_est_rls_line
     SET bill_rate_per_hr = NVL(l_bph, bill_rate_per_hr),
         updated_by       = l_user,
         updated_on       = SYSTIMESTAMP
   WHERE rc_labor_line_id = :line_id
     AND is_active        = 'Y';

  FOR v_est IN (
    SELECT DISTINCT rls.estimation_id
      FROM oc_est_rls_line rls
     WHERE rls.rc_labor_line_id = :line_id
       AND rls.is_active        = 'Y'
  ) LOOP
    BEGIN
      pkg_oc_estimation.save_estimation(v_est.estimation_id, l_user);
    EXCEPTION WHEN OTHERS THEN NULL;
    END;
  END LOOP;

  COMMIT;
  HTP.P('{"status":"updated","billRatePerHour":' || NVL(l_bph,0) || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ── POST /oc/tm/:rc_id/labor-lines/:line_id/delete ───────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/labor-lines/:line_id/delete');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => ':rc_id/labor-lines/:line_id/delete', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
DECLARE
  v_ref_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_ref_cnt
    FROM oc_est_rls_line WHERE rc_labor_line_id = :line_id;
  IF v_ref_cnt > 0 THEN
    :status_code := 400;
    HTP.P('{"error":"This labour line is in use by ' || v_ref_cnt ||
          ' estimation resource(s) and cannot be deleted."}');
    RETURN;
  END IF;

  DELETE FROM oc_rc_labor_line WHERE line_id = :line_id AND rate_card_id = :rc_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Labor line not found"}');
  ELSE COMMIT; HTP.P('{"status":"deleted"}'); END IF;
END;
    ]');
  COMMIT;
END;
/


-- ── GET /oc/tm/:rc_id/tm-info ─────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/tm-info');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => ':rc_id/tm-info', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT info_id, rate_card_id,
             scope_of_work, sla_terms, payment_terms,
             notice_period_days, governing_law, notes,
             created_by, created_on
        FROM oc_rc_tm_info
       WHERE rate_card_id = :rc_id
    ]');
  COMMIT;
END;
/

-- ── POST /oc/tm/:rc_id/tm-info ────────────────────────────────
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.tm', p_pattern => ':rc_id/tm-info', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_id   NUMBER;
  l_user VARCHAR2(100) := JSON_VALUE(l_body,'$.createdBy');
BEGIN
  SELECT info_id INTO l_id FROM oc_rc_tm_info WHERE rate_card_id = :rc_id;
  UPDATE oc_rc_tm_info
     SET scope_of_work      = JSON_VALUE(l_body,'$.scopeOfWork'),
         sla_terms          = JSON_VALUE(l_body,'$.slaTerms'),
         payment_terms      = JSON_VALUE(l_body,'$.paymentTerms'),
         notice_period_days = TO_NUMBER(JSON_VALUE(l_body,'$.noticePeriodDays')),
         governing_law      = JSON_VALUE(l_body,'$.governingLaw'),
         notes              = JSON_VALUE(l_body,'$.notes'),
         updated_by         = l_user,
         updated_on         = SYSTIMESTAMP
   WHERE rate_card_id = :rc_id;
  COMMIT;
  HTP.P('{"status":"updated","infoId":' || l_id || '}');
EXCEPTION WHEN NO_DATA_FOUND THEN
  INSERT INTO oc_rc_tm_info (
    rate_card_id, scope_of_work, sla_terms, payment_terms,
    notice_period_days, governing_law, notes, created_by)
  VALUES (:rc_id,
    JSON_VALUE(l_body,'$.scopeOfWork'), JSON_VALUE(l_body,'$.slaTerms'),
    JSON_VALUE(l_body,'$.paymentTerms'),
    TO_NUMBER(JSON_VALUE(l_body,'$.noticePeriodDays')),
    JSON_VALUE(l_body,'$.governingLaw'), JSON_VALUE(l_body,'$.notes'), l_user)
  RETURNING info_id INTO l_id;
  COMMIT; :status_code := 201;
  HTP.P('{"status":"created","infoId":' || l_id || '}');
WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── GET /oc/tm/:rc_id/cola ────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/cola');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => ':rc_id/cola', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT cola_id, rate_card_id, country, cola_pct,
             TO_CHAR(effective_from,'YYYY-MM-DD') AS effective_from,
             TO_CHAR(effective_to,  'YYYY-MM-DD') AS effective_to,
             notes, created_by, created_on
        FROM oc_rc_tm_cola
       WHERE rate_card_id = :rc_id
       ORDER BY country, effective_from
    ]');
  COMMIT;
END;
/

-- ── POST /oc/tm/:rc_id/cola/create ───────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/cola/create');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.tm', p_pattern => ':rc_id/cola/create', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_id   NUMBER;
BEGIN
  INSERT INTO oc_rc_tm_cola (
    rate_card_id, country, cola_pct, effective_from, effective_to, notes, created_by)
  VALUES (:rc_id,
    JSON_VALUE(l_body,'$.country'),
    TO_NUMBER(JSON_VALUE(l_body,'$.colaPct')),
    TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveFrom'),1,10),'YYYY-MM-DD'),
    CASE WHEN JSON_VALUE(l_body,'$.effectiveTo') IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveTo'),1,10),'YYYY-MM-DD') END,
    JSON_VALUE(l_body,'$.notes'),
    JSON_VALUE(l_body,'$.createdBy'))
  RETURNING cola_id INTO l_id;
  COMMIT; :status_code := 201;
  HTP.P('{"colaId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ── POST /oc/tm/:rc_id/cola/:cola_id/delete ──────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/cola/:cola_id/delete');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => ':rc_id/cola/:cola_id/delete', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
BEGIN
  DELETE FROM oc_rc_tm_cola WHERE cola_id = :cola_id AND rate_card_id = :rc_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"COLA entry not found"}');
  ELSE COMMIT; HTP.P('{"status":"deleted"}'); END IF;
END;
    ]');
  COMMIT;
END;
/


-- ── GET /oc/tm/:rc_id/discounts ──────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/discounts');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => ':rc_id/discounts', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT discount_id, rate_card_id, slab_no,
             hours_from, hours_to, discount_pct,
             created_by, created_on
        FROM oc_rc_tm_discount
       WHERE rate_card_id = :rc_id
       ORDER BY slab_no
    ]');
  COMMIT;
END;
/

-- ── POST /oc/tm/:rc_id/discounts  (replace all slabs) ────────
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.tm', p_pattern => ':rc_id/discounts', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := JSON_VALUE(l_body,'$.createdBy');
BEGIN
  DELETE FROM oc_rc_tm_discount WHERE rate_card_id = :rc_id;

  INSERT INTO oc_rc_tm_discount (rate_card_id, slab_no, hours_from, hours_to, discount_pct, created_by, created_on)
  SELECT :rc_id, s.slab_no, s.hours_from, s.hours_to, s.discount_pct, l_user, SYSTIMESTAMP
    FROM JSON_TABLE(l_body,'$.slabs[*]' COLUMNS (
         slab_no      NUMBER PATH '$.slabNo',
         hours_from   NUMBER PATH '$.hoursFrom',
         hours_to     NUMBER PATH '$.hoursTo',
         discount_pct NUMBER PATH '$.discountPct')) s;

  COMMIT;
  HTP.P('{"status":"saved","count":' || SQL%ROWCOUNT || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

PROMPT >> models/tm/05_ords.sql complete.

-- ============================================================
-- SOURCE: models/estimation/09_ords.sql
-- ============================================================
--==============================================================
-- models/estimation/09_ords.sql
-- O2C Platform — Estimation ORDS Module (oc.estimation)
--
-- Base path: /oc/estimations/
-- Endpoints (lifecycle):
--   GET   list                  → filterable estimation list
--   GET   :id                   → header + P&L totals
--   POST  create                → new Draft estimation
--   POST  :id/update            → update header fields
--   POST  :id/save              → recompute P&L (pkg_oc_estimation.save_estimation)
--   POST  :id/submit            → Draft → PendingL1
--   POST  :id/approve           → L1 or L2 approval (body: {"level":1|2})
--   POST  :id/reject            → any pending → Rejected
--   POST  :id/cancel            → any active → Cancelled
--   POST  :id/copy              → clone to new Draft version
--   GET   :id/history           → version snapshots
--   GET   :id/pnl               → monthly P&L snapshot rows
--
-- Resource Loading Sheet:
--   GET   :id/rls               → all active RLS lines
--   POST  :id/rls/upsert        → create/update RLS lines (JSON array)
--   DELETE :id/rls/:line_id     → soft-delete a line (is_active='N')
--   GET   :id/rls/:line_id/monthly  → monthly headcount rows
--   POST  :id/rls/:line_id/monthly/save → save monthly headcount (JSON array)
--
-- Other Cost / Revenue:
--   GET   :id/other-costs       → all active Other Cost lines
--   POST  :id/other-costs/upsert → create/update (JSON array)
--   DELETE :id/other-costs/:cost_id → soft-delete
--   GET   :id/other-costs/:cost_id/monthly → monthly amounts
--   POST  :id/other-costs/:cost_id/monthly/save → save monthly amounts
--
-- Volume Lines (Volume model):
--   GET   :id/vol-lines         → all active volume lines
--   POST  :id/vol-lines/upsert  → create/update (JSON array)
--   DELETE :id/vol-lines/:line_id → soft-delete
--   GET   :id/vol-lines/:line_id/monthly → monthly estimates
--   POST  :id/vol-lines/:line_id/monthly/save → save monthly volumes
--
-- General Inputs:
--   GET   :id/general-inputs    → GI % rows + country COLA table
--   POST  :id/general-inputs/save → save GI % rows (JSON array, year 0-7)
--   POST  :id/general-inputs/countries/save → save country COLA (JSON array)
--
-- Revenue Adjustment:
--   GET   :id/adjust-revenue    → current adjustment
--   POST  :id/adjust-revenue/save → upsert adjustment
--
-- Corporate Role / Rate LOVs (for RLS dropdowns):
--   GET   corp-roles            → OC_CORP_ROLE_MASTER list
--   GET   corp-rates            → OC_CORP_RATE_MASTER filtered by role/country
--
-- Full rebuild (DELETE_MODULE first).
-- Depends on: all estimation DDL, 08_pkg_estimation.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.estimation'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.estimation',
    p_base_path      => '/oc/estimations/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'O2C Revenue Estimation module.'
  );
  COMMIT;
END;
/


-- ================================================================
-- LIST  GET /oc/estimations/list
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => 'list');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => 'list', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT e.estimation_id,
             e.estimation_number,
             e.estimation_name,
             c.customer_name                         AS client_name,
             e.opportunity_name,
             e.model                                 AS revenue_model,
             e.contract_number,
             e.project_id,
             e.currency_code,
             e.status,
             e.version_no,
             e.is_latest,
             TO_CHAR(e.start_date, 'YYYY-MM-DD')     AS start_date,
             TO_CHAR(e.end_date,   'YYYY-MM-DD')     AS end_date,
             e.created_by,
             TO_CHAR(e.created_on, 'YYYY-MM-DD')     AS created_on,
             NVL(p.total_net_rev, 0)                 AS total_net_revenue,
             NVL(p.total_oper_margin, 0)             AS total_operating_margin
        FROM oc_estimation e
        JOIN oc_customer   c ON e.client_id = c.customer_id
        LEFT JOIN (
          SELECT estimation_id,
                 SUM(net_revenue)       AS total_net_rev,
                 SUM(operating_margin)  AS total_oper_margin
            FROM oc_est_pnl_monthly
           GROUP BY estimation_id
        ) p ON p.estimation_id = e.estimation_id
       WHERE (:status IS NULL OR e.status = :status)
         AND (:model  IS NULL OR e.model  = :model)
         AND (:client_name IS NULL OR UPPER(c.customer_name) LIKE '%' || UPPER(:client_name) || '%')
         AND (:is_latest IS NULL OR e.is_latest = :is_latest)
       ORDER BY e.created_on DESC
    ]');
  COMMIT;
END;
/


-- ================================================================
-- DETAIL  GET /oc/estimations/:id
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id', p_method => 'GET',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
DECLARE
  v_hdr  oc_estimation%ROWTYPE;
  v_ccy  VARCHAR2(10);
  v_cli  VARCHAR2(200);
  v_rc   VARCHAR2(40);
  v_totals SYS_REFCURSOR;
  v_tnet    NUMBER; v_tgross NUMBER; v_toper NUMBER;
  v_tdir    NUMBER; v_tgm    NUMBER; v_tcost  NUMBER; v_tgmpct NUMBER;
  v_json VARCHAR2(32767);
BEGIN
  SELECT * INTO v_hdr FROM oc_estimation WHERE estimation_id = :id;
  SELECT customer_name INTO v_cli FROM oc_customer WHERE customer_id = v_hdr.client_id;
  BEGIN
    SELECT rate_card_number INTO v_rc FROM oc_rate_card WHERE rate_card_id = v_hdr.rate_card_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_rc := NULL; END;

  SELECT NVL(SUM(gross_revenue),0), NVL(SUM(net_revenue),0),
         NVL(SUM(operating_margin),0), NVL(SUM(total_direct_cost),0),
         NVL(SUM(gross_margin),0),    NVL(SUM(total_cost),0)
    INTO v_tgross, v_tnet, v_toper, v_tdir, v_tgm, v_tcost
    FROM oc_est_pnl_monthly WHERE estimation_id = :id;
  v_tgmpct := CASE WHEN v_tgross > 0 THEN ROUND(v_tgm / v_tgross * 100, 2) ELSE 0 END;

  v_json :=
    '{"estimationId":' || v_hdr.estimation_id ||
    ',"estimationNumber":"' || NVL(v_hdr.estimation_number,'') || '"' ||
    ',"estimationName":"' || REPLACE(v_hdr.estimation_name,'"','\"') || '"' ||
    ',"clientId":' || v_hdr.client_id ||
    ',"clientName":"' || REPLACE(v_cli,'"','\"') || '"' ||
    ',"opportunityName":"' || REPLACE(v_hdr.opportunity_name,'"','\"') || '"' ||
    ',"opportunityId":' || NVL(TO_CHAR(v_hdr.opportunity_id),'null') ||
    ',"contractNumber":"' || NVL(v_hdr.contract_number,'') || '"' ||
    ',"model":"' || v_hdr.model || '"' ||
    ',"currencyCode":"' || v_hdr.currency_code || '"' ||
    ',"rateCardId":' || NVL(TO_CHAR(v_hdr.rate_card_id),'null') ||
    ',"rateCardNumber":"' || NVL(v_rc,'') || '"' ||
    ',"startDate":"' || TO_CHAR(v_hdr.start_date,'YYYY-MM-DD') || '"' ||
    ',"endDate":"' || TO_CHAR(v_hdr.end_date,'YYYY-MM-DD') || '"' ||
    ',"transitionEndDate":' || CASE WHEN v_hdr.transition_end_date IS NULL THEN 'null'
       ELSE '"' || TO_CHAR(v_hdr.transition_end_date,'YYYY-MM-DD') || '"' END ||
    ',"versionNo":"' || v_hdr.version_no || '"' ||
    ',"isLatest":"' || v_hdr.is_latest || '"' ||
    ',"parentEstimationId":' || NVL(TO_CHAR(v_hdr.parent_estimation_id),'null') ||
    ',"status":"' || v_hdr.status || '"' ||
    ',"submittedBy":"' || NVL(v_hdr.submitted_by,'') || '"' ||
    ',"l1ApprovedBy":"' || NVL(v_hdr.l1_approved_by,'') || '"' ||
    ',"l2ApprovedBy":"' || NVL(v_hdr.l2_approved_by,'') || '"' ||
    ',"notes":"' || REPLACE(NVL(v_hdr.notes,''),'"','\"') || '"' ||
    ',"createdBy":"' || v_hdr.created_by || '"' ||
    ',"createdOn":"' || TO_CHAR(v_hdr.created_on,'YYYY-MM-DD') || '"' ||
    ',"pnlTotals":{"grossRevenue":' || v_tgross ||
      ',"netRevenue":' || v_tnet ||
      ',"totalDirectCost":' || v_tdir ||
      ',"totalCost":' || v_tcost ||
      ',"grossMargin":' || v_tgm ||
      ',"grossMarginPct":' || v_tgmpct ||
      ',"operatingMargin":' || v_toper || '}' ||
    '}';
  HTP.P(v_json);
EXCEPTION
  WHEN NO_DATA_FOUND THEN :status_code := 404; HTP.P('{"error":"Estimation not found"}');
  WHEN OTHERS THEN :status_code := 500;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- CREATE  POST /oc/estimations/create
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => 'create');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => 'create', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body      CLOB    := :body_text;
  l_id        NUMBER;
  l_est_name  VARCHAR2(200);
  l_client_id NUMBER;
  l_model     VARCHAR2(50);
  l_cur_code  VARCHAR2(20);
BEGIN
  -- estimation_name: accept camelCase or snake_case, fallback to opportunity name
  l_est_name := NVL(
    JSON_VALUE(l_body,'$.estimationName'),
    NVL(JSON_VALUE(l_body,'$.estimation_name'),
        JSON_VALUE(l_body,'$.opportunity_name'))
  );

  -- client: accept clientId (numeric) or client_name (string lookup)
  l_client_id := TO_NUMBER(JSON_VALUE(l_body,'$.clientId'));
  IF l_client_id IS NULL THEN
    BEGIN
      SELECT customer_id INTO l_client_id
        FROM oc_customer
       WHERE UPPER(customer_name) = UPPER(JSON_VALUE(l_body,'$.client_name'))
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN l_client_id := NULL; END;
  END IF;

  -- model: accept model or revenue_model
  l_model := NVL(JSON_VALUE(l_body,'$.model'), JSON_VALUE(l_body,'$.revenue_model'));

  -- currency: accept currencyCode or currency_code
  l_cur_code := NVL(JSON_VALUE(l_body,'$.currencyCode'), JSON_VALUE(l_body,'$.currency_code'));

  INSERT INTO oc_estimation (
    estimation_name, client_id, opportunity_name, opportunity_id,
    contract_number, model, currency_code, rate_card_id,
    start_date, end_date, transition_end_date, created_by
  ) VALUES (
    l_est_name,
    l_client_id,
    NVL(JSON_VALUE(l_body,'$.opportunityName'),  JSON_VALUE(l_body,'$.opportunity_name')),
    NVL(JSON_VALUE(l_body,'$.opportunityId'),    JSON_VALUE(l_body,'$.opportunity_id')),
    NVL(JSON_VALUE(l_body,'$.contractNumber'),   JSON_VALUE(l_body,'$.contract_number')),
    l_model,
    l_cur_code,
    NVL(
      TO_NUMBER(NVL(JSON_VALUE(l_body,'$.rateCardId'), JSON_VALUE(l_body,'$.rate_card_id'))),
      (SELECT om.rate_card_id
         FROM oc_opportunities_master om
        WHERE om.opportunity_id = TO_NUMBER(NVL(JSON_VALUE(l_body,'$.opportunityId'),
                                                JSON_VALUE(l_body,'$.opportunity_id')))
          AND ROWNUM = 1)
    ),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.startDate'),   JSON_VALUE(l_body,'$.start_date')),   'YYYY-MM-DD'),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.endDate'),     JSON_VALUE(l_body,'$.end_date')),     'YYYY-MM-DD'),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.transitionEndDate'), JSON_VALUE(l_body,'$.transition_end_date')), 'YYYY-MM-DD'),
    NVL(JSON_VALUE(l_body,'$.createdBy'), JSON_VALUE(l_body,'$.created_by'))
  ) RETURNING estimation_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"estimationId":' || l_id || ',"status":"Draft","versionNo":"V0.001"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- UPDATE  POST /oc/estimations/:id/update
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/update');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/update', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
BEGIN
  UPDATE oc_estimation
     SET estimation_name    = NVL(JSON_VALUE(l_body,'$.estimationName'),  estimation_name),
         opportunity_name   = NVL(JSON_VALUE(l_body,'$.opportunityName'), opportunity_name),
         opportunity_id     = NVL(JSON_VALUE(l_body,'$.opportunityId'),   opportunity_id),
         contract_number    = NVL(JSON_VALUE(l_body,'$.contractNumber'),  contract_number),
         currency_code      = NVL(JSON_VALUE(l_body,'$.currencyCode'),    currency_code),
         rate_card_id       = NVL(TO_NUMBER(JSON_VALUE(l_body,'$.rateCardId')), rate_card_id),
         start_date         = NVL(TO_DATE(JSON_VALUE(l_body,'$.startDate'),'YYYY-MM-DD'),  start_date),
         end_date           = NVL(TO_DATE(JSON_VALUE(l_body,'$.endDate'),  'YYYY-MM-DD'),  end_date),
         transition_end_date= NVL(TO_DATE(JSON_VALUE(l_body,'$.transitionEndDate'),'YYYY-MM-DD'),
                                  transition_end_date),
         notes              = NVL(JSON_VALUE(l_body,'$.notes'), notes),
         updated_by         = JSON_VALUE(l_body,'$.updatedBy'),
         updated_on         = SYSTIMESTAMP
   WHERE estimation_id = :id AND status = 'Draft';
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Estimation not found or not in Draft"}');
  ELSE COMMIT; HTP.P('{"status":"updated"}'); END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- SAVE  POST /oc/estimations/:id/save
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_user VARCHAR2(100) := JSON_VALUE(:body_text,'$.user');
BEGIN
  pkg_oc_estimation.save_estimation(:id, NVL(l_user,'system'));
  HTP.P('{"status":"saved","estimationId":' || :id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- SUBMIT  POST /oc/estimations/:id/submit
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/submit');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/submit', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_user VARCHAR2(100) := JSON_VALUE(:body_text,'$.user');
BEGIN
  pkg_oc_estimation.submit_estimation(:id, NVL(l_user,'system'));
  HTP.P('{"status":"PendingL1"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- APPROVE  POST /oc/estimations/:id/approve
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/approve');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/approve', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body  CLOB   := :body_text;
  l_user  VARCHAR2(100) := JSON_VALUE(l_body,'$.user');
  l_level NUMBER        := NVL(TO_NUMBER(JSON_VALUE(l_body,'$.level')), 1);
  l_note  VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
BEGIN
  pkg_oc_estimation.approve_estimation(:id, NVL(l_user,'system'), l_level, l_note);
  HTP.P('{"status":"' || CASE WHEN l_level=1 THEN 'PendingL2' ELSE 'Approved' END || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- REJECT  POST /oc/estimations/:id/reject
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/reject');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/reject', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
BEGIN
  pkg_oc_estimation.reject_estimation(
    :id,
    NVL(JSON_VALUE(l_body,'$.user'),'system'),
    NVL(JSON_VALUE(l_body,'$.reason'),'No reason provided')
  );
  HTP.P('{"status":"Rejected"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- CANCEL  POST /oc/estimations/:id/cancel
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/cancel');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/cancel', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
BEGIN
  pkg_oc_estimation.cancel_estimation(
    :id,
    NVL(JSON_VALUE(l_body,'$.user'),'system'),
    JSON_VALUE(l_body,'$.reason')
  );
  HTP.P('{"status":"Cancelled"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- COPY  POST /oc/estimations/:id/copy
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/copy');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/copy', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_user   VARCHAR2(100) := JSON_VALUE(:body_text,'$.user');
  l_new_id NUMBER;
BEGIN
  l_new_id := pkg_oc_estimation.copy_estimation(:id, NVL(l_user,'system'));
  :status_code := 201;
  HTP.P('{"newEstimationId":' || l_new_id || ',"status":"Draft"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- HISTORY  GET /oc/estimations/:id/history
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/history');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/history', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT history_id, estimation_id, version_no,
             created_by, TO_CHAR(created_on,'YYYY-MM-DD HH24:MI:SS') AS created_on,
             snapshot_json
        FROM oc_estimation_history
       WHERE estimation_id = :id
       ORDER BY history_id DESC
    ]');
  COMMIT;
END;
/


-- ================================================================
-- P&L  GET /oc/estimations/:id/pnl
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/pnl');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/pnl', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT pnl_id, estimation_id, period_year, period_month, month_index,
             headcount_total, billed_hrs, working_hrs,
             labor_revenue, volume_revenue, fixed_revenue, other_revenue_total,
             gross_revenue, discount, net_revenue,
             resource_cost, other_direct_labor, other_direct_non_labor, total_direct_cost,
             direct_gm, travel_cost, contingency_cost, commission_cost,
             innovation_cost, mgmt_overhead, gross_margin,
             sga_cost, total_cost, operating_margin,
             computed_by, TO_CHAR(computed_on,'YYYY-MM-DD HH24:MI:SS') AS computed_on
        FROM oc_est_pnl_monthly
       WHERE estimation_id = :id
       ORDER BY period_year, period_month
    ]');
  COMMIT;
END;
/


-- ================================================================
-- RLS LINES  GET /oc/estimations/:id/rls
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/rls');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/rls', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT r.line_id, r.estimation_id, r.line_no,
             r.role_id, r.role_name, r.grade, cr.role_code,
             r.description, r.client_role_id, r.resource_type,
             r.client_interview, r.billing_status,
             r.country_id, oc.country_name, r.city,
             r.resource_count,
             r.allocation_pct, r.billable_hrs_per_day, r.utilization_pct,
             r.bill_rate_per_hr, r.corp_rate_per_hr,
             r.cost_rate_per_hr, r.contractor_cost_per_hr,
             TO_CHAR(r.eff_start_date,      'YYYY-MM-DD') AS eff_start_date,
             TO_CHAR(r.transition_end_date, 'YYYY-MM-DD') AS transition_end_date,
             TO_CHAR(r.eff_end_date,        'YYYY-MM-DD') AS eff_end_date,
             r.rc_labor_line_id,
             TO_CHAR(ll.effective_start_date, 'YYYY-MM-DD') AS rc_line_effective_start,
             TO_CHAR(ll.effective_end_date,   'YYYY-MM-DD') AS rc_line_effective_end,
             ll.uom,
             ll.uom_bill_rate,
             r.is_active
        FROM oc_est_rls_line    r
        LEFT JOIN oc_corp_role_master cr ON r.role_id         = cr.role_id
        LEFT JOIN oc_country          oc ON r.country_id      = oc.country_id
        LEFT JOIN oc_rc_labor_line    ll ON r.rc_labor_line_id = ll.line_id
       WHERE r.estimation_id = :id AND r.is_active = 'Y'
       ORDER BY r.line_no
    ]');
  COMMIT;
END;
/


-- ================================================================
-- RLS UPSERT  POST /oc/estimations/:id/rls/upsert
-- Body: {"user":"...", "lines":[{lineNo, roleId, roleName, grade,
--   clientRoleId, resourceType, billingStatus, countryId,
--   resourceCount, allocationPct, billableHrsPerDay, utilizationPct,
--   billRatePerHr, corpRatePerHr, costRatePerHr, contractorCostPerHr,
--   effStartDate, transitionEndDate, effEndDate,
--   rcLaborLineId},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/rls/upsert');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/rls/upsert', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body    CLOB         := :body_text;
  l_user    VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_next_no NUMBER;
  l_cnt     NUMBER        := 0;
BEGIN
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_id                NUMBER        PATH '$.lineId',
        line_no                NUMBER        PATH '$.lineNo',
        role_id                NUMBER        PATH '$.roleId',
        role_name              VARCHAR2(200) PATH '$.roleName',
        grade                  VARCHAR2(50)  PATH '$.grade',
        description            VARCHAR2(500) PATH '$.description',
        client_role_id         NUMBER        PATH '$.clientRoleId',
        resource_type          VARCHAR2(20)  PATH '$.resourceType',
        client_interview       VARCHAR2(1)   PATH '$.clientInterview',
        billing_status         VARCHAR2(20)  PATH '$.billingStatus',
        country_id             NUMBER        PATH '$.countryId',
        city                   VARCHAR2(100) PATH '$.city',
        resource_count         NUMBER        PATH '$.resourceCount',
        allocation_pct         NUMBER        PATH '$.allocationPct',
        billable_hrs_per_day   NUMBER        PATH '$.billableHrsPerDay',
        utilization_pct        NUMBER        PATH '$.utilizationPct',
        bill_rate_per_hr       NUMBER        PATH '$.billRatePerHr',
        corp_rate_per_hr       NUMBER        PATH '$.corpRatePerHr',
        cost_rate_per_hr       NUMBER        PATH '$.costRatePerHr',
        contractor_cost_per_hr NUMBER        PATH '$.contractorCostPerHr',
        eff_start_date         VARCHAR2(10)  PATH '$.effStartDate',
        transition_end_date    VARCHAR2(10)  PATH '$.transitionEndDate',
        eff_end_date           VARCHAR2(10)  PATH '$.effEndDate',
        rc_labor_line_id       NUMBER        PATH '$.rcLaborLineId'
      )) jt
  ) LOOP
    /* Resolve line_no: prefer line_id lookup (PK) over client-sent line_no */
    IF rec.line_id IS NOT NULL THEN
      BEGIN
        SELECT line_no INTO l_next_no
          FROM oc_est_rls_line
         WHERE line_id = rec.line_id AND estimation_id = :id;
      EXCEPTION WHEN NO_DATA_FOUND THEN l_next_no := NULL;
      END;
    END IF;
    IF l_next_no IS NULL THEN
      IF rec.line_no IS NULL THEN
        SELECT NVL(MAX(line_no), 0) + 1 INTO l_next_no
          FROM oc_est_rls_line WHERE estimation_id = :id;
      ELSE
        l_next_no := rec.line_no;
      END IF;
    END IF;

    MERGE INTO oc_est_rls_line dest
    USING (SELECT :id AS estimation_id, l_next_no AS line_no FROM DUAL) src
    ON (dest.estimation_id = src.estimation_id AND dest.line_no = src.line_no)
    WHEN MATCHED THEN UPDATE SET
      role_id                = NVL(rec.role_id,              dest.role_id),
      role_name              = NVL(rec.role_name,            dest.role_name),
      grade                  = NVL(rec.grade,                dest.grade),
      description            = rec.description,
      client_role_id         = rec.client_role_id,
      resource_type          = NVL(rec.resource_type,        dest.resource_type),
      client_interview       = NVL(rec.client_interview,     dest.client_interview),
      billing_status         = NVL(rec.billing_status,       dest.billing_status),
      country_id             = NVL(rec.country_id,           dest.country_id),
      city                   = rec.city,
      resource_count         = NVL(rec.resource_count,       dest.resource_count),
      allocation_pct         = NVL(rec.allocation_pct,       dest.allocation_pct),
      billable_hrs_per_day   = NVL(rec.billable_hrs_per_day, dest.billable_hrs_per_day),
      utilization_pct        = NVL(rec.utilization_pct,      dest.utilization_pct),
      bill_rate_per_hr       = NVL(rec.bill_rate_per_hr,     dest.bill_rate_per_hr),
      corp_rate_per_hr       = NVL(rec.corp_rate_per_hr,     dest.corp_rate_per_hr),
      cost_rate_per_hr       = NVL(rec.cost_rate_per_hr,     dest.cost_rate_per_hr),
      contractor_cost_per_hr = NVL(rec.contractor_cost_per_hr, dest.contractor_cost_per_hr),
      eff_start_date         = NVL(TO_DATE(rec.eff_start_date,'YYYY-MM-DD'), dest.eff_start_date),
      transition_end_date    = TO_DATE(rec.transition_end_date,'YYYY-MM-DD'),
      eff_end_date           = TO_DATE(rec.eff_end_date,'YYYY-MM-DD'),
      rc_labor_line_id       = NVL(rec.rc_labor_line_id, dest.rc_labor_line_id),
      is_active  = 'Y',
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, role_id, role_name, grade, description,
      client_role_id, resource_type, client_interview, billing_status,
      country_id, city,
      resource_count, allocation_pct, billable_hrs_per_day, utilization_pct,
      bill_rate_per_hr, corp_rate_per_hr, cost_rate_per_hr, contractor_cost_per_hr,
      eff_start_date, transition_end_date, eff_end_date,
      rc_labor_line_id, created_by
    ) VALUES (
      :id, l_next_no, rec.role_id,
      NVL(rec.role_name, (SELECT role_name FROM oc_corp_role_master WHERE role_id = rec.role_id)),
      NVL(rec.grade,     (SELECT grade     FROM oc_corp_role_master WHERE role_id = rec.role_id)),
      rec.description, rec.client_role_id,
      rec.resource_type, NVL(rec.client_interview,'N'), rec.billing_status,
      rec.country_id, rec.city,
      NVL(rec.resource_count,1), NVL(rec.allocation_pct,100),
      NVL(rec.billable_hrs_per_day,8), NVL(rec.utilization_pct,100),
      rec.bill_rate_per_hr, rec.corp_rate_per_hr, rec.cost_rate_per_hr, rec.contractor_cost_per_hr,
      TO_DATE(rec.eff_start_date,'YYYY-MM-DD'),
      TO_DATE(rec.transition_end_date,'YYYY-MM-DD'),
      TO_DATE(rec.eff_end_date,'YYYY-MM-DD'),
      rec.rc_labor_line_id, l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT;
  :status_code := 201;
  HTP.P('{"upserted":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- RLS DELETE  DELETE /oc/estimations/:id/rls/:line_id
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/rls/:line_id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/rls/:line_id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
BEGIN
  UPDATE oc_est_rls_line SET is_active='N', updated_on=SYSTIMESTAMP
   WHERE line_id=:line_id AND estimation_id=:id;
  IF SQL%ROWCOUNT=0 THEN :status_code:=404; HTP.P('{"error":"RLS line not found"}');
  ELSE COMMIT; HTP.P('{"status":"deleted"}'); END IF;
EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code:=400;
  HTP.P('{"error":"'||REPLACE(SQLERRM,'"','\"')||'"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- RLS MONTHLY  GET /oc/estimations/:id/rls/:line_id/monthly
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/rls/:line_id/monthly');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern => ':id/rls/:line_id/monthly', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT monthly_id, line_id, period_year, period_month, month_index,
             headcount, is_override
        FROM oc_est_rls_monthly
       WHERE line_id = :line_id
       ORDER BY period_year, period_month
    ]');
  COMMIT;
END;
/


-- ================================================================
-- RLS MONTHLY SAVE  POST /oc/estimations/:id/rls/:line_id/monthly/save
-- Body: {"user":"...", "months":[{periodYear, periodMonth, monthIndex,
--         headcount, isOverride},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/rls/:line_id/monthly/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rls/:line_id/monthly/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_cnt  NUMBER := 0;
BEGIN
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.months[*]' COLUMNS (
        period_year  NUMBER       PATH '$.periodYear',
        period_month NUMBER       PATH '$.periodMonth',
        month_index  NUMBER       PATH '$.monthIndex',
        headcount    NUMBER       PATH '$.headcount',
        is_override  VARCHAR2(1)  PATH '$.isOverride'
      )) jt
  ) LOOP
    MERGE INTO oc_est_rls_monthly dest
    USING (SELECT :line_id AS line_id, rec.period_year AS py, rec.period_month AS pm FROM DUAL) src
    ON (dest.line_id = src.line_id AND dest.period_year = src.py AND dest.period_month = src.pm)
    WHEN MATCHED THEN UPDATE SET
      headcount   = NVL(rec.headcount,   dest.headcount),
      is_override = NVL(rec.is_override, dest.is_override),
      updated_by  = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      line_id, period_year, period_month, month_index, headcount, is_override, created_by
    ) VALUES (
      :line_id, rec.period_year, rec.period_month, NVL(rec.month_index,1),
      NVL(rec.headcount,0), NVL(rec.is_override,'N'), l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT;
  :status_code := 201; HTP.P('{"saved":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- OTHER COSTS  GET /oc/estimations/:id/other-costs
-- Returns: [{ocr_id, category, cost_type, vendor_name, description,
--            total_amount, monthly_amounts:{label:amount,...}}]
-- ================================================================
BEGIN
  -- DEFINE_TEMPLATE/DEFINE_HANDLER are idempotent (ORDS has no per-template delete).
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/other-costs');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/other-costs',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
DECLARE
  CURSOR c_lines IS
    SELECT o.cost_id,
           NVL(o.category,    '') AS category,
           NVL(ct.type_name,  '') AS cost_type,
           NVL(o.vendor_name, '') AS vendor_name,
           NVL(o.description, '') AS description,
           NVL((SELECT SUM(m.amount) FROM oc_est_other_cost_monthly m
                 WHERE m.cost_id = o.cost_id), 0) AS total_amount
      FROM oc_est_other_cost o
      LEFT JOIN oc_est_cost_type ct ON o.cost_type_id = ct.cost_type_id
     WHERE o.estimation_id = :id AND o.is_active = 'Y'
     ORDER BY o.line_no;
  CURSOR c_monthly(p_id NUMBER) IS
    SELECT period_year, period_month, amount
      FROM oc_est_other_cost_monthly
     WHERE cost_id = p_id ORDER BY period_year, period_month;
  l_mon CONSTANT VARCHAR2(40) := 'JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC';
  l_json CLOB := '{"items":[';
  l_mth  CLOB;
  l_first  BOOLEAN := TRUE;
  l_mfirst BOOLEAN;
  l_lbl VARCHAR2(10);
BEGIN
  FOR r IN c_lines LOOP
    l_mth := '{'; l_mfirst := TRUE;
    FOR m IN c_monthly(r.cost_id) LOOP
      l_lbl := SUBSTR(l_mon,(m.period_month-1)*3+1,3)
               ||' '||LPAD(TO_CHAR(MOD(m.period_year,100)),2,'0');
      IF NOT l_mfirst THEN l_mth := l_mth||','; END IF;
      l_mth    := l_mth||'"'||l_lbl||'":'||TO_CHAR(NVL(m.amount,0));
      l_mfirst := FALSE;
    END LOOP;
    l_mth := l_mth||'}';
    IF NOT l_first THEN l_json := l_json||','; END IF;
    l_json := l_json
      ||'{"ocr_id":'       ||r.cost_id
      ||',"category":"'    ||REPLACE(r.category,   '"','\"')||'"'
      ||',"cost_type":"'   ||REPLACE(r.cost_type,  '"','\"')||'"'
      ||',"vendor_name":"' ||REPLACE(r.vendor_name,'"','\"')||'"'
      ||',"description":"' ||REPLACE(r.description,'"','\"')||'"'
      ||',"total_amount":' ||r.total_amount
      ||',"monthly_amounts":'||l_mth
      ||'}';
    l_first := FALSE;
  END LOOP;
  HTP.P(l_json||']}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- OTHER COSTS UPSERT  POST /oc/estimations/:id/other-costs/upsert
-- Body: {ocrId(null=INSERT), category, costType(name string),
--        vendorName, description, months:[{label:"MMM YY",amount}], user}
-- ================================================================
BEGIN
  -- DEFINE_TEMPLATE/DEFINE_HANDLER are idempotent (ORDS has no per-template delete).
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/other-costs/upsert');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/other-costs/upsert',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body     CLOB          := :body_text;
  l_user     VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_ocr_id   NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.ocrId'));
  l_category VARCHAR2(50)  := JSON_VALUE(l_body,'$.category');
  l_ctype    VARCHAR2(100) := JSON_VALUE(l_body,'$.costType');
  l_vendor   VARCHAR2(200) := JSON_VALUE(l_body,'$.vendorName');
  l_desc     VARCHAR2(500) := JSON_VALUE(l_body,'$.description');
  l_type_id  NUMBER;
  l_line_no  NUMBER;
  l_cost_id  NUMBER;
  l_mon      CONSTANT VARCHAR2(40) := 'JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC';
  l_lbl3     VARCHAR2(3);
  l_year     NUMBER;
  l_month    NUMBER;
BEGIN
  -- Resolve cost_type_id by name; auto-create entry if not seeded
  BEGIN
    SELECT cost_type_id INTO l_type_id FROM oc_est_cost_type
     WHERE category = l_category AND type_name = l_ctype AND ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    INSERT INTO oc_est_cost_type (category, type_name, status, created_by)
    VALUES (l_category, l_ctype, 'Active', l_user)
    RETURNING cost_type_id INTO l_type_id;
  END;

  IF l_ocr_id IS NULL THEN
    SELECT NVL(MAX(line_no), 0) + 1 INTO l_line_no
      FROM oc_est_other_cost WHERE estimation_id = :id;
    INSERT INTO oc_est_other_cost
      (estimation_id, line_no, category, cost_type_id, vendor_name, description, created_by)
    VALUES (:id, l_line_no, l_category, l_type_id, l_vendor, l_desc, l_user)
    RETURNING cost_id INTO l_cost_id;
  ELSE
    UPDATE oc_est_other_cost
       SET category     = l_category,
           cost_type_id = l_type_id,
           vendor_name  = l_vendor,
           description  = l_desc,
           updated_by   = l_user,
           updated_on   = SYSTIMESTAMP
     WHERE cost_id = l_ocr_id AND estimation_id = :id;
    l_cost_id := l_ocr_id;
  END IF;

  -- Save monthly amounts inline: months:[{label:"JAN 26", amount:500}]
  FOR m IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.months[*]' COLUMNS (
        label  VARCHAR2(10) PATH '$.label',
        amount NUMBER       PATH '$.amount',
        idx    FOR ORDINALITY
      )) jt
  ) LOOP
    BEGIN
      l_lbl3  := UPPER(SUBSTR(m.label, 1, 3));
      l_year  := 2000 + TO_NUMBER(TRIM(SUBSTR(m.label, 5, 2)));
      l_month := (INSTR(l_mon, l_lbl3) + 2) / 3;
      IF l_month BETWEEN 1 AND 12 AND l_year > 2000 THEN
        MERGE INTO oc_est_other_cost_monthly dest
        USING (SELECT l_cost_id AS cid, l_year AS py, l_month AS pm FROM DUAL) src
        ON (dest.cost_id = src.cid AND dest.period_year = src.py AND dest.period_month = src.pm)
        WHEN MATCHED THEN UPDATE SET
          amount = NVL(m.amount, 0), month_index = m.idx - 1,
          updated_by = l_user, updated_on = SYSTIMESTAMP
        WHEN NOT MATCHED THEN INSERT
          (cost_id, period_year, period_month, month_index, amount, created_by)
        VALUES (l_cost_id, l_year, l_month, m.idx - 1, NVL(m.amount, 0), l_user);
      END IF;
    EXCEPTION WHEN OTHERS THEN NULL;
    END;
  END LOOP;

  COMMIT;
  :status_code := 201;
  HTP.P('{"costId":' || l_cost_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- OTHER COSTS DELETE  DELETE /oc/estimations/:id/other-costs/:cost_id
-- Soft-deletes a cost line (sets is_active = 'N')
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/other-costs/:cost_id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/other-costs/:cost_id',
    p_method        => 'DELETE',
    p_source_type   => ORDS.source_type_plsql,
    p_source => q'~
DECLARE l_rows NUMBER;
BEGIN
  UPDATE oc_est_other_cost
     SET is_active = 'N', updated_on = SYSTIMESTAMP
   WHERE cost_id = :cost_id AND estimation_id = :id;
  l_rows := SQL%ROWCOUNT;
  COMMIT;
  :status_code := 200;
  HTP.P('{"deleted":' || l_rows || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- OTHER COSTS MONTHLY  GET /oc/estimations/:id/other-costs/:cost_id/monthly
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/other-costs/:cost_id/monthly');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern => ':id/other-costs/:cost_id/monthly', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT monthly_id, cost_id, period_year, period_month, month_index, amount
        FROM oc_est_other_cost_monthly
       WHERE cost_id = :cost_id
       ORDER BY period_year, period_month
    ]');
  COMMIT;
END;
/


-- ================================================================
-- OTHER COSTS MONTHLY SAVE
--   POST /oc/estimations/:id/other-costs/:cost_id/monthly/save
-- Body: {"user":"...", "months":[{periodYear, periodMonth, monthIndex, amount},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/other-costs/:cost_id/monthly/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/other-costs/:cost_id/monthly/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_cnt  NUMBER := 0;
BEGIN
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.months[*]' COLUMNS (
        period_year  NUMBER PATH '$.periodYear',
        period_month NUMBER PATH '$.periodMonth',
        month_index  NUMBER PATH '$.monthIndex',
        amount       NUMBER PATH '$.amount'
      )) jt
  ) LOOP
    MERGE INTO oc_est_other_cost_monthly dest
    USING (SELECT :cost_id AS cost_id, rec.period_year AS py, rec.period_month AS pm FROM DUAL) src
    ON (dest.cost_id = src.cost_id AND dest.period_year = src.py AND dest.period_month = src.pm)
    WHEN MATCHED THEN UPDATE SET
      amount=NVL(rec.amount,0), updated_by=l_user, updated_on=SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT
      (cost_id, period_year, period_month, month_index, amount, created_by)
    VALUES (:cost_id, rec.period_year, rec.period_month,
            NVL(rec.month_index,1), NVL(rec.amount,0), l_user);
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT; :status_code := 201; HTP.P('{"saved":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- VOL LINES  GET /oc/estimations/:id/vol-lines
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/vol-lines');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/vol-lines', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT v.line_id, v.estimation_id, v.line_no,
             v.item_id, ci.item_name,
             v.unit_id, cu.unit_name,
             v.rate_card_line_id,
             rcl.rate_type, rcl.baseline_volume, rcl.rate AS flat_rate,
             rcl.fixed_amount, rcl.deadband_applicable, rcl.deadband_type,
             v.is_active
        FROM oc_est_vol_line    v
        LEFT JOIN oc_catalogue_item ci  ON v.item_id          = ci.item_id
        LEFT JOIN oc_catalogue_unit cu  ON v.unit_id          = cu.unit_id
        LEFT JOIN oc_rc_vol_line    rcl ON v.rate_card_line_id = rcl.line_id
       WHERE v.estimation_id = :id AND v.is_active = 'Y'
       ORDER BY v.line_no
    ]');
  COMMIT;
END;
/


-- ================================================================
-- VOL LINES UPSERT  POST /oc/estimations/:id/vol-lines/upsert
-- Body: {"user":"...", "lines":[{lineNo, itemId, unitId, rateCardLineId},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/vol-lines/upsert');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/vol-lines/upsert', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_cnt  NUMBER := 0;
BEGIN
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_no          NUMBER PATH '$.lineNo',
        item_id          NUMBER PATH '$.itemId',
        unit_id          NUMBER PATH '$.unitId',
        rate_card_line_id NUMBER PATH '$.rateCardLineId'
      )) jt
  ) LOOP
    MERGE INTO oc_est_vol_line dest
    USING (SELECT :id AS estimation_id, rec.line_no AS ln FROM DUAL) src
    ON (dest.estimation_id = src.estimation_id AND dest.line_no = src.ln)
    WHEN MATCHED THEN UPDATE SET
      item_id           = NVL(rec.item_id,           dest.item_id),
      unit_id           = NVL(rec.unit_id,           dest.unit_id),
      rate_card_line_id = NVL(rec.rate_card_line_id, dest.rate_card_line_id),
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, item_id, unit_id, rate_card_line_id, created_by
    ) VALUES (
      :id, rec.line_no, rec.item_id, rec.unit_id, rec.rate_card_line_id, l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT; :status_code := 201; HTP.P('{"upserted":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- VOL MONTHLY  GET /oc/estimations/:id/vol-lines/:line_id/monthly
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/vol-lines/:line_id/monthly');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern => ':id/vol-lines/:line_id/monthly', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT monthly_id, line_id, period_year, period_month, month_index,
             est_volume, est_revenue
        FROM oc_est_vol_monthly
       WHERE line_id = :line_id
       ORDER BY period_year, period_month
    ]');
  COMMIT;
END;
/


-- ================================================================
-- VOL MONTHLY SAVE
--   POST /oc/estimations/:id/vol-lines/:line_id/monthly/save
-- Body: {"user":"...", "months":[{periodYear, periodMonth, monthIndex, estVolume},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/vol-lines/:line_id/monthly/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/vol-lines/:line_id/monthly/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_cnt  NUMBER := 0;
BEGIN
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.months[*]' COLUMNS (
        period_year  NUMBER PATH '$.periodYear',
        period_month NUMBER PATH '$.periodMonth',
        month_index  NUMBER PATH '$.monthIndex',
        est_volume   NUMBER PATH '$.estVolume'
      )) jt
  ) LOOP
    MERGE INTO oc_est_vol_monthly dest
    USING (SELECT :line_id AS line_id, rec.period_year AS py, rec.period_month AS pm FROM DUAL) src
    ON (dest.line_id = src.line_id AND dest.period_year = src.py AND dest.period_month = src.pm)
    WHEN MATCHED THEN UPDATE SET
      est_volume  = rec.est_volume,
      est_revenue = NULL,  -- will be recomputed on next save
      updated_by  = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      line_id, period_year, period_month, month_index, est_volume, created_by
    ) VALUES (:line_id, rec.period_year, rec.period_month,
              NVL(rec.month_index,1), rec.est_volume, l_user);
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT; :status_code := 201; HTP.P('{"saved":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- GENERAL INPUTS  GET /oc/estimations/:id/general-inputs
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/general-inputs');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/general-inputs', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT gi_id, estimation_id, year_index,
             travel_pct, contingency_pct, commissions_pct,
             innovation_fund_pct, mgmt_overheads_pct, sga_costs_pct
        FROM oc_est_general_input
       WHERE estimation_id = :id
       ORDER BY year_index
    ]');
  COMMIT;
END;
/


-- ================================================================
-- GENERAL INPUTS SAVE  POST /oc/estimations/:id/general-inputs/save
-- Body: {"user":"...", "rows":[{yearIndex, travelPct, contingencyPct,
--   commissionsPct, innovationFundPct, mgmtOverheadsPct, sgaCostsPct},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/general-inputs/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/general-inputs/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_cnt  NUMBER := 0;
BEGIN
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.rows[*]' COLUMNS (
        year_index          NUMBER PATH '$.yearIndex',
        travel_pct          NUMBER PATH '$.travelPct',
        contingency_pct     NUMBER PATH '$.contingencyPct',
        commissions_pct     NUMBER PATH '$.commissionsPct',
        innovation_fund_pct NUMBER PATH '$.innovationFundPct',
        mgmt_overheads_pct  NUMBER PATH '$.mgmtOverheadsPct',
        sga_costs_pct       NUMBER PATH '$.sgaCostsPct'
      )) jt
  ) LOOP
    MERGE INTO oc_est_general_input dest
    USING (SELECT :id AS estimation_id, rec.year_index AS yi FROM DUAL) src
    ON (dest.estimation_id = src.estimation_id AND dest.year_index = src.yi)
    WHEN MATCHED THEN UPDATE SET
      travel_pct          = NVL(rec.travel_pct,          dest.travel_pct),
      contingency_pct     = NVL(rec.contingency_pct,     dest.contingency_pct),
      commissions_pct     = NVL(rec.commissions_pct,     dest.commissions_pct),
      innovation_fund_pct = NVL(rec.innovation_fund_pct, dest.innovation_fund_pct),
      mgmt_overheads_pct  = NVL(rec.mgmt_overheads_pct,  dest.mgmt_overheads_pct),
      sga_costs_pct       = NVL(rec.sga_costs_pct,       dest.sga_costs_pct),
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, year_index, travel_pct, contingency_pct, commissions_pct,
      innovation_fund_pct, mgmt_overheads_pct, sga_costs_pct, created_by
    ) VALUES (
      :id, rec.year_index, NVL(rec.travel_pct,0), NVL(rec.contingency_pct,0),
      NVL(rec.commissions_pct,0), NVL(rec.innovation_fund_pct,0),
      NVL(rec.mgmt_overheads_pct,0), NVL(rec.sga_costs_pct,0), l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT; :status_code := 201; HTP.P('{"saved":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- COUNTRY COLA  GET /oc/estimations/:id/country-cola
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/country-cola');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/country-cola', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT gc.gi_country_id, gc.country_id, c.country_name,
             cc.cola_id, cc.year_index,
             cc.contractor_cola_pct, cc.annual_rate_discount_pct
        FROM oc_est_gi_country       gc
        JOIN oc_country              c  ON gc.country_id    = c.country_id
        JOIN oc_est_gi_country_cola  cc ON gc.gi_country_id = cc.gi_country_id
       WHERE gc.estimation_id = :id
       ORDER BY c.country_name, cc.year_index
    ]');
  COMMIT;
END;
/


-- ================================================================
-- COUNTRY COLA SAVE  POST /oc/estimations/:id/country-cola/save
-- Body: {"user":"...", "countries":[{countryId, cola:[{yearIndex,
--   contractorColaPct, annualRateDiscountPct},...]},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/country-cola/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/country-cola/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body   CLOB   := :body_text;
  l_user   VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_gc_id  NUMBER;
  l_cnt    NUMBER := 0;
BEGIN
  -- Iterate countries
  FOR cty IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.countries[*]' COLUMNS (
        country_id NUMBER PATH '$.countryId',
        cola       CLOB   FORMAT JSON PATH '$.cola'
      )) jt
  ) LOOP
    -- Ensure GI_COUNTRY row exists
    BEGIN
      SELECT gi_country_id INTO l_gc_id
        FROM oc_est_gi_country
       WHERE estimation_id = :id AND country_id = cty.country_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        INSERT INTO oc_est_gi_country (estimation_id, country_id, created_by)
        VALUES (:id, cty.country_id, l_user)
        RETURNING gi_country_id INTO l_gc_id;
    END;

    -- Upsert COLA rows for this country
    FOR cr IN (
      SELECT jt2.*
        FROM JSON_TABLE(cty.cola, '$[*]' COLUMNS (
          year_index              NUMBER PATH '$.yearIndex',
          contractor_cola_pct     NUMBER PATH '$.contractorColaPct',
          annual_rate_discount_pct NUMBER PATH '$.annualRateDiscountPct'
        )) jt2
    ) LOOP
      MERGE INTO oc_est_gi_country_cola dest
      USING (SELECT l_gc_id AS gid, cr.year_index AS yi FROM DUAL) src
      ON (dest.gi_country_id = src.gid AND dest.year_index = src.yi)
      WHEN MATCHED THEN UPDATE SET
        contractor_cola_pct      = NVL(cr.contractor_cola_pct,      dest.contractor_cola_pct),
        annual_rate_discount_pct = NVL(cr.annual_rate_discount_pct, dest.annual_rate_discount_pct),
        updated_by = l_user, updated_on = SYSTIMESTAMP
      WHEN NOT MATCHED THEN INSERT (
        gi_country_id, year_index, contractor_cola_pct, annual_rate_discount_pct, created_by
      ) VALUES (
        l_gc_id, cr.year_index,
        NVL(cr.contractor_cola_pct,0), NVL(cr.annual_rate_discount_pct,0), l_user
      );
      l_cnt := l_cnt + 1;
    END LOOP;
  END LOOP;
  COMMIT; :status_code := 201; HTP.P('{"saved":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- ADJUST REVENUE  GET /oc/estimations/:id/adjust-revenue
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/adjust-revenue');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/adjust-revenue', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT adj_id, estimation_id, adjusted_revenue, discount_pct,
             apply_uniformly, updated_by,
             TO_CHAR(updated_on,'YYYY-MM-DD HH24:MI:SS') AS updated_on
        FROM oc_est_adjust_revenue
       WHERE estimation_id = :id
    ]');
  COMMIT;
END;
/


-- ================================================================
-- ADJUST REVENUE SAVE  POST /oc/estimations/:id/adjust-revenue/save
-- Body: {"user":"...", "adjustedRevenue":9000000, "discountPct":5.0,
--        "applyUniformly":"Y"}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/adjust-revenue/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/adjust-revenue/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
BEGIN
  MERGE INTO oc_est_adjust_revenue dest
  USING (SELECT :id AS estimation_id FROM DUAL) src
  ON (dest.estimation_id = src.estimation_id)
  WHEN MATCHED THEN UPDATE SET
    adjusted_revenue = TO_NUMBER(JSON_VALUE(l_body,'$.adjustedRevenue')),
    discount_pct     = TO_NUMBER(JSON_VALUE(l_body,'$.discountPct')),
    apply_uniformly  = JSON_VALUE(l_body,'$.applyUniformly'),
    updated_by       = l_user,
    updated_on       = SYSTIMESTAMP
  WHEN NOT MATCHED THEN INSERT (
    estimation_id, adjusted_revenue, discount_pct, apply_uniformly, updated_by, updated_on
  ) VALUES (
    :id,
    TO_NUMBER(JSON_VALUE(l_body,'$.adjustedRevenue')),
    TO_NUMBER(JSON_VALUE(l_body,'$.discountPct')),
    JSON_VALUE(l_body,'$.applyUniformly'),
    l_user, SYSTIMESTAMP
  );
  COMMIT; HTP.P('{"status":"saved"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- CORP ROLES LOV  GET /oc/estimations/corp-roles
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => 'corp-roles');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => 'corp-roles', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT role_id, role_code, role_name, grade, status
        FROM oc_corp_role_master
       WHERE status = 'Active'
       ORDER BY role_name
    ]');
  COMMIT;
END;
/


-- ================================================================
-- CORP RATES LOV  GET /oc/estimations/corp-rates
-- Filterable by role_id and/or country_id
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => 'corp-rates');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => 'corp-rates', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT cr.rate_id, cr.role_id, rm.role_name, rm.role_code,
             cr.country_id, c.country_name,
             cr.currency_code,
             cr.cost_per_month, cr.cost_per_hr,
             cr.margin_pct,     cr.revenue_rate_per_hr,
             TO_CHAR(cr.effective_start_date,'YYYY-MM-DD') AS effective_start_date,
             TO_CHAR(cr.effective_end_date,  'YYYY-MM-DD') AS effective_end_date
        FROM oc_corp_rate_master cr
        JOIN oc_corp_role_master rm ON cr.role_id    = rm.role_id
        JOIN oc_country          c  ON cr.country_id = c.country_id
       WHERE (:role_id    IS NULL OR cr.role_id    = TO_NUMBER(:role_id))
         AND (:country_id IS NULL OR cr.country_id = TO_NUMBER(:country_id))
         AND cr.status = 'Active'
         AND (cr.effective_end_date IS NULL OR cr.effective_end_date >= TRUNC(SYSDATE))
       ORDER BY rm.role_name, c.country_name
    ]');
  COMMIT;
END;
/

-- ================================================================
-- APPROVE L1  POST /oc/estimations/:id/approve-l1
-- Moves estimation from PendingL1 → PendingL2
-- Body: {"actor":"...", "comments":"..."}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/approve-l1');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/approve-l1', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body  CLOB          := :body_text;
  l_actor VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.actor'), JSON_VALUE(l_body,'$.user'));
  l_note  VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
BEGIN
  pkg_oc_estimation.approve_estimation(:id, NVL(l_actor,'system'), 1, l_note);
  HTP.P('{"status":"PendingL2"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- APPROVE L2  POST /oc/estimations/:id/approve-l2
-- Moves estimation from PendingL2 → Approved (final Finance sign-off)
-- Body: {"actor":"...", "comments":"..."}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/approve-l2');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/approve-l2', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body  CLOB          := :body_text;
  l_actor VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.actor'), JSON_VALUE(l_body,'$.user'));
  l_note  VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
BEGIN
  pkg_oc_estimation.approve_estimation(:id, NVL(l_actor,'system'), 2, l_note);
  HTP.P('{"status":"Approved"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- COMPUTE P&L  POST /oc/estimations/:id/compute-pnl
-- Recomputes monthly P&L snapshot (alias for /save — same package call)
-- Body: {"actor":"..."} (optional)
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/compute-pnl');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/compute-pnl', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_actor VARCHAR2(100) := NVL(
    JSON_VALUE(:body_text,'$.actor'),
    JSON_VALUE(:body_text,'$.user')
  );
BEGIN
  pkg_oc_estimation.save_estimation(:id, NVL(l_actor,'system'));
  HTP.P('{"status":"computed","estimationId":' || :id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- VOL MONTHLY (ALL LINES)  GET /oc/estimations/:id/vol-monthly
-- Returns every monthly volume row for all active vol-lines of
-- the estimation, keyed by line_id + rate_card_line_id
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/vol-monthly');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/vol-monthly', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT vm.monthly_id,
             vm.line_id,
             vl.line_no,
             vl.rate_card_line_id,
             vm.period_year,
             vm.period_month,
             vm.month_index,
             vm.est_volume,
             vm.est_revenue
        FROM oc_est_vol_monthly vm
        JOIN oc_est_vol_line    vl ON vm.line_id = vl.line_id
       WHERE vl.estimation_id = :id
         AND vl.is_active = 'Y'
       ORDER BY vl.line_no, vm.period_year, vm.period_month
    ]');
  COMMIT;
END;
/


-- ==============================================================
-- GET :id/pnl-by-year
-- Returns oc_est_pnl_monthly aggregated by year_index
-- (year_index computed inline using same logic as get_year_index)
-- ==============================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/pnl-by-year');
  ORDS.define_handler(
    p_module_name    => 'oc.estimation',
    p_pattern        => ':id/pnl-by-year',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_source         => q'[
      WITH dated AS (
        SELECT p.*,
               CASE
                 WHEN e.transition_end_date IS NOT NULL
                  AND TO_DATE(p.period_year||'-'||LPAD(p.period_month,2,'0')||'-01','YYYY-MM-DD')
                      <= TRUNC(e.transition_end_date,'MM') THEN 0
                 ELSE LEAST(7, GREATEST(1, CEIL(
                   MONTHS_BETWEEN(
                     TO_DATE(p.period_year||'-'||LPAD(p.period_month,2,'0')||'-01','YYYY-MM-DD'),
                     NVL(TRUNC(e.transition_end_date,'MM'),
                         ADD_MONTHS(TRUNC(e.start_date,'MM'),-1))
                   ) / 12
                 )))
               END AS year_index
          FROM oc_est_pnl_monthly p
          JOIN oc_estimation      e ON e.estimation_id = p.estimation_id
         WHERE p.estimation_id = :id
      )
      SELECT year_index,
             COUNT(*)                      AS month_count,
             ROUND(AVG(headcount_total),4) AS head_count,
             SUM(labor_revenue)            AS labor_revenue,
             SUM(volume_revenue)           AS volume_revenue,
             SUM(gross_revenue)            AS gross_revenue,
             SUM(discount)                 AS discount,
             SUM(net_revenue)              AS net_revenue,
             SUM(resource_cost)            AS resource_cost,
             SUM(other_direct_labor)       AS other_direct_labor,
             SUM(other_direct_non_labor)   AS other_direct_non_labor,
             SUM(total_direct_cost)        AS total_direct_cost,
             SUM(direct_gm)                AS direct_gm,
             SUM(travel_cost)              AS travel_cost,
             SUM(contingency_cost)         AS contingency_cost,
             SUM(commission_cost)          AS commission_cost,
             SUM(innovation_cost)          AS innovation_cost,
             SUM(mgmt_overhead)            AS mgmt_overhead,
             SUM(gross_margin)             AS gross_margin,
             SUM(sga_cost)                 AS sga_cost,
             SUM(total_cost)               AS total_cost,
             SUM(operating_margin)         AS operating_margin,
             SUM(billed_hrs)               AS billed_hrs,
             SUM(working_hrs)              AS working_hrs
        FROM dated
       GROUP BY year_index
       ORDER BY year_index
    ]');
  COMMIT;
END;
/

-- ================================================================
-- T&M LINES  GET /oc/estimations/:id/tm-lines
-- Returns the rate card's labor lines for a Labor / T&M estimation.
-- Includes effective dates so the UI can display the rate validity
-- window alongside each role / bill rate.
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/tm-lines');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/tm-lines', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ll.line_id        AS rc_labor_line_id,
             ll.line_no,
             ll.role_catalogue_id,
             ll.role_name,
             ll.band_grade,
             ll.country,
             ll.uom,
             ll.uom_bill_rate,
             ll.bill_rate_per_hour,
             TO_CHAR(ll.effective_start_date, 'YYYY-MM-DD') AS effective_start_date,
             TO_CHAR(ll.effective_end_date,   'YYYY-MM-DD') AS effective_end_date
        FROM oc_rc_labor_line ll
        JOIN oc_estimation    est ON est.rate_card_id = ll.rate_card_id
       WHERE est.estimation_id = :id
         AND est.model         = 'Labor / T&M'
       ORDER BY ll.line_no
    ]');
  COMMIT;
END;
/


-- ================================================================
-- T&M SEED  POST /oc/estimations/:id/rls/seed-from-rc
-- Auto-populates RLS lines from the linked T&M rate card's labor
-- lines.  Each labor line becomes one RLS row; bill rate, UOM, and
-- effective dates are carried over.  Existing RLS lines keyed by the
-- same rc_labor_line_id are updated (not duplicated).
-- Body: {"user":"...", "defaultResourceCount":1,
--        "defaultBillingStatus":"Billable",
--        "defaultResourceType":"Employee", "defaultCountryId":<n>}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/rls/seed-from-rc');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rls/seed-from-rc', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body           CLOB          := :body_text;
  l_user           VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'), 'system');
  l_def_count      NUMBER        := NVL(TO_NUMBER(JSON_VALUE(l_body,'$.defaultResourceCount')), 1);
  l_def_bill_st    VARCHAR2(20)  := NVL(JSON_VALUE(l_body,'$.defaultBillingStatus'),  'Billable');
  l_def_res_type   VARCHAR2(20)  := NVL(JSON_VALUE(l_body,'$.defaultResourceType'),   'Employee');
  l_def_country_id NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.defaultCountryId'));

  l_rc_id    NUMBER;
  l_model    VARCHAR2(30);
  l_start    DATE;
  l_end      DATE;
  l_cnt      NUMBER := 0;
  l_cty_id   NUMBER;
  l_crole_id NUMBER;
  l_crate    NUMBER;
BEGIN
  SELECT rate_card_id, model, start_date, end_date
    INTO l_rc_id, l_model, l_start, l_end
    FROM oc_estimation
   WHERE estimation_id = :id;

  IF l_model != 'Labor / T&M' THEN
    :status_code := 400;
    HTP.P('{"error":"seed-from-rc is only valid for Labor / T&M estimations"}');
    RETURN;
  END IF;

  IF l_rc_id IS NULL THEN
    -- Fallback: find rate card by opportunity_name + client_id
    BEGIN
      SELECT rc.rate_card_id INTO l_rc_id
        FROM oc_rate_card rc
        JOIN oc_estimation est ON est.estimation_id = :id
       WHERE rc.client_id        = est.client_id
         AND rc.opportunity_name = est.opportunity_name
         AND rc.revenue_model    = 'Labor / T&M'
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN NULL;
    END;
  END IF;

  IF l_rc_id IS NULL THEN
    :status_code := 400;
    HTP.P('{"error":"Estimation has no linked rate card"}');
    RETURN;
  END IF;

  FOR ll IN (
    SELECT line_id AS rc_labor_line_id,
           role_catalogue_id,
           role_name, band_grade, country,
           bill_rate_per_hour,
           uom, uom_bill_rate,
           NVL(effective_start_date, l_start) AS eff_start,
           NVL(effective_end_date,   l_end)   AS eff_end
      FROM oc_rc_labor_line
     WHERE rate_card_id = l_rc_id
     ORDER BY line_no
  ) LOOP
    /* Resolve country */
    IF l_def_country_id IS NOT NULL THEN
      l_cty_id := l_def_country_id;
    ELSE
      BEGIN
        SELECT country_id INTO l_cty_id
          FROM oc_country
         WHERE UPPER(country_name) = UPPER(ll.country) AND ROWNUM = 1;
      EXCEPTION WHEN NO_DATA_FOUND THEN l_cty_id := NULL;
      END;
    END IF;

    /* Match corp role by role name; fall back to any active role */
    BEGIN
      SELECT role_id INTO l_crole_id
        FROM oc_corp_role_master
       WHERE UPPER(role_name) = UPPER(ll.role_name)
         AND status = 'Active' AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      BEGIN
        SELECT MIN(role_id) INTO l_crole_id
          FROM oc_corp_role_master WHERE status = 'Active';
      EXCEPTION WHEN NO_DATA_FOUND THEN l_crole_id := NULL;
      END;
    END;

    /* Resolve corp cost rate for this role + country */
    BEGIN
      SELECT cost_per_hr INTO l_crate
        FROM oc_corp_rate_master
       WHERE role_id    = l_crole_id
         AND country_id = l_cty_id
         AND status     = 'Active'
         AND (effective_end_date IS NULL OR effective_end_date >= TRUNC(SYSDATE))
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      l_crate := NULL;
    END;

    MERGE INTO oc_est_rls_line dest
    USING (SELECT :id AS eid, ll.rc_labor_line_id AS llid FROM DUAL) src
    ON (dest.estimation_id = src.eid AND dest.rc_labor_line_id = src.llid
        AND dest.is_active = 'Y')
    WHEN MATCHED THEN UPDATE SET
      role_id              = l_crole_id,
      role_name            = ll.role_name,
      corp_rate_per_hr     = l_crate,
      bill_rate_per_hr     = ll.bill_rate_per_hour,
      country_id           = l_cty_id,
      eff_start_date       = ll.eff_start,
      eff_end_date         = ll.eff_end,
      updated_by           = l_user,
      updated_on           = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, role_id, role_name, grade,
      client_role_id, resource_type, billing_status,
      country_id, resource_count, allocation_pct,
      billable_hrs_per_day, utilization_pct,
      bill_rate_per_hr, corp_rate_per_hr,
      eff_start_date, eff_end_date,
      rc_labor_line_id, created_by
    ) VALUES (
      :id,
      (SELECT NVL(MAX(line_no), 0) + 1 FROM oc_est_rls_line WHERE estimation_id = :id),
      l_crole_id,
      ll.role_name,
      ll.band_grade,
      ll.role_catalogue_id,
      l_def_res_type,
      l_def_bill_st,
      l_cty_id,
      l_def_count,
      100, 8, 100,
      ll.bill_rate_per_hour, l_crate,
      ll.eff_start, ll.eff_end,
      ll.rc_labor_line_id, l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;

  COMMIT;
  :status_code := 201;
  HTP.P('{"seeded":' || l_cnt || ',"estimationId":' || :id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


PROMPT >> models/estimation/09_ords.sql complete.
PROMPT >> Module: oc.estimation  Base: /oc/estimations/
PROMPT >> Lifecycle: list, :id, create, :id/update, :id/save, :id/submit
PROMPT >>            :id/approve, :id/reject, :id/cancel, :id/copy, :id/history
PROMPT >> Data:      :id/pnl, :id/pnl-by-year, :id/rls/*, :id/other-costs/*,
PROMPT >>            :id/vol-lines/*, :id/general-inputs, :id/country-cola
PROMPT >>            :id/adjust-revenue, corp-roles, corp-rates
PROMPT >> T&M:       :id/tm-lines, :id/rls/seed-from-rc

-- ============================================================
-- SOURCE: models/estimation/10_corp_master_ords.sql
-- ============================================================
--==============================================================
-- models/estimation/10_corp_master_ords.sql
-- O2C Platform — Corporate Master CRUD ORDS Module (oc.corp)
--
-- Base path: /oc/corp/
-- Endpoints:
--   GET    corp-roles            → list all (filterable by status, skill_complexity)
--   GET    corp-roles/:role_id   → single role
--   POST   corp-roles            → create role
--   PUT    corp-roles/:role_id   → update role
--   DELETE corp-roles/:role_id   → delete role (hard delete if no FK refs)
--
--   GET    corp-rates            → list all (filterable by role_id, country_id, status)
--   GET    corp-rates/:rate_id   → single rate
--   POST   corp-rates            → create rate
--   PUT    corp-rates/:rate_id   → update rate
--   DELETE corp-rates/:rate_id   → delete rate
--
-- Depends on: models/estimation/01_master_tables.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.corp'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.corp',
    p_base_path      => '/oc/corp/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Corporate Role and Rate Master CRUD.');
  COMMIT;
END;
/


-- ================================================================
-- CORP ROLES  GET /oc/corp/corp-roles
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.corp', p_pattern => 'corp-roles');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-roles', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT role_id, role_code, role_name, grade,
             skill_complexity, skills, status,
             TO_CHAR(created_on, 'YYYY-MM-DD"T"HH24:MI:SS') AS created_on
        FROM oc_corp_role_master
       WHERE (:p_status           IS NULL OR status           = :p_status)
         AND (:p_skill_complexity IS NULL OR skill_complexity = :p_skill_complexity)
       ORDER BY role_name
    ]');
  COMMIT;
END;
/

-- POST /oc/corp/corp-roles
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-roles', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  l_body    CLOB := :body_text;
  l_id      NUMBER;
BEGIN
  INSERT INTO oc_corp_role_master (
    role_code, role_name, grade, skill_complexity, skills, status, created_by
  ) VALUES (
    UPPER(TRIM(JSON_VALUE(l_body, '$.roleCode'))),
    TRIM(JSON_VALUE(l_body, '$.roleName')),
    TRIM(JSON_VALUE(l_body, '$.grade')),
    JSON_VALUE(l_body, '$.skillComplexity'),
    TRIM(JSON_VALUE(l_body, '$.skills')),
    NVL(JSON_VALUE(l_body, '$.status'), 'Active'),
    NVL(JSON_VALUE(l_body, '$.createdBy'), 'VBCS_USER')
  ) RETURNING role_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"roleId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;]');
  COMMIT;
END;
/


-- ================================================================
-- CORP ROLES  GET/PUT/DELETE /oc/corp/corp-roles/:role_id
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.corp', p_pattern => 'corp-roles/:role_id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-roles/:role_id', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_item,
    p_source => q'[
      SELECT role_id, role_code, role_name, grade,
             skill_complexity, skills, status,
             TO_CHAR(created_on, 'YYYY-MM-DD"T"HH24:MI:SS') AS created_on
        FROM oc_corp_role_master
       WHERE role_id = :role_id
    ]');
  COMMIT;
END;
/

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-roles/:role_id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  l_body            CLOB         := :body_text;
  l_role_code       VARCHAR2(20) := UPPER(TRIM(JSON_VALUE(l_body, '$.roleCode')));
  l_role_name       VARCHAR2(200):= TRIM(JSON_VALUE(l_body, '$.roleName'));
  l_grade           VARCHAR2(50) := TRIM(JSON_VALUE(l_body, '$.grade'));
  l_skill_complexity VARCHAR2(20):= JSON_VALUE(l_body, '$.skillComplexity');
  l_skills          VARCHAR2(500):= TRIM(JSON_VALUE(l_body, '$.skills'));
  l_status          VARCHAR2(20) := JSON_VALUE(l_body, '$.status');
  l_updated_by      VARCHAR2(100):= NVL(JSON_VALUE(l_body, '$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_corp_role_master
     SET role_code        = NVL(l_role_code,        role_code),
         role_name        = NVL(l_role_name,        role_name),
         grade            = NVL(l_grade,            grade),
         skill_complexity = l_skill_complexity,
         skills           = l_skills,
         status           = NVL(l_status,           status),
         updated_by       = l_updated_by,
         updated_on       = SYSTIMESTAMP
   WHERE role_id = :role_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Not found"}');
  ELSE
    COMMIT; HTP.P('{"roleId":' || :role_id || '}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;]');
  COMMIT;
END;
/

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-roles/:role_id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
DECLARE
  l_ref_count NUMBER := 0;
BEGIN
  SELECT COUNT(*) INTO l_ref_count
    FROM oc_corp_rate_master WHERE role_id = :role_id;
  IF l_ref_count > 0 THEN
    :status_code := 409;
    HTP.P('{"error":"Cannot delete: role has ' || l_ref_count || ' associated rate record(s). Remove rates first."}');
    RETURN;
  END IF;
  DELETE FROM oc_corp_role_master WHERE role_id = :role_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Not found"}');
  ELSE
    COMMIT; HTP.P('{"deleted":true}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;]');
  COMMIT;
END;
/


-- ================================================================
-- CORP RATES  GET /oc/corp/corp-rates
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.corp', p_pattern => 'corp-rates');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-rates', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT cr.rate_id,
             cr.role_id,      rm.role_code,  rm.role_name,  rm.grade,
             cr.country_id,   c.country_name,
             cr.currency_code,
             cr.cost_per_month,
             cr.cost_per_hr,
             cr.margin_pct,
             cr.revenue_rate_per_hr,
             TO_CHAR(cr.effective_start_date, 'YYYY-MM-DD') AS effective_start_date,
             TO_CHAR(cr.effective_end_date,   'YYYY-MM-DD') AS effective_end_date,
             cr.status,
             TO_CHAR(cr.created_on, 'YYYY-MM-DD"T"HH24:MI:SS') AS created_on
        FROM oc_corp_rate_master cr
        JOIN oc_corp_role_master rm ON cr.role_id    = rm.role_id
        JOIN oc_country          c  ON cr.country_id = c.country_id
       WHERE (:p_role_id    IS NULL OR cr.role_id    = TO_NUMBER(:p_role_id))
         AND (:p_country_id IS NULL OR cr.country_id = TO_NUMBER(:p_country_id))
         AND (:p_status     IS NULL OR cr.status     = :p_status)
       ORDER BY rm.role_name, c.country_name, cr.effective_start_date
    ]');
  COMMIT;
END;
/

-- POST /oc/corp/corp-rates
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-rates', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  l_body          CLOB         := :body_text;
  l_id            NUMBER;
  l_cost_month    NUMBER       := TO_NUMBER(JSON_VALUE(l_body, '$.costPerMonth'));
  l_margin_pct    NUMBER       := TO_NUMBER(JSON_VALUE(l_body, '$.marginPct'));
  l_cost_hr       NUMBER;
  l_rev_hr        NUMBER;
BEGIN
  -- Derive cost/hr = cost_per_month / 168 (21 working days × 8 hrs)
  l_cost_hr := ROUND(l_cost_month / 168, 4);
  l_rev_hr  := ROUND(l_cost_hr * (1 + NVL(l_margin_pct, 0) / 100), 4);

  INSERT INTO oc_corp_rate_master (
    role_id, country_id, currency_code,
    cost_per_month, cost_per_hr, margin_pct, revenue_rate_per_hr,
    effective_start_date, effective_end_date, status, created_by
  ) VALUES (
    TO_NUMBER(JSON_VALUE(l_body, '$.roleId')),
    TO_NUMBER(JSON_VALUE(l_body, '$.countryId')),
    UPPER(TRIM(JSON_VALUE(l_body, '$.currencyCode'))),
    l_cost_month,
    l_cost_hr,
    l_margin_pct,
    l_rev_hr,
    TO_DATE(JSON_VALUE(l_body, '$.effectiveStartDate'), 'YYYY-MM-DD'),
    CASE WHEN JSON_VALUE(l_body, '$.effectiveEndDate') IS NOT NULL
         THEN TO_DATE(JSON_VALUE(l_body, '$.effectiveEndDate'), 'YYYY-MM-DD')
         ELSE NULL END,
    NVL(JSON_VALUE(l_body, '$.status'), 'Active'),
    NVL(JSON_VALUE(l_body, '$.createdBy'), 'VBCS_USER')
  ) RETURNING rate_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"rateId":' || l_id || ',"costPerHr":' || l_cost_hr || ',"revenueRatePerHr":' || l_rev_hr || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;]');
  COMMIT;
END;
/


-- ================================================================
-- CORP RATES  GET/PUT/DELETE /oc/corp/corp-rates/:rate_id
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.corp', p_pattern => 'corp-rates/:rate_id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-rates/:rate_id', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_item,
    p_source => q'[
      SELECT cr.rate_id,
             cr.role_id,      rm.role_code,  rm.role_name,  rm.grade,
             cr.country_id,   c.country_name,
             cr.currency_code,
             cr.cost_per_month,  cr.cost_per_hr,
             cr.margin_pct,      cr.revenue_rate_per_hr,
             TO_CHAR(cr.effective_start_date, 'YYYY-MM-DD') AS effective_start_date,
             TO_CHAR(cr.effective_end_date,   'YYYY-MM-DD') AS effective_end_date,
             cr.status
        FROM oc_corp_rate_master cr
        JOIN oc_corp_role_master rm ON cr.role_id    = rm.role_id
        JOIN oc_country          c  ON cr.country_id = c.country_id
       WHERE cr.rate_id = :rate_id
    ]');
  COMMIT;
END;
/

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-rates/:rate_id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  l_body          CLOB         := :body_text;
  l_cost_month    NUMBER       := TO_NUMBER(JSON_VALUE(l_body, '$.costPerMonth'));
  l_margin_pct    NUMBER       := TO_NUMBER(JSON_VALUE(l_body, '$.marginPct'));
  l_role_id       NUMBER       := TO_NUMBER(JSON_VALUE(l_body, '$.roleId'));
  l_country_id    NUMBER       := TO_NUMBER(JSON_VALUE(l_body, '$.countryId'));
  l_currency_code VARCHAR2(10) := UPPER(TRIM(JSON_VALUE(l_body, '$.currencyCode')));
  l_status        VARCHAR2(20) := JSON_VALUE(l_body, '$.status');
  l_updated_by    VARCHAR2(100):= NVL(JSON_VALUE(l_body, '$.updatedBy'), 'VBCS_USER');
  l_cost_hr       NUMBER;
  l_rev_hr        NUMBER;
BEGIN
  IF l_cost_month IS NOT NULL THEN
    l_cost_hr := ROUND(l_cost_month / 168, 4);
  END IF;
  IF l_cost_hr IS NOT NULL AND l_margin_pct IS NOT NULL THEN
    l_rev_hr := ROUND(l_cost_hr * (1 + l_margin_pct / 100), 4);
  END IF;

  UPDATE oc_corp_rate_master
     SET role_id              = NVL(l_role_id,        role_id),
         country_id           = NVL(l_country_id,     country_id),
         currency_code        = NVL(l_currency_code,  currency_code),
         cost_per_month       = NVL(l_cost_month,     cost_per_month),
         cost_per_hr          = NVL(l_cost_hr,        cost_per_hr),
         margin_pct           = NVL(l_margin_pct,     margin_pct),
         revenue_rate_per_hr  = NVL(l_rev_hr,         revenue_rate_per_hr),
         effective_start_date = NVL(
           TO_DATE(JSON_VALUE(l_body, '$.effectiveStartDate'), 'YYYY-MM-DD'),
           effective_start_date),
         effective_end_date   = CASE
           WHEN JSON_VALUE(l_body, '$.effectiveEndDate') IS NOT NULL
           THEN TO_DATE(JSON_VALUE(l_body, '$.effectiveEndDate'), 'YYYY-MM-DD')
           ELSE effective_end_date END,
         status               = NVL(l_status,         status),
         updated_by           = l_updated_by,
         updated_on           = SYSTIMESTAMP
   WHERE rate_id = :rate_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Not found"}');
  ELSE
    COMMIT; HTP.P('{"rateId":' || :rate_id || '}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;]');
  COMMIT;
END;
/

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-rates/:rate_id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
DECLARE
  l_ref_count NUMBER := 0;
BEGIN
  SELECT COUNT(*) INTO l_ref_count
    FROM oc_est_rls_line
   WHERE corp_rate_per_hr IS NOT NULL
     AND role_id IN (
       SELECT role_id FROM oc_corp_rate_master WHERE rate_id = :rate_id
     )
     AND is_active = 'Y'
     AND ROWNUM = 1;
  DELETE FROM oc_corp_rate_master WHERE rate_id = :rate_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Not found"}');
  ELSE
    COMMIT; HTP.P('{"deleted":true}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;]');
  COMMIT;
END;
/

PROMPT >> models/estimation/10_corp_master_ords.sql complete.
PROMPT >> Module: oc.corp  Base: /oc/corp/
PROMPT >> Endpoints: corp-roles (GET/POST), corp-roles/:id (GET/PUT/DELETE)
PROMPT >>            corp-rates (GET/POST), corp-rates/:id (GET/PUT/DELETE)

-- ============================================================
-- SOURCE: core/patch_customer_effective_end_date.sql  [ORDS handler statements only (POST + PUT customers); ALTER TABLE excluded]
-- ============================================================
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

-- ============================================================
-- SOURCE: core/patch_uom_billable_per_rc.sql  [ORDS handler statements only (GET + POST billable-hours); CREATE TABLE/index excluded]
-- ============================================================
PROMPT ============================================================
PROMPT [2/3] Patch GET /oc/ratecards/:id/billable-hours
PROMPT ============================================================

-- ORDS.DEFINE_HANDLER replaces an existing handler in place (no delete needed)
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard',
    p_pattern     => ':id/billable-hours',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT country, billable_hours
        FROM oc_rc_uom_billable
       WHERE rate_card_id = :id
       ORDER BY country
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Patched GET :id/billable-hours.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Error patching GET handler: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT [3/3] Patch POST /oc/ratecards/:id/billable-hours
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => ':id/billable-hours',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body VARCHAR2(32767) := :body_text;
  l_user VARCHAR2(100)  := NVL(JSON_VALUE(l_body, '$.createdBy'), 'VBCS_USER');
BEGIN
  DELETE FROM oc_rc_uom_billable WHERE rate_card_id = :id;

  INSERT INTO oc_rc_uom_billable (rate_card_id, country, billable_hours, created_by)
  SELECT :id, j.country, j.billable_hours, l_user
    FROM JSON_TABLE(l_body, '$.entries[*]' COLUMNS (
      country        VARCHAR2(50) PATH '$.country',
      billable_hours NUMBER       PATH '$.billableHours'
    )) j
   WHERE j.country IS NOT NULL AND j.billable_hours > 0;

  COMMIT;
  HTP.P('{"status":"ok"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Patched POST :id/billable-hours.');
END;
/

-- ============================================================
-- SOURCE: migrations/05_opportunity_master.sql  [ORDS statements only (sections 4/6,5/6,6/6); CREATE TABLE/index/constraint excluded]
-- ============================================================
-- ============================================================
-- [4/6] ORDS — ensure oc.masters module exists
-- ============================================================
PROMPT
PROMPT [4/6] ORDS — oc.masters module
PROMPT

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.masters',
    p_base_path      => '/oc/masters/',
    p_items_per_page => 25,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC master data CRUD module'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('oc.masters module defined/updated.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('oc.masters module error: ' || SQLERRM);
END;
/

-- ============================================================
-- [5/6] ORDS — opportunity handlers (list, create, update, delete)
-- ============================================================
PROMPT
PROMPT [5/6] ORDS — opportunity handlers
PROMPT

-- LIST (GET with client_name join)
BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name    => 'oc.masters',
    p_pattern        => 'opportunities'
  );
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'opportunities',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_source         => q'[
      SELECT
        o.opportunity_id,
        o.opportunity_name,
        o.client_id,
        c.customer_name  AS client_name,
        o.status,
        o.created_by,
        o.created_on,
        o.updated_by,
        o.updated_on
      FROM oc_opportunities_master o
      JOIN oc_customer c ON c.customer_id = o.client_id
      ORDER BY o.opportunity_name
    ]',
    p_comments       => 'List all opportunities with client name'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET opportunities handler defined.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('GET opportunities handler error: ' || SQLERRM);
END;
/

-- CREATE (POST)
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'opportunities',
    p_method         => 'POST',
    p_source_type    => ORDS.source_type_plsql,
    p_source         => q'[
      DECLARE
        v_id   NUMBER;
        v_name VARCHAR2(200) := :opportunityName;
        v_cid  NUMBER        := :clientId;
        v_st   VARCHAR2(20)  := NVL(:status, 'Open');
        v_by   VARCHAR2(100) := NVL(:createdBy, 'SYSTEM');
      BEGIN
        IF v_name IS NULL THEN
          :status_code := 400;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error','opportunityName is required');
          APEX_JSON.CLOSE_OBJECT;
          RETURN;
        END IF;
        IF v_cid IS NULL THEN
          :status_code := 400;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error','clientId is required');
          APEX_JSON.CLOSE_OBJECT;
          RETURN;
        END IF;
        INSERT INTO oc_opportunities_master
          (opportunity_name, client_id, status, created_by, created_on)
        VALUES
          (v_name, v_cid, v_st, v_by, SYSTIMESTAMP)
        RETURNING opportunity_id INTO v_id;
        COMMIT;
        :status_code := 201;
        APEX_JSON.OPEN_OBJECT;
        APEX_JSON.WRITE('opportunityId', v_id);
        APEX_JSON.CLOSE_OBJECT;
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK;
          :status_code := 400;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error','Opportunity name already exists');
          APEX_JSON.CLOSE_OBJECT;
        WHEN OTHERS THEN
          ROLLBACK;
          :status_code := 500;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error', SQLERRM);
          APEX_JSON.CLOSE_OBJECT;
      END;
    ]',
    p_comments => 'Create an opportunity'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST opportunities handler defined.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('POST opportunities handler error: ' || SQLERRM);
END;
/

-- UPDATE (PUT /:opportunity_id)
BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.masters',
    p_pattern     => 'opportunities/:opportunity_id'
  );
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'opportunities/:opportunity_id',
    p_method         => 'PUT',
    p_source_type    => ORDS.source_type_plsql,
    p_source         => q'[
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
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error','Opportunity not found');
          APEX_JSON.CLOSE_OBJECT;
          RETURN;
        END IF;
        COMMIT;
        :status_code := 200;
        APEX_JSON.OPEN_OBJECT;
        APEX_JSON.WRITE('opportunityId', v_id);
        APEX_JSON.CLOSE_OBJECT;
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK;
          :status_code := 400;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error','Opportunity name already exists');
          APEX_JSON.CLOSE_OBJECT;
        WHEN OTHERS THEN
          ROLLBACK;
          :status_code := 500;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error', SQLERRM);
          APEX_JSON.CLOSE_OBJECT;
      END;
    ]',
    p_comments => 'Update an opportunity'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('PUT opportunities/:id handler defined.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('PUT opportunities/:id handler error: ' || SQLERRM);
END;
/

-- DELETE
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'opportunities/:opportunity_id',
    p_method         => 'DELETE',
    p_source_type    => ORDS.source_type_plsql,
    p_source         => q'[
      DECLARE
        v_id   NUMBER := :opportunity_id;
        v_rows NUMBER;
      BEGIN
        DELETE FROM oc_opportunities_master WHERE opportunity_id = v_id;
        v_rows := SQL%ROWCOUNT;
        IF v_rows = 0 THEN
          ROLLBACK;
          :status_code := 404;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error','Opportunity not found');
          APEX_JSON.CLOSE_OBJECT;
          RETURN;
        END IF;
        COMMIT;
        :status_code := 200;
        APEX_JSON.OPEN_OBJECT;
        APEX_JSON.WRITE('opportunityId', v_id);
        APEX_JSON.CLOSE_OBJECT;
      EXCEPTION
        WHEN OTHERS THEN
          ROLLBACK;
          :status_code := 409;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error', 'Cannot delete: opportunity is referenced by rate cards or estimations');
          APEX_JSON.CLOSE_OBJECT;
      END;
    ]',
    p_comments => 'Delete an opportunity'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('DELETE opportunities/:id handler defined.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('DELETE opportunities/:id handler error: ' || SQLERRM);
END;
/

-- ============================================================
-- [6/6] ORDS — LOV endpoint: opportunities with client_name
-- ============================================================
PROMPT
PROMPT [6/6] ORDS — oc.lov opportunities LOV
PROMPT

-- NOTE: Do NOT call ORDS.DEFINE_MODULE here — oc.lov already exists and
--       DEFINE_MODULE would wipe all existing templates/handlers.
--       Just add the new template and handler directly.
BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.lov',
    p_pattern     => 'opportunities'
  );
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.lov',
    p_pattern        => 'opportunities',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_source         => q'[
      SELECT
        o.opportunity_id,
        o.opportunity_name,
        o.client_id,
        c.customer_name  AS client_name,
        o.status
      FROM oc_opportunities_master o
      JOIN oc_customer c ON c.customer_id = o.client_id
      WHERE o.status NOT IN ('Cancelled', 'Lost')
      ORDER BY o.opportunity_name
    ]',
    p_comments => 'LOV: opportunities with client name for dropdowns'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET oc.lov/opportunities handler defined.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('LOV opportunities handler error: ' || SQLERRM);
END;
/

PROMPT
PROMPT ============================================================
PROMPT Migration 05_opportunity_master complete.
PROMPT ============================================================

-- ============================================================
-- SOURCE: migrations/05b_remediate_lov_module.sql
-- ============================================================
--==============================================================
-- scripts/migrations/05b_remediate_lov_module.sql
-- REMEDIATION: Restore oc.lov ORDS module after 05_opportunity_master.sql
--              inadvertently wiped it with ORDS.DEFINE_MODULE.
--
-- Run this in SQL Developer as the ORDS-enabled schema (O2C_UAT).
--
-- What this does:
--   1. Drops and re-creates the oc.lov module cleanly
--   2. Restores all 10 original handlers
--   3. Adds the new opportunities handler (from 05_opportunity_master.sql)
--
-- Safe to run multiple times — DROP_MODULE handles missing module gracefully.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT STEP 1: Drop and re-create oc.lov module
PROMPT ============================================================

BEGIN
  ORDS.DELETE_MODULE(p_module_name => 'oc.lov');
  DBMS_OUTPUT.PUT_LINE('Dropped existing oc.lov module.');
  COMMIT;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('No existing module to drop (OK).');
END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.lov',
    p_base_path      => '/oc/lov/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC lookup/LOV endpoints — active rows only.');
  DBMS_OUTPUT.PUT_LINE('Module oc.lov created.');
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT STEP 2: Restore original handlers
PROMPT ============================================================

PROMPT -- active-customer-groups
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-customer-groups');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-customer-groups',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT group_id, group_name
        FROM oc_customer_group
       WHERE status = 'Active'
       ORDER BY UPPER(group_name)
    ]');
  DBMS_OUTPUT.PUT_LINE('GET active-customer-groups restored.');
  COMMIT;
END;
/

PROMPT -- active-customers
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-customers');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-customers',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT c.customer_id, c.customer_name, c.customer_code,
             c.group_id, g.group_name
        FROM oc_customer c
        JOIN oc_customer_group g ON g.group_id = c.group_id
       WHERE c.status = 'Active'
         AND (:group_id IS NULL OR c.group_id = :group_id)
       ORDER BY UPPER(c.customer_name)
    ]');
  DBMS_OUTPUT.PUT_LINE('GET active-customers restored.');
  COMMIT;
END;
/

PROMPT -- active-countries
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-countries');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-countries',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT country_id, continent, country_name, country_code
        FROM oc_country
       WHERE status = 'Active'
       ORDER BY continent, UPPER(country_name)
    ]');
  DBMS_OUTPUT.PUT_LINE('GET active-countries restored.');
  COMMIT;
END;
/

PROMPT -- active-currencies
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-currencies');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-currencies',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT cu.currency_id, cu.currency_code,
             ct.country_name, ct.country_code
        FROM oc_currency cu
        JOIN oc_country  ct ON ct.country_id = cu.country_id
       WHERE cu.status = 'Active'
         AND (:country_id IS NULL OR cu.country_id = :country_id)
       ORDER BY cu.currency_code
    ]');
  DBMS_OUTPUT.PUT_LINE('GET active-currencies restored.');
  COMMIT;
END;
/

PROMPT -- active-items
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-items');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-items',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT item_id, item_name, description
        FROM oc_catalogue_item
       WHERE status = 'Active'
       ORDER BY UPPER(item_name)
    ]');
  DBMS_OUTPUT.PUT_LINE('GET active-items restored.');
  COMMIT;
END;
/

PROMPT -- active-units
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-units');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-units',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT unit_id, unit_name, description
        FROM oc_catalogue_unit
       WHERE status = 'Active'
       ORDER BY UPPER(unit_name)
    ]');
  DBMS_OUTPUT.PUT_LINE('GET active-units restored.');
  COMMIT;
END;
/

PROMPT -- items-with-lock
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'items-with-lock');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'items-with-lock',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT item_id, item_name, description, status, is_locked
        FROM v_oc_catalogue_item_lock
       ORDER BY UPPER(item_name)
    ]');
  DBMS_OUTPUT.PUT_LINE('GET items-with-lock restored.');
  COMMIT;
END;
/

PROMPT -- units-with-lock
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'units-with-lock');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'units-with-lock',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT unit_id, unit_name, description, status, is_locked
        FROM v_oc_catalogue_unit_lock
       ORDER BY UPPER(unit_name)
    ]');
  DBMS_OUTPUT.PUT_LINE('GET units-with-lock restored.');
  COMMIT;
END;
/

PROMPT -- conversion-factors
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'conversion-factors');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'conversion-factors',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT conversion_id, currency_from, currency_to,
             effective_start_date, multiplier_rate, divisor, status
        FROM oc_conversion_factor
       WHERE (:currency_from IS NULL OR currency_from = :currency_from)
         AND (:currency_to   IS NULL OR currency_to   = :currency_to)
       ORDER BY effective_start_date DESC
    ]');
  DBMS_OUTPUT.PUT_LINE('GET conversion-factors restored.');
  COMMIT;
END;
/

PROMPT -- projects-with-approved-ratecard
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'projects-with-approved-ratecard');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'projects-with-approved-ratecard',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT project_id, project_number, project_name,
             customer_id, customer_name,
             approved_rate_card_id, approved_rate_card_number,
             currency_code
        FROM v_oc_project_with_rc
       WHERE (:customer_id IS NULL OR customer_id = :customer_id)
       ORDER BY project_number
    ]');
  DBMS_OUTPUT.PUT_LINE('GET projects-with-approved-ratecard restored.');
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT STEP 3: Add new opportunities handler
PROMPT ============================================================

PROMPT -- opportunities
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'opportunities');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'opportunities',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT opportunity_id,
             opportunity_name,
             client_id,
             client_name,
             status
        FROM oc_opportunities_master
       WHERE status NOT IN ('Cancelled', 'Lost')
       ORDER BY UPPER(opportunity_name)
    ]');
  DBMS_OUTPUT.PUT_LINE('GET opportunities added.');
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT STEP 4: Verify — list all oc.lov templates
PROMPT ============================================================

SELECT m.name AS module_name, t.uri_template
  FROM user_ords_templates t
  JOIN user_ords_modules   m ON m.id = t.module_id
 WHERE m.name = 'oc.lov'
 ORDER BY t.uri_template;

PROMPT ============================================================
PROMPT DONE. Expect 11 rows above (10 original + opportunities).
PROMPT ============================================================

-- ============================================================
-- SOURCE: migrations/08_fix_opportunity_handlers_final.sql
-- ============================================================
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

-- ============================================================
-- SOURCE: migrations/09_fix_lov_opportunities_handler.sql
-- ============================================================
--==============================================================
-- migrations/09_fix_lov_opportunities_handler.sql
-- O2C Platform — Fix oc.lov / opportunities GET handler
--
-- 05b_remediate_lov_module.sql selected client_name directly
-- from oc_opportunities_master, which has no such column.
-- ORDS compiles the collection_feed SELECT into a PL/SQL block;
-- the ORA-00904 (invalid identifier) is wrapped as 403 Forbidden.
--
-- Fix: JOIN oc_customer to retrieve customer_name AS client_name.
--
-- Idempotent.  Run as the ORDS-enabled schema in SQL Developer.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Fix GET oc.lov / opportunities  (add JOIN oc_customer)
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov',
    p_pattern     => 'opportunities',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source      => q'[
      SELECT o.opportunity_id,
             o.opportunity_name,
             o.client_id,
             c.customer_name AS client_name,
             o.status
        FROM oc_opportunities_master o
        JOIN oc_customer c ON c.customer_id = o.client_id
       WHERE o.status NOT IN ('Cancelled', 'Lost')
       ORDER BY UPPER(o.opportunity_name)
    ]'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET oc.lov/opportunities fixed (client_name JOIN added).');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Fix error: ' || SQLERRM);
END;
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 09 complete.
PROMPT  GET /oc/lov/opportunities now JOINs oc_customer for client_name
PROMPT ============================================================

-- ============================================================
-- SOURCE: migrations/10_fix_rls_upsert_char_type.sql
-- ============================================================
--==============================================================
-- migrations/10_fix_rls_upsert_char_type.sql
-- O2C Platform — Fix two ORDS handlers in oc.estimation
--
-- Fix 1 (upsert): Oracle JSON_TABLE does not support CHAR type.
--   CHAR(1) → VARCHAR2(1) for client_interview.
--   Also adds rc_labor_line_id column (added post-initial build).
--
-- Fix 2 (seed-from-rc): Populate corp_rate_per_hr by matching
--   corp role name + country from oc_corp_rate_master.
--   Also sets role_id via name-match instead of placeholder.
--
-- Idempotent.  Run as the ORDS-enabled schema in SQL Developer.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Fix 1: POST oc.estimation / :id/rls/upsert
PROMPT         CHAR(1) -> VARCHAR2(1) + add rc_labor_line_id
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rls/upsert',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body    CLOB          := :body_text;
  l_user    VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_next_no NUMBER;
  l_cnt     NUMBER        := 0;
BEGIN
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_id                NUMBER        PATH '$.lineId',
        line_no                NUMBER        PATH '$.lineNo',
        role_id                NUMBER        PATH '$.roleId',
        role_name              VARCHAR2(200) PATH '$.roleName',
        grade                  VARCHAR2(50)  PATH '$.grade',
        description            VARCHAR2(500) PATH '$.description',
        client_role_id         NUMBER        PATH '$.clientRoleId',
        resource_type          VARCHAR2(20)  PATH '$.resourceType',
        client_interview       VARCHAR2(1)   PATH '$.clientInterview',
        billing_status         VARCHAR2(20)  PATH '$.billingStatus',
        country_id             NUMBER        PATH '$.countryId',
        city                   VARCHAR2(100) PATH '$.city',
        resource_count         NUMBER        PATH '$.resourceCount',
        allocation_pct         NUMBER        PATH '$.allocationPct',
        billable_hrs_per_day   NUMBER        PATH '$.billableHrsPerDay',
        utilization_pct        NUMBER        PATH '$.utilizationPct',
        bill_rate_per_hr       NUMBER        PATH '$.billRatePerHr',
        corp_rate_per_hr       NUMBER        PATH '$.corpRatePerHr',
        cost_rate_per_hr       NUMBER        PATH '$.costRatePerHr',
        contractor_cost_per_hr NUMBER        PATH '$.contractorCostPerHr',
        eff_start_date         VARCHAR2(10)  PATH '$.effStartDate',
        transition_end_date    VARCHAR2(10)  PATH '$.transitionEndDate',
        eff_end_date           VARCHAR2(10)  PATH '$.effEndDate',
        rc_labor_line_id       NUMBER        PATH '$.rcLaborLineId'
      )) jt
  ) LOOP
    /* Resolve line_no: prefer line_id lookup (PK) over client-sent line_no */
    IF rec.line_id IS NOT NULL THEN
      BEGIN
        SELECT line_no INTO l_next_no
          FROM oc_est_rls_line
         WHERE line_id = rec.line_id AND estimation_id = :id;
      EXCEPTION WHEN NO_DATA_FOUND THEN l_next_no := NULL;
      END;
    END IF;
    IF l_next_no IS NULL THEN
      IF rec.line_no IS NULL THEN
        SELECT NVL(MAX(line_no), 0) + 1 INTO l_next_no
          FROM oc_est_rls_line WHERE estimation_id = :id;
      ELSE
        l_next_no := rec.line_no;
      END IF;
    END IF;

    MERGE INTO oc_est_rls_line dest
    USING (SELECT :id AS estimation_id, l_next_no AS line_no FROM DUAL) src
    ON (dest.estimation_id = src.estimation_id AND dest.line_no = src.line_no)
    WHEN MATCHED THEN UPDATE SET
      role_id                = NVL(rec.role_id,                dest.role_id),
      role_name              = NVL(rec.role_name,              dest.role_name),
      grade                  = NVL(rec.grade,                  dest.grade),
      description            = rec.description,
      client_role_id         = rec.client_role_id,
      resource_type          = NVL(rec.resource_type,          dest.resource_type),
      client_interview       = NVL(rec.client_interview,       dest.client_interview),
      billing_status         = NVL(rec.billing_status,         dest.billing_status),
      country_id             = NVL(rec.country_id,             dest.country_id),
      city                   = rec.city,
      resource_count         = NVL(rec.resource_count,         dest.resource_count),
      allocation_pct         = NVL(rec.allocation_pct,         dest.allocation_pct),
      billable_hrs_per_day   = NVL(rec.billable_hrs_per_day,   dest.billable_hrs_per_day),
      utilization_pct        = NVL(rec.utilization_pct,        dest.utilization_pct),
      bill_rate_per_hr       = NVL(rec.bill_rate_per_hr,       dest.bill_rate_per_hr),
      corp_rate_per_hr       = NVL(rec.corp_rate_per_hr,       dest.corp_rate_per_hr),
      cost_rate_per_hr       = NVL(rec.cost_rate_per_hr,       dest.cost_rate_per_hr),
      contractor_cost_per_hr = NVL(rec.contractor_cost_per_hr, dest.contractor_cost_per_hr),
      eff_start_date         = NVL(TO_DATE(rec.eff_start_date,'YYYY-MM-DD'),    dest.eff_start_date),
      transition_end_date    = TO_DATE(rec.transition_end_date,'YYYY-MM-DD'),
      eff_end_date           = TO_DATE(rec.eff_end_date,'YYYY-MM-DD'),
      rc_labor_line_id       = NVL(rec.rc_labor_line_id, dest.rc_labor_line_id),
      is_active  = 'Y',
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, role_id, role_name, grade, description,
      client_role_id, resource_type, client_interview, billing_status,
      country_id, city,
      resource_count, allocation_pct, billable_hrs_per_day, utilization_pct,
      bill_rate_per_hr, corp_rate_per_hr, cost_rate_per_hr, contractor_cost_per_hr,
      eff_start_date, transition_end_date, eff_end_date,
      rc_labor_line_id, created_by
    ) VALUES (
      :id, l_next_no, rec.role_id,
      NVL(rec.role_name, (SELECT role_name FROM oc_corp_role_master WHERE role_id = rec.role_id)),
      NVL(rec.grade,     (SELECT grade     FROM oc_corp_role_master WHERE role_id = rec.role_id)),
      rec.description, rec.client_role_id,
      rec.resource_type, NVL(rec.client_interview,'N'), rec.billing_status,
      rec.country_id, rec.city,
      NVL(rec.resource_count,1), NVL(rec.allocation_pct,100),
      NVL(rec.billable_hrs_per_day,8), NVL(rec.utilization_pct,100),
      rec.bill_rate_per_hr, rec.corp_rate_per_hr, rec.cost_rate_per_hr, rec.contractor_cost_per_hr,
      TO_DATE(rec.eff_start_date,'YYYY-MM-DD'),
      TO_DATE(rec.transition_end_date,'YYYY-MM-DD'),
      TO_DATE(rec.eff_end_date,'YYYY-MM-DD'),
      rec.rc_labor_line_id, l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT;
  :status_code := 201;
  HTP.P('{"upserted":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Fix 1 applied: upsert handler — VARCHAR2(1) + rc_labor_line_id.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Fix 1 error: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT Fix 2: POST oc.estimation / :id/rls/seed-from-rc
PROMPT         Populate corp_rate_per_hr via role-name match
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rls/seed-from-rc',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body           CLOB          := :body_text;
  l_user           VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'), 'system');
  l_def_count      NUMBER        := NVL(TO_NUMBER(JSON_VALUE(l_body,'$.defaultResourceCount')), 1);
  l_def_bill_st    VARCHAR2(20)  := NVL(JSON_VALUE(l_body,'$.defaultBillingStatus'),  'Billable');
  l_def_res_type   VARCHAR2(20)  := NVL(JSON_VALUE(l_body,'$.defaultResourceType'),   'Employee');
  l_def_country_id NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.defaultCountryId'));

  l_rc_id    NUMBER;
  l_model    VARCHAR2(30);
  l_start    DATE;
  l_end      DATE;
  l_cnt      NUMBER := 0;
  l_cty_id   NUMBER;
  l_crole_id NUMBER;
  l_crate    NUMBER;
BEGIN
  SELECT rate_card_id, model, start_date, end_date
    INTO l_rc_id, l_model, l_start, l_end
    FROM oc_estimation
   WHERE estimation_id = :id;

  IF l_model != 'Labor / T&M' THEN
    :status_code := 400;
    HTP.P('{"error":"seed-from-rc is only valid for Labor / T&M estimations"}');
    RETURN;
  END IF;

  IF l_rc_id IS NULL THEN
    BEGIN
      SELECT rc.rate_card_id INTO l_rc_id
        FROM oc_rate_card rc
        JOIN oc_estimation est ON est.estimation_id = :id
       WHERE rc.client_id        = est.client_id
         AND rc.opportunity_name = est.opportunity_name
         AND rc.revenue_model    = 'Labor / T&M'
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN NULL;
    END;
  END IF;

  IF l_rc_id IS NULL THEN
    :status_code := 400;
    HTP.P('{"error":"Estimation has no linked rate card"}');
    RETURN;
  END IF;

  FOR ll IN (
    SELECT line_id AS rc_labor_line_id,
           role_catalogue_id,
           role_name, band_grade, country,
           bill_rate_per_hour,
           uom, uom_bill_rate,
           NVL(effective_start_date, l_start) AS eff_start,
           NVL(effective_end_date,   l_end)   AS eff_end
      FROM oc_rc_labor_line
     WHERE rate_card_id = l_rc_id
     ORDER BY line_no
  ) LOOP
    /* Resolve country */
    IF l_def_country_id IS NOT NULL THEN
      l_cty_id := l_def_country_id;
    ELSE
      BEGIN
        SELECT country_id INTO l_cty_id
          FROM oc_country
         WHERE UPPER(country_name) = UPPER(ll.country) AND ROWNUM = 1;
      EXCEPTION WHEN NO_DATA_FOUND THEN l_cty_id := NULL;
      END;
    END IF;

    /* Match corp role by name; fall back to any active role */
    BEGIN
      SELECT role_id INTO l_crole_id
        FROM oc_corp_role_master
       WHERE UPPER(role_name) = UPPER(ll.role_name)
         AND status = 'Active' AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      BEGIN
        SELECT MIN(role_id) INTO l_crole_id
          FROM oc_corp_role_master WHERE status = 'Active';
      EXCEPTION WHEN NO_DATA_FOUND THEN l_crole_id := NULL;
      END;
    END;

    /* Corp cost rate for this role + country */
    BEGIN
      SELECT cost_per_hr INTO l_crate
        FROM oc_corp_rate_master
       WHERE role_id    = l_crole_id
         AND country_id = l_cty_id
         AND status     = 'Active'
         AND (effective_end_date IS NULL OR effective_end_date >= TRUNC(SYSDATE))
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      l_crate := NULL;
    END;

    MERGE INTO oc_est_rls_line dest
    USING (SELECT :id AS eid, ll.rc_labor_line_id AS llid FROM DUAL) src
    ON (dest.estimation_id = src.eid AND dest.rc_labor_line_id = src.llid
        AND dest.is_active = 'Y')
    WHEN MATCHED THEN UPDATE SET
      role_id              = l_crole_id,
      role_name            = ll.role_name,
      corp_rate_per_hr     = l_crate,
      bill_rate_per_hr     = ll.bill_rate_per_hour,
      country_id           = l_cty_id,
      eff_start_date       = ll.eff_start,
      eff_end_date         = ll.eff_end,
      updated_by           = l_user,
      updated_on           = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, role_id, role_name, grade,
      client_role_id, resource_type, billing_status,
      country_id, resource_count, allocation_pct,
      billable_hrs_per_day, utilization_pct,
      bill_rate_per_hr, corp_rate_per_hr,
      eff_start_date, eff_end_date,
      rc_labor_line_id, created_by
    ) VALUES (
      :id,
      (SELECT NVL(MAX(line_no), 0) + 1 FROM oc_est_rls_line WHERE estimation_id = :id),
      l_crole_id,
      ll.role_name,
      ll.band_grade,
      ll.role_catalogue_id,
      l_def_res_type,
      l_def_bill_st,
      l_cty_id,
      l_def_count,
      100, 8, 100,
      ll.bill_rate_per_hour, l_crate,
      ll.eff_start, ll.eff_end,
      ll.rc_labor_line_id, l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;

  COMMIT;
  :status_code := 201;
  HTP.P('{"seeded":' || l_cnt || ',"estimationId":' || :id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Fix 2 applied: seed-from-rc — corp_rate_per_hr + role_id by name match.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Fix 2 error: ' || SQLERRM);
END;
/


PROMPT
PROMPT ============================================================
PROMPT  Migration 10 complete.
PROMPT  Fix 1: :id/rls/upsert      — VARCHAR2(1), rc_labor_line_id
PROMPT  Fix 2: :id/rls/seed-from-rc — corp_rate_per_hr + role_id
PROMPT ============================================================

-- ============================================================
-- SOURCE: migrations/11_ocr_ords_v2.sql  [ORDS statements only (sections 2/5-5/5); ALTER TABLE excluded]
-- ============================================================

PROMPT ============================================================
PROMPT [2/5] GET :id/other-costs
PROMPT        Returns ocr_id, category, cost_type, vendor_name,
PROMPT        description, total_amount, monthly_amounts (JSON obj)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/other-costs',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
DECLARE
  l_out  CLOB        := '[';
  l_sep  VARCHAR2(1) := '';
  l_ma   VARCHAR2(4000);
  l_msep VARCHAR2(1);
  l_tot  NUMBER;
BEGIN
  FOR h IN (
    SELECT o.cost_id,
           o.category,
           NVL(o.cost_type, ct.type_name) AS cost_type,
           NVL(o.vendor_name,  '') AS vendor_name,
           NVL(o.description,  '') AS description
      FROM oc_est_other_cost o
      LEFT JOIN oc_est_cost_type ct ON o.cost_type_id = ct.cost_type_id
     WHERE o.estimation_id = :id AND o.is_active = 'Y'
     ORDER BY o.line_no
  ) LOOP
    l_ma   := '{';
    l_msep := '';
    SELECT NVL(SUM(amount), 0) INTO l_tot
      FROM oc_est_other_cost_monthly WHERE cost_id = h.cost_id;
    FOR m IN (
      SELECT period_year, period_month, amount
        FROM oc_est_other_cost_monthly
       WHERE cost_id = h.cost_id
       ORDER BY period_year, period_month
    ) LOOP
      l_ma := l_ma || l_msep || '"' ||
        CASE m.period_month
          WHEN 1  THEN 'JAN' WHEN 2  THEN 'FEB' WHEN 3  THEN 'MAR'
          WHEN 4  THEN 'APR' WHEN 5  THEN 'MAY' WHEN 6  THEN 'JUN'
          WHEN 7  THEN 'JUL' WHEN 8  THEN 'AUG' WHEN 9  THEN 'SEP'
          WHEN 10 THEN 'OCT' WHEN 11 THEN 'NOV' ELSE            'DEC'
        END || ' ' || SUBSTR(TO_CHAR(m.period_year), 3) ||
        '":' || TO_CHAR(m.amount);
      l_msep := ',';
    END LOOP;
    l_ma  := l_ma || '}';
    l_out := l_out || l_sep ||
      '{"ocr_id":'       || h.cost_id ||
      ',"category":"'    || REPLACE(h.category,    '"', '\"') || '"' ||
      ',"cost_type":"'   || REPLACE(h.cost_type,   '"', '\"') || '"' ||
      ',"vendor_name":"' || REPLACE(h.vendor_name, '"', '\"') || '"' ||
      ',"description":"' || REPLACE(h.description, '"', '\"') || '"' ||
      ',"total_amount":' || TO_CHAR(l_tot) ||
      ',"monthly_amounts":' || l_ma || '}';
    l_sep := ',';
  END LOOP;
  l_out := l_out || ']';
  :status_code := 200;
  HTP.P('{"items":' || l_out || '}');
EXCEPTION WHEN OTHERS THEN
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET :id/other-costs redefined.');
END;
/


PROMPT ============================================================
PROMPT [3/5] POST :id/other-costs/upsert
PROMPT        Body: { ocrId, category, costType, vendorName,
PROMPT               description, months:[{label,amount}], user }
PROMPT        ocrId null → INSERT; ocrId set → UPDATE
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/other-costs/upsert',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body  CLOB          := :body_text;
  l_user  VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_ocrid NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.ocrId'));
  l_cat   VARCHAR2(50)  := JSON_VALUE(l_body,'$.category');
  l_type  VARCHAR2(100) := JSON_VALUE(l_body,'$.costType');
  l_vndr  VARCHAR2(200) := JSON_VALUE(l_body,'$.vendorName');
  l_desc  VARCHAR2(500) := JSON_VALUE(l_body,'$.description');
  l_cid   NUMBER;
  l_next  NUMBER;
  l_tot   NUMBER := 0;
BEGIN
  IF l_ocrid IS NULL THEN
    SELECT NVL(MAX(line_no), 0) + 1 INTO l_next
      FROM oc_est_other_cost WHERE estimation_id = :id;
    INSERT INTO oc_est_other_cost (
      estimation_id, line_no, category, cost_type,
      vendor_name, description, is_active, created_by
    ) VALUES (
      :id, l_next, l_cat, l_type, l_vndr, l_desc, 'Y', l_user
    ) RETURNING cost_id INTO l_cid;
  ELSE
    UPDATE oc_est_other_cost SET
      category    = l_cat,
      cost_type   = l_type,
      vendor_name = l_vndr,
      description = l_desc,
      is_active   = 'Y',
      updated_by  = l_user,
      updated_on  = SYSTIMESTAMP
    WHERE cost_id = l_ocrid AND estimation_id = :id;
    l_cid := l_ocrid;
  END IF;

  -- Replace monthly amounts
  DELETE FROM oc_est_other_cost_monthly WHERE cost_id = l_cid;
  FOR rec IN (
    SELECT jt.lbl, jt.amt
      FROM JSON_TABLE(l_body, '$.months[*]' COLUMNS (
        lbl VARCHAR2(10) PATH '$.label',
        amt NUMBER       PATH '$.amount'
      )) jt
     WHERE jt.amt > 0
  ) LOOP
    INSERT INTO oc_est_other_cost_monthly (
      cost_id, period_year, period_month, month_index, amount, created_by
    ) VALUES (
      l_cid,
      2000 + TO_NUMBER(SUBSTR(rec.lbl, 5, 2)),
      CASE SUBSTR(rec.lbl, 1, 3)
        WHEN 'JAN' THEN 1  WHEN 'FEB' THEN 2  WHEN 'MAR' THEN 3
        WHEN 'APR' THEN 4  WHEN 'MAY' THEN 5  WHEN 'JUN' THEN 6
        WHEN 'JUL' THEN 7  WHEN 'AUG' THEN 8  WHEN 'SEP' THEN 9
        WHEN 'OCT' THEN 10 WHEN 'NOV' THEN 11 ELSE            12
      END,
      1, rec.amt, l_user
    );
    l_tot := l_tot + rec.amt;
  END LOOP;

  COMMIT;
  :status_code := 201;
  HTP.P('{"ocr_id":' || l_cid || ',"total_amount":' || l_tot || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST :id/other-costs/upsert redefined.');
END;
/


PROMPT ============================================================
PROMPT [4/5] DELETE :id/other-costs/:cost_id  (soft delete)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/other-costs/:cost_id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/other-costs/:cost_id',
    p_method      => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
BEGIN
  UPDATE oc_est_other_cost
     SET is_active  = 'N',
         updated_on = SYSTIMESTAMP
   WHERE cost_id = :cost_id AND estimation_id = :id;
  DELETE FROM oc_est_other_cost_monthly WHERE cost_id = :cost_id;
  COMMIT;
  :status_code := 200;
  HTP.P('{"deleted":1}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('DELETE :id/other-costs/:cost_id defined.');
END;
/


PROMPT ============================================================
PROMPT [5/5] Verify handler counts for oc.estimation OCR patterns
PROMPT ============================================================

SELECT p.uri_template, h.method, h.source_type
  FROM user_ords_templates p
  JOIN user_ords_handlers  h ON p.id = h.template_id
  JOIN user_ords_modules   m ON p.module_id = m.id
 WHERE m.name = 'oc.estimation'
   AND p.uri_template LIKE '%other-cost%'
 ORDER BY p.uri_template, h.method;

PROMPT
PROMPT ============================================================
PROMPT  Migration 11 complete.
PROMPT  IMPORTANT — VBCS service catalog changes required:
PROMPT
PROMPT  endpoint ID         HTTP    ORDS pattern
PROMPT  ------------------  ------  -------------------------------
PROMPT  getOcrByEstimation  GET     :id/other-costs        (uri: id=estimationId)
PROMPT  addOcrLine          POST    :id/other-costs/upsert (uri: id=estimationId)
PROMPT  updateOcrLine       POST    :id/other-costs/upsert (uri: id=estimationId)
PROMPT  deleteOcrLine       DELETE  :id/other-costs/:cost_id (uri: id=estimationId, cost_id=ocrId)
PROMPT
PROMPT  If addOcrLine / updateOcrLine currently have no uri params
PROMPT  in the catalog, re-map them to include id=estimationId.
PROMPT ============================================================

-- ============================================================
-- SOURCE: migrations/12_rate_card_id_on_estimation.sql  [ORDS handler statements only (sections 2/3,3/3); ALTER/CREATE VIEW excluded]
-- ============================================================
PROMPT ============================================================
PROMPT [2/3] Patch oc.ratecard/list handler — expose + filter by opportunity_id
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard',
    p_pattern     => 'list',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source      => q'[
      SELECT rate_card_id, rate_card_number, client_name,
             opportunity_name, opportunity_id,
             currency_code, contract_number,
             status, revenue_model, version_no,
             effective_start_date, effective_end_date,
             line_count, created_by, created_on
        FROM v_oc_rate_card_summary
       WHERE (:status         IS NULL OR status         = :status)
         AND (:client_name    IS NULL OR UPPER(client_name) LIKE '%' || UPPER(:client_name) || '%')
         AND (:revenue_model  IS NULL OR revenue_model  = :revenue_model)
         AND (:opportunity_id IS NULL OR opportunity_id = TO_NUMBER(:opportunity_id))
       ORDER BY created_on DESC
    ]'
  );
  COMMIT;
END;
/

PROMPT oc.ratecard/list handler patched.

PROMPT ============================================================
PROMPT [3/3] Patch oc.estimation create handler — INSERT rate_card_id
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => 'create',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body      CLOB    := :body_text;
  l_id        NUMBER;
  l_est_name  VARCHAR2(200);
  l_client_id NUMBER;
  l_model     VARCHAR2(50);
  l_cur_code  VARCHAR2(20);
BEGIN
  -- estimation_name: accept camelCase or snake_case, fallback to opportunity name
  l_est_name := NVL(
    JSON_VALUE(l_body,'$.estimationName'),
    NVL(JSON_VALUE(l_body,'$.estimation_name'),
        JSON_VALUE(l_body,'$.opportunity_name'))
  );

  -- client: accept clientId (numeric) or client_name (string lookup)
  l_client_id := TO_NUMBER(JSON_VALUE(l_body,'$.clientId'));
  IF l_client_id IS NULL THEN
    BEGIN
      SELECT customer_id INTO l_client_id
        FROM oc_customer
       WHERE UPPER(customer_name) = UPPER(JSON_VALUE(l_body,'$.client_name'))
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN l_client_id := NULL; END;
  END IF;

  -- model: accept model or revenue_model
  l_model := NVL(JSON_VALUE(l_body,'$.model'), JSON_VALUE(l_body,'$.revenue_model'));

  -- currency: accept currencyCode or currency_code
  l_cur_code := NVL(JSON_VALUE(l_body,'$.currencyCode'), JSON_VALUE(l_body,'$.currency_code'));

  INSERT INTO oc_estimation (
    estimation_name, client_id, opportunity_name, opportunity_id,
    contract_number, model, currency_code, rate_card_id,
    start_date, end_date, transition_end_date, created_by
  ) VALUES (
    l_est_name,
    l_client_id,
    NVL(JSON_VALUE(l_body,'$.opportunityName'),  JSON_VALUE(l_body,'$.opportunity_name')),
    NVL(JSON_VALUE(l_body,'$.opportunityId'),    JSON_VALUE(l_body,'$.opportunity_id')),
    NVL(JSON_VALUE(l_body,'$.contractNumber'),   JSON_VALUE(l_body,'$.contract_number')),
    l_model,
    l_cur_code,
    TO_NUMBER(JSON_VALUE(l_body,'$.rateCardId')),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.startDate'),   JSON_VALUE(l_body,'$.start_date')),   'YYYY-MM-DD'),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.endDate'),     JSON_VALUE(l_body,'$.end_date')),     'YYYY-MM-DD'),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.transitionEndDate'), JSON_VALUE(l_body,'$.transition_end_date')), 'YYYY-MM-DD'),
    NVL(JSON_VALUE(l_body,'$.createdBy'), JSON_VALUE(l_body,'$.created_by'))
  ) RETURNING estimation_id INTO l_id;

  COMMIT;

  HTP.P('{"estimation_id":' || l_id || '}');
END;
~'
  );
  COMMIT;
END;
/

PROMPT oc.estimation create handler patched.
PROMPT >> migrations/12_rate_card_id_on_estimation.sql complete.

-- ============================================================
-- SOURCE: migrations/13_vol_lines_ords.sql  [ORDS statements only (sections 3/5-5/5); CREATE TABLE/index excluded]
-- ============================================================

PROMPT ============================================================
PROMPT [3/5] GET :id/vol-lines
PROMPT        Returns vol-line rows for the estimation including
PROMPT        item_name, unit_name (joined), rate_card_line_id
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/vol-lines',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT vl.line_id,
             vl.line_no,
             vl.item_id,
             vl.unit_id,
             vl.rate_card_line_id,
             ci.item_name,
             cu.unit_name
        FROM oc_est_vol_line     vl
        LEFT JOIN oc_catalogue_item ci ON ci.item_id = vl.item_id
        LEFT JOIN oc_catalogue_unit cu ON cu.unit_id = vl.unit_id
       WHERE vl.estimation_id = :id
         AND vl.is_active     = 'Y'
       ORDER BY vl.line_no
    ]'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET :id/vol-lines defined.');
END;
/

PROMPT ============================================================
PROMPT [4/5] POST :id/vol-lines/upsert
PROMPT        Body: { user, lines:[{lineNo,itemId,unitId,rateCardLineId}] }
PROMPT        MERGE on (estimation_id, line_no) — safe to call repeatedly
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/vol-lines/upsert',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body  CLOB         := :body_text;
  l_user  VARCHAR2(200) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_cnt   NUMBER        := 0;
BEGIN
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_no           NUMBER PATH '$.lineNo',
        item_id           NUMBER PATH '$.itemId',
        unit_id           NUMBER PATH '$.unitId',
        rate_card_line_id NUMBER PATH '$.rateCardLineId'
      )) jt
     WHERE jt.line_no IS NOT NULL
  ) LOOP
    MERGE INTO oc_est_vol_line dest
    USING (SELECT :id       AS estimation_id,
                  rec.line_no AS line_no
             FROM DUAL) src
    ON (dest.estimation_id = src.estimation_id
    AND dest.line_no       = src.line_no)
    WHEN MATCHED THEN UPDATE SET
      item_id           = NVL(rec.item_id,           dest.item_id),
      unit_id           = NVL(rec.unit_id,           dest.unit_id),
      rate_card_line_id = NVL(rec.rate_card_line_id, dest.rate_card_line_id),
      is_active         = 'Y',
      updated_by        = l_user,
      updated_on        = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, item_id, unit_id, rate_card_line_id,
      is_active, created_by, created_on
    ) VALUES (
      :id, rec.line_no, rec.item_id, rec.unit_id, rec.rate_card_line_id,
      'Y', l_user, SYSTIMESTAMP
    );
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT;
  :status_code := 200;
  HTP.P('{"status":"ok","count":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST :id/vol-lines/upsert defined.');
END;
/

PROMPT ============================================================
PROMPT [5/5] POST :id/vol-lines/:line_id/monthly/save
PROMPT        Body: { user, months:[{periodYear,periodMonth,monthIndex,estVolume}] }
PROMPT        MERGE on (line_id, period_year, period_month)
PROMPT        null estVolume deletes the row (clears the month)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/vol-lines/:line_id/monthly/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/vol-lines/:line_id/monthly/save',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body  CLOB         := :body_text;
  l_user  VARCHAR2(200) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_cnt   NUMBER        := 0;
BEGIN
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.months[*]' COLUMNS (
        period_year  NUMBER PATH '$.periodYear',
        period_month NUMBER PATH '$.periodMonth',
        month_index  NUMBER PATH '$.monthIndex',
        est_volume   NUMBER PATH '$.estVolume'
      )) jt
     WHERE jt.period_year IS NOT NULL AND jt.period_month IS NOT NULL
  ) LOOP
    IF rec.est_volume IS NULL THEN
      -- Null volume → remove the saved row (treat as un-entered)
      DELETE FROM oc_est_vol_monthly
       WHERE line_id      = :line_id
         AND period_year  = rec.period_year
         AND period_month = rec.period_month;
    ELSE
      MERGE INTO oc_est_vol_monthly dest
      USING (SELECT :line_id       AS line_id,
                    rec.period_year  AS period_year,
                    rec.period_month AS period_month
               FROM DUAL) src
      ON (dest.line_id      = src.line_id
      AND dest.period_year  = src.period_year
      AND dest.period_month = src.period_month)
      WHEN MATCHED THEN UPDATE SET
        month_index = rec.month_index,
        est_volume  = rec.est_volume,
        updated_by  = l_user,
        updated_on  = SYSTIMESTAMP
      WHEN NOT MATCHED THEN INSERT (
        line_id, period_year, period_month, month_index, est_volume, created_by, created_on
      ) VALUES (
        :line_id, rec.period_year, rec.period_month, rec.month_index,
        rec.est_volume, l_user, SYSTIMESTAMP
      );
      l_cnt := l_cnt + 1;
    END IF;
  END LOOP;
  COMMIT;
  :status_code := 200;
  HTP.P('{"status":"ok","saved":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST :id/vol-lines/:line_id/monthly/save defined.');
END;
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 13 complete.
PROMPT
PROMPT  Endpoint summary (module: oc.estimation):
PROMPT
PROMPT  operationId      HTTP  ORDS pattern
PROMPT  ---------------  ----  -------------------------------------
PROMPT  getVolLines      GET   :id/vol-lines
PROMPT  upsertVolLines   POST  :id/vol-lines/upsert
PROMPT  saveVolMonthly   POST  :id/vol-lines/:line_id/monthly/save
PROMPT
PROMPT  Tables created if missing:
PROMPT    OC_EST_VOL_LINE    — links estimation to rate card lines
PROMPT    OC_EST_VOL_MONTHLY — monthly estimated volumes per line
PROMPT ============================================================

-- ============================================================
-- SOURCE: migrations/14_vol_restore_pnl.sql
-- ============================================================
--==============================================================
-- migrations/14_vol_restore_pnl.sql
-- O2C Platform — Volume page DB restore + PnL recompute endpoints
--
-- Adds two ORDS handlers to the oc.estimation module:
--
--   [1] GET  :id/vol-monthly
--       Returns all monthly volume rows for every active vol-line
--       of the estimation. Used by loadVolumeChain.js to restore
--       previously-saved volumes on page entry.
--
--   [2] POST :id/compute-pnl
--       Calls pkg_oc_estimation.save_estimation which runs compute_pnl
--       and stamps updated_on. Called by saveVolumesChain.js after
--       volumes are persisted so KPI cards reflect the new volumes.
--
-- Run as the ORDS-enabled schema in SQL Developer.
-- Idempotent: re-running replaces handlers safely.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] GET :id/vol-monthly
PROMPT        Returns all monthly volume rows for all active vol-lines
PROMPT        keyed by rate_card_line_id so JS can restore the grid.
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/vol-monthly',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT vl.rate_card_line_id,
             m.line_id,
             m.period_year,
             m.period_month,
             m.est_volume
        FROM oc_est_vol_monthly m
        JOIN oc_est_vol_line    vl ON vl.line_id = m.line_id
       WHERE vl.estimation_id = :id
         AND vl.is_active     = 'Y'
       ORDER BY m.line_id, m.period_year, m.period_month
    ]'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET :id/vol-monthly defined.');
END;
/

PROMPT ============================================================
PROMPT [2/2] POST :id/compute-pnl
PROMPT        Calls pkg_oc_estimation.save_estimation which runs
PROMPT        compute_pnl (including VOL_REV) and stamps updated_on.
PROMPT        Body: { "user": "someone@example.com" }
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/compute-pnl');

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/compute-pnl',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_user VARCHAR2(200) := NVL(JSON_VALUE(:body_text, '$.user'), 'system');
BEGIN
  pkg_oc_estimation.save_estimation(:id, l_user);
  :status_code := 200;
  HTP.P('{"status":"ok"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST :id/compute-pnl defined.');
END;
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 14 complete.
PROMPT
PROMPT  New endpoints (module: oc.estimation):
PROMPT
PROMPT  operationId     HTTP  ORDS pattern
PROMPT  --------------  ----  ---------------------------
PROMPT  getVolMonthly   GET   :id/vol-monthly
PROMPT  computePnl      POST  :id/compute-pnl
PROMPT
PROMPT  NEXT: Register both endpoints in the VBCS service catalog
PROMPT  (VBCS IDE → Services → oc_estimation → + Endpoint):
PROMPT
PROMPT  getVolMonthly  GET  {+baseUrl}/{id}/vol-monthly
PROMPT  computePnl     POST {+baseUrl}/{id}/compute-pnl
PROMPT ============================================================

-- ============================================================
-- SOURCE: migrations/14b_fix_vol_monthly_get.sql
-- ============================================================
--==============================================================
-- migrations/14b_fix_vol_monthly_get.sql
-- O2C Platform — Fix GET :id/vol-monthly handler
--
-- 14_vol_restore_pnl.sql: POST :id/compute-pnl succeeded.
-- GET :id/vol-monthly failed — source_type_collection_feed with
-- a JOIN causes ORDS to raise a null exception at definition time
-- in some Oracle versions. Re-defining as source_type_plsql with
-- an explicit template and HTP.P output is always reliable.
--
-- Run as the ORDS-enabled schema in SQL Developer.
-- Idempotent: replaces the handler if it partially exists.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Patching GET :id/vol-monthly (plsql source)
PROMPT ============================================================

BEGIN
  -- Explicit template first — idempotent (ignore "already exists")
  BEGIN
    ORDS.DEFINE_TEMPLATE(
      p_module_name => 'oc.estimation',
      p_pattern     => ':id/vol-monthly');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Template already exists: ' || SQLERRM);
  END;

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/vol-monthly',
    p_method        => 'GET',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => '',
    p_source => q'~
DECLARE
  l_clob CLOB    := '{"items":[';
  l_sep  CHAR(1) := '';
BEGIN
  FOR rec IN (
    SELECT vl.rate_card_line_id,
           m.line_id,
           m.period_year,
           m.period_month,
           m.est_volume
      FROM oc_est_vol_monthly m
      JOIN oc_est_vol_line    vl ON vl.line_id = m.line_id
     WHERE vl.estimation_id = :id
       AND vl.is_active     = 'Y'
     ORDER BY m.line_id, m.period_year, m.period_month
  ) LOOP
    l_clob := l_clob || l_sep
      || '{"rate_card_line_id":' || rec.rate_card_line_id
      || ',"line_id":'           || rec.line_id
      || ',"period_year":'       || rec.period_year
      || ',"period_month":'      || rec.period_month
      || ',"est_volume":'        || NVL(TO_CHAR(rec.est_volume), 'null')
      || '}';
    l_sep := ',';
  END LOOP;
  l_clob := l_clob || ']}';
  :status_code := 200;
  HTP.P(l_clob);
EXCEPTION WHEN OTHERS THEN
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET :id/vol-monthly defined (plsql source). OK.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('FAILED: ' || SQLERRM);
END;
/

PROMPT
PROMPT ============================================================
PROMPT  14b complete.
PROMPT  GET :id/vol-monthly now uses source_type_plsql.
PROMPT  Response format: {"items":[{rate_card_line_id, line_id,
PROMPT                               period_year, period_month,
PROMPT                               est_volume}, ...]}
PROMPT  (loadVolumeChain.js already parses this format)
PROMPT ============================================================

-- ============================================================
-- SOURCE: migrations/15_fix_vol_billing.sql  [ORDS.DEFINE_HANDLER block only (POST :id/update); CREATE PACKAGE spec+body excluded]
-- ============================================================
PROMPT ============================================================
PROMPT FIX 2 — Redefine POST :id/update to MERGE vol lines in-place
PROMPT         (avoids FK_OC_EVOL_RCL violation on OC_EST_VOL_LINE)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => ':id/update',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body        CLOB          := :body_text;
  l_user        VARCHAR2(100) := JSON_VALUE(l_body,'$.createdBy');
  l_rc_id       NUMBER        := :id;
  l_prev_status VARCHAR2(20);
  l_new_status  VARCHAR2(20);
  l_prev_ver    NUMBER;
  l_new_ver     NUMBER;
  l_model       VARCHAR2(30);
  l_new_model   VARCHAR2(30);
  l_line_id     NUMBER;
  l_reset       VARCHAR2(1) := 'N';
  l_bump        VARCHAR2(1) := 'N';
  l_snapshot    CLOB;
  l_lines_json  CLOB;
  l_bph         NUMBER;
  l_hours       NUMBER;
  l_processed_labor_lines SYS.ODCINUMBERLIST := SYS.ODCINUMBERLIST();
BEGIN
  SELECT status, NVL(version_no,1), NVL(revenue_model,'Volume')
    INTO l_prev_status, l_prev_ver, l_model
    FROM oc_rate_card WHERE rate_card_id = l_rc_id FOR UPDATE;

  IF l_prev_status = 'Cancelled' THEN
    :status_code := 403;
    HTP.P('{"error":"Rate card in status Cancelled cannot be edited."}');
    RETURN;
  END IF;

  IF l_prev_status IN ('PendingL1','PendingL2','Rejected','Approved') THEN
    l_new_status := 'PendingL1'; l_reset := 'Y';
  ELSE
    l_new_status := l_prev_status;
  END IF;

  IF l_prev_status = 'Approved' THEN
    l_bump := 'Y'; l_new_ver := l_prev_ver + 1;
  ELSE
    l_new_ver := l_prev_ver;
  END IF;

  IF l_bump = 'Y' THEN
    l_lines_json := TO_CLOB('[]');
    IF l_model = 'Volume' THEN
      SELECT JSON_ARRAYAGG(
               JSON_OBJECT('lineNo' VALUE vl.line_no,'itemId' VALUE vl.item_id,
                 'unitId' VALUE vl.unit_id,'rateType' VALUE vl.rate_type,'rate' VALUE vl.rate,
                 'fixedAmount' VALUE vl.fixed_amount,'mbgApplicable' VALUE vl.mbg_applicable,
                 'mbgAmount' VALUE vl.mbg_amount,'deadbandApplicable' VALUE vl.deadband_applicable,
                 'deadbandType' VALUE vl.deadband_type,'baselineVolume' VALUE vl.baseline_volume,
                 'upsidePct' VALUE vl.upside_pct,'downsidePct' VALUE vl.downside_pct,
                 'arcUnitRate' VALUE vl.arc_unit_rate,'rrcUnitRate' VALUE vl.rrc_unit_rate,
                 'revenueCalcFrom' VALUE vl.revenue_calc_from,'quarterlyAdhoc' VALUE vl.quarterly_adhoc,
                 'effectiveStartDate' VALUE TO_CHAR(vl.effective_start_date,'YYYY-MM-DD'),
                 'effectiveEndDate'   VALUE TO_CHAR(vl.effective_end_date,  'YYYY-MM-DD')
                 RETURNING CLOB) ORDER BY vl.line_no RETURNING CLOB)
      INTO l_lines_json FROM oc_rc_vol_line vl WHERE vl.rate_card_id = l_rc_id;
    ELSIF l_model = 'Labor / T&M' THEN
      SELECT JSON_ARRAYAGG(
               JSON_OBJECT('lineNo' VALUE ll.line_no,'roleCatalogueId' VALUE ll.role_catalogue_id,
                 'roleName' VALUE ll.role_name,'bandGrade' VALUE ll.band_grade,
                 'country' VALUE ll.country,'uom' VALUE ll.uom,
                 'uomBillRate' VALUE ll.uom_bill_rate,'billRatePerHour' VALUE ll.bill_rate_per_hour,
                 'effectiveStartDate' VALUE TO_CHAR(ll.effective_start_date,'YYYY-MM-DD'),
                 'effectiveEndDate'   VALUE TO_CHAR(ll.effective_end_date,  'YYYY-MM-DD')
                 RETURNING CLOB) ORDER BY ll.line_no RETURNING CLOB)
      INTO l_lines_json FROM oc_rc_labor_line ll WHERE ll.rate_card_id = l_rc_id;
    END IF;
    IF l_lines_json IS NULL THEN l_lines_json := TO_CLOB('[]'); END IF;

    SELECT JSON_OBJECT(
             'rateCardId' VALUE rc.rate_card_id,'rateCardNumber' VALUE rc.rate_card_number,
             'versionNo' VALUE rc.version_no,'status' VALUE rc.status,
             'revenueModel' VALUE rc.revenue_model,'clientId' VALUE rc.client_id,
             'opportunityName' VALUE rc.opportunity_name,'currencyCode' VALUE rc.currency_code,
             'lines' VALUE l_lines_json FORMAT JSON RETURNING CLOB)
    INTO l_snapshot FROM oc_rate_card rc WHERE rc.rate_card_id = l_rc_id;

    INSERT INTO oc_rate_card_history (rate_card_id, version_no, snapshot_json, created_by)
    VALUES (l_rc_id, l_prev_ver, l_snapshot, l_user);
  END IF;

  UPDATE oc_rate_card
     SET client_id            = TO_NUMBER(JSON_VALUE(l_body,'$.clientId')),
         opportunity_name     = JSON_VALUE(l_body,'$.opportunityName'),
         opportunity_id       = JSON_VALUE(l_body,'$.opportunityId'),
         currency_code        = JSON_VALUE(l_body,'$.currencyCode'),
         contract_number      = JSON_VALUE(l_body,'$.contractNumber'),
         revenue_model        = NVL(JSON_VALUE(l_body,'$.revenueModel'), revenue_model),
         uom                  = JSON_VALUE(l_body,'$.uom'),
         estimated_revenue    = TO_NUMBER(JSON_VALUE(l_body,'$.estimatedRevenue')),
         effective_start_date = CASE WHEN JSON_VALUE(l_body,'$.effectiveStartDate') IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveStartDate'),1,10),'YYYY-MM-DD') END,
         effective_end_date   = CASE WHEN JSON_VALUE(l_body,'$.effectiveEndDate') IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveEndDate'),1,10),'YYYY-MM-DD') END,
         contract_start_date  = CASE WHEN JSON_VALUE(l_body,'$.contractStartDate') IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.contractStartDate'),1,10),'YYYY-MM-DD') END,
         contract_end_date    = CASE WHEN JSON_VALUE(l_body,'$.contractEndDate') IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.contractEndDate'),1,10),'YYYY-MM-DD') END,
         status               = l_new_status,
         version_no           = l_new_ver,
         updated_by           = l_user,
         updated_on           = SYSTIMESTAMP,
         submitted_by         = CASE WHEN l_reset='Y' THEN l_user ELSE submitted_by END,
         submitted_on         = CASE WHEN l_reset='Y' THEN SYSTIMESTAMP ELSE submitted_on END,
         l1_approved_by       = CASE WHEN l_reset='Y' THEN NULL ELSE l1_approved_by END,
         l1_approved_on       = CASE WHEN l_reset='Y' THEN NULL ELSE l1_approved_on END,
         l2_approved_by       = CASE WHEN l_reset='Y' THEN NULL ELSE l2_approved_by END,
         l2_approved_on       = CASE WHEN l_reset='Y' THEN NULL ELSE l2_approved_on END,
         rejection_reason     = CASE WHEN l_reset='Y' THEN NULL ELSE rejection_reason END
   WHERE rate_card_id = l_rc_id;

  l_new_model := NVL(JSON_VALUE(l_body,'$.revenueModel'), l_model);

  IF l_new_model = 'Volume' THEN
    -- MERGE approach: update existing line_no in-place (preserves line_id FK),
    -- insert new line_nos, delete removed line_nos only when not referenced.
    -- Slabs/tiers are always replaced (no FK from estimation to these tables).
    DELETE FROM oc_rc_vol_slab WHERE line_id IN (SELECT line_id FROM oc_rc_vol_line WHERE rate_card_id = l_rc_id);
    DELETE FROM oc_rc_vol_tier  WHERE line_id IN (SELECT line_id FROM oc_rc_vol_line WHERE rate_card_id = l_rc_id);

    DELETE FROM oc_rc_vol_line
     WHERE rate_card_id = l_rc_id
       AND line_no NOT IN (
         SELECT j.line_no FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (line_no NUMBER PATH '$.lineNo')) j)
       AND line_id NOT IN (SELECT DISTINCT rate_card_line_id FROM oc_est_vol_line);

    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no             NUMBER       PATH '$.lineNo',
        item_id             NUMBER       PATH '$.itemId',
        unit_id             NUMBER       PATH '$.unitId',
        rate_type           VARCHAR2(30) PATH '$.rateType',
        rate                NUMBER       PATH '$.rate',
        fixed_amount        NUMBER       PATH '$.fixedAmount',
        mbg_applicable      VARCHAR2(3)  PATH '$.mbgApplicable',
        mbg_amount          NUMBER       PATH '$.mbgAmount',
        deadband_applicable VARCHAR2(3)  PATH '$.deadbandApplicable',
        deadband_type       VARCHAR2(30) PATH '$.deadbandType',
        baseline_volume     NUMBER       PATH '$.baselineVolume',
        upside_pct          NUMBER       PATH '$.upsidePct',
        downside_pct        NUMBER       PATH '$.downsidePct',
        arc_unit_rate       NUMBER       PATH '$.arcUnitRate',
        rrc_unit_rate       NUMBER       PATH '$.rrcUnitRate',
        revenue_calc_from   VARCHAR2(30) PATH '$.revenueCalcFrom',
        quarterly_adhoc     VARCHAR2(3)  PATH '$.quarterlyAdhoc',
        eff_start_str       VARCHAR2(50) PATH '$.effectiveStartDate',
        eff_end_str         VARCHAR2(50) PATH '$.effectiveEndDate',
        slabs_json          CLOB FORMAT JSON PATH '$.slabs',
        tiers_json          CLOB FORMAT JSON PATH '$.tiers'))
    ) LOOP
      BEGIN
        SELECT line_id INTO l_line_id FROM oc_rc_vol_line
         WHERE rate_card_id = l_rc_id AND line_no = ln.line_no;
        UPDATE oc_rc_vol_line
           SET item_id             = ln.item_id,
               unit_id             = ln.unit_id,
               rate_type           = ln.rate_type,
               rate                = ln.rate,
               fixed_amount        = ln.fixed_amount,
               mbg_applicable      = NVL(ln.mbg_applicable,'No'),
               mbg_amount          = ln.mbg_amount,
               deadband_applicable = NVL(ln.deadband_applicable,'No'),
               deadband_type       = ln.deadband_type,
               baseline_volume     = ln.baseline_volume,
               upside_pct          = ln.upside_pct,
               downside_pct        = ln.downside_pct,
               arc_unit_rate       = ln.arc_unit_rate,
               rrc_unit_rate       = ln.rrc_unit_rate,
               revenue_calc_from   = ln.revenue_calc_from,
               quarterly_adhoc     = NVL(ln.quarterly_adhoc,'No'),
               effective_start_date = CASE WHEN ln.eff_start_str IS NULL THEN NULL
                                          ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
               effective_end_date   = CASE WHEN ln.eff_end_str IS NULL THEN NULL
                                          ELSE TO_DATE(SUBSTR(ln.eff_end_str,1,10),'YYYY-MM-DD') END,
               updated_by = l_user,
               updated_on = SYSTIMESTAMP
         WHERE line_id = l_line_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN
        INSERT INTO oc_rc_vol_line (
          rate_card_id, line_no, item_id, unit_id,
          rate_type, rate, fixed_amount, mbg_applicable, mbg_amount,
          deadband_applicable, deadband_type, baseline_volume, upside_pct, downside_pct,
          arc_unit_rate, rrc_unit_rate, revenue_calc_from, quarterly_adhoc,
          effective_start_date, effective_end_date, created_by, created_on)
        VALUES (l_rc_id, ln.line_no, ln.item_id, ln.unit_id,
                ln.rate_type, ln.rate, ln.fixed_amount,
                NVL(ln.mbg_applicable,'No'), ln.mbg_amount,
                NVL(ln.deadband_applicable,'No'), ln.deadband_type,
                ln.baseline_volume, ln.upside_pct, ln.downside_pct,
                ln.arc_unit_rate, ln.rrc_unit_rate, ln.revenue_calc_from,
                NVL(ln.quarterly_adhoc,'No'),
                CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
                CASE WHEN ln.eff_end_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,1,10),'YYYY-MM-DD') END,
                l_user, SYSTIMESTAMP)
        RETURNING line_id INTO l_line_id;
      END;

      IF ln.slabs_json IS NOT NULL AND ln.slabs_json != '[]' THEN
        INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
        SELECT l_line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.slabs_json,'$[*]' COLUMNS (
               slab_no NUMBER PATH '$.slabNo', volume_from NUMBER PATH '$.volumeFrom',
               volume_to NUMBER PATH '$.volumeTo', slab_rate NUMBER PATH '$.slabRate')) s;
      END IF;

      IF ln.tiers_json IS NOT NULL AND ln.tiers_json != '[]' THEN
        INSERT INTO oc_rc_vol_tier (
          line_id, direction, tier_no, tier_label,
          unit_rate_change_pct, tier_unit_rate, tier_amount,
          volume_from, volume_to, created_by, created_on)
        SELECT l_line_id, t.direction, t.tier_no, t.tier_label,
               t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
               t.volume_from, t.volume_to, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.tiers_json,'$[*]' COLUMNS (
               direction VARCHAR2(3) PATH '$.direction', tier_no NUMBER PATH '$.tierNo',
               tier_label VARCHAR2(30) PATH '$.tierLabel',
               unit_rate_change_pct NUMBER PATH '$.unitRateChangePct',
               tier_unit_rate NUMBER PATH '$.tierUnitRate', tier_amount NUMBER PATH '$.tierAmount',
               volume_from NUMBER PATH '$.volumeFrom', volume_to NUMBER PATH '$.volumeTo')) t;
      END IF;
    END LOOP;

  ELSE
    -- Milestone lines have no estimation FK: safe to DELETE+INSERT.
    -- Labor lines DO have an FK (FK_OC_ERLS_LABOR_LINE, oc_est_rls_line) and
    -- are handled via UPSERT in the 'Labor / T&M' branch below — never
    -- blanket-deleted here (would raise ORA-02292 whenever an estimation
    -- still references the line).
    DELETE FROM oc_rc_milestone  WHERE rate_card_id = l_rc_id;

    IF l_new_model = 'Labor / T&M' THEN
      FOR ln IN (
        SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
          line_no           NUMBER        PATH '$.lineNo',
          role_catalogue_id NUMBER        PATH '$.roleCatalogueId',
          role_name         VARCHAR2(200) PATH '$.roleName',
          band_grade        VARCHAR2(100) PATH '$.bandGrade',
          country           VARCHAR2(50)  PATH '$.country',
          uom               VARCHAR2(30)  PATH '$.uom',
          uom_bill_rate     NUMBER        PATH '$.uomBillRate',
          eff_start_str     VARCHAR2(50)  PATH '$.effectiveStartDate',
          eff_end_str       VARCHAR2(50)  PATH '$.effectiveEndDate'))
      ) LOOP
        l_bph := NULL; l_hours := NULL;
        IF ln.uom_bill_rate IS NOT NULL THEN
          IF    LOWER(ln.uom) = 'hourly' THEN l_bph := ROUND(ln.uom_bill_rate, 2);
          ELSIF LOWER(ln.uom) = 'daily'  THEN l_bph := ROUND(ln.uom_bill_rate / 8, 2);
          ELSIF LOWER(ln.uom) = 'weekly' THEN l_bph := ROUND(ln.uom_bill_rate / 40, 2);
          ELSE
            BEGIN SELECT billable_hours INTO l_hours FROM oc_rc_uom_billable
                   WHERE rate_card_id = l_rc_id AND LOWER(country) = LOWER(ln.country) AND ROWNUM = 1;
            EXCEPTION WHEN NO_DATA_FOUND THEN l_hours := NULL; END;
            IF l_hours IS NULL THEN
              BEGIN SELECT billable_hours INTO l_hours FROM oc_billable_hours
                     WHERE LOWER(country) = LOWER(ln.country) AND LOWER(uom) = LOWER(ln.uom)
                       AND status = 'Active'
                       AND effective_from = (SELECT MAX(effective_from) FROM oc_billable_hours
                                              WHERE LOWER(country) = LOWER(ln.country)
                                                AND LOWER(uom) = LOWER(ln.uom) AND status = 'Active');
              EXCEPTION WHEN NO_DATA_FOUND THEN l_hours := NULL; END;
            END IF;
            IF l_hours IS NOT NULL AND l_hours > 0 THEN l_bph := ROUND(ln.uom_bill_rate / l_hours, 2); END IF;
          END IF;
        END IF;

        -- UPSERT: update existing line (preserves line_id so FK_OC_ERLS_LABOR_LINE
        -- from estimations stays valid); insert only when line_no is new on this RC.
        UPDATE oc_rc_labor_line
           SET role_catalogue_id    = ln.role_catalogue_id,
               role_name            = ln.role_name,
               band_grade           = ln.band_grade,
               country              = ln.country,
               uom                  = ln.uom,
               uom_bill_rate        = ln.uom_bill_rate,
               bill_rate_per_hour   = l_bph,
               effective_start_date = CASE WHEN ln.eff_start_str IS NULL THEN NULL
                                           ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
               effective_end_date   = CASE WHEN ln.eff_end_str   IS NULL THEN NULL
                                           ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
               updated_by           = l_user,
               updated_on           = SYSTIMESTAMP
         WHERE rate_card_id = l_rc_id AND line_no = ln.line_no;

        IF SQL%ROWCOUNT = 0 THEN
          INSERT INTO oc_rc_labor_line (
            rate_card_id, line_no, role_catalogue_id, role_name, band_grade,
            country, uom, uom_bill_rate, bill_rate_per_hour,
            effective_start_date, effective_end_date, created_by, created_on)
          VALUES (l_rc_id, ln.line_no, ln.role_catalogue_id, ln.role_name, ln.band_grade,
                  ln.country, ln.uom, ln.uom_bill_rate, l_bph,
                  CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
                  CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
                  l_user, SYSTIMESTAMP);
        END IF;

        l_processed_labor_lines.EXTEND;
        l_processed_labor_lines(l_processed_labor_lines.LAST) := ln.line_no;
      END LOOP;

      -- Drop labor lines removed from the payload only when they are not
      -- referenced by any estimation's Resource Loading (FK_OC_ERLS_LABOR_LINE).
      DELETE FROM oc_rc_labor_line ll
       WHERE ll.rate_card_id = l_rc_id
         AND ll.line_no NOT IN (SELECT COLUMN_VALUE FROM TABLE(l_processed_labor_lines))
         AND NOT EXISTS (SELECT 1 FROM oc_est_rls_line rls WHERE rls.rc_labor_line_id = ll.line_id);

    ELSIF l_new_model IN ('Capacity','Milestone') THEN
      FOR ln IN (
        SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
          line_no          NUMBER         PATH '$.lineNo',
          milestone_name   VARCHAR2(500)  PATH '$.milestoneName',
          target_date_str  VARCHAR2(50)   PATH '$.targetDate',
          fixed_amount     NUMBER         PATH '$.fixedAmount',
          sign_off_def     VARCHAR2(2000) PATH '$.signOffDefinition',
          impact           VARCHAR2(2000) PATH '$.impact',
          percent_of_total NUMBER         PATH '$.percentOfTotal',
          accrual_status   VARCHAR2(50)   PATH '$.accrualStatus'))
      ) LOOP
        INSERT INTO oc_rc_milestone (
          rate_card_id, line_no, milestone_name, target_date,
          fixed_amount, sign_off_definition, impact,
          percent_of_total, accrual_status, created_by, created_on)
        VALUES (l_rc_id, ln.line_no, ln.milestone_name,
                CASE WHEN ln.target_date_str IS NULL THEN NULL
                     ELSE TO_DATE(SUBSTR(ln.target_date_str,1,10),'YYYY-MM-DD') END,
                ln.fixed_amount, ln.sign_off_def, ln.impact,
                ln.percent_of_total, ln.accrual_status, l_user, SYSTIMESTAMP);
      END LOOP;
    END IF;
  END IF;

  IF l_reset = 'Y' THEN
    INSERT INTO oc_rate_card_approval (
      rate_card_id, action, prev_status, new_status, performed_by, comments)
    VALUES (l_rc_id, 'Edit', l_prev_status, l_new_status, l_user,
            CASE WHEN l_bump='Y'
              THEN 'Edited by '||l_user||'. v'||l_prev_ver||' preserved in history. Approval reset.'
              ELSE 'Edited by '||l_user||' in '||l_prev_status||'. Approval reset to PendingL1.'
            END);
  END IF;

  COMMIT;
  :status_code := 200;
  HTP.P('{"rateCardId":'||l_rc_id||
        ',"prevStatus":"'||l_prev_status||
        '","status":"'||l_new_status||
        '","resetApproval":'||CASE WHEN l_reset='Y' THEN 'true' ELSE 'false' END||'}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"'||REPLACE(SQLERRM,'"','\"')||'"}');
END;
    ~'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST :id/update handler redefined (MERGE vol lines). OK.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('FAILED: ' || SQLERRM);
END;
/

PROMPT
PROMPT ============================================================
PROMPT  15_fix_vol_billing.sql complete.
PROMPT  FIX 1: pkg_oc_calc recompiled — Baseline Volume formula active.
PROMPT  FIX 2: POST :id/update MERGE — FK_OC_EVOL_RCL no longer fires.
PROMPT  Run self-test: SET SERVEROUTPUT ON; EXEC pkg_oc_calc.self_test;
PROMPT ============================================================

-- ============================================================
-- SOURCE: migrations/20_ords_opportunities.sql  [ORDS statements only (Step 2 + verify); ALTER TABLE excluded]
-- ============================================================

PROMPT -- Step 2: ORDS templates + handlers for opportunities

BEGIN
  -- Template: opportunities (collection)
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'opportunities');
  EXCEPTION WHEN OTHERS THEN NULL; END;

  -- GET /oc/masters/opportunities
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'opportunities',
    p_method        => 'GET',
    p_source_type   => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source        => q'[
SELECT opportunity_id, opportunity_name, client_id, status, rate_card_id,
       created_by, created_on, updated_by, updated_on
  FROM oc_opportunities_master
 ORDER BY created_on DESC]');

  -- POST /oc/masters/opportunities
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'opportunities',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'[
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
  COMMIT;
  :status_code := 201;
  HTP.P('{"opportunityId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;]');
  COMMIT;
END;
/


BEGIN
  -- Template: opportunities/:opportunity_id (single record)
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'opportunities/:opportunity_id');
  EXCEPTION WHEN OTHERS THEN NULL; END;

  -- PUT /oc/masters/opportunities/:opportunity_id
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'opportunities/:opportunity_id',
    p_method        => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'[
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
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Not found"}');
  ELSE
    COMMIT;
    HTP.P('{"opportunityId":' || :opportunity_id || '}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;]');

  -- DELETE /oc/masters/opportunities/:opportunity_id
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'opportunities/:opportunity_id',
    p_method        => 'DELETE',
    p_source_type   => ORDS.source_type_plsql,
    p_source        => q'[
DECLARE
  l_rc_count  NUMBER := 0;
  l_est_count NUMBER := 0;
BEGIN
  SELECT COUNT(*) INTO l_rc_count
    FROM oc_rate_card
   WHERE opportunity_id = :opportunity_id;

  SELECT COUNT(*) INTO l_est_count
    FROM oc_estimation
   WHERE opportunity_id = :opportunity_id;

  IF l_rc_count > 0 OR l_est_count > 0 THEN
    :status_code := 409;
    HTP.P('{"error":"Cannot delete — referenced by ' || l_rc_count ||
          ' rate card(s) and ' || l_est_count || ' estimation(s)."}');
    RETURN;
  END IF;

  DELETE FROM oc_opportunities_master WHERE opportunity_id = :opportunity_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Not found"}');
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


PROMPT ============================================================
PROMPT Verify
PROMPT ============================================================

SELECT t.uri_template, h.method
  FROM user_ords_templates t
  JOIN user_ords_handlers  h ON h.template_id = t.id
  JOIN user_ords_modules   m ON m.id = t.module_id
 WHERE m.name = 'oc.masters'
   AND t.uri_template LIKE '%opportunit%'
 ORDER BY t.uri_template, h.method;

PROMPT >> 20_ords_opportunities.sql complete.

-- ============================================================
-- SOURCE: migrations/21_cascade_opp_name.sql  [ORDS.DEFINE_HANDLER block only (POST :id/update); backfill UPDATE excluded]
-- ============================================================
PROMPT -- Step 2: Redeploy updateRateCard handler with cascade to oc_estimation
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => ':id/update',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body        CLOB          := :body_text;
  l_user        VARCHAR2(100) := JSON_VALUE(l_body,'$.createdBy');
  l_rc_id       NUMBER        := :id;
  l_prev_status VARCHAR2(20);
  l_new_status  VARCHAR2(20);
  l_prev_ver    NUMBER;
  l_new_ver     NUMBER;
  l_model       VARCHAR2(30);
  l_new_model   VARCHAR2(30);
  l_line_id     NUMBER;
  l_reset       VARCHAR2(1) := 'N';
  l_bump        VARCHAR2(1) := 'N';
  l_snapshot    CLOB;
  l_lines_json  CLOB;
  l_bph         NUMBER;
  l_hours       NUMBER;
  l_processed_labor_lines SYS.ODCINUMBERLIST := SYS.ODCINUMBERLIST();
BEGIN
  SELECT status, NVL(version_no,1), NVL(revenue_model,'Volume')
    INTO l_prev_status, l_prev_ver, l_model
    FROM oc_rate_card WHERE rate_card_id = l_rc_id FOR UPDATE;

  IF l_prev_status = 'Cancelled' THEN
    :status_code := 403;
    HTP.P('{"error":"Rate card in status Cancelled cannot be edited."}');
    RETURN;
  END IF;

  IF l_prev_status IN ('PendingL1','PendingL2','Rejected','Approved') THEN
    l_new_status := 'PendingL1'; l_reset := 'Y';
  ELSE
    l_new_status := l_prev_status;
  END IF;

  IF l_prev_status = 'Approved' THEN
    l_bump := 'Y'; l_new_ver := l_prev_ver + 1;
  ELSE
    l_new_ver := l_prev_ver;
  END IF;

  IF l_bump = 'Y' THEN
    l_lines_json := TO_CLOB('[]');
    IF l_model = 'Volume' THEN
      SELECT JSON_ARRAYAGG(
               JSON_OBJECT('lineNo' VALUE vl.line_no,'itemId' VALUE vl.item_id,
                 'itemName' VALUE (SELECT item_name FROM oc_catalogue_item WHERE item_id=vl.item_id),
                 'unitId' VALUE vl.unit_id,
                 'unitName' VALUE (SELECT unit_name FROM oc_catalogue_unit WHERE unit_id=vl.unit_id),
                 'rateType' VALUE vl.rate_type,'rate' VALUE vl.rate,
                 'fixedAmount' VALUE vl.fixed_amount,
                 'mbgApplicable' VALUE vl.mbg_applicable,'mbgAmount' VALUE vl.mbg_amount,
                 'deadbandApplicable' VALUE vl.deadband_applicable,
                 'deadbandType' VALUE vl.deadband_type,
                 'baselineVolume' VALUE vl.baseline_volume,'upsidePct' VALUE vl.upside_pct,
                 'downsidePct' VALUE vl.downside_pct,'arcUnitRate' VALUE vl.arc_unit_rate,
                 'rrcUnitRate' VALUE vl.rrc_unit_rate,'revenueCalcFrom' VALUE vl.revenue_calc_from,
                 'quarterlyAdhoc' VALUE vl.quarterly_adhoc,
                 'effectiveStartDate' VALUE TO_CHAR(vl.effective_start_date,'YYYY-MM-DD'),
                 'effectiveEndDate'   VALUE TO_CHAR(vl.effective_end_date,  'YYYY-MM-DD')
                 RETURNING CLOB) ORDER BY vl.line_no RETURNING CLOB)
      INTO l_lines_json FROM oc_rc_vol_line vl WHERE vl.rate_card_id = l_rc_id;
    ELSIF l_model = 'Labor / T&M' THEN
      SELECT JSON_ARRAYAGG(
               JSON_OBJECT('lineNo' VALUE ll.line_no,
                 'roleCatalogueId' VALUE ll.role_catalogue_id,
                 'roleName' VALUE ll.role_name,'bandGrade' VALUE ll.band_grade,
                 'country' VALUE ll.country,'uom' VALUE ll.uom,
                 'uomBillRate' VALUE ll.uom_bill_rate,'billRatePerHour' VALUE ll.bill_rate_per_hour,
                 'effectiveStartDate' VALUE TO_CHAR(ll.effective_start_date,'YYYY-MM-DD'),
                 'effectiveEndDate'   VALUE TO_CHAR(ll.effective_end_date,  'YYYY-MM-DD')
                 RETURNING CLOB) ORDER BY ll.line_no RETURNING CLOB)
      INTO l_lines_json FROM oc_rc_labor_line ll WHERE ll.rate_card_id = l_rc_id;
    END IF;
    IF l_lines_json IS NULL THEN l_lines_json := TO_CLOB('[]'); END IF;

    SELECT JSON_OBJECT(
             'rateCardId' VALUE rc.rate_card_id,'rateCardNumber' VALUE rc.rate_card_number,
             'versionNo' VALUE rc.version_no,'status' VALUE rc.status,
             'revenueModel' VALUE rc.revenue_model,'clientId' VALUE rc.client_id,
             'clientName' VALUE (SELECT customer_name FROM oc_customer WHERE customer_id = rc.client_id),
             'opportunityName' VALUE rc.opportunity_name,'currencyCode' VALUE rc.currency_code,
             'lines' VALUE l_lines_json FORMAT JSON RETURNING CLOB)
    INTO l_snapshot FROM oc_rate_card rc WHERE rc.rate_card_id = l_rc_id;

    INSERT INTO oc_rate_card_history (rate_card_id, version_no, snapshot_json, created_by)
    VALUES (l_rc_id, l_prev_ver, l_snapshot, l_user);
  END IF;

  UPDATE oc_rate_card
     SET client_id            = TO_NUMBER(JSON_VALUE(l_body,'$.clientId')),
         opportunity_name     = JSON_VALUE(l_body,'$.opportunityName'),
         opportunity_id       = JSON_VALUE(l_body,'$.opportunityId'),
         currency_code        = JSON_VALUE(l_body,'$.currencyCode'),
         contract_number      = JSON_VALUE(l_body,'$.contractNumber'),
         revenue_model        = NVL(JSON_VALUE(l_body,'$.revenueModel'), revenue_model),
         uom                  = JSON_VALUE(l_body,'$.uom'),
         estimated_revenue    = TO_NUMBER(JSON_VALUE(l_body,'$.estimatedRevenue')),
         effective_start_date = CASE WHEN JSON_VALUE(l_body,'$.effectiveStartDate') IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveStartDate'),1,10),'YYYY-MM-DD') END,
         effective_end_date   = CASE WHEN JSON_VALUE(l_body,'$.effectiveEndDate')   IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveEndDate'),  1,10),'YYYY-MM-DD') END,
         contract_start_date  = CASE WHEN JSON_VALUE(l_body,'$.contractStartDate')  IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.contractStartDate'), 1,10),'YYYY-MM-DD') END,
         contract_end_date    = CASE WHEN JSON_VALUE(l_body,'$.contractEndDate')    IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.contractEndDate'),   1,10),'YYYY-MM-DD') END,
         status               = l_new_status,
         version_no           = l_new_ver,
         updated_by           = l_user,
         updated_on           = SYSTIMESTAMP,
         submitted_by         = CASE WHEN l_reset='Y' THEN l_user ELSE submitted_by END,
         submitted_on         = CASE WHEN l_reset='Y' THEN SYSTIMESTAMP ELSE submitted_on END,
         l1_approved_by       = CASE WHEN l_reset='Y' THEN NULL ELSE l1_approved_by END,
         l1_approved_on       = CASE WHEN l_reset='Y' THEN NULL ELSE l1_approved_on END,
         l2_approved_by       = CASE WHEN l_reset='Y' THEN NULL ELSE l2_approved_by END,
         l2_approved_on       = CASE WHEN l_reset='Y' THEN NULL ELSE l2_approved_on END,
         rejection_reason     = CASE WHEN l_reset='Y' THEN NULL ELSE rejection_reason END
   WHERE rate_card_id = l_rc_id;

  -- Cascade opportunity name to all estimations linked to this RC
  IF JSON_VALUE(l_body,'$.opportunityName') IS NOT NULL THEN
    UPDATE oc_estimation
       SET opportunity_name = JSON_VALUE(l_body,'$.opportunityName'),
           updated_on       = SYSTIMESTAMP
     WHERE rate_card_id = l_rc_id;
  END IF;

  l_new_model := NVL(JSON_VALUE(l_body,'$.revenueModel'), l_model);

  DELETE FROM oc_rc_vol_line   WHERE rate_card_id = l_rc_id;
  -- Labor lines DO have an FK (FK_OC_ERLS_LABOR_LINE, oc_est_rls_line) and are
  -- handled via UPSERT in the 'Labor / T&M' branch below — never
  -- blanket-deleted here (would raise ORA-02292 whenever an estimation
  -- still references the line).
  DELETE FROM oc_rc_milestone  WHERE rate_card_id = l_rc_id;

  IF l_new_model = 'Volume' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no             NUMBER       PATH '$.lineNo',
        item_id             NUMBER       PATH '$.itemId',
        unit_id             NUMBER       PATH '$.unitId',
        rate_type           VARCHAR2(30) PATH '$.rateType',
        rate                NUMBER       PATH '$.rate',
        fixed_amount        NUMBER       PATH '$.fixedAmount',
        mbg_applicable      VARCHAR2(3)  PATH '$.mbgApplicable',
        mbg_amount          NUMBER       PATH '$.mbgAmount',
        deadband_applicable VARCHAR2(3)  PATH '$.deadbandApplicable',
        deadband_type       VARCHAR2(30) PATH '$.deadbandType',
        baseline_volume     NUMBER       PATH '$.baselineVolume',
        upside_pct          NUMBER       PATH '$.upsidePct',
        downside_pct        NUMBER       PATH '$.downsidePct',
        arc_unit_rate       NUMBER       PATH '$.arcUnitRate',
        rrc_unit_rate       NUMBER       PATH '$.rrcUnitRate',
        revenue_calc_from   VARCHAR2(30) PATH '$.revenueCalcFrom',
        quarterly_adhoc     VARCHAR2(3)  PATH '$.quarterlyAdhoc',
        eff_start_str       VARCHAR2(50) PATH '$.effectiveStartDate',
        eff_end_str         VARCHAR2(50) PATH '$.effectiveEndDate',
        slabs_json          CLOB FORMAT JSON PATH '$.slabs',
        tiers_json          CLOB FORMAT JSON PATH '$.tiers'))
    ) LOOP
      INSERT INTO oc_rc_vol_line (
        rate_card_id, line_no, item_id, unit_id,
        rate_type, rate, fixed_amount,
        mbg_applicable, mbg_amount,
        deadband_applicable, deadband_type,
        baseline_volume, upside_pct, downside_pct,
        arc_unit_rate, rrc_unit_rate,
        revenue_calc_from, quarterly_adhoc,
        effective_start_date, effective_end_date,
        created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.item_id, ln.unit_id,
              ln.rate_type, ln.rate, ln.fixed_amount,
              NVL(ln.mbg_applicable,'No'), ln.mbg_amount,
              NVL(ln.deadband_applicable,'No'), ln.deadband_type,
              ln.baseline_volume, ln.upside_pct, ln.downside_pct,
              ln.arc_unit_rate, ln.rrc_unit_rate,
              ln.revenue_calc_from, NVL(ln.quarterly_adhoc,'No'),
              CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
              CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
              l_user, SYSTIMESTAMP)
      RETURNING line_id INTO l_line_id;

      IF ln.slabs_json IS NOT NULL AND ln.slabs_json != '[]' THEN
        INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
        SELECT l_line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.slabs_json,'$[*]' COLUMNS (
               slab_no NUMBER PATH '$.slabNo', volume_from NUMBER PATH '$.volumeFrom',
               volume_to NUMBER PATH '$.volumeTo', slab_rate NUMBER PATH '$.slabRate')) s;
      END IF;

      IF ln.tiers_json IS NOT NULL AND ln.tiers_json != '[]' THEN
        INSERT INTO oc_rc_vol_tier (
          line_id, direction, tier_no, tier_label,
          unit_rate_change_pct, tier_unit_rate, tier_amount,
          volume_from, volume_to, created_by, created_on)
        SELECT l_line_id, t.direction, t.tier_no, t.tier_label,
               t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
               t.volume_from, t.volume_to, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.tiers_json,'$[*]' COLUMNS (
               direction VARCHAR2(3) PATH '$.direction', tier_no NUMBER PATH '$.tierNo',
               tier_label VARCHAR2(30) PATH '$.tierLabel',
               unit_rate_change_pct NUMBER PATH '$.unitRateChangePct',
               tier_unit_rate NUMBER PATH '$.tierUnitRate', tier_amount NUMBER PATH '$.tierAmount',
               volume_from NUMBER PATH '$.volumeFrom', volume_to NUMBER PATH '$.volumeTo')) t;
      END IF;
    END LOOP;

  ELSIF l_new_model = 'Labor / T&M' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no            NUMBER        PATH '$.lineNo',
        role_catalogue_id  NUMBER        PATH '$.roleCatalogueId',
        role_name          VARCHAR2(200) PATH '$.roleName',
        band_grade         VARCHAR2(100) PATH '$.bandGrade',
        country            VARCHAR2(50)  PATH '$.country',
        uom                VARCHAR2(30)  PATH '$.uom',
        uom_bill_rate      NUMBER        PATH '$.uomBillRate',
        eff_start_str      VARCHAR2(50)  PATH '$.effectiveStartDate',
        eff_end_str        VARCHAR2(50)  PATH '$.effectiveEndDate'))
    ) LOOP
      l_bph := NULL; l_hours := NULL;
      IF ln.uom_bill_rate IS NOT NULL THEN
        IF    LOWER(ln.uom) = 'hourly'  THEN l_bph := ROUND(ln.uom_bill_rate, 2);
        ELSIF LOWER(ln.uom) = 'daily'   THEN l_bph := ROUND(ln.uom_bill_rate / 8, 2);
        ELSIF LOWER(ln.uom) = 'weekly'  THEN l_bph := ROUND(ln.uom_bill_rate / 40, 2);
        ELSE
          BEGIN
            SELECT billable_hours INTO l_hours
              FROM oc_rc_uom_billable
             WHERE rate_card_id = l_rc_id
               AND LOWER(country) = LOWER(ln.country)
               AND ROWNUM = 1;
          EXCEPTION WHEN NO_DATA_FOUND THEN l_hours := NULL; END;
          IF l_hours IS NULL THEN
            BEGIN
              SELECT billable_hours INTO l_hours
                FROM oc_billable_hours
               WHERE LOWER(country) = LOWER(ln.country)
                 AND LOWER(uom)     = LOWER(ln.uom)
                 AND status         = 'Active'
                 AND effective_from = (
                       SELECT MAX(effective_from) FROM oc_billable_hours
                        WHERE LOWER(country) = LOWER(ln.country)
                          AND LOWER(uom)     = LOWER(ln.uom)
                          AND status         = 'Active');
            EXCEPTION WHEN NO_DATA_FOUND THEN l_hours := NULL; END;
          END IF;
          IF l_hours IS NOT NULL AND l_hours > 0 THEN
            l_bph := ROUND(ln.uom_bill_rate / l_hours, 2);
          END IF;
        END IF;
      END IF;
      -- UPSERT: update existing line (preserves line_id so FK_OC_ERLS_LABOR_LINE
      -- from estimations stays valid); insert only when line_no is new on this RC.
      UPDATE oc_rc_labor_line
         SET role_catalogue_id    = ln.role_catalogue_id,
             role_name            = ln.role_name,
             band_grade           = ln.band_grade,
             country              = ln.country,
             uom                  = ln.uom,
             uom_bill_rate        = ln.uom_bill_rate,
             bill_rate_per_hour   = l_bph,
             effective_start_date = CASE WHEN ln.eff_start_str IS NULL THEN NULL
                                         ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
             effective_end_date   = CASE WHEN ln.eff_end_str   IS NULL THEN NULL
                                         ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
             updated_by           = l_user,
             updated_on           = SYSTIMESTAMP
       WHERE rate_card_id = l_rc_id AND line_no = ln.line_no;

      IF SQL%ROWCOUNT = 0 THEN
        INSERT INTO oc_rc_labor_line (
          rate_card_id, line_no, role_catalogue_id, role_name, band_grade,
          country, uom, uom_bill_rate, bill_rate_per_hour,
          effective_start_date, effective_end_date, created_by, created_on)
        VALUES (l_rc_id, ln.line_no, ln.role_catalogue_id, ln.role_name, ln.band_grade,
                ln.country, ln.uom, ln.uom_bill_rate, l_bph,
                CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
                CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
                l_user, SYSTIMESTAMP);
      END IF;

      l_processed_labor_lines.EXTEND;
      l_processed_labor_lines(l_processed_labor_lines.LAST) := ln.line_no;
    END LOOP;

    -- Drop labor lines removed from the payload only when they are not
    -- referenced by any estimation's Resource Loading (FK_OC_ERLS_LABOR_LINE).
    DELETE FROM oc_rc_labor_line ll
     WHERE ll.rate_card_id = l_rc_id
       AND ll.line_no NOT IN (SELECT COLUMN_VALUE FROM TABLE(l_processed_labor_lines))
       AND NOT EXISTS (SELECT 1 FROM oc_est_rls_line rls WHERE rls.rc_labor_line_id = ll.line_id);

  ELSIF l_new_model = 'Capacity' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no         NUMBER        PATH '$.lineNo',
        milestone_name  VARCHAR2(500) PATH '$.milestoneName',
        target_date_str VARCHAR2(50)  PATH '$.targetDate',
        fixed_amount    NUMBER        PATH '$.fixedAmount'))
    ) LOOP
      INSERT INTO oc_rc_milestone (
        rate_card_id, line_no, milestone_name, target_date,
        fixed_amount, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.milestone_name,
              CASE WHEN ln.target_date_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.target_date_str,1,10),'YYYY-MM-DD') END,
              ln.fixed_amount, l_user, SYSTIMESTAMP);
    END LOOP;

  ELSIF l_new_model = 'Milestone' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no          NUMBER         PATH '$.lineNo',
        milestone_name   VARCHAR2(500)  PATH '$.milestoneName',
        target_date_str  VARCHAR2(50)   PATH '$.targetDate',
        fixed_amount     NUMBER         PATH '$.fixedAmount',
        sign_off_def     VARCHAR2(2000) PATH '$.signOffDefinition',
        impact           VARCHAR2(2000) PATH '$.impact',
        percent_of_total NUMBER         PATH '$.percentOfTotal',
        accrual_status   VARCHAR2(50)   PATH '$.accrualStatus'))
    ) LOOP
      INSERT INTO oc_rc_milestone (
        rate_card_id, line_no, milestone_name, target_date,
        fixed_amount, sign_off_definition, impact,
        percent_of_total, accrual_status, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.milestone_name,
              CASE WHEN ln.target_date_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.target_date_str,1,10),'YYYY-MM-DD') END,
              ln.fixed_amount, ln.sign_off_def, ln.impact,
              ln.percent_of_total, ln.accrual_status, l_user, SYSTIMESTAMP);
    END LOOP;
  END IF;

  IF l_reset = 'Y' THEN
    INSERT INTO oc_rate_card_approval (
      rate_card_id, action, prev_status, new_status, performed_by, comments)
    VALUES (l_rc_id, 'Edit', l_prev_status, l_new_status, l_user,
            CASE WHEN l_bump='Y'
              THEN 'Edited by ' || l_user || '. v' || l_prev_ver || ' preserved in history. Approval reset.'
              ELSE 'Edited by ' || l_user || ' in ' || l_prev_status || '. Approval reset to PendingL1.'
            END);
  END IF;

  COMMIT;
  :status_code := 200;
  HTP.P('{"rateCardId":' || l_rc_id ||
        ',"prevStatus":"' || l_prev_status ||
        '","status":"' || l_new_status ||
        '","resetApproval":' || CASE WHEN l_reset='Y' THEN 'true' ELSE 'false' END || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ============================================================
-- SOURCE: migrations/22_fix_rate_card_linkage.sql  [ORDS handler statements only (Steps 3 & 4); backfill UPDATE/DML excluded]
-- ============================================================
PROMPT ============================================================
PROMPT Step 3 — Redeploy lovOpportunities GET (add rate_card_id)
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov',
    p_pattern     => 'opportunities',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source      => q'[
      SELECT o.opportunity_id,
             o.opportunity_name,
             o.client_id,
             c.customer_name AS client_name,
             o.status,
             o.rate_card_id
        FROM oc_opportunities_master o
        JOIN oc_customer c ON c.customer_id = o.client_id
       WHERE o.status NOT IN ('Cancelled', 'Lost')
       ORDER BY UPPER(o.opportunity_name)
    ]'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('lovOpportunities redeployed with rate_card_id.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Step 3 error: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT Step 4 — Redeploy createEstimation POST handler
PROMPT         (reads rate_card_id from oc_opportunities_master)
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => 'create',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body      CLOB    := :body_text;
  l_id        NUMBER;
  l_est_name  VARCHAR2(200);
  l_client_id NUMBER;
  l_model     VARCHAR2(50);
  l_cur_code  VARCHAR2(20);
BEGIN
  -- estimation_name: accept camelCase or snake_case, fallback to opportunity name
  l_est_name := NVL(
    JSON_VALUE(l_body,'$.estimationName'),
    NVL(JSON_VALUE(l_body,'$.estimation_name'),
        JSON_VALUE(l_body,'$.opportunity_name'))
  );

  -- client: accept clientId (numeric) or client_name (string lookup)
  l_client_id := TO_NUMBER(JSON_VALUE(l_body,'$.clientId'));
  IF l_client_id IS NULL THEN
    BEGIN
      SELECT customer_id INTO l_client_id
        FROM oc_customer
       WHERE UPPER(customer_name) = UPPER(JSON_VALUE(l_body,'$.client_name'))
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN l_client_id := NULL; END;
  END IF;

  -- model: accept model or revenue_model
  l_model := NVL(JSON_VALUE(l_body,'$.model'), JSON_VALUE(l_body,'$.revenue_model'));

  -- currency: accept currencyCode or currency_code
  l_cur_code := NVL(JSON_VALUE(l_body,'$.currencyCode'), JSON_VALUE(l_body,'$.currency_code'));

  INSERT INTO oc_estimation (
    estimation_name, client_id, opportunity_name, opportunity_id,
    contract_number, model, currency_code, rate_card_id,
    start_date, end_date, transition_end_date, created_by
  ) VALUES (
    l_est_name,
    l_client_id,
    NVL(JSON_VALUE(l_body,'$.opportunityName'),  JSON_VALUE(l_body,'$.opportunity_name')),
    NVL(JSON_VALUE(l_body,'$.opportunityId'),    JSON_VALUE(l_body,'$.opportunity_id')),
    NVL(JSON_VALUE(l_body,'$.contractNumber'),   JSON_VALUE(l_body,'$.contract_number')),
    l_model,
    l_cur_code,
    (SELECT om.rate_card_id
       FROM oc_opportunities_master om
      WHERE om.opportunity_id = TO_NUMBER(NVL(JSON_VALUE(l_body,'$.opportunityId'),
                                              JSON_VALUE(l_body,'$.opportunity_id')))
        AND ROWNUM = 1),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.startDate'),   JSON_VALUE(l_body,'$.start_date')),   'YYYY-MM-DD'),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.endDate'),     JSON_VALUE(l_body,'$.end_date')),     'YYYY-MM-DD'),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.transitionEndDate'), JSON_VALUE(l_body,'$.transition_end_date')), 'YYYY-MM-DD'),
    NVL(JSON_VALUE(l_body,'$.createdBy'), JSON_VALUE(l_body,'$.created_by'))
  ) RETURNING estimation_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"estimationId":' || l_id || ',"status":"Draft","versionNo":"V0.001"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('createEstimation handler redeployed.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Step 4 error: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT Verify — current linkage state
PROMPT ============================================================
SELECT 'RC without opportunity_id' AS check_name, COUNT(*) AS cnt
  FROM oc_rate_card
 WHERE opportunity_id IS NULL
   AND opportunity_name IS NOT NULL
UNION ALL
SELECT 'EST without rate_card_id', COUNT(*)
  FROM oc_estimation
 WHERE rate_card_id IS NULL
   AND opportunity_id IS NOT NULL
UNION ALL
SELECT 'OPP_MASTER without rate_card_id', COUNT(*)
  FROM oc_opportunities_master
 WHERE rate_card_id IS NULL
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 22 complete.
PROMPT  Run the verify query above to confirm zero broken links.
PROMPT ============================================================

-- ============================================================
-- SOURCE: migrations/26_item_grouping.sql  [ORDS statements only (sections 3/6,4/6,5/6); CREATE TABLE/ALTER/index and MERGE seed excluded]
-- ============================================================
PROMPT ============================================================
PROMPT [3/6] AutoREST enable OC_ITEM_GROUPING
PROMPT ============================================================

BEGIN
  ORDS.ENABLE_OBJECT(
    p_enabled        => TRUE,
    p_schema         => SYS_CONTEXT('USERENV','CURRENT_USER'),
    p_object         => 'OC_ITEM_GROUPING',
    p_object_type    => 'TABLE',
    p_object_alias   => 'oc_item_groupings',
    p_auto_rest_auth => FALSE
  );
  COMMIT;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('AutoREST enable note: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT [4/6] oc.masters handlers — item-groupings
PROMPT ============================================================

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


PROMPT ============================================================
PROMPT [5/6] oc.lov handler — active-item-groupings
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-item-groupings');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-item-groupings',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT grouping_id, grouping_name, description
        FROM oc_item_grouping
       WHERE status = 'Active'
       ORDER BY UPPER(grouping_name)
    ]');
  COMMIT;
END;
/

-- ============================================================
-- SOURCE: migrations/27_item_unit_link.sql  [ORDS statements only (sections 3/4,4/4); ALTER TABLE oc_catalogue_item unit_id column/FK/UNIQUE DDL excluded — lives in 01_tables.sql]
-- ============================================================
PROMPT ============================================================
PROMPT [3/4] Extend oc.masters catalogue-items POST/PUT (unitId + itemGroupingId)
PROMPT ============================================================

PROMPT -- POST /oc/masters/catalogue-items
BEGIN
  -- Idempotent redefine: ORDS has no DELETE_HANDLER, and DEFINE_HANDLER raises a
  -- bare "null" error if this handler already exists (e.g. from core 03_ords_masters above).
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
  -- Idempotent redefine: ORDS has no DELETE_HANDLER, and DEFINE_HANDLER raises a
  -- bare "null" error if this handler already exists (e.g. from core 03_ords_masters above).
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
      SET status      = NVL(l_status, status),
          item_name   = NVL(l_item_name, item_name),
          description  = NVL(l_desc, description),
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

PROMPT ============================================================
PROMPT [4/4] oc.lov assignable-units (active + not tagged to another item)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'assignable-units');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'assignable-units',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT u.unit_id, u.unit_name, u.description
        FROM oc_catalogue_unit u
       WHERE u.status = 'Active'
         AND u.unit_id NOT IN (
               SELECT ci.unit_id
                 FROM oc_catalogue_item ci
                WHERE ci.unit_id IS NOT NULL
                  AND (:item_id IS NULL OR ci.item_id <> :item_id)
             )
       ORDER BY UPPER(u.unit_name)
    ]');
  COMMIT;
END;
/

PROMPT >> migrations/27_item_unit_link.sql complete.

-- ============================================================
-- SOURCE: migrations/28_active_items_unit_lov.sql
-- ============================================================
--==============================================================
-- migrations/28_active_items_unit_lov.sql
-- O2C Platform — active-items LOV returns the item's tagged unit
--
-- Redefines oc.lov active-items to also return unit_id + unit_name
-- (the item's tagged unit), so the Rate Card "Add Line" dialog can
-- auto-fill the Unit when an Item is selected.
--
-- Also (re)defines oc.lov 'opportunities' (template + handler). The
-- 'opportunities' LOV handler lives only in migrations, not in
-- core/ords/02_ords_lov.sql; if that core script was re-run it would
-- have dropped 'opportunities' (→ 404). This restores it idempotently
-- alongside the active-items change so a single run leaves oc.lov whole.
--
-- Idempotent: redefining a template/handler replaces it. Safe to re-run.
-- Depends on: 27_item_unit_link.sql (oc_catalogue_item.unit_id)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT -- redefine oc.lov active-items (with unit)
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-items',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT i.item_id, i.item_name, i.description,
             i.unit_id, u.unit_name
        FROM oc_catalogue_item i
        LEFT JOIN oc_catalogue_unit u ON u.unit_id = i.unit_id
       WHERE i.status = 'Active'
       ORDER BY UPPER(i.item_name)
    ]');
  COMMIT;
END;
/

PROMPT -- restore oc.lov opportunities (template + handler; JOIN customer for client_name)
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'opportunities');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'opportunities',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT o.opportunity_id,
             o.opportunity_name,
             o.client_id,
             c.customer_name AS client_name,
             o.status
        FROM oc_opportunities_master o
        JOIN oc_customer c ON c.customer_id = o.client_id
       WHERE o.status NOT IN ('Cancelled', 'Lost')
       ORDER BY UPPER(o.opportunity_name)
    ]');
  COMMIT;
END;
/

PROMPT >> migrations/28_active_items_unit_lov.sql complete.

-- ============================================================
-- SOURCE: migrations/31_admin_sod_exemption.sql
-- ============================================================
/* Copyright (c) 2025, Oracle and/or its affiliates */
/*
 * Script : 31_admin_sod_exemption.sql
 * Purpose: Let the Admin role perform the entire rate card workflow end-to-end
 *          (RC creation/submit, L1 approval, L2 approval) by exempting Admin
 *          from the Separation-of-Duties (SOD) checks.
 *
 *          Frontend already shows the New / Submit / Approve-L1 / Approve-L2
 *          buttons to Admin (main-rate-cards-page.html). The remaining blocker
 *          was the server-side SOD guard, which rejects the same person
 *          approving their own submission regardless of role:
 *            - L1 approver cannot equal submitter
 *            - L2 approver cannot equal L1 approver
 *          For Admin these checks are now skipped, so a single Admin can drive
 *          the whole chain. Non-Admin roles keep the SOD guard unchanged.
 *
 * Endpoints patched (re-defines handlers from 12_deploy_ratecard_module.sql):
 *   POST /oc/ratecards/:id/approve-l1
 *   POST /oc/ratecards/:id/approve-l2
 *
 * Deployment note:
 *   Each p_source is wrapped in REPLACE(..., 'BIND_', CHR(58)) so SQL*Plus /
 *   SQLcl never see a bare colon-variable (no SP2-0552 / ORA-17041). Oracle
 *   substitutes the CHR(58) prefix at runtime, storing the correct :varname
 *   in the ORDS handler metadata. This matches 23_oc_ownership_enforcement.sql.
 */
SET SERVEROUTPUT ON

-- ============================================================
-- 1. APPROVE-L1 handler  POST /oc/ratecards/:id/approve-l1
--    Admin is exempt from "L1 approver cannot equal submitter".
-- ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => CHR(58)||'id/approve-l1',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => REPLACE(q'~
DECLARE
  l_body       CLOB          := BIND_body_text;
  l_user       VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_comments   VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
  l_prev       VARCHAR2(20);
  l_allowed    VARCHAR2(200) := 'PendingL1';
  l_to         VARCHAR2(20)  := 'PendingL2';
  l_action     VARCHAR2(30)  := 'ApproveL1';
  l_actor_role VARCHAR2(50);
  l_sub        VARCHAR2(100);
BEGIN
  SELECT status INTO l_prev FROM oc_rate_card
    WHERE rate_card_id = BIND_id FOR UPDATE;

  IF INSTR(','||l_allowed||',' , ','||l_prev||',') = 0 THEN
    BIND_status_code := 409;
    HTP.P('{"error":"invalid transition from ' || l_prev ||
          ' via ' || l_action || '"}');
    RETURN;
  END IF;

  -- Resolve actor role for SOD exemption
  BEGIN
    SELECT role INTO l_actor_role
      FROM oc_users WHERE LOWER(email) = LOWER(l_user);
  EXCEPTION WHEN NO_DATA_FOUND THEN l_actor_role := NULL; END;

  -- SOD: L1 approver cannot equal submitter (Admin exempt)
  IF NVL(l_actor_role,'NONE') <> 'Admin' THEN
    SELECT submitted_by INTO l_sub FROM oc_rate_card WHERE rate_card_id = BIND_id;
    IF l_sub IS NOT NULL AND UPPER(l_sub) = UPPER(l_user) THEN
      BIND_status_code := 403;
      HTP.P('{"error":"SOD: L1 approver cannot equal submitter"}');
      RETURN;
    END IF;
  END IF;

  UPDATE oc_rate_card
     SET status         = l_to,
         updated_by     = l_user,
         updated_on     = SYSTIMESTAMP,
         l1_approved_by = l_user,
         l1_approved_on = SYSTIMESTAMP
   WHERE rate_card_id = BIND_id;

  INSERT INTO oc_rate_card_approval (
    rate_card_id, action, prev_status, new_status, performed_by, comments)
  VALUES (BIND_id, l_action, l_prev, l_to, l_user, l_comments);

  COMMIT;
  HTP.P('{"rateCardId":' || BIND_id || ',"prevStatus":"' || l_prev ||
        '","status":"' || l_to || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  BIND_status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
~', 'BIND_', CHR(58)));

  DBMS_OUTPUT.PUT_LINE('POST /oc/ratecards/:id/approve-l1 handler re-defined (Admin SOD exempt).');
  COMMIT;
END;
/

-- ============================================================
-- 2. APPROVE-L2 handler  POST /oc/ratecards/:id/approve-l2
--    Admin is exempt from "L2 approver cannot equal L1 approver".
-- ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => CHR(58)||'id/approve-l2',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => REPLACE(q'~
DECLARE
  l_body       CLOB          := BIND_body_text;
  l_user       VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_comments   VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
  l_prev       VARCHAR2(20);
  l_allowed    VARCHAR2(200) := 'PendingL2';
  l_to         VARCHAR2(20)  := 'Approved';
  l_action     VARCHAR2(30)  := 'ApproveL2';
  l_actor_role VARCHAR2(50);
  l_l1         VARCHAR2(100);
BEGIN
  SELECT status INTO l_prev FROM oc_rate_card
    WHERE rate_card_id = BIND_id FOR UPDATE;

  IF INSTR(','||l_allowed||',' , ','||l_prev||',') = 0 THEN
    BIND_status_code := 409;
    HTP.P('{"error":"invalid transition from ' || l_prev ||
          ' via ' || l_action || '"}');
    RETURN;
  END IF;

  -- Resolve actor role for SOD exemption
  BEGIN
    SELECT role INTO l_actor_role
      FROM oc_users WHERE LOWER(email) = LOWER(l_user);
  EXCEPTION WHEN NO_DATA_FOUND THEN l_actor_role := NULL; END;

  -- SOD: L2 approver cannot equal L1 approver (Admin exempt)
  IF NVL(l_actor_role,'NONE') <> 'Admin' THEN
    SELECT l1_approved_by INTO l_l1 FROM oc_rate_card WHERE rate_card_id = BIND_id;
    IF l_l1 IS NOT NULL AND UPPER(l_l1) = UPPER(l_user) THEN
      BIND_status_code := 403;
      HTP.P('{"error":"SOD: L2 approver cannot equal L1 approver"}');
      RETURN;
    END IF;
  END IF;

  UPDATE oc_rate_card
     SET status         = l_to,
         updated_by     = l_user,
         updated_on     = SYSTIMESTAMP,
         l2_approved_by = l_user,
         l2_approved_on = SYSTIMESTAMP
   WHERE rate_card_id = BIND_id;

  INSERT INTO oc_rate_card_approval (
    rate_card_id, action, prev_status, new_status, performed_by, comments)
  VALUES (BIND_id, l_action, l_prev, l_to, l_user, l_comments);

  COMMIT;
  HTP.P('{"rateCardId":' || BIND_id || ',"prevStatus":"' || l_prev ||
        '","status":"' || l_to || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  BIND_status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
~', 'BIND_', CHR(58)));

  DBMS_OUTPUT.PUT_LINE('POST /oc/ratecards/:id/approve-l2 handler re-defined (Admin SOD exempt).');
  COMMIT;
END;
/

PROMPT 31_admin_sod_exemption.sql applied. Admin may now create, submit, L1- and L2-approve the same rate card.

-- ============================================================
-- SOURCE: accrual/07_accrual_ords.sql
-- ============================================================
--==============================================================
-- accrual/07_accrual_ords.sql
-- O2C Platform — Revenue Accrual: ORDS module (oc.accrual)
--
-- Base path: /oc/accrual/   (full URL: <ords>/<schema>/oc/accrual/...)
-- Full rebuild (DELETE_MODULE first), consistent with oc.milestone.
--
-- Endpoints
--   GET    projects                                  list project headers
--   GET    projects/:id/resources                    resource lines for a project
--   POST   projects/:id/resources                    add resource allocation
--   PUT    resources/:id                             update resource allocation
--   DELETE resources/:id                             remove resource allocation
--   GET    calendar/:customerId/:countryId/:year/:month  client calendar
--   POST   calendar                                  upsert calendar entry
--   GET    timesheet/:projectId/:year/:month         timesheet headers
--   PUT    timesheet/header/:id                      update monthly header hours
--   GET    timesheet/lines/:headerId                 daily lines
--   PUT    timesheet/lines/:lineId                   update a daily line
--   GET    accruals                                  accrual list (V_OC_ACCRUAL_LIST)
--   GET    accruals/:id                              accrual header
--   GET    accruals/:id/lines                        accrual detail lines
--   POST   accruals                                  create accrual for project+month
--   PUT    accruals/:id                              save draft header
--   POST   accruals/:id/confirm                      confirm accrual
--   GET    accruals/:id/milestones                   milestone snapshot
--   GET    accruals/:id/btg                          balance-to-go
--   PUT    accruals/:id/btg                          upsert BTG + PM confirmation
--
-- NOTE: All write handlers emit their JSON response via HTP.P (not APEX_JSON).
--       APEX is not installed on every target schema (e.g. o2c_uat on SIT);
--       referencing APEX_JSON there makes ORDS reject the handler with a 403
--       ("...function or procedure...not accessible or does not exist"). HTP.P
--       is always available, matching migrations/20_ords_opportunities.sql.
--
-- Depends on: accrual/01-06.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.accrual'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.accrual',
    p_base_path      => '/oc/accrual/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Revenue Accrual & Confirmation module.');
  COMMIT;
END;
/

-- ── GET projects ─────────────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'projects');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT project_id, project_number, project_name, customer_id, customer_name,
             opportunity_id, opportunity_name, order_id, contract_id, revenue_model,
             currency_code,
             TO_CHAR(project_start_date,'YYYY-MM-DD') AS project_start_date,
             TO_CHAR(project_end_date,'YYYY-MM-DD')   AS project_end_date,
             rate_card_id, rate_card_number, status
        FROM v_oc_project_header
       WHERE status = 'Active'
       ORDER BY project_number
    ]');
  COMMIT;
END;
/

-- ── POST projects (create) ───────────────────────────────────
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        INSERT INTO oc_project
          (project_name, customer_id, opportunity_id, order_id, contract_id,
           rate_card_id, revenue_model, currency_code, project_start_date,
           project_end_date, status, created_by)
        VALUES
          (:projectName, :customerId, :opportunityId, :orderId, :contractId,
           :rateCardId, :revenueModel, :currencyCode,
           TO_DATE(:projectStartDate,'YYYY-MM-DD'), TO_DATE(:projectEndDate,'YYYY-MM-DD'),
           NVL(:status,'Active'), NVL(:createdBy,'SYSTEM'))
        RETURNING project_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"projectId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Project number already exists"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── PUT/DELETE projects/:id ──────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'projects/:id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects/:id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_project SET
          project_name       = NVL(:projectName, project_name),
          customer_id        = NVL(:customerId, customer_id),
          opportunity_id     = NVL(:opportunityId, opportunity_id),
          order_id           = NVL(:orderId, order_id),
          contract_id        = NVL(:contractId, contract_id),
          rate_card_id       = NVL(:rateCardId, rate_card_id),
          revenue_model      = NVL(:revenueModel, revenue_model),
          currency_code      = NVL(:currencyCode, currency_code),
          project_start_date = NVL(TO_DATE(:projectStartDate,'YYYY-MM-DD'), project_start_date),
          project_end_date   = NVL(TO_DATE(:projectEndDate,'YYYY-MM-DD'), project_end_date),
          status             = NVL(:status, status),
          updated_by         = NVL(:updatedBy,'SYSTEM'),
          updated_on         = SYSTIMESTAMP
        WHERE project_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Project not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"projectId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects/:id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        DELETE FROM oc_project WHERE project_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Project not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"projectId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 409;
        HTP.P('{"error":"Cannot delete: project is referenced by allocations, timesheets, accruals or revenue calcs"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET projects/:id/resources ───────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'projects/:id/resources');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects/:id/resources', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT allocation_id, resource_number, project_id, employee_name, employee_id,
             org_designation,
             TO_CHAR(allocation_start,'YYYY-MM-DD') AS allocation_start,
             TO_CHAR(allocation_end,'YYYY-MM-DD')   AS allocation_end,
             billing_status, resource_type, country_id, country_name,
             client_role_id, client_role_name, grade, skill,
             corp_cost_per_hr, bill_rate_per_hr, rate_currency,
             billable_hrs_per_day, allocation_pct, status
        FROM v_oc_resource_allocation
       WHERE project_id = :id
       ORDER BY resource_number
    ]');
  COMMIT;
END;
/

-- ── POST projects/:id/resources ──────────────────────────────
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects/:id/resources', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        INSERT INTO oc_resource_allocation
          (project_id, employee_name, employee_id, org_designation, corp_role_id, role_name,
           allocation_start, allocation_end, billing_status, resource_type, country_id,
           client_role_id, client_role_name, grade, skill, corp_cost_per_hr, bill_rate_per_hr,
           rate_currency, billable_hrs_per_day, allocation_pct, status, created_by)
        VALUES
          (:id, :employeeName, :employeeId, :orgDesignation, :corpRoleId, :roleName,
           TO_DATE(:allocationStart,'YYYY-MM-DD'), TO_DATE(:allocationEnd,'YYYY-MM-DD'),
           :billingStatus, :resourceType, :countryId, :clientRoleId, :clientRoleName,
           :grade, :skill, :corpCostPerHr, :billRatePerHr, :rateCurrency,
           NVL(:billableHrsPerDay,8), NVL(:allocationPct,100), 'Active', NVL(:createdBy,'SYSTEM'))
        RETURNING allocation_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"allocationId":' || v_id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── PUT resources/:id ────────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'resources/:id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'resources/:id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_resource_allocation SET
          employee_name    = NVL(:employeeName, employee_name),
          employee_id      = NVL(:employeeId, employee_id),
          org_designation  = NVL(:orgDesignation, org_designation),
          allocation_start = NVL(TO_DATE(:allocationStart,'YYYY-MM-DD'), allocation_start),
          allocation_end   = NVL(TO_DATE(:allocationEnd,'YYYY-MM-DD'), allocation_end),
          billing_status   = NVL(:billingStatus, billing_status),
          resource_type    = NVL(:resourceType, resource_type),
          country_id       = NVL(:countryId, country_id),
          client_role_id   = NVL(:clientRoleId, client_role_id),
          client_role_name = NVL(:clientRoleName, client_role_name),
          grade            = NVL(:grade, grade),
          skill            = NVL(:skill, skill),
          corp_cost_per_hr = NVL(:corpCostPerHr, corp_cost_per_hr),
          bill_rate_per_hr = NVL(:billRatePerHr, bill_rate_per_hr),
          rate_currency    = NVL(:rateCurrency, rate_currency),
          billable_hrs_per_day = NVL(:billableHrsPerDay, billable_hrs_per_day),
          allocation_pct   = NVL(:allocationPct, allocation_pct),
          status           = NVL(:status, status),
          updated_by       = NVL(:updatedBy,'SYSTEM')
        WHERE allocation_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Allocation not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"allocationId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  -- ── DELETE resources/:id ──
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'resources/:id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        DELETE FROM oc_resource_allocation WHERE allocation_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Allocation not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"allocationId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 409;
        HTP.P('{"error":"Cannot delete: resource is referenced by timesheets or accruals"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── POST resources (standalone create; projectId in body) ───
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'resources');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'resources', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        IF :projectId IS NULL THEN
          :status_code := 400;
          HTP.P('{"error":"projectId is required"}');
          RETURN;
        END IF;
        INSERT INTO oc_resource_allocation
          (project_id, employee_name, employee_id, org_designation, corp_role_id, role_name,
           allocation_start, allocation_end, billing_status, resource_type, country_id,
           client_role_id, client_role_name, grade, skill, corp_cost_per_hr, bill_rate_per_hr,
           rate_currency, billable_hrs_per_day, allocation_pct, status, created_by)
        VALUES
          (:projectId, :employeeName, :employeeId, :orgDesignation, :corpRoleId, :roleName,
           TO_DATE(:allocationStart,'YYYY-MM-DD'), TO_DATE(:allocationEnd,'YYYY-MM-DD'),
           :billingStatus, :resourceType, :countryId, :clientRoleId, :clientRoleName,
           :grade, :skill, :corpCostPerHr, :billRatePerHr, :rateCurrency,
           NVL(:billableHrsPerDay,8), NVL(:allocationPct,100), 'Active', NVL(:createdBy,'SYSTEM'))
        RETURNING allocation_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"allocationId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Resource already allocated to this project for that start date"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET calendar/:customerId/:countryId/:year/:month ─────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual',
    p_pattern => 'calendar/:customerId/:countryId/:year/:month');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual',
    p_pattern => 'calendar/:customerId/:countryId/:year/:month', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT calendar_id, customer_id, opportunity_id, country_id,
             cal_month, cal_year, TO_CHAR(cal_date,'YYYY-MM-DD') AS cal_date,
             day_of_week, is_workday, description
        FROM oc_client_calendar
       WHERE customer_id = :customerId AND country_id = :countryId
         AND cal_year = :year AND cal_month = :month
       ORDER BY cal_date
    ]');
  COMMIT;
END;
/

-- ── POST calendar (upsert one date) ──────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'calendar');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'calendar', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_date DATE := TO_DATE(:calDate,'YYYY-MM-DD');
      BEGIN
        MERGE INTO oc_client_calendar t
        USING (SELECT :customerId AS cid, :countryId AS coid, v_date AS cdate FROM dual) s
        ON (t.customer_id = s.cid AND t.country_id = s.coid AND t.cal_date = s.cdate)
        WHEN MATCHED THEN UPDATE SET
          is_workday = NVL(:isWorkday, t.is_workday),
          description = :description,
          opportunity_id = :opportunityId,
          updated_by = NVL(:updatedBy,'SYSTEM')
        WHEN NOT MATCHED THEN INSERT
          (customer_id, opportunity_id, country_id, cal_month, cal_year, cal_date,
           is_workday, description, created_by)
        VALUES
          (:customerId, :opportunityId, :countryId,
           EXTRACT(MONTH FROM v_date), EXTRACT(YEAR FROM v_date), v_date,
           NVL(:isWorkday,'Y'), :description, NVL(:createdBy,'SYSTEM'));
        COMMIT; :status_code := 200;
        HTP.P('{"status":"ok"}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET timesheet/:projectId/:year/:month ────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/:projectId/:year/:month');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/:projectId/:year/:month', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ts_header_id, project_id, allocation_id, employee_id, employee_name,
             billing_status, period_year, period_month, working_days, cap_type, cap_hours,
             leave_hours, billable_hours, non_billable_hours, total_hours, client_role,
             bill_rate_per_hr, revenue, status
        FROM oc_timesheet_header
       WHERE project_id = :projectId AND period_year = :year AND period_month = :month
       ORDER BY employee_name
    ]');
  COMMIT;
END;
/

-- ── PUT timesheet/header/:id ─────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/header/:id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/header/:id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_timesheet_header SET
          working_days       = NVL(:workingDays, working_days),
          cap_type           = NVL(:capType, cap_type),
          cap_hours          = NVL(:capHours, cap_hours),
          leave_hours        = NVL(:leaveHours, leave_hours),
          billable_hours     = NVL(:billableHours, billable_hours),
          non_billable_hours = NVL(:nonBillableHours, non_billable_hours),
          bill_rate_per_hr   = NVL(:billRatePerHr, bill_rate_per_hr),
          status             = NVL(:status, status),
          updated_by         = NVL(:updatedBy,'SYSTEM')
        WHERE ts_header_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Timesheet header not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"tsHeaderId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── POST timesheet (create monthly header) ──────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        INSERT INTO oc_timesheet_header
          (project_id, allocation_id, employee_id, employee_name, billing_status,
           period_year, period_month, working_days, cap_type, cap_hours, leave_hours,
           billable_hours, non_billable_hours, client_role, bill_rate_per_hr, status, created_by)
        VALUES
          (:projectId, :allocationId, :employeeId, :employeeName, :billingStatus,
           :periodYear, :periodMonth, :workingDays, :capType, :capHours, NVL(:leaveHours,0),
           NVL(:billableHours,0), NVL(:nonBillableHours,0), :clientRole, :billRatePerHr,
           'Draft', NVL(:createdBy,'SYSTEM'))
        RETURNING ts_header_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"tsHeaderId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Timesheet already exists for this resource and period"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET / POST timesheet/lines/:headerId ─────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:headerId');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:headerId', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ts_line_id, ts_header_id, TO_CHAR(entry_date,'YYYY-MM-DD') AS entry_date,
             billable_hours, non_billable_hours, is_leave, remarks
        FROM oc_timesheet_line
       WHERE ts_header_id = :headerId
       ORDER BY entry_date
    ]');
  -- Create a daily line under a header (rollup trigger updates header totals).
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:headerId', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        INSERT INTO oc_timesheet_line
          (ts_header_id, entry_date, billable_hours, non_billable_hours, is_leave, remarks, created_by)
        VALUES
          (:headerId, TO_DATE(:entryDate,'YYYY-MM-DD'), NVL(:billableHours,0),
           NVL(:nonBillableHours,0), NVL(:isLeave,'N'), :remarks, NVL(:createdBy,'SYSTEM'))
        RETURNING ts_line_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"tsLineId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"A line for this date already exists"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── PUT timesheet/lines/:lineId/update ───────────────────────
-- NOTE: distinct pattern from GET 'timesheet/lines/:headerId'. Two templates
-- with the same URI shape (timesheet/lines/{x}) collide and make ORDS fail to
-- route the whole module, so the single-line update uses a '/update' suffix.
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:lineId/update');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:lineId/update', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_timesheet_line SET
          billable_hours     = NVL(:billableHours, billable_hours),
          non_billable_hours = NVL(:nonBillableHours, non_billable_hours),
          is_leave           = NVL(:isLeave, is_leave),
          remarks            = :remarks,
          updated_by         = NVL(:updatedBy,'SYSTEM')
        WHERE ts_line_id = :lineId;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Timesheet line not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"tsLineId":' || :lineId || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET accruals (list) ──────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT accrual_id, project_number, project_name, customer_name, opportunity_name,
             revenue_model, contract_number, currency_code, status, period_label,
             period_year, period_month, total_calc_revenue, total_milestone_revenue
        FROM v_oc_accrual_list
       ORDER BY period_year DESC, period_month DESC, project_number
    ]');
  -- ── POST accruals (create header for project+month) ──
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE
        v_id NUMBER; v_yr NUMBER := :periodYear; v_mo NUMBER := :periodMonth;
        v_label VARCHAR2(10);
        v_h v_oc_project_header%ROWTYPE;
      BEGIN
        SELECT * INTO v_h FROM v_oc_project_header WHERE project_id = :projectId;
        v_label := INITCAP(TO_CHAR(TO_DATE(v_mo,'MM'),'Mon')) || '-' || v_yr;
        INSERT INTO oc_accrual_header
          (project_id, rate_card_id, customer_name, contract_number, period_year, period_month,
           period_label, revenue_model, currency_code, status, created_by)
        VALUES
          (:projectId, v_h.rate_card_id, v_h.customer_name, v_h.contract_id, v_yr, v_mo,
           v_label, v_h.revenue_model, v_h.currency_code, 'Draft', NVL(:createdBy,'SYSTEM'))
        RETURNING accrual_id INTO v_id;
        COMMIT; :status_code := 201;
        HTP.P('{"accrualId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Accrual already exists for this project and month"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET/PUT accruals/:id ─────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT a.accrual_id, a.project_id, p.project_number, p.project_name,
             a.customer_name, o.opportunity_name, a.contract_number, a.period_year,
             a.period_month, a.period_label, a.revenue_model, a.currency_code,
             a.revenue_source, a.total_calc_revenue, a.total_milestone_revenue,
             a.total_resources, a.status, a.confirmed_by,
             TO_CHAR(a.confirmed_on,'YYYY-MM-DD"T"HH24:MI:SS') AS confirmed_on
        FROM oc_accrual_header a
        JOIN oc_project p ON p.project_id = a.project_id
        LEFT JOIN oc_opportunities_master o ON o.opportunity_id = p.opportunity_id
       WHERE a.accrual_id = :id
    ]');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_accrual_header SET
          revenue_source          = NVL(:revenueSource, revenue_source),
          total_calc_revenue      = NVL(:totalCalcRevenue, total_calc_revenue),
          total_milestone_revenue = NVL(:totalMilestoneRevenue, total_milestone_revenue),
          total_resources         = NVL(:totalResources, total_resources),
          updated_by              = NVL(:updatedBy,'SYSTEM')
        WHERE accrual_id = :id AND status = 'Draft';
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Accrual not found or already confirmed"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET accruals/:id/lines ───────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/lines');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/lines', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT accrual_line_id, accrual_id, allocation_id, employee_id, employee_name,
             billing_status, cap_type, cap_hours, total_ts_hours, billable_hours,
             non_billable_hours, client_role, country, bill_rate_per_hr,
             calculated_revenue, volume_tier, effective_rate, volume_revenue, pq_revenue
        FROM v_oc_accrual_detail
       WHERE accrual_id = :id
       ORDER BY employee_name
    ]');
  COMMIT;
END;
/

-- ── POST accruals/:id/confirm ────────────────────────────────
-- Recomputes T&M-style line revenue (billable x rate) and rolls up to
-- the header, then locks the accrual. Volume / Milestone / Capacity
-- specific overrides are applied in oc_accrual_line before confirm.
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/confirm');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/confirm', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_total NUMBER(18,2);
      BEGIN
        -- Default calculated_revenue for lines that don't already carry a
        -- model-specific override (volume_revenue / pq_revenue).
        UPDATE oc_accrual_line
           SET calculated_revenue =
                 COALESCE(volume_revenue, pq_revenue,
                          NVL(billable_hours,0) * NVL(bill_rate_per_hr,0))
         WHERE accrual_id = :id;
        SELECT NVL(SUM(calculated_revenue),0) INTO v_total
          FROM oc_accrual_line WHERE accrual_id = :id;
        UPDATE oc_accrual_header
           SET total_calc_revenue = v_total,
               status       = 'Confirmed',
               confirmed_by = NVL(:confirmedBy,'SYSTEM'),
               confirmed_on = SYSTIMESTAMP,
               updated_by   = NVL(:confirmedBy,'SYSTEM')
         WHERE accrual_id = :id AND status = 'Draft';
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Accrual not found or already confirmed"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || :id || ',"totalCalcRevenue":' || v_total || ',"status":"Confirmed"}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET accruals/:id/milestones ──────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/milestones');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/milestones', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT snap_id, accrual_id, milestone_id, milestone_name,
             TO_CHAR(due_date,'YYYY-MM-DD') AS due_date, amount, is_billed
        FROM oc_accrual_milestone_snap
       WHERE accrual_id = :id
       ORDER BY due_date
    ]');
  COMMIT;
END;
/

-- ── GET/PUT accruals/:id/btg ─────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/btg');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/btg', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT btg_id, accrual_id, total_effort_hrs, effort_to_go_hrs, pm_confirmation_note,
             confirmed_by, TO_CHAR(confirmed_on,'YYYY-MM-DD"T"HH24:MI:SS') AS confirmed_on
        FROM oc_accrual_btg
       WHERE accrual_id = :id
    ]');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/btg', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        MERGE INTO oc_accrual_btg t
        USING (SELECT :id AS aid FROM dual) s ON (t.accrual_id = s.aid)
        WHEN MATCHED THEN UPDATE SET
          total_effort_hrs     = NVL(:totalEffortHrs, t.total_effort_hrs),
          effort_to_go_hrs     = NVL(:effortToGoHrs, t.effort_to_go_hrs),
          pm_confirmation_note = :pmConfirmationNote,
          confirmed_by         = :confirmedBy,
          confirmed_on         = CASE WHEN :confirmedBy IS NULL THEN t.confirmed_on ELSE SYSTIMESTAMP END,
          updated_by           = NVL(:confirmedBy,'SYSTEM')
        WHEN NOT MATCHED THEN INSERT
          (accrual_id, total_effort_hrs, effort_to_go_hrs, pm_confirmation_note,
           confirmed_by, confirmed_on, created_by)
        VALUES
          (:id, NVL(:totalEffortHrs,0), NVL(:effortToGoHrs,0), :pmConfirmationNote,
           :confirmedBy, CASE WHEN :confirmedBy IS NULL THEN NULL ELSE SYSTIMESTAMP END,
           NVL(:confirmedBy,'SYSTEM'));
        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── ORDS-enable the accrual read views for VBCS auto-REST ────
DECLARE
  PROCEDURE enable_obj(p_object VARCHAR2, p_alias VARCHAR2, p_type VARCHAR2 DEFAULT 'VIEW') IS
  BEGIN
    ORDS.ENABLE_OBJECT(
      p_enabled => TRUE, p_schema => SYS_CONTEXT('USERENV','CURRENT_USER'),
      p_object => p_object, p_object_type => p_type, p_object_alias => p_alias,
      p_auto_rest_auth => FALSE);
  END;
BEGIN
  enable_obj('V_OC_PROJECT_HEADER',     'v_oc_project_header');
  enable_obj('V_OC_RESOURCE_ALLOCATION','v_oc_resource_allocation');
  enable_obj('V_OC_ACCRUAL_LIST',       'v_oc_accrual_list');
  enable_obj('V_OC_ACCRUAL_DETAIL',     'v_oc_accrual_detail');
  COMMIT;
END;
/

PROMPT
PROMPT ============================================================
PROMPT accrual/07_accrual_ords complete.  Module: oc.accrual
PROMPT ============================================================



-- ============================================================
-- EXCLUDED (SUPERSEDED) ORDS MIGRATIONS — intentionally NOT included
-- ============================================================
-- The following ORDS migrations were superseded by later migrations and
-- are deliberately omitted from this cumulative file. Their final-state
-- handlers are already produced by the migrations that replaced them:
--
--   migrations/03_fix_rls_upsert_handler.sql     superseded by 10_fix_rls_upsert_char_type.sql
--   migrations/04_fix_rls_handlers_full.sql      superseded by 10_fix_rls_upsert_char_type.sql
--   migrations/06_fix_opportunity_handlers.sql   superseded by 08_fix_opportunity_handlers_final.sql
--   migrations/07_fix_opportunity_handlers_v2.sql superseded by 08_fix_opportunity_handlers_final.sql
--   migrations/07_fix_ocr_handlers.sql           superseded by 11_ocr_ords_v2.sql
-- ============================================================


-- ============================================================
-- SOURCE: accrual/07_accrual_ords.sql  [APEX-free rebuild of oc.accrual — overrides earlier APEX_JSON definitions; last-definition-wins]
-- (appended 2026-06-26 — session sync)
-- ============================================================
--==============================================================
-- accrual/07_accrual_ords.sql
-- O2C Platform — Revenue Accrual: ORDS module (oc.accrual)
--
-- Base path: /oc/accrual/   (full URL: <ords>/<schema>/oc/accrual/...)
-- Full rebuild (DELETE_MODULE first), consistent with oc.milestone.
--
-- Endpoints
--   GET    projects                                  list project headers
--   GET    projects/:id/resources                    resource lines for a project
--   POST   projects/:id/resources                    add resource allocation
--   PUT    resources/:id                             update resource allocation
--   DELETE resources/:id                             remove resource allocation
--   GET    calendar/:customerId/:countryId/:year/:month  client calendar
--   POST   calendar                                  upsert calendar entry
--   GET    timesheet/:projectId/:year/:month         timesheet headers
--   PUT    timesheet/header/:id                      update monthly header hours
--   GET    timesheet/lines/:headerId                 daily lines
--   PUT    timesheet/lines/:lineId                   update a daily line
--   GET    accruals                                  accrual list (V_OC_ACCRUAL_LIST)
--   GET    accruals/:id                              accrual header
--   GET    accruals/:id/lines                        accrual detail lines
--   POST   accruals                                  create accrual for project+month
--   PUT    accruals/:id                              save draft header
--   POST   accruals/:id/confirm                      confirm accrual
--   GET    accruals/:id/milestones                   milestone snapshot
--   GET    accruals/:id/btg                          balance-to-go
--   PUT    accruals/:id/btg                          upsert BTG + PM confirmation
--
-- NOTE: All write handlers emit their JSON response via HTP.P (not APEX_JSON).
--       APEX is not installed on every target schema (e.g. o2c_uat on SIT);
--       referencing APEX_JSON there makes ORDS reject the handler with a 403
--       ("...function or procedure...not accessible or does not exist"). HTP.P
--       is always available, matching migrations/20_ords_opportunities.sql.
--
-- Depends on: accrual/01-06.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.accrual'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.accrual',
    p_base_path      => '/oc/accrual/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Revenue Accrual & Confirmation module.');
  COMMIT;
END;
/

-- ── GET projects ─────────────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'projects');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT project_id, project_number, project_name, customer_id, customer_name,
             opportunity_id, opportunity_name, order_id, contract_id, revenue_model,
             currency_code,
             TO_CHAR(project_start_date,'YYYY-MM-DD') AS project_start_date,
             TO_CHAR(project_end_date,'YYYY-MM-DD')   AS project_end_date,
             rate_card_id, rate_card_number, status
        FROM v_oc_project_header
       WHERE status = 'Active'
       ORDER BY project_number
    ]');
  COMMIT;
END;
/

-- ── POST projects (create) ───────────────────────────────────
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        INSERT INTO oc_project
          (project_name, customer_id, opportunity_id, order_id, contract_id,
           rate_card_id, revenue_model, currency_code, project_start_date,
           project_end_date, status, created_by)
        VALUES
          (:projectName, :customerId, :opportunityId, :orderId, :contractId,
           :rateCardId, :revenueModel, :currencyCode,
           TO_DATE(:projectStartDate,'YYYY-MM-DD'), TO_DATE(:projectEndDate,'YYYY-MM-DD'),
           NVL(:status,'Active'), NVL(:createdBy,'SYSTEM'))
        RETURNING project_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"projectId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Project number already exists"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── PUT/DELETE projects/:id ──────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'projects/:id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects/:id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_project SET
          project_name       = NVL(:projectName, project_name),
          customer_id        = NVL(:customerId, customer_id),
          opportunity_id     = NVL(:opportunityId, opportunity_id),
          order_id           = NVL(:orderId, order_id),
          contract_id        = NVL(:contractId, contract_id),
          rate_card_id       = NVL(:rateCardId, rate_card_id),
          revenue_model      = NVL(:revenueModel, revenue_model),
          currency_code      = NVL(:currencyCode, currency_code),
          project_start_date = NVL(TO_DATE(:projectStartDate,'YYYY-MM-DD'), project_start_date),
          project_end_date   = NVL(TO_DATE(:projectEndDate,'YYYY-MM-DD'), project_end_date),
          status             = NVL(:status, status),
          updated_by         = NVL(:updatedBy,'SYSTEM'),
          updated_on         = SYSTIMESTAMP
        WHERE project_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Project not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"projectId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects/:id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        DELETE FROM oc_project WHERE project_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Project not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"projectId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 409;
        HTP.P('{"error":"Cannot delete: project is referenced by allocations, timesheets, accruals or revenue calcs"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET projects/:id/resources ───────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'projects/:id/resources');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects/:id/resources', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT allocation_id, resource_number, project_id, employee_name, employee_id,
             org_designation,
             TO_CHAR(allocation_start,'YYYY-MM-DD') AS allocation_start,
             TO_CHAR(allocation_end,'YYYY-MM-DD')   AS allocation_end,
             billing_status, resource_type, country_id, country_name,
             client_role_id, client_role_name, grade, skill,
             corp_cost_per_hr, bill_rate_per_hr, rate_currency,
             billable_hrs_per_day, allocation_pct, status
        FROM v_oc_resource_allocation
       WHERE project_id = :id
       ORDER BY resource_number
    ]');
  COMMIT;
END;
/

-- ── POST projects/:id/resources ──────────────────────────────
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects/:id/resources', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        INSERT INTO oc_resource_allocation
          (project_id, employee_name, employee_id, org_designation, corp_role_id, role_name,
           allocation_start, allocation_end, billing_status, resource_type, country_id,
           client_role_id, client_role_name, grade, skill, corp_cost_per_hr, bill_rate_per_hr,
           rate_currency, billable_hrs_per_day, allocation_pct, status, created_by)
        VALUES
          (:id, :employeeName, :employeeId, :orgDesignation, :corpRoleId, :roleName,
           TO_DATE(:allocationStart,'YYYY-MM-DD'), TO_DATE(:allocationEnd,'YYYY-MM-DD'),
           :billingStatus, :resourceType, :countryId, :clientRoleId, :clientRoleName,
           :grade, :skill, :corpCostPerHr, :billRatePerHr, :rateCurrency,
           NVL(:billableHrsPerDay,8), NVL(:allocationPct,100), 'Active', NVL(:createdBy,'SYSTEM'))
        RETURNING allocation_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"allocationId":' || v_id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── PUT resources/:id ────────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'resources/:id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'resources/:id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_resource_allocation SET
          employee_name    = NVL(:employeeName, employee_name),
          employee_id      = NVL(:employeeId, employee_id),
          org_designation  = NVL(:orgDesignation, org_designation),
          allocation_start = NVL(TO_DATE(:allocationStart,'YYYY-MM-DD'), allocation_start),
          allocation_end   = NVL(TO_DATE(:allocationEnd,'YYYY-MM-DD'), allocation_end),
          billing_status   = NVL(:billingStatus, billing_status),
          resource_type    = NVL(:resourceType, resource_type),
          country_id       = NVL(:countryId, country_id),
          client_role_id   = NVL(:clientRoleId, client_role_id),
          client_role_name = NVL(:clientRoleName, client_role_name),
          grade            = NVL(:grade, grade),
          skill            = NVL(:skill, skill),
          corp_cost_per_hr = NVL(:corpCostPerHr, corp_cost_per_hr),
          bill_rate_per_hr = NVL(:billRatePerHr, bill_rate_per_hr),
          rate_currency    = NVL(:rateCurrency, rate_currency),
          billable_hrs_per_day = NVL(:billableHrsPerDay, billable_hrs_per_day),
          allocation_pct   = NVL(:allocationPct, allocation_pct),
          status           = NVL(:status, status),
          updated_by       = NVL(:updatedBy,'SYSTEM')
        WHERE allocation_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Allocation not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"allocationId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  -- ── DELETE resources/:id ──
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'resources/:id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        DELETE FROM oc_resource_allocation WHERE allocation_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Allocation not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"allocationId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 409;
        HTP.P('{"error":"Cannot delete: resource is referenced by timesheets or accruals"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── POST resources (standalone create; projectId in body) ───
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'resources');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'resources', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        IF :projectId IS NULL THEN
          :status_code := 400;
          HTP.P('{"error":"projectId is required"}');
          RETURN;
        END IF;
        INSERT INTO oc_resource_allocation
          (project_id, employee_name, employee_id, org_designation, corp_role_id, role_name,
           allocation_start, allocation_end, billing_status, resource_type, country_id,
           client_role_id, client_role_name, grade, skill, corp_cost_per_hr, bill_rate_per_hr,
           rate_currency, billable_hrs_per_day, allocation_pct, status, created_by)
        VALUES
          (:projectId, :employeeName, :employeeId, :orgDesignation, :corpRoleId, :roleName,
           TO_DATE(:allocationStart,'YYYY-MM-DD'), TO_DATE(:allocationEnd,'YYYY-MM-DD'),
           :billingStatus, :resourceType, :countryId, :clientRoleId, :clientRoleName,
           :grade, :skill, :corpCostPerHr, :billRatePerHr, :rateCurrency,
           NVL(:billableHrsPerDay,8), NVL(:allocationPct,100), 'Active', NVL(:createdBy,'SYSTEM'))
        RETURNING allocation_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"allocationId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Resource already allocated to this project for that start date"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET calendar/:customerId/:countryId/:year/:month ─────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual',
    p_pattern => 'calendar/:customerId/:countryId/:year/:month');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual',
    p_pattern => 'calendar/:customerId/:countryId/:year/:month', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT calendar_id, customer_id, opportunity_id, country_id,
             cal_month, cal_year, TO_CHAR(cal_date,'YYYY-MM-DD') AS cal_date,
             day_of_week, is_workday, description
        FROM oc_client_calendar
       WHERE customer_id = :customerId AND country_id = :countryId
         AND cal_year = :year AND cal_month = :month
       ORDER BY cal_date
    ]');
  COMMIT;
END;
/

-- ── POST calendar (upsert one date) ──────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'calendar');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'calendar', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_date DATE := TO_DATE(:calDate,'YYYY-MM-DD');
      BEGIN
        MERGE INTO oc_client_calendar t
        USING (SELECT :customerId AS cid, :countryId AS coid, v_date AS cdate FROM dual) s
        ON (t.customer_id = s.cid AND t.country_id = s.coid AND t.cal_date = s.cdate)
        WHEN MATCHED THEN UPDATE SET
          is_workday = NVL(:isWorkday, t.is_workday),
          description = :description,
          opportunity_id = :opportunityId,
          updated_by = NVL(:updatedBy,'SYSTEM')
        WHEN NOT MATCHED THEN INSERT
          (customer_id, opportunity_id, country_id, cal_month, cal_year, cal_date,
           is_workday, description, created_by)
        VALUES
          (:customerId, :opportunityId, :countryId,
           EXTRACT(MONTH FROM v_date), EXTRACT(YEAR FROM v_date), v_date,
           NVL(:isWorkday,'Y'), :description, NVL(:createdBy,'SYSTEM'));
        COMMIT; :status_code := 200;
        HTP.P('{"status":"ok"}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET timesheet/:projectId/:year/:month ────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/:projectId/:year/:month');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/:projectId/:year/:month', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ts_header_id, project_id, allocation_id, employee_id, employee_name,
             billing_status, period_year, period_month, working_days, cap_type, cap_hours,
             leave_hours, billable_hours, non_billable_hours, total_hours, client_role,
             bill_rate_per_hr, revenue, status
        FROM oc_timesheet_header
       WHERE project_id = :projectId AND period_year = :year AND period_month = :month
       ORDER BY employee_name
    ]');
  COMMIT;
END;
/

-- ── PUT timesheet/header/:id ─────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/header/:id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/header/:id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_timesheet_header SET
          working_days       = NVL(:workingDays, working_days),
          cap_type           = NVL(:capType, cap_type),
          cap_hours          = NVL(:capHours, cap_hours),
          leave_hours        = NVL(:leaveHours, leave_hours),
          billable_hours     = NVL(:billableHours, billable_hours),
          non_billable_hours = NVL(:nonBillableHours, non_billable_hours),
          bill_rate_per_hr   = NVL(:billRatePerHr, bill_rate_per_hr),
          status             = NVL(:status, status),
          updated_by         = NVL(:updatedBy,'SYSTEM')
        WHERE ts_header_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Timesheet header not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"tsHeaderId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── POST timesheet (create monthly header) ──────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        INSERT INTO oc_timesheet_header
          (project_id, allocation_id, employee_id, employee_name, billing_status,
           period_year, period_month, working_days, cap_type, cap_hours, leave_hours,
           billable_hours, non_billable_hours, client_role, bill_rate_per_hr, status, created_by)
        VALUES
          (:projectId, :allocationId, :employeeId, :employeeName, :billingStatus,
           :periodYear, :periodMonth, :workingDays, :capType, :capHours, NVL(:leaveHours,0),
           NVL(:billableHours,0), NVL(:nonBillableHours,0), :clientRole, :billRatePerHr,
           'Draft', NVL(:createdBy,'SYSTEM'))
        RETURNING ts_header_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"tsHeaderId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Timesheet already exists for this resource and period"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET / POST timesheet/lines/:headerId ─────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:headerId');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:headerId', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ts_line_id, ts_header_id, TO_CHAR(entry_date,'YYYY-MM-DD') AS entry_date,
             billable_hours, non_billable_hours, is_leave, remarks
        FROM oc_timesheet_line
       WHERE ts_header_id = :headerId
       ORDER BY entry_date
    ]');
  -- Create a daily line under a header (rollup trigger updates header totals).
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:headerId', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        INSERT INTO oc_timesheet_line
          (ts_header_id, entry_date, billable_hours, non_billable_hours, is_leave, remarks, created_by)
        VALUES
          (:headerId, TO_DATE(:entryDate,'YYYY-MM-DD'), NVL(:billableHours,0),
           NVL(:nonBillableHours,0), NVL(:isLeave,'N'), :remarks, NVL(:createdBy,'SYSTEM'))
        RETURNING ts_line_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"tsLineId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"A line for this date already exists"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── PUT timesheet/lines/:lineId/update ───────────────────────
-- NOTE: distinct pattern from GET 'timesheet/lines/:headerId'. Two templates
-- with the same URI shape (timesheet/lines/{x}) collide and make ORDS fail to
-- route the whole module, so the single-line update uses a '/update' suffix.
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:lineId/update');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:lineId/update', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_timesheet_line SET
          billable_hours     = NVL(:billableHours, billable_hours),
          non_billable_hours = NVL(:nonBillableHours, non_billable_hours),
          is_leave           = NVL(:isLeave, is_leave),
          remarks            = :remarks,
          updated_by         = NVL(:updatedBy,'SYSTEM')
        WHERE ts_line_id = :lineId;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Timesheet line not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"tsLineId":' || :lineId || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET accruals (list) ──────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT accrual_id, project_number, project_name, customer_name, opportunity_name,
             revenue_model, contract_number, currency_code, status, period_label,
             period_year, period_month, total_calc_revenue, total_milestone_revenue
        FROM v_oc_accrual_list
       ORDER BY period_year DESC, period_month DESC, project_number
    ]');
  -- ── POST accruals (create header for project+month) ──
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE
        v_id NUMBER; v_yr NUMBER := :periodYear; v_mo NUMBER := :periodMonth;
        v_label VARCHAR2(10);
        v_h v_oc_project_header%ROWTYPE;
      BEGIN
        SELECT * INTO v_h FROM v_oc_project_header WHERE project_id = :projectId;
        v_label := INITCAP(TO_CHAR(TO_DATE(v_mo,'MM'),'Mon')) || '-' || v_yr;
        INSERT INTO oc_accrual_header
          (project_id, rate_card_id, customer_name, contract_number, period_year, period_month,
           period_label, revenue_model, currency_code, status, created_by)
        VALUES
          (:projectId, v_h.rate_card_id, v_h.customer_name, v_h.contract_id, v_yr, v_mo,
           v_label, v_h.revenue_model, v_h.currency_code, 'Draft', NVL(:createdBy,'SYSTEM'))
        RETURNING accrual_id INTO v_id;
        COMMIT; :status_code := 201;
        HTP.P('{"accrualId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Accrual already exists for this project and month"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET/PUT accruals/:id ─────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT a.accrual_id, a.project_id, p.project_number, p.project_name,
             a.customer_name, o.opportunity_name, a.contract_number, a.period_year,
             a.period_month, a.period_label, a.revenue_model, a.currency_code,
             a.revenue_source, a.total_calc_revenue, a.total_milestone_revenue,
             a.total_resources, a.status, a.confirmed_by,
             TO_CHAR(a.confirmed_on,'YYYY-MM-DD"T"HH24:MI:SS') AS confirmed_on
        FROM oc_accrual_header a
        JOIN oc_project p ON p.project_id = a.project_id
        LEFT JOIN oc_opportunities_master o ON o.opportunity_id = p.opportunity_id
       WHERE a.accrual_id = :id
    ]');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_accrual_header SET
          revenue_source          = NVL(:revenueSource, revenue_source),
          total_calc_revenue      = NVL(:totalCalcRevenue, total_calc_revenue),
          total_milestone_revenue = NVL(:totalMilestoneRevenue, total_milestone_revenue),
          total_resources         = NVL(:totalResources, total_resources),
          updated_by              = NVL(:updatedBy,'SYSTEM')
        WHERE accrual_id = :id AND status = 'Draft';
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Accrual not found or already confirmed"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET accruals/:id/lines ───────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/lines');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/lines', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT accrual_line_id, accrual_id, allocation_id, employee_id, employee_name,
             billing_status, cap_type, cap_hours, total_ts_hours, billable_hours,
             non_billable_hours, client_role, country, bill_rate_per_hr,
             calculated_revenue, volume_tier, effective_rate, volume_revenue, pq_revenue
        FROM v_oc_accrual_detail
       WHERE accrual_id = :id
       ORDER BY employee_name
    ]');
  COMMIT;
END;
/

-- ── POST accruals/:id/confirm ────────────────────────────────
-- Recomputes T&M-style line revenue (billable x rate) and rolls up to
-- the header, then locks the accrual. Volume / Milestone / Capacity
-- specific overrides are applied in oc_accrual_line before confirm.
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/confirm');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/confirm', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_total NUMBER(18,2);
      BEGIN
        -- Default calculated_revenue for lines that don't already carry a
        -- model-specific override (volume_revenue / pq_revenue).
        UPDATE oc_accrual_line
           SET calculated_revenue =
                 COALESCE(volume_revenue, pq_revenue,
                          NVL(billable_hours,0) * NVL(bill_rate_per_hr,0))
         WHERE accrual_id = :id;
        SELECT NVL(SUM(calculated_revenue),0) INTO v_total
          FROM oc_accrual_line WHERE accrual_id = :id;
        UPDATE oc_accrual_header
           SET total_calc_revenue = v_total,
               status       = 'Confirmed',
               confirmed_by = NVL(:confirmedBy,'SYSTEM'),
               confirmed_on = SYSTIMESTAMP,
               updated_by   = NVL(:confirmedBy,'SYSTEM')
         WHERE accrual_id = :id AND status = 'Draft';
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Accrual not found or already confirmed"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || :id || ',"totalCalcRevenue":' || v_total || ',"status":"Confirmed"}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET accruals/:id/milestones ──────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/milestones');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/milestones', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT snap_id, accrual_id, milestone_id, milestone_name,
             TO_CHAR(due_date,'YYYY-MM-DD') AS due_date, amount, is_billed
        FROM oc_accrual_milestone_snap
       WHERE accrual_id = :id
       ORDER BY due_date
    ]');
  COMMIT;
END;
/

-- ── GET/PUT accruals/:id/btg ─────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/btg');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/btg', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT btg_id, accrual_id, total_effort_hrs, effort_to_go_hrs, pm_confirmation_note,
             confirmed_by, TO_CHAR(confirmed_on,'YYYY-MM-DD"T"HH24:MI:SS') AS confirmed_on
        FROM oc_accrual_btg
       WHERE accrual_id = :id
    ]');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/btg', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        MERGE INTO oc_accrual_btg t
        USING (SELECT :id AS aid FROM dual) s ON (t.accrual_id = s.aid)
        WHEN MATCHED THEN UPDATE SET
          total_effort_hrs     = NVL(:totalEffortHrs, t.total_effort_hrs),
          effort_to_go_hrs     = NVL(:effortToGoHrs, t.effort_to_go_hrs),
          pm_confirmation_note = :pmConfirmationNote,
          confirmed_by         = :confirmedBy,
          confirmed_on         = CASE WHEN :confirmedBy IS NULL THEN t.confirmed_on ELSE SYSTIMESTAMP END,
          updated_by           = NVL(:confirmedBy,'SYSTEM')
        WHEN NOT MATCHED THEN INSERT
          (accrual_id, total_effort_hrs, effort_to_go_hrs, pm_confirmation_note,
           confirmed_by, confirmed_on, created_by)
        VALUES
          (:id, NVL(:totalEffortHrs,0), NVL(:effortToGoHrs,0), :pmConfirmationNote,
           :confirmedBy, CASE WHEN :confirmedBy IS NULL THEN NULL ELSE SYSTIMESTAMP END,
           NVL(:confirmedBy,'SYSTEM'));
        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── ORDS-enable the accrual read views for VBCS auto-REST ────
DECLARE
  PROCEDURE enable_obj(p_object VARCHAR2, p_alias VARCHAR2, p_type VARCHAR2 DEFAULT 'VIEW') IS
  BEGIN
    ORDS.ENABLE_OBJECT(
      p_enabled => TRUE, p_schema => SYS_CONTEXT('USERENV','CURRENT_USER'),
      p_object => p_object, p_object_type => p_type, p_object_alias => p_alias,
      p_auto_rest_auth => FALSE);
  END;
BEGIN
  enable_obj('V_OC_PROJECT_HEADER',     'v_oc_project_header');
  enable_obj('V_OC_RESOURCE_ALLOCATION','v_oc_resource_allocation');
  enable_obj('V_OC_ACCRUAL_LIST',       'v_oc_accrual_list');
  enable_obj('V_OC_ACCRUAL_DETAIL',     'v_oc_accrual_detail');
  COMMIT;
END;
/

PROMPT
PROMPT ============================================================
PROMPT accrual/07_accrual_ords complete.  Module: oc.accrual
PROMPT ============================================================


-- ============================================================
-- SOURCE: migrations/35_resource_import_handler.sql  [POST /oc/accrual/projects/:id/resources/import — must follow the oc.accrual rebuild above]
-- ============================================================
--==============================================================
-- scripts/migrations/35_resource_import_handler.sql
-- O2C Platform — RitePulse resource import handler
--
-- POST /oc/accrual/projects/:id/resources/import
--   :id  = oc_project.project_id (numeric PK)
--   body = one RitePulse resource_allocation_line_item (camelCased)
--
-- Accepts the RitePulse-shaped fields by NAME and resolves everything from
-- the O2C masters, per the agreed mapping (docs/ritepulse_resource_sync_mapping.md):
--   * org_designation   = roleName
--   * country_id        ← oc_country (by name)
--   * corp_role_id      ← oc_corp_role_master (by role_name + grade)
--   * corp_cost_per_hr  ← oc_corp_rate_master (role_id + country_id + currency,
--                         Active, effective today); fallback = body corpCostApi
--   * bill_rate_per_hr  ← project's rate card: oc_rc_labor_line (role_name+country)
--                         uom_bill_rate / billable_hours  (override then global),
--                         mirroring features/.../08_ords_est_rc_bill_rate_lookup.sql
--   * billing_status / resource_type — normalized to the table's allowed casing
--
-- HTP.P responses (APEX-free). Idempotent: DEFINE_HANDLER replaces in place.
-- Depends on: accrual/02_resource_allocation, models/estimation/01_master_tables,
--             core rate-card + billable-hours tables, migrations/20 (rate_card_id).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'projects/:id/resources/import');
  EXCEPTION WHEN OTHERS THEN NULL; END;

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.accrual',
    p_pattern       => 'projects/:id/resources/import',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  v_body        CLOB          := :body_text;
  v_proj        NUMBER        := :id;
  v_emp_name    VARCHAR2(200) := JSON_VALUE(v_body, '$.employeeName');
  v_emp_id      VARCHAR2(100) := JSON_VALUE(v_body, '$.employeeId');
  v_role_name   VARCHAR2(200) := JSON_VALUE(v_body, '$.roleName');
  v_grade       VARCHAR2(50)  := JSON_VALUE(v_body, '$.grade');
  v_skill       VARCHAR2(400) := JSON_VALUE(v_body, '$.skill');
  v_country_nm  VARCHAR2(100) := JSON_VALUE(v_body, '$.country');
  v_currency    VARCHAR2(10)  := JSON_VALUE(v_body, '$.currency');
  v_billing_raw VARCHAR2(40)  := JSON_VALUE(v_body, '$.billingStatus');
  v_restype_raw VARCHAR2(40)  := JSON_VALUE(v_body, '$.resourceType');
  v_start       VARCHAR2(10)  := JSON_VALUE(v_body, '$.allocationStart');
  v_end         VARCHAR2(10)  := JSON_VALUE(v_body, '$.allocationEnd');
  v_hrs_day     NUMBER        := TO_NUMBER(JSON_VALUE(v_body, '$.billableHrsPerDay'));
  v_alloc_pct   NUMBER        := TO_NUMBER(JSON_VALUE(v_body, '$.allocationPct'));
  v_corp_api    NUMBER        := TO_NUMBER(JSON_VALUE(v_body, '$.corpCostApi'));
  v_client_role_in VARCHAR2(200) := JSON_VALUE(v_body, '$.clientRole');
  v_by          VARCHAR2(100) := NVL(JSON_VALUE(v_body, '$.createdBy'), 'RITEPULSE');

  v_billing     VARCHAR2(20);
  v_restype     VARCHAR2(20);
  v_country_id  NUMBER;
  v_corp_role   NUMBER;
  v_corp_cost   NUMBER;
  v_rc_id       NUMBER;
  v_bill_rate   NUMBER;
  v_est_id          NUMBER;
  v_rls_client_role VARCHAR2(200);
  v_client_role     VARCHAR2(200);
  v_match           VARCHAR2(200);
  v_id          NUMBER;
BEGIN
  -- Normalize enums to the table's allowed casing
  v_billing := CASE LOWER(v_billing_raw)
                 WHEN 'billable' THEN 'Billable'
                 WHEN 'non_billable' THEN 'Non-Billable'
                 WHEN 'non-billable' THEN 'Non-Billable'
                 ELSE INITCAP(v_billing_raw) END;
  v_restype := CASE LOWER(v_restype_raw)
                 WHEN 'employee' THEN 'Employee'
                 WHEN 'contractor' THEN 'Contractor'
                 ELSE INITCAP(v_restype_raw) END;

  -- country name -> id
  BEGIN
    SELECT country_id INTO v_country_id
      FROM oc_country WHERE UPPER(country_name) = UPPER(v_country_nm) AND ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_country_id := NULL; END;

  -- corp role (by name + grade)
  BEGIN
    SELECT role_id INTO v_corp_role
      FROM oc_corp_role_master
     WHERE UPPER(role_name) = UPPER(v_role_name)
       AND UPPER(grade)     = UPPER(v_grade) AND ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_corp_role := NULL; END;

  -- bill rate, corp cost and client role come from the project's ESTIMATION
  -- (RLS line), matched by client role. Option A: the latest/Approved estimation
  -- on the project's rate card. RitePulse supplies only the actuals (hours).
  -- Match key = RitePulse client_role when present, else its role_name.
  v_match := NVL(v_client_role_in, v_role_name);

  BEGIN
    SELECT rate_card_id INTO v_rc_id FROM oc_project WHERE project_id = v_proj;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_rc_id := NULL; END;

  IF v_rc_id IS NOT NULL THEN
    BEGIN
      SELECT estimation_id INTO v_est_id FROM (
        SELECT estimation_id FROM oc_estimation
         WHERE rate_card_id = v_rc_id
         ORDER BY CASE WHEN status = 'Approved' THEN 0 ELSE 1 END,
                  CASE WHEN is_latest = 'Y' THEN 0 ELSE 1 END,
                  estimation_id DESC
      ) WHERE ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN v_est_id := NULL; END;
  END IF;

  IF v_est_id IS NOT NULL THEN
    BEGIN
      SELECT erls.bill_rate_per_hr, erls.corp_rate_per_hr, crm.role_name
        INTO v_bill_rate, v_corp_cost, v_rls_client_role
        FROM oc_est_rls_line erls
        LEFT JOIN oc_corp_role_master crm ON crm.role_id = erls.client_role_id
       WHERE erls.estimation_id = v_est_id
         AND ( UPPER(crm.role_name)   = UPPER(v_match)
            OR UPPER(erls.role_name)  = UPPER(v_match) )
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN NULL; END;
  END IF;

  -- Fallbacks when the estimation has no matching RLS line.
  IF v_corp_cost IS NULL THEN v_corp_cost := v_corp_api; END IF;
  v_client_role := NVL(v_rls_client_role, v_match);

  -- Upsert on the natural key (project_id, employee_id, allocation_start) so
  -- re-running "Get Resources" refreshes existing rows instead of failing on
  -- the unique constraint.
  UPDATE oc_resource_allocation
     SET employee_name        = v_emp_name,
         org_designation      = v_role_name,
         corp_role_id         = v_corp_role,
         role_name            = v_role_name,
         allocation_end       = TO_DATE(v_end,'YYYY-MM-DD'),
         billing_status       = v_billing,
         resource_type        = v_restype,
         country_id           = v_country_id,
         client_role_name     = v_client_role,
         grade                = v_grade,
         skill                = v_skill,
         corp_cost_per_hr     = v_corp_cost,
         bill_rate_per_hr     = v_bill_rate,
         rate_currency        = v_currency,
         billable_hrs_per_day = NVL(v_hrs_day,8),
         allocation_pct       = NVL(v_alloc_pct,100),
         updated_by           = v_by,
         updated_on           = SYSTIMESTAMP
   WHERE project_id       = v_proj
     AND employee_id      = v_emp_id
     AND allocation_start = TO_DATE(v_start,'YYYY-MM-DD');

  IF SQL%ROWCOUNT = 0 THEN
    INSERT INTO oc_resource_allocation
      (project_id, employee_name, employee_id, org_designation, corp_role_id, role_name,
       allocation_start, allocation_end, billing_status, resource_type, country_id,
       client_role_id, client_role_name, grade, skill, corp_cost_per_hr, bill_rate_per_hr,
       rate_currency, billable_hrs_per_day, allocation_pct, status, created_by)
    VALUES
      (v_proj, v_emp_name, v_emp_id, v_role_name, v_corp_role, v_role_name,
       TO_DATE(v_start,'YYYY-MM-DD'), TO_DATE(v_end,'YYYY-MM-DD'), v_billing, v_restype, v_country_id,
       NULL, v_client_role, v_grade, v_skill, v_corp_cost, v_bill_rate,
       v_currency, NVL(v_hrs_day,8), NVL(v_alloc_pct,100), 'Active', v_by)
    RETURNING allocation_id INTO v_id;
    :status_code := 201;
  ELSE
    SELECT allocation_id INTO v_id
      FROM oc_resource_allocation
     WHERE project_id = v_proj AND employee_id = v_emp_id
       AND allocation_start = TO_DATE(v_start,'YYYY-MM-DD');
    :status_code := 200;
  END IF;
  COMMIT;
  HTP.P('{"allocationId":' || v_id ||
        ',"corpCostPerHr":' || NVL(TO_CHAR(v_corp_cost),'null') ||
        ',"billRatePerHr":' || NVL(TO_CHAR(v_bill_rate),'null') || '}');
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM, CHR(34), CHR(92)||CHR(34)) || '"}');
END;]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST projects/:id/resources/import handler defined.');
END;
/

PROMPT
PROMPT ============================================================
PROMPT 35_resource_import_handler.sql complete.
PROMPT   POST /oc/accrual/projects/:id/resources/import
PROMPT ============================================================


-- ============================================================
-- SOURCE: migrations/32_opportunity_code.sql  [ORDS: oc.masters/oc.lov opportunity GET/POST/PUT/DELETE, APEX-free + opportunity_code + customer_id filter]
-- ============================================================
-- ============================================================
-- [4/5] ORDS — expose OPPORTUNITY_CODE in GET handlers
-- ============================================================
PROMPT
PROMPT [4/5] ORDS — add opportunity_code to GET handlers
PROMPT

-- Ensure the oc.masters opportunity templates exist, ONCE, before any handler.
-- (They are normally created by core masters / migrations 05 & 20.) Defining a
-- template after its handlers are attached can orphan them — so we never call
-- DEFINE_TEMPLATE again below; every handler is attached after this block.
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'opportunities'); EXCEPTION WHEN OTHERS THEN NULL; END;
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'opportunities/:opportunity_id'); EXCEPTION WHEN OTHERS THEN NULL; END;
  COMMIT;
END;
/

-- GET /oc/masters/opportunities
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'opportunities',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source         => q'[
SELECT opportunity_id, opportunity_code, opportunity_name, client_id, status, rate_card_id,
       created_by, created_on, updated_by, updated_on
  FROM oc_opportunities_master
 ORDER BY created_on DESC]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('  GET oc.masters/opportunities updated.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('  GET oc.masters/opportunities error: ' || SQLERRM);
END;
/

-- GET /oc/lov/opportunities  (optionally filtered by :customer_id)
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.lov',
    p_pattern        => 'opportunities',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_source         => q'[
SELECT
  o.opportunity_id,
  o.opportunity_code,
  o.opportunity_name,
  o.client_id,
  c.customer_name  AS client_name,
  o.status
FROM oc_opportunities_master o
JOIN oc_customer c ON c.customer_id = o.client_id
WHERE o.status NOT IN ('Cancelled', 'Lost')
  AND (:customer_id IS NULL OR o.client_id = :customer_id)
ORDER BY o.opportunity_name]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('  GET oc.lov/opportunities updated.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('  GET oc.lov/opportunities error: ' || SQLERRM);
END;
/

-- ============================================================
-- [4b/5] ORDS — APEX-free POST/PUT/DELETE for oc.masters/opportunities
--   Some schemas (e.g. o2c_uat) still have the original APEX_JSON-based
--   write handlers, which fail with "...function or procedure...not
--   accessible..." because APEX isn't installed. Re-define them with HTP.P
--   so Opportunity Master create/update/delete works everywhere.
-- ============================================================
PROMPT
PROMPT [4b/5] ORDS — APEX-free opportunity write handlers
PROMPT

-- POST /oc/masters/opportunities  (template already ensured above)
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.masters', p_pattern => 'opportunities', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  v_body CLOB          := :body_text;
  v_name VARCHAR2(200) := TRIM(JSON_VALUE(v_body, '$.opportunityName'));
  v_cid  NUMBER        := TO_NUMBER(JSON_VALUE(v_body, '$.clientId'));
  v_st   VARCHAR2(20)  := NVL(JSON_VALUE(v_body, '$.status'), 'Open');
  v_by   VARCHAR2(100) := NVL(JSON_VALUE(v_body, '$.createdBy'), 'SYSTEM');
  v_id   NUMBER;
BEGIN
  IF v_name IS NULL THEN
    :status_code := 400; HTP.P('{"error":"opportunityName is required"}'); RETURN;
  END IF;
  IF v_cid IS NULL THEN
    :status_code := 400; HTP.P('{"error":"clientId is required"}'); RETURN;
  END IF;
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  VALUES (v_name, v_cid, v_st, v_by, SYSTIMESTAMP)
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
  DBMS_OUTPUT.PUT_LINE('  POST oc.masters/opportunities updated (APEX-free).');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('  POST oc.masters/opportunities error: ' || SQLERRM);
END;
/

-- PUT / DELETE /oc/masters/opportunities/:opportunity_id  (template already ensured above)
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.masters', p_pattern => 'opportunities/:opportunity_id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  v_body CLOB          := :body_text;
  v_id   NUMBER        := :opportunity_id;
  v_name VARCHAR2(200) := TRIM(JSON_VALUE(v_body, '$.opportunityName'));
  v_cid  NUMBER        := TO_NUMBER(JSON_VALUE(v_body, '$.clientId'));
  v_st   VARCHAR2(20)  := JSON_VALUE(v_body, '$.status');
  v_by   VARCHAR2(100) := NVL(JSON_VALUE(v_body, '$.updatedBy'), 'SYSTEM');
BEGIN
  UPDATE oc_opportunities_master
     SET opportunity_name = NVL(v_name, opportunity_name),
         client_id        = NVL(v_cid,  client_id),
         status           = NVL(v_st,   status),
         updated_by       = v_by,
         updated_on       = SYSTIMESTAMP
   WHERE opportunity_id   = v_id;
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

  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.masters', p_pattern => 'opportunities/:opportunity_id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
DECLARE
  v_id        NUMBER := :opportunity_id;
  l_rc_count  NUMBER := 0;
  l_est_count NUMBER := 0;
BEGIN
  SELECT COUNT(*) INTO l_rc_count  FROM oc_rate_card  WHERE opportunity_id = v_id;
  SELECT COUNT(*) INTO l_est_count FROM oc_estimation WHERE opportunity_id = v_id;
  IF l_rc_count > 0 OR l_est_count > 0 THEN
    :status_code := 409;
    HTP.P('{"error":"Cannot delete — referenced by ' || l_rc_count ||
          ' rate card(s) and ' || l_est_count || ' estimation(s)."}');
    RETURN;
  END IF;
  DELETE FROM oc_opportunities_master WHERE opportunity_id = v_id;
  IF SQL%ROWCOUNT = 0 THEN
    ROLLBACK; :status_code := 404; HTP.P('{"error":"Opportunity not found"}'); RETURN;
  END IF;
  COMMIT;
  :status_code := 200;
  HTP.P('{"opportunityId":' || v_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, CHR(34), CHR(92)||CHR(34)) || '"}');
END;]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('  PUT/DELETE oc.masters/opportunities/:id updated (APEX-free).');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('  PUT/DELETE oc.masters/opportunities/:id error: ' || SQLERRM);
END;
/


-- ============================================================
-- SOURCE: migrations/37_timesheet_import_handlers.sql  [POST timesheet/import + timesheet/lines/import/:headerId — must follow the oc.accrual rebuild above]
-- (appended 2026-06-26 — session sync)
-- ============================================================
--==============================================================
-- scripts/migrations/37_timesheet_import_handlers.sql
-- O2C Platform — RitePulse timesheet import handlers
--
--   POST /oc/accrual/timesheet/import
--        body: projectId, employeeId, employeeName, billingStatus,
--              periodYear, periodMonth, billRatePerHr,
--              billableHours, nonBillableHours, leaveHours, createdBy
--        Upserts OC_TIMESHEET_HEADER on (project_id, allocation_id,
--        period_year, period_month). allocation_id is resolved from
--        OC_RESOURCE_ALLOCATION by (project_id, employee_id) — so the
--        employee must already be allocated (run "Get Resources" first).
--
--   POST /oc/accrual/timesheet/lines/import/:headerId
--        body: entryDate, billableHours, nonBillableHours, isLeave,
--              remarks, createdBy
--        Upserts OC_TIMESHEET_LINE on (ts_header_id, entry_date). The
--        existing rollup trigger recomputes header billable/non-billable.
--
-- APEX-free (HTP.P). Idempotent. Run as the ORDS-enabled schema.
-- Depends on: accrual/04_timesheet, accrual/02_resource_allocation, 07 (module).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- ── POST timesheet/import  (header upsert) ───────────────────
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/import'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/import', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  v_body   CLOB          := :body_text;
  v_proj   NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.projectId'));
  v_emp_id VARCHAR2(50)  := JSON_VALUE(v_body,'$.employeeId');
  v_emp_nm VARCHAR2(200) := JSON_VALUE(v_body,'$.employeeName');
  v_braw   VARCHAR2(40)  := JSON_VALUE(v_body,'$.billingStatus');
  v_yr     NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.periodYear'));
  v_mo     NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.periodMonth'));
  v_rate   NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.billRatePerHr'));
  v_bhrs   NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.billableHours'));
  v_nbhrs  NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.nonBillableHours'));
  v_lv     NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.leaveHours'));
  v_by     VARCHAR2(100) := NVL(JSON_VALUE(v_body,'$.createdBy'),'RITEPULSE');
  v_billing VARCHAR2(20);
  v_alloc  NUMBER;
  v_role   VARCHAR2(120);
  v_hpd    NUMBER;
  v_rc_id    NUMBER;
  v_est_id   NUMBER;
  v_rls_bill NUMBER;
  v_rls_role VARCHAR2(200);
  v_id     NUMBER;
BEGIN
  v_billing := CASE LOWER(v_braw)
                 WHEN 'billable' THEN 'Billable'
                 WHEN 'non_billable' THEN 'Non-Billable'
                 WHEN 'non-billable' THEN 'Non-Billable'
                 ELSE 'Billable' END;

  -- Resolve the resource allocation (for allocation_id) and pull the client role
  -- + billable hours/day from it — RitePulse's timesheet feed has neither.
  BEGIN
    SELECT allocation_id, client_role_name, billable_hrs_per_day
      INTO v_alloc, v_role, v_hpd
    FROM (
      SELECT allocation_id, client_role_name, billable_hrs_per_day
        FROM oc_resource_allocation
       WHERE project_id = v_proj AND employee_id = v_emp_id
       ORDER BY allocation_id DESC
    ) WHERE ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_alloc := NULL; END;

  IF v_alloc IS NULL THEN
    :status_code := 400;
    HTP.P('{"error":"No resource allocation for employee ' || v_emp_id || ' — run Get Resources first"}');
    RETURN;
  END IF;

  -- Bill rate from the rate card (labor line, then estimation), matched by the
  -- resource's client role + country; rate card linked via project client +
  -- opportunity (best version). Falls back to the RitePulse rate. [migrations/43]
  BEGIN
    SELECT rate_card_id INTO v_rc_id FROM (
      SELECT rc.rate_card_id
        FROM oc_resource_allocation ra
        JOIN oc_project p   ON p.project_id = ra.project_id
        JOIN oc_rate_card rc ON rc.client_id = p.customer_id
                            AND rc.opportunity_id = p.opportunity_id
       WHERE ra.allocation_id = v_alloc
       ORDER BY CASE WHEN rc.status='Approved' THEN 0 ELSE 1 END, rc.version_no DESC
    ) WHERE ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_rc_id := NULL; END;

  v_rls_bill := NULL;
  IF v_rc_id IS NOT NULL THEN
    BEGIN
      SELECT bill_rate_per_hour INTO v_rls_bill FROM (
        SELECT ll.bill_rate_per_hour
          FROM oc_rc_labor_line ll
          JOIN oc_country ct ON ct.country_name = ll.country
          JOIN oc_resource_allocation ra ON ra.allocation_id = v_alloc
         WHERE ll.rate_card_id = v_rc_id
           AND ct.country_id = ra.country_id
           AND ( ll.role_catalogue_id = ra.client_role_id
              OR UPPER(ll.role_name) = UPPER(ra.client_role_name) )
           AND ll.bill_rate_per_hour IS NOT NULL
         ORDER BY ll.effective_start_date DESC NULLS LAST, ll.line_no DESC
      ) WHERE ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN v_rls_bill := NULL; END;

    IF v_rls_bill IS NULL THEN
      BEGIN
        SELECT bill_rate_per_hr INTO v_rls_bill FROM (
          SELECT rls.bill_rate_per_hr
            FROM oc_estimation e
            JOIN oc_est_rls_line rls ON rls.estimation_id = e.estimation_id
            JOIN oc_resource_allocation ra ON ra.allocation_id = v_alloc
           WHERE e.rate_card_id = v_rc_id
             AND rls.country_id = ra.country_id
             AND ( rls.client_role_id = ra.client_role_id
                OR UPPER(rls.role_name) = UPPER(ra.client_role_name) )
             AND rls.bill_rate_per_hr IS NOT NULL
           ORDER BY CASE WHEN e.status='Approved' THEN 0 ELSE 1 END,
                    CASE WHEN e.is_latest='Y' THEN 0 ELSE 1 END,
                    e.estimation_id DESC
        ) WHERE ROWNUM = 1;
      EXCEPTION WHEN NO_DATA_FOUND THEN v_rls_bill := NULL; END;
    END IF;
  END IF;
  v_rate := NVL(v_rls_bill, v_rate);

  UPDATE oc_timesheet_header
     SET employee_name      = v_emp_nm,
         billing_status     = v_billing,
         bill_rate_per_hr   = v_rate,
         client_role        = v_role,
         billable_hours     = NVL(v_bhrs,0),
         non_billable_hours = NVL(v_nbhrs,0),
         leave_hours        = NVL(v_lv,0),
         updated_by         = v_by,
         updated_on         = SYSTIMESTAMP
   WHERE project_id  = v_proj AND allocation_id = v_alloc
     AND period_year = v_yr   AND period_month  = v_mo;

  IF SQL%ROWCOUNT = 0 THEN
    INSERT INTO oc_timesheet_header
      (project_id, allocation_id, employee_id, employee_name, billing_status,
       period_year, period_month, leave_hours, billable_hours, non_billable_hours,
       bill_rate_per_hr, client_role, status, created_by)
    VALUES
      (v_proj, v_alloc, v_emp_id, v_emp_nm, v_billing,
       v_yr, v_mo, NVL(v_lv,0), NVL(v_bhrs,0), NVL(v_nbhrs,0),
       v_rate, v_role, 'Draft', v_by)
    RETURNING ts_header_id INTO v_id;
    :status_code := 201;
  ELSE
    SELECT ts_header_id INTO v_id FROM oc_timesheet_header
     WHERE project_id=v_proj AND allocation_id=v_alloc
       AND period_year=v_yr AND period_month=v_mo;
    :status_code := 200;
  END IF;
  COMMIT;
  HTP.P('{"tsHeaderId":' || v_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, CHR(34), CHR(92)||CHR(34)) || '"}');
END;]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST timesheet/import handler defined.');
END;
/

-- ── POST timesheet/lines/import/:headerId  (line upsert) ─────
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/import/:headerId'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/import/:headerId', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  v_hdr  NUMBER        := :headerId;
  v_body CLOB          := :body_text;
  v_date VARCHAR2(10)  := JSON_VALUE(v_body,'$.entryDate');
  v_bh   NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.billableHours'));
  v_nbh  NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.nonBillableHours'));
  v_lv   VARCHAR2(1)   := NVL(JSON_VALUE(v_body,'$.isLeave'),'N');
  v_rm   VARCHAR2(500) := JSON_VALUE(v_body,'$.remarks');
  v_by   VARCHAR2(100) := NVL(JSON_VALUE(v_body,'$.createdBy'),'RITEPULSE');
  v_id   NUMBER;
BEGIN
  UPDATE oc_timesheet_line
     SET billable_hours     = NVL(v_bh,0),
         non_billable_hours = NVL(v_nbh,0),
         is_leave           = v_lv,
         remarks            = v_rm,
         updated_by         = v_by,
         updated_on         = SYSTIMESTAMP
   WHERE ts_header_id = v_hdr AND entry_date = TO_DATE(v_date,'YYYY-MM-DD');

  IF SQL%ROWCOUNT = 0 THEN
    INSERT INTO oc_timesheet_line
      (ts_header_id, entry_date, billable_hours, non_billable_hours, is_leave, remarks, created_by)
    VALUES
      (v_hdr, TO_DATE(v_date,'YYYY-MM-DD'), NVL(v_bh,0), NVL(v_nbh,0), v_lv, v_rm, v_by)
    RETURNING ts_line_id INTO v_id;
    :status_code := 201;
  ELSE
    SELECT ts_line_id INTO v_id FROM oc_timesheet_line
     WHERE ts_header_id = v_hdr AND entry_date = TO_DATE(v_date,'YYYY-MM-DD');
    :status_code := 200;
  END IF;
  COMMIT;
  HTP.P('{"tsLineId":' || v_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, CHR(34), CHR(92)||CHR(34)) || '"}');
END;]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST timesheet/lines/import/:headerId handler defined.');
END;
/

PROMPT
PROMPT ============================================================
PROMPT 37_timesheet_import_handlers.sql complete.
PROMPT   POST /oc/accrual/timesheet/import
PROMPT   POST /oc/accrual/timesheet/lines/import/:headerId
PROMPT ============================================================


-- ============================================================
-- SOURCE: migrations/37 — GET timesheet/:projectId/:year/:month re-defined to add LAST_SYNCED_ON
-- (appended 2026-06-27 — session sync)
-- ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/:projectId/:year/:month', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ts_header_id, project_id, allocation_id, employee_id, employee_name,
             billing_status, period_year, period_month, working_days, cap_type, cap_hours,
             leave_hours, billable_hours, non_billable_hours, total_hours, client_role,
             bill_rate_per_hr, revenue, status,
             TO_CHAR(NVL(updated_on, created_on), 'YYYY-MM-DD"T"HH24:MI:SS') AS last_synced_on
        FROM oc_timesheet_header
       WHERE project_id = :projectId AND period_year = :year AND period_month = :month
       ORDER BY employee_name
    ]');
  COMMIT;
END;
/

-- ============================================================
-- SOURCE: migrations/38_country_location_map.sql  [ORDS only]
-- (appended 2026-06-27 — session sync)
-- GET  oc/lov/country-locations              (list + resolved type)
-- PUT  oc/masters/country-locations/:country_id  (upsert mapping)
-- GET  timesheet/:projectId/:year/:month re-defined to add LOCATION_TYPE
--   (last-wins: must follow the LAST_SYNCED_ON definition above).
-- ============================================================
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.lov', p_pattern => 'country-locations');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'country-locations',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT country_id, country_name, country_code, continent, location_type
        FROM v_oc_country_location
       ORDER BY UPPER(country_name)
    ]');
  COMMIT;
END;
/

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'country-locations/:country_id');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.masters', p_pattern => 'country-locations/:country_id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  l_body     CLOB         := :body_text;
  l_type     VARCHAR2(20) := JSON_VALUE(l_body,'$.locationType');
  l_status   VARCHAR2(20) := NVL(JSON_VALUE(l_body,'$.status'),'Active');
  l_by       VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.updatedBy'),'VBCS_USER');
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
    UPDATE SET m.location_type = l_type, m.status = l_status,
               m.updated_by = l_by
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
END;
/

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/:projectId/:year/:month', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ts_header_id, project_id, allocation_id, employee_id, employee_name,
             billing_status, period_year, period_month, working_days, cap_type, cap_hours,
             leave_hours, billable_hours, non_billable_hours, total_hours, client_role,
             bill_rate_per_hr, revenue, status, location_type,
             TO_CHAR(NVL(updated_on, created_on), 'YYYY-MM-DD"T"HH24:MI:SS') AS last_synced_on
        FROM oc_timesheet_header
       WHERE project_id = :projectId AND period_year = :year AND period_month = :month
       ORDER BY employee_name
    ]');
  COMMIT;
END;
/

-- ============================================================
-- SOURCE: migrations/41_timesheet_get_live_cap.sql
-- (appended 2026-06-27 — session sync)
-- GET timesheet re-defined to resolve cap_hours LIVE from the rate card's
-- onsite/offshore caps (NVL: stored cap wins). Fresh install uses oc_rc_info;
-- the migration auto-detects OC_RC_ADDITIONAL_INFO vs OC_RC_INFO. Last-wins:
-- must follow the location_type version above.
-- ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/:projectId/:year/:month', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT h.ts_header_id, h.project_id, h.allocation_id, h.employee_id, h.employee_name,
             h.billing_status, h.period_year, h.period_month, h.working_days, h.cap_type,
             NVL(h.cap_hours,
                 CASE NVL(h.location_type, NVL(m.location_type,'Onsite'))
                   WHEN 'Offshore' THEN ci.capped_hours_offshore
                   ELSE ci.capped_hours_onsite
                 END) AS cap_hours,
             h.leave_hours, h.billable_hours, h.non_billable_hours, h.total_hours, h.client_role,
             h.bill_rate_per_hr, h.revenue, h.status,
             NVL(h.location_type, NVL(m.location_type,'Onsite')) AS location_type,
             TO_CHAR(NVL(h.updated_on, h.created_on), 'YYYY-MM-DD"T"HH24:MI:SS') AS last_synced_on
        FROM oc_timesheet_header h
        LEFT JOIN oc_resource_allocation ra ON ra.allocation_id = h.allocation_id
        LEFT JOIN oc_country_location_map m  ON m.country_id = ra.country_id AND m.status = 'Active'
        LEFT JOIN oc_project p               ON p.project_id = h.project_id
        LEFT JOIN (
          SELECT client_id, opportunity_id, rate_card_id,
                 ROW_NUMBER() OVER (PARTITION BY client_id, opportunity_id
                   ORDER BY CASE WHEN status='Approved' THEN 0 ELSE 1 END, version_no DESC) rn
            FROM oc_rate_card
        ) rc ON rc.client_id = p.customer_id
            AND rc.opportunity_id = p.opportunity_id
            AND rc.rn = 1
        LEFT JOIN oc_rc_info ci              ON ci.rate_card_id = rc.rate_card_id
       WHERE h.project_id = :projectId AND h.period_year = :year AND h.period_month = :month
       ORDER BY h.employee_name
    ]');
  COMMIT;
END;
/

-- ── POST timesheet (create header) — bill rate from rate card [migrations/44] ─
-- Generate Timesheets resolves bill_rate_per_hr from the rate card matched by
-- the resource's client role + country (labor line -> estimation RLS ->
-- caller-supplied rate fallback), same chain as timesheet/import [migrations/43].
-- Last-wins: this is the effective POST timesheet handler.
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE
        v_alloc   NUMBER := :allocationId;
        v_rate    NUMBER := TO_NUMBER(:billRatePerHr);
        v_rc_id   NUMBER;
        v_rc_rate NUMBER;
        v_id      NUMBER;
      BEGIN
        BEGIN
          SELECT rate_card_id INTO v_rc_id FROM (
            SELECT rc.rate_card_id
              FROM oc_resource_allocation ra
              JOIN oc_project p    ON p.project_id = ra.project_id
              JOIN oc_rate_card rc ON rc.client_id = p.customer_id
                                  AND rc.opportunity_id = p.opportunity_id
             WHERE ra.allocation_id = v_alloc
             ORDER BY CASE WHEN rc.status='Approved' THEN 0 ELSE 1 END, rc.version_no DESC
          ) WHERE ROWNUM = 1;
        EXCEPTION WHEN NO_DATA_FOUND THEN v_rc_id := NULL; END;

        IF v_rc_id IS NOT NULL THEN
          BEGIN
            SELECT bill_rate_per_hour INTO v_rc_rate FROM (
              SELECT ll.bill_rate_per_hour
                FROM oc_rc_labor_line ll
                JOIN oc_country ct ON ct.country_name = ll.country
                JOIN oc_resource_allocation ra ON ra.allocation_id = v_alloc
               WHERE ll.rate_card_id = v_rc_id
                 AND ct.country_id = ra.country_id
                 AND ( ll.role_catalogue_id = ra.client_role_id
                    OR UPPER(ll.role_name) = UPPER(ra.client_role_name) )
                 AND ll.bill_rate_per_hour IS NOT NULL
               ORDER BY ll.effective_start_date DESC NULLS LAST, ll.line_no DESC
            ) WHERE ROWNUM = 1;
          EXCEPTION WHEN NO_DATA_FOUND THEN v_rc_rate := NULL; END;

          IF v_rc_rate IS NULL THEN
            BEGIN
              SELECT bill_rate_per_hr INTO v_rc_rate FROM (
                SELECT rls.bill_rate_per_hr
                  FROM oc_estimation e
                  JOIN oc_est_rls_line rls ON rls.estimation_id = e.estimation_id
                  JOIN oc_resource_allocation ra ON ra.allocation_id = v_alloc
                 WHERE e.rate_card_id = v_rc_id
                   AND rls.country_id = ra.country_id
                   AND ( rls.client_role_id = ra.client_role_id
                      OR UPPER(rls.role_name) = UPPER(ra.client_role_name) )
                   AND rls.bill_rate_per_hr IS NOT NULL
                 ORDER BY CASE WHEN e.status='Approved' THEN 0 ELSE 1 END,
                          CASE WHEN e.is_latest='Y' THEN 0 ELSE 1 END,
                          e.estimation_id DESC
              ) WHERE ROWNUM = 1;
            EXCEPTION WHEN NO_DATA_FOUND THEN v_rc_rate := NULL; END;
          END IF;
        END IF;
        v_rate := NVL(v_rc_rate, v_rate);

        INSERT INTO oc_timesheet_header
          (project_id, allocation_id, employee_id, employee_name, billing_status,
           period_year, period_month, working_days, cap_type, cap_hours, leave_hours,
           billable_hours, non_billable_hours, client_role, bill_rate_per_hr, status, created_by)
        VALUES
          (:projectId, :allocationId, :employeeId, :employeeName, :billingStatus,
           :periodYear, :periodMonth, :workingDays, :capType, :capHours, NVL(:leaveHours,0),
           NVL(:billableHours,0), NVL(:nonBillableHours,0), :clientRole, v_rate,
           'Draft', NVL(:createdBy,'SYSTEM'))
        RETURNING ts_header_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"tsHeaderId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Timesheet already exists for this resource and period"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST timesheet (create header) defined (bill rate from rate card).');
END;
/

-- ── POST accruals/generate — accrual header + lines from timesheets [migrations/45] ─
-- UPSERTS the Draft accrual header for a project + period and REBUILDS its
-- per-resource lines from that period's SUBMITTED timesheets. T&M revenue =
-- billable_hours x bill_rate_per_hr; a Confirmed accrual is never regenerated.
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/generate'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/generate', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE
        v_proj   NUMBER        := :projectId;
        v_yr     NUMBER        := :periodYear;
        v_mo     NUMBER        := :periodMonth;
        v_by     VARCHAR2(100) := NVL(:createdBy,'SYSTEM');
        v_label  VARCHAR2(10);
        v_h      v_oc_project_header%ROWTYPE;
        v_id     NUMBER;
        v_status VARCHAR2(20);
        v_lines  NUMBER := 0;
        v_total  NUMBER(18,2) := 0;
      BEGIN
        v_label := INITCAP(TO_CHAR(TO_DATE(v_mo,'MM'),'Mon')) || '-' || v_yr;

        SELECT * INTO v_h FROM v_oc_project_header WHERE project_id = v_proj;

        BEGIN
          SELECT accrual_id, status INTO v_id, v_status
            FROM oc_accrual_header
           WHERE project_id = v_proj AND period_year = v_yr AND period_month = v_mo;
        EXCEPTION WHEN NO_DATA_FOUND THEN v_id := NULL; END;

        IF v_id IS NOT NULL AND v_status = 'Confirmed' THEN
          :status_code := 409;
          HTP.P('{"error":"Accrual already confirmed for this period; cannot regenerate","accrualId":' || v_id || '}');
          RETURN;
        END IF;

        IF v_id IS NULL THEN
          INSERT INTO oc_accrual_header
            (project_id, rate_card_id, customer_name, contract_number, period_year, period_month,
             period_label, revenue_model, currency_code, revenue_source, status, created_by)
          VALUES
            (v_proj, v_h.rate_card_id, v_h.customer_name, v_h.contract_id, v_yr, v_mo,
             v_label, v_h.revenue_model, v_h.currency_code, 'TIME', 'Draft', v_by)
          RETURNING accrual_id INTO v_id;
        ELSE
          UPDATE oc_accrual_header
             SET rate_card_id    = v_h.rate_card_id,
                 customer_name   = v_h.customer_name,
                 contract_number = v_h.contract_id,
                 revenue_model   = v_h.revenue_model,
                 currency_code   = v_h.currency_code,
                 revenue_source  = 'TIME',
                 updated_by      = v_by,
                 updated_on      = SYSTIMESTAMP
           WHERE accrual_id = v_id;
          DELETE FROM oc_accrual_line WHERE accrual_id = v_id;
        END IF;

        INSERT INTO oc_accrual_line
          (accrual_id, allocation_id, employee_id, employee_name, billing_status,
           cap_type, cap_hours, total_ts_hours, billable_hours, non_billable_hours,
           client_role, country, bill_rate_per_hr, calculated_revenue, created_by)
        SELECT v_id, t.allocation_id, t.employee_id, t.employee_name, t.billing_status,
               t.cap_type, t.cap_hours,
               NVL(t.total_hours, NVL(t.billable_hours,0) + NVL(t.non_billable_hours,0)),
               NVL(t.billable_hours,0), NVL(t.non_billable_hours,0),
               t.client_role, ct.country_name, t.bill_rate_per_hr,
               NVL(t.billable_hours,0) * NVL(t.bill_rate_per_hr,0),
               v_by
          FROM oc_timesheet_header t
          JOIN oc_resource_allocation ra ON ra.allocation_id = t.allocation_id
          LEFT JOIN oc_country ct ON ct.country_id = ra.country_id
         WHERE t.project_id  = v_proj
           AND t.period_year = v_yr AND t.period_month = v_mo;
        v_lines := SQL%ROWCOUNT;

        SELECT NVL(SUM(calculated_revenue),0) INTO v_total
          FROM oc_accrual_line WHERE accrual_id = v_id;

        UPDATE oc_accrual_header
           SET total_resources    = v_lines,
               total_calc_revenue = v_total,
               updated_by         = v_by,
               updated_on         = SYSTIMESTAMP
         WHERE accrual_id = v_id;

        COMMIT;
        :status_code := 200;
        HTP.P('{"accrualId":' || v_id || ',"lines":' || v_lines || ',"totalCalcRevenue":' || v_total || '}');
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"Project not found for accrual generation"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST accruals/generate defined (accrual from submitted timesheets).');
END;
/

-- ── POST accruals/:id/confirm — version-aware [migrations/46] ────────
-- Accepts Draft OR Pending Confirmation, writes a 'Confirmed' version row.
-- Last-wins: this is the effective confirm handler.
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/confirm', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE
        v_total NUMBER(18,2); v_mil NUMBER(18,2); v_res NUMBER; v_ver NUMBER;
        v_by VARCHAR2(100) := NVL(:confirmedBy,'SYSTEM');
      BEGIN
        UPDATE oc_accrual_line
           SET calculated_revenue =
                 COALESCE(volume_revenue, pq_revenue,
                          NVL(billable_hours,0) * NVL(bill_rate_per_hr,0))
         WHERE accrual_id = :id;
        SELECT NVL(SUM(calculated_revenue),0) INTO v_total
          FROM oc_accrual_line WHERE accrual_id = :id;
        UPDATE oc_accrual_header
           SET total_calc_revenue = v_total, status = 'Confirmed',
               confirmed_by = v_by, confirmed_on = SYSTIMESTAMP, updated_by = v_by
         WHERE accrual_id = :id AND status IN ('Draft','Pending Confirmation');
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Accrual not found or already confirmed"}'); RETURN;
        END IF;
        SELECT total_milestone_revenue, total_resources INTO v_mil, v_res
          FROM oc_accrual_header WHERE accrual_id = :id;
        SELECT NVL(MAX(version_no),0)+1 INTO v_ver
          FROM oc_accrual_version WHERE accrual_id = :id;
        INSERT INTO oc_accrual_version
          (accrual_id, version_no, action, status, total_calc_revenue,
           total_milestone_revenue, total_resources, action_by)
        VALUES (:id, v_ver, 'Confirmed', 'Confirmed', v_total, v_mil, v_res, v_by);
        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || :id || ',"version":' || v_ver ||
              ',"totalCalcRevenue":' || v_total || ',"status":"Confirmed"}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST accruals/:id/confirm re-defined (version-aware).');
END;
/

-- ── POST accruals/:id/reconfirm — Confirmed -> Pending Confirmation [migrations/46] ─
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/reconfirm'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/reconfirm', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE
        v_total NUMBER(18,2); v_mil NUMBER(18,2); v_res NUMBER; v_ver NUMBER;
        v_by VARCHAR2(100) := NVL(:reopenedBy,'SYSTEM');
      BEGIN
        UPDATE oc_accrual_header
           SET status = 'Pending Confirmation', updated_by = v_by, updated_on = SYSTIMESTAMP
         WHERE accrual_id = :id AND status = 'Confirmed';
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Only a Confirmed accrual can be reconfirmed"}'); RETURN;
        END IF;
        SELECT total_calc_revenue, total_milestone_revenue, total_resources
          INTO v_total, v_mil, v_res FROM oc_accrual_header WHERE accrual_id = :id;
        SELECT NVL(MAX(version_no),0)+1 INTO v_ver
          FROM oc_accrual_version WHERE accrual_id = :id;
        INSERT INTO oc_accrual_version
          (accrual_id, version_no, action, status, total_calc_revenue,
           total_milestone_revenue, total_resources, action_by)
        VALUES (:id, v_ver, 'Reopened', 'Pending Confirmation', v_total, v_mil, v_res, v_by);
        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || :id || ',"version":' || v_ver ||
              ',"status":"Pending Confirmation"}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST accruals/:id/reconfirm defined.');
END;
/

-- ── GET accruals/:id/versions — version history feed [migrations/46] ─
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/versions'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/versions', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT version_id, accrual_id, version_no, action, status,
             total_calc_revenue, total_milestone_revenue, total_resources,
             action_by,
             TO_CHAR(action_on,'YYYY-MM-DD"T"HH24:MI:SS') AS action_on
        FROM oc_accrual_version
       WHERE accrual_id = :id
       ORDER BY version_no DESC
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET accruals/:id/versions defined.');
END;
/

-- ── POST accruals/generate — stamp accrual_number ACL-YYYY-MM [migrations/47] ─
-- Last-wins redefine of the generate handler.
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/generate', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE
        v_proj   NUMBER        := :projectId;
        v_yr     NUMBER        := :periodYear;
        v_mo     NUMBER        := :periodMonth;
        v_by     VARCHAR2(100) := NVL(:createdBy,'SYSTEM');
        v_label  VARCHAR2(10);
        v_acrno  VARCHAR2(60);
        v_h      v_oc_project_header%ROWTYPE;
        v_id     NUMBER;
        v_status VARCHAR2(20);
        v_lines  NUMBER := 0;
        v_total  NUMBER(18,2) := 0;
      BEGIN
        v_label := INITCAP(TO_CHAR(TO_DATE(v_mo,'MM'),'Mon')) || '-' || v_yr;
        v_acrno := 'ACL-' || v_yr || '-' || LPAD(v_mo,2,'0');
        SELECT * INTO v_h FROM v_oc_project_header WHERE project_id = v_proj;
        BEGIN
          SELECT accrual_id, status INTO v_id, v_status
            FROM oc_accrual_header
           WHERE project_id = v_proj AND period_year = v_yr AND period_month = v_mo;
        EXCEPTION WHEN NO_DATA_FOUND THEN v_id := NULL; END;
        IF v_id IS NOT NULL AND v_status = 'Confirmed' THEN
          :status_code := 409;
          HTP.P('{"error":"Accrual already confirmed for this period; cannot regenerate","accrualId":' || v_id || '}');
          RETURN;
        END IF;
        IF v_id IS NULL THEN
          INSERT INTO oc_accrual_header
            (project_id, accrual_number, rate_card_id, customer_name, contract_number,
             period_year, period_month, period_label, revenue_model, currency_code,
             revenue_source, status, created_by)
          VALUES
            (v_proj, v_acrno, v_h.rate_card_id, v_h.customer_name, v_h.contract_id,
             v_yr, v_mo, v_label, v_h.revenue_model, v_h.currency_code,
             'TIME', 'Draft', v_by)
          RETURNING accrual_id INTO v_id;
        ELSE
          UPDATE oc_accrual_header
             SET accrual_number  = NVL(accrual_number, v_acrno),
                 rate_card_id    = v_h.rate_card_id,
                 customer_name   = v_h.customer_name,
                 contract_number = v_h.contract_id,
                 revenue_model   = v_h.revenue_model,
                 currency_code   = v_h.currency_code,
                 revenue_source  = 'TIME',
                 updated_by      = v_by,
                 updated_on      = SYSTIMESTAMP
           WHERE accrual_id = v_id;
          DELETE FROM oc_accrual_line WHERE accrual_id = v_id;
        END IF;
        INSERT INTO oc_accrual_line
          (accrual_id, allocation_id, employee_id, employee_name, billing_status,
           cap_type, cap_hours, total_ts_hours, billable_hours, non_billable_hours,
           client_role, country, bill_rate_per_hr, calculated_revenue, created_by)
        SELECT v_id, t.allocation_id, t.employee_id, t.employee_name, t.billing_status,
               t.cap_type, t.cap_hours,
               NVL(t.total_hours, NVL(t.billable_hours,0) + NVL(t.non_billable_hours,0)),
               NVL(t.billable_hours,0), NVL(t.non_billable_hours,0),
               t.client_role, ct.country_name, t.bill_rate_per_hr,
               NVL(t.billable_hours,0) * NVL(t.bill_rate_per_hr,0),
               v_by
          FROM oc_timesheet_header t
          JOIN oc_resource_allocation ra ON ra.allocation_id = t.allocation_id
          LEFT JOIN oc_country ct ON ct.country_id = ra.country_id
         WHERE t.project_id  = v_proj
           AND t.period_year = v_yr AND t.period_month = v_mo;
        v_lines := SQL%ROWCOUNT;
        SELECT NVL(SUM(calculated_revenue),0) INTO v_total
          FROM oc_accrual_line WHERE accrual_id = v_id;
        UPDATE oc_accrual_header
           SET total_resources = v_lines, total_calc_revenue = v_total,
               updated_by = v_by, updated_on = SYSTIMESTAMP
         WHERE accrual_id = v_id;
        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || v_id || ',"accrualNumber":"' || v_acrno ||
              '","lines":' || v_lines || ',"totalCalcRevenue":' || v_total || '}');
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"Project not found for accrual generation"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST accruals/generate re-defined (accrual_number).');
END;
/

-- ── GET accruals/by-project/:projectId [migrations/47] ───────────────
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/by-project/:projectId'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/by-project/:projectId', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT a.accrual_id, a.accrual_number, p.project_number, a.period_year, a.period_month,
             a.period_label, a.revenue_model, a.currency_code, a.status,
             a.total_calc_revenue, a.total_milestone_revenue, a.total_resources,
             a.confirmed_by,
             TO_CHAR(a.confirmed_on,'YYYY-MM-DD"T"HH24:MI:SS') AS confirmed_on
        FROM oc_accrual_header a
        JOIN oc_project p ON p.project_id = a.project_id
       WHERE a.project_id = :projectId
       ORDER BY a.period_year DESC, a.period_month DESC
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET accruals/by-project/:projectId defined.');
END;
/

-- ── GET accruals/:id — include accrual_number [migrations/47] ─────────
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT a.accrual_id, a.accrual_number, a.project_id, p.project_number, p.project_name,
             a.customer_name, o.opportunity_name, a.contract_number, a.period_year,
             a.period_month, a.period_label, a.revenue_model, a.currency_code,
             a.revenue_source, a.total_calc_revenue, a.total_milestone_revenue,
             a.total_resources, a.status, a.confirmed_by,
             TO_CHAR(a.confirmed_on,'YYYY-MM-DD"T"HH24:MI:SS') AS confirmed_on
        FROM oc_accrual_header a
        JOIN oc_project p ON p.project_id = a.project_id
        LEFT JOIN oc_opportunities_master o ON o.opportunity_id = p.opportunity_id
       WHERE a.accrual_id = :id
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET accruals/:id re-defined (accrual_number).');
END;
/

-- ── GET /oc/lov/opportunities — add revenue_model (from rate card) [migrations/48] ─
-- Last-wins redefine: opportunity LOV returns the rate card's revenue model
-- (best version for the client + opportunity) so the project dialog can auto-fill it.
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.lov',
    p_pattern        => 'opportunities',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_source         => q'[
SELECT
  o.opportunity_id,
  o.opportunity_code,
  o.opportunity_name,
  o.client_id,
  c.customer_name  AS client_name,
  o.status,
  (SELECT rc.revenue_model FROM (
     SELECT revenue_model,
            ROW_NUMBER() OVER (PARTITION BY client_id, opportunity_name
              ORDER BY CASE WHEN status = 'Approved' THEN 0 ELSE 1 END, version_no DESC) rn
       FROM oc_rate_card
      WHERE client_id = o.client_id
        AND opportunity_name = o.opportunity_name
   ) rc WHERE rc.rn = 1) AS revenue_model
FROM oc_opportunities_master o
JOIN oc_customer c ON c.customer_id = o.client_id
WHERE o.status NOT IN ('Cancelled', 'Lost')
  AND (:customer_id IS NULL OR o.client_id = :customer_id)
ORDER BY o.opportunity_name]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET oc.lov/opportunities re-defined (revenue_model).');
END;
/

--==============================================================
-- Manually appended (session sync) — fold into ordered positions
-- on a future re-consolidation, then drop these tail appends.
-- All are ORDS.DEFINE_HANDLER (replace-in-place) on already-created
-- modules, so appending at EOF makes them the last-wins definitions.
--==============================================================

-- ── SOURCE: migrations/49_rc_client_roles_country_dates.sql ──
-- GET /oc/estimations/:id/rc-client-roles — one row per labour line with
-- country + effective date window (drives the RLS Add-Resource role filter).
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/rc-client-roles');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rc-client-roles', p_method => 'GET',
    p_source_type   => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT DISTINCT
             lbl.role_catalogue_id AS role_id,
             lbl.role_name         AS role_name,
             lbl.band_grade        AS grade,
             lbl.country           AS country,
             TO_CHAR(lbl.effective_start_date, 'YYYY-MM-DD') AS effective_start_date,
             TO_CHAR(lbl.effective_end_date,   'YYYY-MM-DD') AS effective_end_date
        FROM oc_rc_labor_line lbl
        JOIN oc_estimation    e   ON e.rate_card_id = lbl.rate_card_id
       WHERE e.estimation_id = :id
         AND lbl.role_name   IS NOT NULL
       ORDER BY lbl.role_name
    ]');
  COMMIT;
END;
/

-- ── SOURCE: migrations/51_opportunity_order_id.sql (ORDS) ──
-- POST /oc/masters/opportunities/:opportunity_id/order-id  (generate + tag, idempotent)
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters',
    p_pattern => 'opportunities/:opportunity_id/order-id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'opportunities/:opportunity_id/order-id',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => '',
    p_source        => q'~
DECLARE
  l_opp_id NUMBER := :opportunity_id;
  l_order  VARCHAR2(60);
  l_code   VARCHAR2(20);
  l_date   VARCHAR2(8) := TO_CHAR(SYSDATE, 'DDMMYYYY');
  l_prefix VARCHAR2(40);
  l_seq    NUMBER;
BEGIN
  SELECT order_id INTO l_order
    FROM oc_opportunities_master WHERE opportunity_id = l_opp_id;
  IF l_order IS NOT NULL THEN
    HTP.P('{"order_id":"' || l_order || '","generated":false}');
    RETURN;
  END IF;

  SELECT c.customer_code INTO l_code
    FROM oc_opportunities_master o
    JOIN oc_customer c ON c.customer_id = o.client_id
   WHERE o.opportunity_id = l_opp_id;

  l_prefix := l_code || l_date;

  SELECT COUNT(*) + 1 INTO l_seq
    FROM oc_opportunities_master
   WHERE order_id LIKE l_prefix || '%';

  l_order := l_prefix || LPAD(l_seq, 3, '0');

  UPDATE oc_opportunities_master
     SET order_id = l_order
   WHERE opportunity_id = l_opp_id;
  COMMIT;

  HTP.P('{"order_id":"' || l_order || '","generated":true}');
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    :status_code := 404;
    HTP.P('{"error":"Opportunity not found"}');
  WHEN OTHERS THEN
    ROLLBACK;
    :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- GET /oc/lov/opportunities — re-defined to include order_id (last-wins over the
-- revenue_model redefine above).
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov',
    p_pattern     => 'opportunities',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source      => q'[
SELECT
  o.opportunity_id,
  o.opportunity_code,
  o.opportunity_name,
  o.client_id,
  c.customer_name  AS client_name,
  o.status,
  o.order_id,
  (SELECT rc.revenue_model FROM (
     SELECT revenue_model,
            ROW_NUMBER() OVER (PARTITION BY client_id, opportunity_name
              ORDER BY CASE WHEN status = 'Approved' THEN 0 ELSE 1 END, version_no DESC) rn
       FROM oc_rate_card
      WHERE client_id = o.client_id
        AND opportunity_name = o.opportunity_name
   ) rc WHERE rc.rn = 1) AS revenue_model
FROM oc_opportunities_master o
JOIN oc_customer c ON c.customer_id = o.client_id
WHERE o.status NOT IN ('Cancelled', 'Lost')
  AND (:customer_id IS NULL OR o.client_id = :customer_id)
ORDER BY o.opportunity_name]');
  COMMIT;
END;
/

-- ── SOURCE: migrations/52_estimation_lite.sql (ORDS module oc.estlite) ──
-- Self-contained module (own DELETE_MODULE + DEFINE_MODULE). Base /oc/estlite/.
BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.estlite'); EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.estlite',
    p_base_path      => '/oc/estlite/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'O2C Estimation Lite (Milestone month-by-month estimation).');
  COMMIT;
END;
/

-- GET estimations — list headers
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estlite', p_pattern => 'estimations');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estlite', p_pattern => 'estimations', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ref, client_name, opportunity_name, project_name, revenue_model,
             currency_code,
             TO_CHAR(est_start_date,'YYYY-MM-DD') AS start_date,
             TO_CHAR(est_end_date,'YYYY-MM-DD')   AS end_date,
             version, status
        FROM oc_est_lite_header
       ORDER BY est_lite_id DESC
    ]');
  COMMIT;
END;
/

-- GET estimations/:ref — one header + months
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estlite', p_pattern => 'estimations/:ref');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estlite', p_pattern => 'estimations/:ref', p_method => 'GET',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
DECLARE
  l_id   NUMBER;
  l_json CLOB;
  l_mon  CLOB := '[]';
BEGIN
  SELECT est_lite_id INTO l_id FROM oc_est_lite_header WHERE ref = :ref;

  SELECT JSON_ARRAYAGG(
           JSON_OBJECT('periodYear' VALUE period_year, 'periodMonth' VALUE period_month,
                       'efforts' VALUE efforts, 'costPerHr' VALUE cost_per_hr,
                       'ratePerHr' VALUE rate_per_hr)
           ORDER BY period_year, period_month RETURNING CLOB)
    INTO l_mon FROM oc_est_lite_month WHERE est_lite_id = l_id;

  SELECT JSON_OBJECT(
           'ref' VALUE ref, 'clientId' VALUE client_id, 'clientName' VALUE client_name,
           'opportunityId' VALUE opportunity_id, 'opportunityCode' VALUE opportunity_code,
           'opportunityName' VALUE opportunity_name,
           'projectId' VALUE project_id, 'projectNumber' VALUE project_number, 'projectName' VALUE project_name,
           'revenueModel' VALUE revenue_model, 'currencyCode' VALUE currency_code,
           'startDate' VALUE TO_CHAR(est_start_date,'YYYY-MM-DD'),
           'endDate'   VALUE TO_CHAR(est_end_date,'YYYY-MM-DD'),
           'version' VALUE version, 'status' VALUE status RETURNING CLOB)
    INTO l_json FROM oc_est_lite_header WHERE est_lite_id = l_id;

  HTP.P('{"header":' || l_json || ',"months":' || NVL(l_mon,'[]') || '}');
EXCEPTION WHEN NO_DATA_FOUND THEN
  :status_code := 404; HTP.P('{"error":"Not found"}');
WHEN OTHERS THEN
  :status_code := 400; HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- POST estimations — upsert header (by ref) + replace months
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estlite', p_pattern => 'estimations', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
  l_ref  VARCHAR2(40) := JSON_VALUE(l_body, '$.ref');
  l_user VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.user'),'VBCS');
  l_id   NUMBER;
  l_seq  NUMBER;
BEGIN
  IF l_ref IS NULL THEN
    SELECT COUNT(*)+1 INTO l_seq FROM oc_est_lite_header;
    l_ref := 'ESTL-' || TO_CHAR(SYSDATE,'YYYY') || '-' || LPAD(l_seq,3,'0');
  END IF;

  MERGE INTO oc_est_lite_header h
  USING (SELECT l_ref AS ref FROM dual) s ON (h.ref = s.ref)
  WHEN MATCHED THEN UPDATE SET
    client_id = JSON_VALUE(l_body,'$.clientId' RETURNING NUMBER),
    client_name = JSON_VALUE(l_body,'$.clientName'),
    opportunity_id = JSON_VALUE(l_body,'$.opportunityId' RETURNING NUMBER),
    opportunity_code = JSON_VALUE(l_body,'$.opportunityCode'),
    opportunity_name = JSON_VALUE(l_body,'$.opportunityName'),
    project_id = JSON_VALUE(l_body,'$.projectId' RETURNING NUMBER),
    project_number = JSON_VALUE(l_body,'$.projectNumber'),
    project_name = JSON_VALUE(l_body,'$.projectName'),
    revenue_model = NVL(JSON_VALUE(l_body,'$.revenueModel'),'Milestone'),
    currency_code = JSON_VALUE(l_body,'$.currencyCode'),
    est_start_date = TO_DATE(JSON_VALUE(l_body,'$.startDate'),'YYYY-MM-DD'),
    est_end_date   = TO_DATE(JSON_VALUE(l_body,'$.endDate'),'YYYY-MM-DD'),
    version = NVL(JSON_VALUE(l_body,'$.version'),'v0.1'),
    status  = NVL(JSON_VALUE(l_body,'$.status'),'Draft'),
    updated_by = l_user, updated_on = SYSTIMESTAMP
  WHEN NOT MATCHED THEN INSERT
    (ref, client_id, client_name, opportunity_id, opportunity_code, opportunity_name,
     project_id, project_number, project_name, revenue_model, currency_code,
     est_start_date, est_end_date, version, status, created_by)
  VALUES
    (l_ref, JSON_VALUE(l_body,'$.clientId' RETURNING NUMBER), JSON_VALUE(l_body,'$.clientName'),
     JSON_VALUE(l_body,'$.opportunityId' RETURNING NUMBER), JSON_VALUE(l_body,'$.opportunityCode'),
     JSON_VALUE(l_body,'$.opportunityName'),
     JSON_VALUE(l_body,'$.projectId' RETURNING NUMBER), JSON_VALUE(l_body,'$.projectNumber'),
     JSON_VALUE(l_body,'$.projectName'), NVL(JSON_VALUE(l_body,'$.revenueModel'),'Milestone'),
     JSON_VALUE(l_body,'$.currencyCode'),
     TO_DATE(JSON_VALUE(l_body,'$.startDate'),'YYYY-MM-DD'),
     TO_DATE(JSON_VALUE(l_body,'$.endDate'),'YYYY-MM-DD'),
     NVL(JSON_VALUE(l_body,'$.version'),'v0.1'), NVL(JSON_VALUE(l_body,'$.status'),'Draft'), l_user);

  SELECT est_lite_id INTO l_id FROM oc_est_lite_header WHERE ref = l_ref;

  DELETE FROM oc_est_lite_month WHERE est_lite_id = l_id;
  INSERT INTO oc_est_lite_month (est_lite_id, period_year, period_month, efforts, cost_per_hr, rate_per_hr)
  SELECT l_id,
         jt.period_year, jt.period_month, jt.efforts, jt.cost_per_hr, jt.rate_per_hr
    FROM JSON_TABLE(l_body, '$.months[*]' COLUMNS (
           period_year  NUMBER PATH '$.periodYear',
           period_month NUMBER PATH '$.periodMonth',
           efforts      NUMBER PATH '$.efforts',
           cost_per_hr  NUMBER PATH '$.costPerHr',
           rate_per_hr  NUMBER PATH '$.ratePerHr')) jt;

  COMMIT;
  :status_code := 201;
  HTP.P('{"ref":"' || l_ref || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ── SOURCE: migrations/55_masters_customer_groups_get.sql ──
-- GET /oc/masters/customer-groups with p_items_per_page => 0 so all customer
-- groups return in one response (replaces the 25-row auto-REST default).
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'customer-groups');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'customer-groups',
    p_method        => 'GET',
    p_source_type   => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source        => q'[
      SELECT group_id, group_name, status, created_by, created_on, updated_by, updated_on
        FROM oc_customer_group
       ORDER BY created_on
    ]');
  COMMIT;
END;
/

-- ── SOURCE: migrations/55_masters_customer_groups_get.sql (customers) ──
-- GET /oc/masters/customers with p_items_per_page => 0 so all customers return
-- in one response (replaces the 25-row auto-REST default).
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'customers');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'customers',
    p_method        => 'GET',
    p_source_type   => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source        => q'[
      SELECT customer_id, group_id, customer_name, customer_code,
             effective_date, effective_end_date, status,
             created_by, created_on, updated_by, updated_on
        FROM oc_customer
       ORDER BY created_on
    ]');
  COMMIT;
END;
/

-- ── SOURCE: migrations/56_accrual_milestones_from_ratecard.sql ──
-- GET accruals/:id/milestones reads live from the Rate Card (oc_rc_milestone),
-- resolving the rate card by client + opportunity (not project.rate_card_id) —
-- the snapshot table is never populated. Appended at EOF (last wins).
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/milestones');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/milestones', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT m.milestone_id                          AS milestone_id,
             m.milestone_name                        AS milestone_name,
             TO_CHAR(m.target_date,'YYYY-MM-DD')     AS due_date,
             m.fixed_amount                          AS amount,
             CASE WHEN m.accrual_status IN ('Billed','Confirmed') THEN 'Y' ELSE 'N' END AS is_billed
        FROM oc_rc_milestone m
       WHERE m.rate_card_id = (
               SELECT rcid FROM (
                 SELECT rc.rate_card_id AS rcid,
                        ROW_NUMBER() OVER (
                          ORDER BY
                            CASE WHEN rc.rate_card_id = a.rate_card_id        THEN 0 ELSE 1 END,
                            CASE WHEN rc.opportunity_name = o.opportunity_name THEN 0 ELSE 1 END,
                            CASE WHEN rc.status = 'Approved'                   THEN 0 ELSE 1 END,
                            rc.version_no DESC
                        ) AS rn
                   FROM oc_accrual_header a
                   JOIN oc_project p                  ON p.project_id = a.project_id
                   LEFT JOIN oc_opportunities_master o ON o.opportunity_id = p.opportunity_id
                   JOIN oc_rate_card rc               ON rc.client_id = p.customer_id
                  WHERE a.accrual_id = :id
               ) WHERE rn = 1
             )
       ORDER BY m.target_date, m.line_no
    ]');
  COMMIT;
END;
/

-- ── SOURCE: migrations/58_accrual_volume_revenue_endpoint.sql (ORDS) ──
-- POST oc/accrual/volume-revenue — batch server-side volume billing via
-- oc_rc_vol_line_revenue (PKG_OC_CALC). Appended at EOF.
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'volume-revenue');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.accrual', p_pattern => 'volume-revenue', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body CLOB := :body_text;
  l_out  CLOB := '';
BEGIN
  FOR r IN (
    SELECT rate_card_line_id, actual_volume, estimated_volume
      FROM JSON_TABLE(l_body, '$.items[*]' COLUMNS (
             rate_card_line_id NUMBER PATH '$.rateCardLineId',
             actual_volume     NUMBER PATH '$.actualVolume',
             estimated_volume  NUMBER PATH '$.estimatedVolume'))
  ) LOOP
    IF l_out IS NOT NULL AND LENGTH(l_out) > 0 THEN l_out := l_out || ','; END IF;
    l_out := l_out || '{"rateCardLineId":' || r.rate_card_line_id ||
             ',"actualRevenue":'    || NVL(TO_CHAR(oc_rc_vol_line_revenue(r.rate_card_line_id, r.actual_volume)),    'null') ||
             ',"estimatedRevenue":' || NVL(TO_CHAR(oc_rc_vol_line_revenue(r.rate_card_line_id, r.estimated_volume)), 'null') || '}';
  END LOOP;
  :status_code := 200;
  HTP.P('{"items":[' || l_out || ']}');
EXCEPTION WHEN OTHERS THEN
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ── SOURCE: migrations/59_opportunity_dates.sql (ORDS) ──
-- GET/POST/PUT oc.masters/opportunities carry opportunity_start_date/end_date.
-- Appended at EOF (last-wins over the migration-32 copies).
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'opportunities'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.masters', p_pattern => 'opportunities', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed, p_items_per_page => 0,
    p_source => q'[
SELECT opportunity_id, opportunity_code, opportunity_name, client_id, status, rate_card_id,
       TO_CHAR(opportunity_start_date,'YYYY-MM-DD') AS opportunity_start_date,
       TO_CHAR(opportunity_end_date,'YYYY-MM-DD')   AS opportunity_end_date,
       created_by, created_on, updated_by, updated_on
  FROM oc_opportunities_master
 ORDER BY created_on DESC]');
  COMMIT;
END;
/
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
  IF v_name IS NULL THEN :status_code := 400; HTP.P('{"error":"opportunityName is required"}'); RETURN; END IF;
  IF v_cid  IS NULL THEN :status_code := 400; HTP.P('{"error":"clientId is required"}'); RETURN; END IF;
  INSERT INTO oc_opportunities_master
    (opportunity_name, client_id, status, opportunity_start_date, opportunity_end_date, created_by, created_on)
  VALUES (v_name, v_cid, v_st, v_start, v_end, v_by, SYSTIMESTAMP)
  RETURNING opportunity_id INTO v_id;
  COMMIT; :status_code := 201; HTP.P('{"opportunityId":' || v_id || '}');
EXCEPTION
  WHEN DUP_VAL_ON_INDEX THEN ROLLBACK; :status_code := 409; HTP.P('{"error":"Opportunity name already exists"}');
  WHEN OTHERS THEN ROLLBACK; :status_code := 400; HTP.P('{"error":"' || REPLACE(SQLERRM, CHR(34), CHR(92)||CHR(34)) || '"}');
END;]');
  COMMIT;
END;
/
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
     SET opportunity_name = NVL(v_name, opportunity_name), client_id = NVL(v_cid, client_id),
         status = NVL(v_st, status),
         opportunity_start_date = NVL(v_start, opportunity_start_date),
         opportunity_end_date   = NVL(v_end,   opportunity_end_date),
         updated_by = v_by, updated_on = SYSTIMESTAMP
   WHERE opportunity_id = v_id;
  IF SQL%ROWCOUNT = 0 THEN ROLLBACK; :status_code := 404; HTP.P('{"error":"Opportunity not found"}'); RETURN; END IF;
  COMMIT; :status_code := 200; HTP.P('{"opportunityId":' || v_id || '}');
EXCEPTION
  WHEN DUP_VAL_ON_INDEX THEN ROLLBACK; :status_code := 409; HTP.P('{"error":"Opportunity name already exists"}');
  WHEN OTHERS THEN ROLLBACK; :status_code := 400; HTP.P('{"error":"' || REPLACE(SQLERRM, CHR(34), CHR(92)||CHR(34)) || '"}');
END;]');
  COMMIT;
END;
/

-- ============================================================
-- SOURCE: migrations/60_milestone_billing_confirmation.sql (2026-07-01)
-- GET accruals/:id/milestones (+billed_on/billed_by) and
-- POST accruals/:id/milestones/confirm. Appended after the migration-56
-- milestones GET copy so last-wins.
-- ============================================================
PROMPT -- [2] GET accruals/:id/milestones (superset of migration 56, + billed_on/by)
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/milestones');
  EXCEPTION WHEN OTHERS THEN NULL; END;

  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/milestones', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT m.milestone_id                          AS milestone_id,
             m.milestone_name                        AS milestone_name,
             TO_CHAR(m.target_date,'YYYY-MM-DD')     AS due_date,
             m.fixed_amount                          AS amount,
             CASE WHEN m.accrual_status IN ('Billed','Confirmed') THEN 'Y' ELSE 'N' END AS is_billed,
             TO_CHAR(m.billed_on,'YYYY-MM-DD')       AS billed_on,
             m.billed_by                             AS billed_by
        FROM oc_rc_milestone m
       WHERE m.rate_card_id = (
               SELECT rcid FROM (
                 SELECT rc.rate_card_id AS rcid,
                        ROW_NUMBER() OVER (
                          ORDER BY
                            CASE WHEN rc.rate_card_id = a.rate_card_id        THEN 0 ELSE 1 END,
                            CASE WHEN rc.opportunity_name = o.opportunity_name THEN 0 ELSE 1 END,
                            CASE WHEN rc.status = 'Approved'                   THEN 0 ELSE 1 END,
                            rc.version_no DESC
                        ) AS rn
                   FROM oc_accrual_header a
                   JOIN oc_project p                  ON p.project_id = a.project_id
                   LEFT JOIN oc_opportunities_master o ON o.opportunity_id = p.opportunity_id
                   JOIN oc_rate_card rc               ON rc.client_id = p.customer_id
                  WHERE a.accrual_id = :id
               ) WHERE rn = 1
             )
       ORDER BY m.target_date, m.line_no
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET accruals/:id/milestones re-defined (+ billed_on/billed_by).');
END;
/

PROMPT -- [3] POST accruals/:id/milestones/confirm (batch upsert)
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/milestones/confirm');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.accrual', p_pattern => 'accruals/:id/milestones/confirm', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body  CLOB := :body_text;
  l_actor VARCHAR2(100) := NVL(JSON_VALUE(l_body, '$.confirmedBy'), 'VBCS_USER');
  l_rcid  NUMBER;
  l_cnt   PLS_INTEGER := 0;
BEGIN
  -- Resolve the accrual's rate card exactly as the milestones GET does, so we
  -- only ever touch milestones that belong to THIS accrual's rate card.
  SELECT rcid INTO l_rcid FROM (
    SELECT rc.rate_card_id AS rcid,
           ROW_NUMBER() OVER (
             ORDER BY
               CASE WHEN rc.rate_card_id = a.rate_card_id        THEN 0 ELSE 1 END,
               CASE WHEN rc.opportunity_name = o.opportunity_name THEN 0 ELSE 1 END,
               CASE WHEN rc.status = 'Approved'                   THEN 0 ELSE 1 END,
               rc.version_no DESC
           ) AS rn
      FROM oc_accrual_header a
      JOIN oc_project p                  ON p.project_id = a.project_id
      LEFT JOIN oc_opportunities_master o ON o.opportunity_id = p.opportunity_id
      JOIN oc_rate_card rc               ON rc.client_id = p.customer_id
     WHERE a.accrual_id = :id
  ) WHERE rn = 1;

  FOR r IN (
    SELECT milestone_id, bill, confirm_date
      FROM JSON_TABLE(l_body, '$.items[*]' COLUMNS (
             milestone_id NUMBER        PATH '$.milestoneId',
             bill         VARCHAR2(1)   PATH '$.bill',
             confirm_date VARCHAR2(10)  PATH '$.confirmDate'))
  ) LOOP
    UPDATE oc_rc_milestone
       SET accrual_status = CASE WHEN r.bill = 'Y' THEN 'Billed' ELSE 'Pending' END,
           billed_on      = CASE WHEN r.bill = 'Y'
                                 THEN NVL(TO_DATE(r.confirm_date,'YYYY-MM-DD'), TRUNC(SYSDATE))
                                 ELSE NULL END,
           billed_by      = CASE WHEN r.bill = 'Y' THEN l_actor ELSE NULL END,
           updated_by     = l_actor,
           updated_on     = SYSTIMESTAMP
     WHERE milestone_id = r.milestone_id
       AND rate_card_id = l_rcid;
    l_cnt := l_cnt + SQL%ROWCOUNT;
  END LOOP;

  COMMIT;
  :status_code := 200;
  HTP.P('{"updated":' || l_cnt || '}');
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    :status_code := 404;
    HTP.P('{"error":"No rate card resolved for this accrual."}');
  WHEN OTHERS THEN
    ROLLBACK;
    :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST accruals/:id/milestones/confirm defined.');
END;
/


-- ============================================================
-- SOURCE: migrations/61_accrual_line_hours_adjust.sql (2026-07-01)
-- POST accruals/:id/lines/adjust — persist per-resource Billable /
-- Non-Billable hour split on oc_accrual_line (+ re-derive calculated_revenue).
-- ============================================================
PROMPT -- POST accruals/:id/lines/adjust (batch billable/non-billable split)
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/lines/adjust');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.accrual', p_pattern => 'accruals/:id/lines/adjust', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body  CLOB := :body_text;
  l_actor VARCHAR2(100) := NVL(JSON_VALUE(l_body, '$.updatedBy'), 'VBCS_USER');
  l_cnt   PLS_INTEGER := 0;
BEGIN
  FOR r IN (
    SELECT accrual_line_id, billable_hours, non_billable_hours
      FROM JSON_TABLE(l_body, '$.items[*]' COLUMNS (
             accrual_line_id    NUMBER PATH '$.accrualLineId',
             billable_hours     NUMBER PATH '$.billableHours',
             non_billable_hours NUMBER PATH '$.nonBillableHours'))
  ) LOOP
    UPDATE oc_accrual_line
       SET billable_hours     = NVL(r.billable_hours, billable_hours),
           non_billable_hours = NVL(r.non_billable_hours, non_billable_hours),
           calculated_revenue = NVL(r.billable_hours, billable_hours) * NVL(bill_rate_per_hr, 0),
           updated_by         = l_actor,
           updated_on         = SYSTIMESTAMP
     WHERE accrual_line_id = r.accrual_line_id
       AND accrual_id      = :id;
    l_cnt := l_cnt + SQL%ROWCOUNT;
  END LOOP;
  COMMIT;
  :status_code := 200;
  HTP.P('{"updated":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST accruals/:id/lines/adjust defined.');
END;
/


-- ============================================================
-- SOURCE: migrations/62_accrual_volume_estimate.sql (2026-07-01)
-- GET accruals/:id/volume-estimate — MONTHLY estimated volume/revenue
-- (oc_est_vol_monthly) per rate-card line for the accrual period.
-- ============================================================
PROMPT -- GET accruals/:id/volume-estimate (monthly estimated volume + revenue)
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/volume-estimate');
  EXCEPTION WHEN OTHERS THEN NULL; END;

  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/volume-estimate', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT evl.rate_card_line_id                AS rate_card_line_id,
             evm.est_volume                       AS est_volume,
             evm.est_revenue                      AS est_revenue
        FROM oc_est_vol_monthly evm
        JOIN oc_est_vol_line    evl ON evl.line_id = evm.line_id
       WHERE evl.estimation_id = (
               SELECT eid FROM (
                 SELECT e.estimation_id AS eid,
                        ROW_NUMBER() OVER (
                          ORDER BY
                            CASE WHEN e.project_id = a.project_id            THEN 0 ELSE 1 END,
                            CASE WHEN e.opportunity_name = o.opportunity_name THEN 0 ELSE 1 END,
                            CASE WHEN e.status = 'Approved'                   THEN 0 ELSE 1 END,
                            e.estimation_id DESC
                        ) AS rn
                   FROM oc_accrual_header a
                   JOIN oc_project p                  ON p.project_id = a.project_id
                   LEFT JOIN oc_opportunities_master o ON o.opportunity_id = p.opportunity_id
                   JOIN oc_estimation e               ON e.client_id = p.customer_id
                  WHERE a.accrual_id = :id
               ) WHERE rn = 1
             )
         AND evm.period_year  = (SELECT period_year  FROM oc_accrual_header WHERE accrual_id = :id)
         AND evm.period_month = (SELECT period_month FROM oc_accrual_header WHERE accrual_id = :id)
       ORDER BY evl.rate_card_line_id
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET accruals/:id/volume-estimate defined.');
END;
/


-- ============================================================
-- SOURCE: migrations/64_client_calendar_bulk_upsert.sql (2026-07-13)
-- POST calendar/bulk — upsert many client-calendar days in one round-trip.
-- dates arrive as a comma-separated ISO list (datesCsv); split in-SQL and
-- upsert every day with a single MERGE.
-- ============================================================
PROMPT -- POST calendar/bulk (bulk upsert calendar days)
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'calendar/bulk');
  EXCEPTION WHEN OTHERS THEN NULL; END;

  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'calendar/bulk', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_cnt PLS_INTEGER := 0;
      BEGIN
        MERGE INTO oc_client_calendar t
        USING (
          SELECT :customerId AS cid,
                 :countryId  AS coid,
                 TO_DATE(TRIM(REGEXP_SUBSTR(:datesCsv, '[^,]+', 1, LEVEL)), 'YYYY-MM-DD') AS cdate
            FROM dual
          CONNECT BY LEVEL <= REGEXP_COUNT(:datesCsv, '[^,]+')
        ) s
        ON (t.customer_id = s.cid AND t.country_id = s.coid AND t.cal_date = s.cdate)
        WHEN MATCHED THEN UPDATE SET
          is_workday     = NVL(:isWorkday, t.is_workday),
          description    = :description,
          opportunity_id = :opportunityId,
          updated_by     = NVL(:updatedBy, NVL(:createdBy, 'SYSTEM'))
        WHEN NOT MATCHED THEN INSERT
          (customer_id, opportunity_id, country_id, cal_month, cal_year, cal_date,
           is_workday, description, created_by)
        VALUES
          (:customerId, :opportunityId, :countryId,
           EXTRACT(MONTH FROM s.cdate), EXTRACT(YEAR FROM s.cdate), s.cdate,
           NVL(:isWorkday, 'Y'), :description, NVL(:createdBy, 'SYSTEM'));
        v_cnt := SQL%ROWCOUNT;
        COMMIT; :status_code := 200;
        HTP.P('{"status":"ok","count":' || v_cnt || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST calendar/bulk defined.');
END;
/

-- ============================================================
-- SOURCE: migrations/64_vol_monthly_estimated_volume.sql (2026-07-09)  [ORDS handlers only]
-- Typed list-cell volume (oc_est_vol_line.monthly_estimated_volume) carried
-- through vol-lines GET / vol-lines upsert / vol-monthly GET.
-- ============================================================

PROMPT -- GET :id/vol-lines — include monthly_estimated_volume
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/vol-lines');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/vol-lines', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT v.line_id, v.estimation_id, v.line_no,
             v.item_id, ci.item_name,
             v.unit_id, cu.unit_name,
             v.rate_card_line_id,
             v.monthly_estimated_volume,
             rcl.rate_type, rcl.baseline_volume, rcl.rate AS flat_rate,
             rcl.fixed_amount, rcl.deadband_applicable, rcl.deadband_type,
             v.is_active
        FROM oc_est_vol_line    v
        LEFT JOIN oc_catalogue_item ci  ON v.item_id          = ci.item_id
        LEFT JOIN oc_catalogue_unit cu  ON v.unit_id          = cu.unit_id
        LEFT JOIN oc_rc_vol_line    rcl ON v.rate_card_line_id = rcl.line_id
       WHERE v.estimation_id = :id AND v.is_active = 'Y'
       ORDER BY v.line_no
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET :id/vol-lines redefined with monthly_estimated_volume.');
END;
/

PROMPT -- POST :id/vol-lines/upsert — accept lines[*].monthlyEstimatedVolume
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/vol-lines/upsert');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/vol-lines/upsert', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_cnt  NUMBER := 0;
BEGIN
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_no           NUMBER PATH '$.lineNo',
        item_id           NUMBER PATH '$.itemId',
        unit_id           NUMBER PATH '$.unitId',
        rate_card_line_id NUMBER PATH '$.rateCardLineId',
        monthly_est_vol   NUMBER PATH '$.monthlyEstimatedVolume',
        has_mev           VARCHAR2(5) EXISTS PATH '$.monthlyEstimatedVolume'
      )) jt
  ) LOOP
    MERGE INTO oc_est_vol_line dest
    USING (SELECT :id AS estimation_id, rec.line_no AS ln FROM DUAL) src
    ON (dest.estimation_id = src.estimation_id AND dest.line_no = src.ln)
    WHEN MATCHED THEN UPDATE SET
      item_id           = NVL(rec.item_id,           dest.item_id),
      unit_id           = NVL(rec.unit_id,           dest.unit_id),
      rate_card_line_id = NVL(rec.rate_card_line_id, dest.rate_card_line_id),
      -- written only when the key is present: explicit null clears the value,
      -- payloads that omit monthlyEstimatedVolume leave the stored value untouched
      monthly_estimated_volume = CASE WHEN rec.has_mev = 'true'
                                      THEN rec.monthly_est_vol
                                      ELSE dest.monthly_estimated_volume END,
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, item_id, unit_id, rate_card_line_id,
      monthly_estimated_volume, created_by
    ) VALUES (
      :id, rec.line_no, rec.item_id, rec.unit_id, rec.rate_card_line_id,
      rec.monthly_est_vol, l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT; :status_code := 201; HTP.P('{"upserted":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST :id/vol-lines/upsert redefined with monthlyEstimatedVolume.');
END;
/

PROMPT -- GET :id/vol-monthly — include monthly_estimated_volume on every row
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/vol-monthly');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/vol-monthly', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT vm.monthly_id,
             vm.line_id,
             vl.line_no,
             vl.rate_card_line_id,
             vl.monthly_estimated_volume,
             vm.period_year,
             vm.period_month,
             vm.month_index,
             vm.est_volume,
             vm.est_revenue
        FROM oc_est_vol_monthly vm
        JOIN oc_est_vol_line    vl ON vm.line_id = vl.line_id
       WHERE vl.estimation_id = :id
         AND vl.is_active = 'Y'
       ORDER BY vl.line_no, vm.period_year, vm.period_month
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET :id/vol-monthly redefined with monthly_estimated_volume.');
END;
/


-- ── SOURCE: migrations/71_masters_list_countries_units_items.sql ──
-- GET /oc/masters/countries, /oc/masters/catalogue-units and
-- /oc/masters/catalogue-items with p_items_per_page => 0 so the full
-- lists return in one response. The Countries / Units / Items pages
-- previously read the auto-REST collections (/oc_countries/ etc.),
-- which always page at 25 rows — new records (sorted last by
-- created_on) never appeared and rows past 25 were never fetched.
-- Same pattern as migration 55 (customers / customer-groups).
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'countries');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'countries',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source         => q'[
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
  DBMS_OUTPUT.PUT_LINE('GET /oc/masters/countries defined (items_per_page 0).');
END;
/

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'catalogue-units');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'catalogue-units',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source         => q'[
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
  DBMS_OUTPUT.PUT_LINE('GET /oc/masters/catalogue-units defined (items_per_page 0).');
END;
/

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'catalogue-items');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'catalogue-items',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source         => q'[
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
  DBMS_OUTPUT.PUT_LINE('GET /oc/masters/catalogue-items defined (items_per_page 0).');
END;
/

-- ── SOURCE: migrations/72_masters_list_currencies_cf_groupings_audit.sql ──
-- GET /oc/masters/currencies, /oc/masters/conversion-factors,
-- /oc/masters/item-groupings, /oc/masters/customer-audit and
-- /oc/ratecards/:id/approvals with p_items_per_page => 0. Same defect
-- class as migrations 55/71: the pages read auto-REST collections that
-- page at 25 rows (Customer Audit visibly broken — only the oldest 25
-- entries returned; approval reads relied on a q filter with the same
-- 25-row default cap).
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'currencies');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'currencies',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source         => q'[
      SELECT currency_id, country_id, currency_code, status,
             created_by,
             TO_CHAR(created_on,'YYYY-MM-DD"T"HH24:MI:SS') AS created_on,
             updated_by,
             TO_CHAR(updated_on,'YYYY-MM-DD"T"HH24:MI:SS') AS updated_on
        FROM oc_currency
       ORDER BY created_on
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET /oc/masters/currencies defined (items_per_page 0).');
END;
/

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'conversion-factors');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'conversion-factors',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source         => q'[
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
  DBMS_OUTPUT.PUT_LINE('GET /oc/masters/conversion-factors defined (items_per_page 0).');
END;
/

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'item-groupings');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'item-groupings',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source         => q'[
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
  DBMS_OUTPUT.PUT_LINE('GET /oc/masters/item-groupings defined (items_per_page 0).');
END;
/

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'customer-audit');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'customer-audit',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source         => q'[
      SELECT audit_id, entity_type, entity_id, entity_name, action,
             old_value, new_value, performed_by,
             TO_CHAR(action_timestamp,'YYYY-MM-DD"T"HH24:MI:SS') AS action_timestamp
        FROM oc_customer_audit
       ORDER BY action_timestamp DESC
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET /oc/masters/customer-audit defined (items_per_page 0, newest first).');
END;
/

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/approvals');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.ratecard',
    p_pattern        => ':id/approvals',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source         => q'[
      SELECT approval_id, rate_card_id, action, prev_status, new_status,
             performed_by,
             TO_CHAR(performed_on,'YYYY-MM-DD"T"HH24:MI:SS') AS performed_on,
             comments
        FROM oc_rate_card_approval
       WHERE rate_card_id = :id
       ORDER BY performed_on, approval_id
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET /oc/ratecards/:id/approvals defined (items_per_page 0).');
END;
/
