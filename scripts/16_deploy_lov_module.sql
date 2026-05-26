--==============================================================
-- 16_deploy_lov_module.sql
-- Standalone deployment of oc.lov ORDS module.
-- All active-only lookup/LOV endpoints.
--
-- Run in SQL Developer as the ORDS-enabled schema.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT STEP 1: Drop old module and recreate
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
    p_comments       => 'OC lookup/LOV endpoints -- active rows only.');
  DBMS_OUTPUT.PUT_LINE('Module oc.lov created.');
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
  DBMS_OUTPUT.PUT_LINE('GET active-customer-groups created.');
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
      SELECT c.customer_id, c.customer_name, c.customer_code, c.group_id, g.group_name
        FROM oc_customer c
        JOIN oc_customer_group g ON g.group_id = c.group_id
       WHERE c.status = 'Active'
         AND (:group_id IS NULL OR c.group_id = :group_id)
       ORDER BY UPPER(c.customer_name)
    ]');
  DBMS_OUTPUT.PUT_LINE('GET active-customers created.');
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
  DBMS_OUTPUT.PUT_LINE('GET active-countries created.');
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
  DBMS_OUTPUT.PUT_LINE('GET active-currencies created.');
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
  DBMS_OUTPUT.PUT_LINE('GET active-items created.');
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
  DBMS_OUTPUT.PUT_LINE('GET active-units created.');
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
  DBMS_OUTPUT.PUT_LINE('GET items-with-lock created.');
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
  DBMS_OUTPUT.PUT_LINE('GET units-with-lock created.');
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
  DBMS_OUTPUT.PUT_LINE('GET conversion-factors created.');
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
  DBMS_OUTPUT.PUT_LINE('GET projects-with-approved-ratecard created.');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT Verify
PROMPT ============================================================

SELECT module_name, uri_prefix, status
  FROM user_ords_modules
 WHERE module_name = 'oc.lov';

PROMPT ============================================================
PROMPT DONE. Test with:
PROMPT   curl http://129.153.17.160:8080/ords/cleanserite/oc/lov/active-currencies
PROMPT ============================================================
