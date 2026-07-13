--==============================================================
-- migrations/71_masters_list_countries_units_items.sql
--
-- Countries / Units / Items pages: new records were invisible and
-- rows beyond 25 never loaded. The pages read the ORDS auto-REST
-- collections (/oc_countries/, /oc_catalogue_units/,
-- /oc_catalogue_items/), which ALWAYS page at 25 rows.
--
-- Fix — same pattern as migration 55 (customers / customer-groups):
-- module GET endpoints on oc.masters with p_items_per_page => 0 so
-- the full list returns in one response:
--
--   GET /oc/masters/countries
--   GET /oc/masters/catalogue-units
--   GET /oc/masters/catalogue-items
--
-- The VBCS chains (fetchCountriesChain, fetchUnitsChain,
-- fetchItemsChain, loadItemsPageDataChain) switch to these with a
-- nocache query param, mirroring fetchCustomersChain.
--
-- Depends on: core/ords/03_ords_masters.sql (oc.masters module)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] GET /oc/masters/countries
PROMPT ============================================================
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

PROMPT ============================================================
PROMPT [2/3] GET /oc/masters/catalogue-units
PROMPT ============================================================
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

PROMPT ============================================================
PROMPT [3/3] GET /oc/masters/catalogue-items
PROMPT ============================================================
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

PROMPT ============================================================
PROMPT Verify — all three should list a GET row
PROMPT ============================================================
SELECT m.name AS module_name, t.uri_template, h.method
  FROM user_ords_modules m
  JOIN user_ords_templates t ON t.module_id = m.id
  JOIN user_ords_handlers  h ON h.template_id = t.id
 WHERE m.name = 'oc.masters'
   AND t.uri_template IN ('countries', 'catalogue-units', 'catalogue-items')
   AND h.method = 'GET'
 ORDER BY t.uri_template;

PROMPT Done — migration 71 complete.
