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

PROMPT -- rate-card-countries  (distinct countries that appear in ANY rate card's rate lines)
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'rate-card-countries');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'rate-card-countries',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT country_name
        FROM (
          SELECT DISTINCT TRIM(country) AS country_name
            FROM oc_rc_labor_line
           WHERE country IS NOT NULL
          UNION
          SELECT DISTINCT ct.country_name
            FROM oc_rc_vol_line_location loc
            JOIN oc_country ct ON ct.country_id = loc.country_id
        )
       WHERE country_name IS NOT NULL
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
