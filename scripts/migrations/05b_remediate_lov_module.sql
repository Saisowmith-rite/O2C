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
