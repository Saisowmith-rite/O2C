--==============================================================
-- 08_oc_ords_modules.sql
-- OC Volume Billing -- Custom ORDS modules
-- Run as: CLEANSERITE
--
-- Base path:  /ords/cleanserite/oc/...
--
-- Modules:
--   oc.lov          -- active-only lookup lists
--   oc.masters      -- master data CRUD helpers
--   oc.ratecard     -- nested create/read + state transitions
--   oc.revenuecalc  -- create/read + compute + state transitions
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- Clean slate so the script is idempotent.
BEGIN
  FOR m IN (SELECT name FROM user_ords_modules
             WHERE name IN ('oc.lov','oc.masters','oc.ratecard','oc.revenuecalc')) LOOP
    ORDS.DELETE_MODULE(p_module_name => m.name);
  END LOOP;
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT [1/4] Module oc.lov -- active-only lookups
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.lov',
    p_base_path      => '/oc/lov/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC lookup/LOV endpoints -- active rows only.');

  ----------------------------------------------------------------
  -- GET /oc/lov/active-customer-groups
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.lov',
    p_pattern     => 'active-customer-groups');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.lov',
    p_pattern      => 'active-customer-groups',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT group_id, group_name
        FROM oc_customer_group
       WHERE status = 'Active'
       ORDER BY UPPER(group_name)
    ]');

  ----------------------------------------------------------------
  -- GET /oc/lov/active-customers?group_id=...
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.lov',
    p_pattern     => 'active-customers');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.lov',
    p_pattern      => 'active-customers',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT c.customer_id, c.customer_name, c.group_id,
             g.group_name
        FROM oc_customer c
        JOIN oc_customer_group g ON g.group_id = c.group_id
       WHERE c.status = 'Active'
         AND (:group_id IS NULL OR c.group_id = :group_id)
       ORDER BY UPPER(c.customer_name)
    ]');

  ----------------------------------------------------------------
  -- GET /oc/lov/active-countries
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.lov',
    p_pattern     => 'active-countries');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.lov',
    p_pattern      => 'active-countries',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT country_id, continent, country_name, country_code
        FROM oc_country
       WHERE status = 'Active'
       ORDER BY continent, UPPER(country_name)
    ]');

  ----------------------------------------------------------------
  -- GET /oc/lov/active-currencies?country_id=...
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.lov',
    p_pattern     => 'active-currencies');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.lov',
    p_pattern      => 'active-currencies',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT cu.currency_id, cu.currency_code,
             ct.country_name, ct.country_code
        FROM oc_currency cu
        JOIN oc_country  ct ON ct.country_id = cu.country_id
       WHERE cu.status = 'Active'
         AND (:country_id IS NULL OR cu.country_id = :country_id)
       ORDER BY cu.currency_code
    ]');

  ----------------------------------------------------------------
  -- GET /oc/lov/active-items
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.lov',
    p_pattern     => 'active-items');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.lov',
    p_pattern      => 'active-items',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT item_id, item_name, description
        FROM oc_catalogue_item
       WHERE status = 'Active'
       ORDER BY UPPER(item_name)
    ]');

  ----------------------------------------------------------------
  -- GET /oc/lov/active-units
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.lov',
    p_pattern     => 'active-units');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.lov',
    p_pattern      => 'active-units',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT unit_id, unit_name, description
        FROM oc_catalogue_unit
       WHERE status = 'Active'
       ORDER BY UPPER(unit_name)
    ]');

  ----------------------------------------------------------------
  -- GET /oc/lov/items-with-lock
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.lov',
    p_pattern     => 'items-with-lock');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.lov',
    p_pattern      => 'items-with-lock',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT item_id, item_name, description, status, is_locked
        FROM v_oc_catalogue_item_lock
       ORDER BY UPPER(item_name)
    ]');

  ----------------------------------------------------------------
  -- GET /oc/lov/units-with-lock
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.lov',
    p_pattern     => 'units-with-lock');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.lov',
    p_pattern      => 'units-with-lock',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT unit_id, unit_name, description, status, is_locked
        FROM v_oc_catalogue_unit_lock
       ORDER BY UPPER(unit_name)
    ]');

  ----------------------------------------------------------------
  -- GET /oc/lov/conversion-factors?currency_from=...&currency_to=...
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.lov',
    p_pattern     => 'conversion-factors');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.lov',
    p_pattern      => 'conversion-factors',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT conversion_id, currency_from, currency_to,
             effective_start_date, multiplier_rate, divisor, status
        FROM oc_conversion_factor
       WHERE (:currency_from IS NULL OR currency_from = :currency_from)
         AND (:currency_to   IS NULL OR currency_to   = :currency_to)
       ORDER BY effective_start_date DESC
    ]');

  ----------------------------------------------------------------
  -- GET /oc/lov/projects-with-approved-ratecard?customer_id=...
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.lov',
    p_pattern     => 'projects-with-approved-ratecard');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.lov',
    p_pattern      => 'projects-with-approved-ratecard',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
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


PROMPT ============================================================
PROMPT [2/4] Module oc.masters -- master data CRUD helpers
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.masters',
    p_base_path      => '/oc/masters/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Master Data CRUD helpers.');

  ----------------------------------------------------------------
  -- POST /oc/masters/customer-groups -- create customer group
  ----------------------------------------------------------------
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

  ----------------------------------------------------------------
  -- POST /oc/masters/customers -- create customer under group
  ----------------------------------------------------------------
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
  INSERT INTO oc_customer (group_id, customer_name, status, created_by)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_body,'$.groupId')),
    JSON_VALUE(l_body,'$.customerName'),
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

  ----------------------------------------------------------------
  -- POST /oc/masters/countries
  ----------------------------------------------------------------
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
  INSERT INTO oc_country (continent, country_name, country_code, status, created_by)
  VALUES (
    JSON_VALUE(l_body,'$.continent'),
    JSON_VALUE(l_body,'$.countryName'),
    JSON_VALUE(l_body,'$.countryCode'),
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

  ----------------------------------------------------------------
  -- POST /oc/masters/currencies
  ----------------------------------------------------------------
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

  ----------------------------------------------------------------
  -- POST /oc/masters/conversion-factors
  ----------------------------------------------------------------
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
    TO_NUMBER(JSON_VALUE(l_body,'$.divisor')),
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

  ----------------------------------------------------------------
  -- POST /oc/masters/catalogue-items
  ----------------------------------------------------------------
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
  INSERT INTO oc_catalogue_item (item_name, description, status, created_by)
  VALUES (
    JSON_VALUE(l_body,'$.itemName'),
    JSON_VALUE(l_body,'$.description'),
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

  ----------------------------------------------------------------
  -- POST /oc/masters/catalogue-units
  ----------------------------------------------------------------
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
  INSERT INTO oc_catalogue_unit (unit_name, description, status, created_by)
  VALUES (
    JSON_VALUE(l_body,'$.unitName'),
    JSON_VALUE(l_body,'$.description'),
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

  COMMIT;
END;
/


PROMPT ============================================================
PROMPT [3/4] Module oc.ratecard -- nested CRUD + state transitions
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.ratecard',
    p_base_path      => '/oc/ratecards/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Volume Billing Rate Card (T1) -- nested JSON.');

  ----------------------------------------------------------------
  -- POST /oc/ratecards  -- create header + lines + slabs + tiers
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>'');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => '',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => q'[
DECLARE
  l_payload    CLOB := :body_text;
  l_rc_id      NUMBER;
  l_rc_num     VARCHAR2(40);
  l_line_id    NUMBER;
  l_status     VARCHAR2(20);
BEGIN
  INSERT INTO oc_rate_card (
    client_id, client_name, opportunity_name, opportunity_id,
    currency_code, contract_number, status, version_no, created_by)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_payload,'$.clientId')),
    JSON_VALUE(l_payload,'$.clientName'),
    JSON_VALUE(l_payload,'$.opportunityName'),
    JSON_VALUE(l_payload,'$.opportunityId'),
    JSON_VALUE(l_payload,'$.currencyCode'),
    JSON_VALUE(l_payload,'$.contractNumber'),
    NVL(JSON_VALUE(l_payload,'$.status'),'Draft'),
    NVL(TO_NUMBER(JSON_VALUE(l_payload,'$.versionNo')),1),
    JSON_VALUE(l_payload,'$.createdBy'))
  RETURNING rate_card_id, rate_card_number, status
       INTO l_rc_id, l_rc_num, l_status;

  -- lines
  FOR ln IN (
    SELECT line_no, item_id, item_name, unit_id, unit_name, rate_type,
           rate_val, fixed_amount, mbg_applicable, mbg_amount,
           deadband_applicable, deadband_type, baseline_volume,
           upside_pct, downside_pct, arc_unit_rate, rrc_unit_rate,
           revenue_calc_from, quarterly_adhoc, slabs_json, tiers_json
      FROM JSON_TABLE(l_payload, '$.lines[*]'
        COLUMNS (
          line_no              NUMBER          PATH '$.lineNo',
          item_id              NUMBER          PATH '$.itemId',
          item_name            VARCHAR2(150)   PATH '$.itemName',
          unit_id              NUMBER          PATH '$.unitId',
          unit_name            VARCHAR2(100)   PATH '$.unitName',
          rate_type            VARCHAR2(30)    PATH '$.rateType',
          rate_val             NUMBER          PATH '$.rate',
          fixed_amount         NUMBER          PATH '$.fixedAmount',
          mbg_applicable       VARCHAR2(3)     PATH '$.mbgApplicable',
          mbg_amount           NUMBER          PATH '$.mbgAmount',
          deadband_applicable  VARCHAR2(3)     PATH '$.deadbandApplicable',
          deadband_type        VARCHAR2(30)    PATH '$.deadbandType',
          baseline_volume      NUMBER          PATH '$.baselineVolume',
          upside_pct           NUMBER          PATH '$.upsidePct',
          downside_pct         NUMBER          PATH '$.downsidePct',
          arc_unit_rate        NUMBER          PATH '$.arcUnitRate',
          rrc_unit_rate        NUMBER          PATH '$.rrcUnitRate',
          revenue_calc_from    VARCHAR2(30)    PATH '$.revenueCalcFrom',
          quarterly_adhoc      VARCHAR2(3)     PATH '$.quarterlyAdhoc',
          slabs_json           CLOB   FORMAT JSON PATH '$.slabs',
          tiers_json           CLOB   FORMAT JSON PATH '$.tiers'))) LOOP

    INSERT INTO oc_rate_card_line (
      rate_card_id, line_no, item_id, item_name, unit_id, unit_name,
      rate_type, rate, fixed_amount,
      mbg_applicable, mbg_amount,
      deadband_applicable, deadband_type,
      baseline_volume, upside_pct, downside_pct,
      arc_unit_rate, rrc_unit_rate,
      revenue_calc_from, quarterly_adhoc)
    VALUES (
      l_rc_id, ln.line_no, ln.item_id, ln.item_name, ln.unit_id, ln.unit_name,
      ln.rate_type, ln.rate_val, ln.fixed_amount,
      NVL(ln.mbg_applicable,'No'), ln.mbg_amount,
      NVL(ln.deadband_applicable,'No'), ln.deadband_type,
      ln.baseline_volume, ln.upside_pct, ln.downside_pct,
      ln.arc_unit_rate, ln.rrc_unit_rate,
      ln.revenue_calc_from, NVL(ln.quarterly_adhoc,'No'))
    RETURNING line_id INTO l_line_id;

    -- slabs (Slab Incr / Slab Bulk)
    IF ln.slabs_json IS NOT NULL THEN
      INSERT INTO oc_rate_card_slab (line_id, slab_no, volume_from, volume_to, slab_rate)
      SELECT l_line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate
        FROM JSON_TABLE(ln.slabs_json, '$[*]'
             COLUMNS (slab_no     NUMBER PATH '$.slabNo',
                      volume_from NUMBER PATH '$.volumeFrom',
                      volume_to   NUMBER PATH '$.volumeTo',
                      slab_rate   NUMBER PATH '$.slabRate')) s;
    END IF;

    -- tiers (Tier Based / Tier Range Based)
    IF ln.tiers_json IS NOT NULL THEN
      INSERT INTO oc_rate_card_tier (
        line_id, direction, tier_no, tier_label,
        unit_rate_change_pct, tier_unit_rate, tier_amount,
        volume_from, volume_to)
      SELECT l_line_id, t.direction, t.tier_no, t.tier_label,
             t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
             t.volume_from, t.volume_to
        FROM JSON_TABLE(ln.tiers_json, '$[*]'
             COLUMNS (direction           VARCHAR2(3)   PATH '$.direction',
                      tier_no             NUMBER        PATH '$.tierNo',
                      tier_label          VARCHAR2(30)  PATH '$.tierLabel',
                      unit_rate_change_pct NUMBER       PATH '$.unitRateChangePct',
                      tier_unit_rate      NUMBER        PATH '$.tierUnitRate',
                      tier_amount         NUMBER        PATH '$.tierAmount',
                      volume_from         NUMBER        PATH '$.volumeFrom',
                      volume_to           NUMBER        PATH '$.volumeTo')) t;
    END IF;
  END LOOP;

  :status_code := 201;
  HTP.P('{"rateCardId":' || l_rc_id ||
        ',"rateCardNumber":"' || l_rc_num ||
        '","status":"' || l_status || '"}');
  COMMIT;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  ----------------------------------------------------------------
  -- GET /oc/ratecards/:id -- nested JSON
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>':id');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => ':id',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_media,
    p_source       => q'[
SELECT 'application/json',
 JSON_OBJECT(
   'rateCardId'       VALUE rc.rate_card_id,
   'rateCardNumber'   VALUE rc.rate_card_number,
   'clientId'         VALUE rc.client_id,
   'clientName'       VALUE rc.client_name,
   'opportunityName'  VALUE rc.opportunity_name,
   'opportunityId'    VALUE rc.opportunity_id,
   'currencyCode'     VALUE rc.currency_code,
   'contractNumber'   VALUE rc.contract_number,
   'status'           VALUE rc.status,
   'versionNo'        VALUE rc.version_no,
   'createdBy'        VALUE rc.created_by,
   'createdOn'        VALUE rc.created_on,
   'lines'            VALUE (
     SELECT JSON_ARRAYAGG(
       JSON_OBJECT(
         'lineId'             VALUE ln.line_id,
         'lineNo'             VALUE ln.line_no,
         'itemId'             VALUE ln.item_id,
         'itemName'           VALUE ln.item_name,
         'unitId'             VALUE ln.unit_id,
         'unitName'           VALUE ln.unit_name,
         'rateType'           VALUE ln.rate_type,
         'rate'               VALUE ln.rate,
         'fixedAmount'        VALUE ln.fixed_amount,
         'mbgApplicable'      VALUE ln.mbg_applicable,
         'mbgAmount'          VALUE ln.mbg_amount,
         'deadbandApplicable' VALUE ln.deadband_applicable,
         'deadbandType'       VALUE ln.deadband_type,
         'baselineVolume'     VALUE ln.baseline_volume,
         'upsidePct'          VALUE ln.upside_pct,
         'downsidePct'        VALUE ln.downside_pct,
         'arcUnitRate'        VALUE ln.arc_unit_rate,
         'rrcUnitRate'        VALUE ln.rrc_unit_rate,
         'revenueCalcFrom'    VALUE ln.revenue_calc_from,
         'quarterlyAdhoc'     VALUE ln.quarterly_adhoc,
         'slabs' VALUE (
           SELECT JSON_ARRAYAGG(
             JSON_OBJECT(
               'slabNo' VALUE s.slab_no,
               'volumeFrom' VALUE s.volume_from,
               'volumeTo'   VALUE s.volume_to,
               'slabRate'   VALUE s.slab_rate)
             ORDER BY s.slab_no RETURNING CLOB)
             FROM oc_rate_card_slab s
            WHERE s.line_id = ln.line_id),
         'tiers' VALUE (
           SELECT JSON_ARRAYAGG(
             JSON_OBJECT(
               'direction'          VALUE t.direction,
               'tierNo'             VALUE t.tier_no,
               'tierLabel'          VALUE t.tier_label,
               'unitRateChangePct'  VALUE t.unit_rate_change_pct,
               'tierUnitRate'       VALUE t.tier_unit_rate,
               'tierAmount'         VALUE t.tier_amount,
               'volumeFrom'        VALUE t.volume_from,
               'volumeTo'          VALUE t.volume_to)
             ORDER BY t.direction, t.tier_no RETURNING CLOB)
             FROM oc_rate_card_tier t
            WHERE t.line_id = ln.line_id)
         RETURNING CLOB)
         ORDER BY ln.line_no RETURNING CLOB)
       FROM oc_rate_card_line ln
      WHERE ln.rate_card_id = rc.rate_card_id)
   RETURNING CLOB)
  FROM oc_rate_card rc
 WHERE rc.rate_card_id = :id
    ]');

  ----------------------------------------------------------------
  -- GET /oc/ratecards -- list all (uses summary view)
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>'list');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => 'list',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT rate_card_id, rate_card_number, client_name,
             opportunity_name, currency_code, contract_number,
             status, created_by, created_on, line_count
        FROM v_oc_rate_card_summary
       WHERE (:status IS NULL OR status = :status)
         AND (:client_name IS NULL OR UPPER(client_name) LIKE '%' || UPPER(:client_name) || '%')
       ORDER BY created_on DESC
    ]');

  ----------------------------------------------------------------
  -- State transitions: POST /oc/ratecards/:id/<action>
  ----------------------------------------------------------------
  FOR a IN (
    SELECT 'submit'      pattern, 'Submit'      action, 'Draft,PendingL1' from_st, 'PendingL1' to_st FROM dual UNION ALL
    SELECT 'approve-l1', 'ApproveL1', 'PendingL1', 'PendingL2' FROM dual UNION ALL
    SELECT 'approve-l2', 'ApproveL2', 'PendingL2', 'Approved'  FROM dual UNION ALL
    SELECT 'reject',     'Reject',    'PendingL1,PendingL2', 'Rejected'  FROM dual UNION ALL
    SELECT 'cancel',     'Cancel',    'Draft,PendingL1,PendingL2,Approved,Rejected', 'Cancelled' FROM dual
  ) LOOP
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard',
      p_pattern => ':id/' || a.pattern);
    ORDS.DEFINE_HANDLER(
      p_module_name => 'oc.ratecard',
      p_pattern     => ':id/' || a.pattern,
      p_method      => 'POST',
      p_source_type => ORDS.source_type_plsql,
      p_mimes_allowed=> 'application/json',
      p_source      => q'[
DECLARE
  l_body     CLOB := :body_text;
  l_user     VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_comments VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
  l_prev     VARCHAR2(20);
  l_allowed  VARCHAR2(200) := ']' || a.from_st || q'[';
  l_to       VARCHAR2(20)  := ']' || a.to_st   || q'[';
  l_action   VARCHAR2(30)  := ']' || a.action  || q'[';
BEGIN
  SELECT status INTO l_prev FROM oc_rate_card
    WHERE rate_card_id = :id FOR UPDATE;

  IF INSTR(','||l_allowed||',' , ','||l_prev||',') = 0 THEN
    :status_code := 409;
    HTP.P('{"error":"invalid transition from ' || l_prev ||
          ' via ' || l_action || '"}');
    RETURN;
  END IF;

  -- SOD enforcement
  IF l_action = 'ApproveL1' THEN
    DECLARE l_sub VARCHAR2(100);
    BEGIN
      SELECT submitted_by INTO l_sub FROM oc_rate_card WHERE rate_card_id = :id;
      IF l_sub IS NOT NULL AND UPPER(l_sub) = UPPER(l_user) THEN
        :status_code := 403;
        HTP.P('{"error":"SOD: L1 approver cannot equal submitter"}');
        RETURN;
      END IF;
    END;
  ELSIF l_action = 'ApproveL2' THEN
    DECLARE l_l1 VARCHAR2(100);
    BEGIN
      SELECT l1_approved_by INTO l_l1 FROM oc_rate_card WHERE rate_card_id = :id;
      IF l_l1 IS NOT NULL AND UPPER(l_l1) = UPPER(l_user) THEN
        :status_code := 403;
        HTP.P('{"error":"SOD: L2 approver cannot equal L1 approver"}');
        RETURN;
      END IF;
    END;
  END IF;

  UPDATE oc_rate_card
     SET status           = l_to,
         updated_by       = l_user,
         updated_on       = SYSTIMESTAMP,
         submitted_by     = CASE WHEN l_action='Submit'     THEN l_user ELSE submitted_by     END,
         submitted_on     = CASE WHEN l_action='Submit'     THEN SYSTIMESTAMP ELSE submitted_on END,
         l1_approved_by   = CASE WHEN l_action='ApproveL1'  THEN l_user ELSE l1_approved_by   END,
         l1_approved_on   = CASE WHEN l_action='ApproveL1'  THEN SYSTIMESTAMP ELSE l1_approved_on END,
         l2_approved_by   = CASE WHEN l_action='ApproveL2'  THEN l_user ELSE l2_approved_by   END,
         l2_approved_on   = CASE WHEN l_action='ApproveL2'  THEN SYSTIMESTAMP ELSE l2_approved_on END,
         cancelled_by     = CASE WHEN l_action='Cancel'     THEN l_user ELSE cancelled_by     END,
         cancelled_on     = CASE WHEN l_action='Cancel'     THEN SYSTIMESTAMP ELSE cancelled_on END,
         rejection_reason = CASE WHEN l_action='Reject'     THEN l_comments ELSE rejection_reason END
   WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card_approval (
    rate_card_id, action, prev_status, new_status, performed_by, comments)
  VALUES (:id, l_action, l_prev, l_to, l_user, l_comments);

  COMMIT;
  HTP.P('{"rateCardId":' || :id || ',"prevStatus":"' || l_prev ||
        '","status":"' || l_to || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
      ]');
  END LOOP;

  ----------------------------------------------------------------
  -- POST /oc/ratecards/:id/copy -- clone to new Draft
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>':id/copy');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard',
    p_pattern     => ':id/copy',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source      => q'[
DECLARE
  l_body  CLOB := :body_text;
  l_user  VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_new   NUMBER;
  l_src   oc_rate_card%ROWTYPE;
BEGIN
  SELECT * INTO l_src FROM oc_rate_card WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card (
    client_id, client_name, opportunity_name, opportunity_id,
    currency_code, contract_number, status, version_no, created_by)
  VALUES (
    l_src.client_id, l_src.client_name, l_src.opportunity_name, l_src.opportunity_id,
    l_src.currency_code, l_src.contract_number, 'Draft', NVL(l_src.version_no,1) + 1, l_user)
  RETURNING rate_card_id INTO l_new;

  INSERT INTO oc_rate_card_line (
    rate_card_id, line_no, item_id, item_name, unit_id, unit_name,
    rate_type, rate, fixed_amount,
    mbg_applicable, mbg_amount,
    deadband_applicable, deadband_type,
    baseline_volume, upside_pct, downside_pct,
    arc_unit_rate, rrc_unit_rate,
    revenue_calc_from, quarterly_adhoc)
  SELECT l_new, line_no, item_id, item_name, unit_id, unit_name,
         rate_type, rate, fixed_amount,
         mbg_applicable, mbg_amount,
         deadband_applicable, deadband_type,
         baseline_volume, upside_pct, downside_pct,
         arc_unit_rate, rrc_unit_rate,
         revenue_calc_from, quarterly_adhoc
    FROM oc_rate_card_line WHERE rate_card_id = :id;

  -- copy slabs
  INSERT INTO oc_rate_card_slab (line_id, slab_no, volume_from, volume_to, slab_rate)
  SELECT nl.line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate
    FROM oc_rate_card_line ol
    JOIN oc_rate_card_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
    JOIN oc_rate_card_slab  s  ON s.line_id = ol.line_id
   WHERE ol.rate_card_id = :id;

  -- copy tiers
  INSERT INTO oc_rate_card_tier (
    line_id, direction, tier_no, tier_label,
    unit_rate_change_pct, tier_unit_rate, tier_amount,
    volume_from, volume_to)
  SELECT nl.line_id, t.direction, t.tier_no, t.tier_label,
         t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
         t.volume_from, t.volume_to
    FROM oc_rate_card_line ol
    JOIN oc_rate_card_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
    JOIN oc_rate_card_tier  t  ON t.line_id = ol.line_id
   WHERE ol.rate_card_id = :id;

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
    ]');

  COMMIT;
END;
/


PROMPT ============================================================
PROMPT [4/4] Module oc.revenuecalc -- create / compute / transitions
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.revenuecalc',
    p_base_path      => '/oc/revenue-calc/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Volume Billing Revenue Calculation (T2).');

  ----------------------------------------------------------------
  -- POST /oc/revenue-calc -- create draft from project+period
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc', p_pattern=>'');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.revenuecalc',
    p_pattern     => '',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source      => q'[
DECLARE
  l_body     CLOB := :body_text;
  l_project  NUMBER := TO_NUMBER(JSON_VALUE(l_body,'$.projectId'));
  l_period   VARCHAR2(10) := JSON_VALUE(l_body,'$.periodLabel');
  l_user     VARCHAR2(100):= JSON_VALUE(l_body,'$.createdBy');
  l_calc_id  NUMBER;
  l_calc_num VARCHAR2(40);
  l_mm       NUMBER(2);
  l_yyyy     NUMBER(4);
  l_rc_id    NUMBER;
  l_ccy      VARCHAR2(10);
  l_cust_id  NUMBER;
  l_cust_nm  VARCHAR2(200);
  l_proj_num VARCHAR2(40);
  l_proj_nm  VARCHAR2(200);
BEGIN
  -- resolve period MMM-YYYY
  l_mm   := TO_NUMBER(TO_CHAR(TO_DATE('01-' || l_period,'DD-MON-YYYY'),'MM'));
  l_yyyy := TO_NUMBER(SUBSTR(l_period, INSTR(l_period,'-')+1));

  SELECT v.approved_rate_card_id, v.currency_code,
         v.customer_id, v.customer_name,
         v.project_number, v.project_name
    INTO l_rc_id, l_ccy, l_cust_id, l_cust_nm, l_proj_num, l_proj_nm
    FROM v_oc_project_with_rc v
   WHERE v.project_id = l_project;

  INSERT INTO oc_revenue_calc (
    customer_id, customer_name, project_id, project_number, project_name,
    rate_card_id, period_label, period_year, period_month,
    currency_code, status, created_by)
  VALUES (l_cust_id, l_cust_nm, l_project, l_proj_num, l_proj_nm,
          l_rc_id, l_period, l_yyyy, l_mm,
          l_ccy, 'Draft', l_user)
  RETURNING calc_id, calc_number INTO l_calc_id, l_calc_num;

  -- seed lines from rate card
  INSERT INTO oc_revenue_calc_line (
    calc_id, rate_card_line_id, line_no, item_name, unit_name,
    rate_type, baseline_volume, upper_boundary, lower_boundary, accrued_volume)
  SELECT l_calc_id, rcl.line_id, rcl.line_no, rcl.item_name, rcl.unit_name,
         rcl.rate_type, rcl.baseline_volume,
         CASE WHEN rcl.upside_pct   IS NULL THEN NULL
              ELSE rcl.baseline_volume * (1 + rcl.upside_pct/100) END,
         CASE WHEN rcl.downside_pct IS NULL THEN NULL
              ELSE rcl.baseline_volume * (1 - rcl.downside_pct/100) END,
         0
    FROM oc_rate_card_line rcl
   WHERE rcl.rate_card_id = l_rc_id;

  COMMIT;
  :status_code := 201;
  HTP.P('{"calcId":' || l_calc_id ||
        ',"calcNumber":"' || l_calc_num ||
        '","status":"Draft"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  ----------------------------------------------------------------
  -- GET /oc/revenue-calc/:id -- nested JSON
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc', p_pattern=>':id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.revenuecalc',
    p_pattern     => ':id',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_media,
    p_source      => q'[
SELECT 'application/json',
 JSON_OBJECT(
   'calcId'             VALUE rc.calc_id,
   'calcNumber'         VALUE rc.calc_number,
   'customerId'         VALUE rc.customer_id,
   'customerName'       VALUE rc.customer_name,
   'projectId'          VALUE rc.project_id,
   'projectNumber'      VALUE rc.project_number,
   'projectName'        VALUE rc.project_name,
   'rateCardId'         VALUE rc.rate_card_id,
   'periodLabel'        VALUE rc.period_label,
   'currencyCode'       VALUE rc.currency_code,
   'totalCalcRevenue'   VALUE rc.total_calc_revenue,
   'totalFinalBilling'  VALUE rc.total_final_billing,
   'status'             VALUE rc.status,
   'lines' VALUE (
     SELECT JSON_ARRAYAGG(
       JSON_OBJECT(
         'lineId'             VALUE ln.line_id,
         'rateCardLineId'     VALUE ln.rate_card_line_id,
         'lineNo'             VALUE ln.line_no,
         'itemName'           VALUE ln.item_name,
         'unitName'           VALUE ln.unit_name,
         'rateType'           VALUE ln.rate_type,
         'baselineVolume'     VALUE ln.baseline_volume,
         'upperBoundary'      VALUE ln.upper_boundary,
         'lowerBoundary'      VALUE ln.lower_boundary,
         'accruedVolume'      VALUE ln.accrued_volume,
         'calculatedRevenue'  VALUE ln.calculated_revenue,
         'finalBillingAmount' VALUE ln.final_billing_amount,
         'mbgOverrideFlag'    VALUE ln.mbg_override_flag,
         'zoneLabel'          VALUE ln.zone_label,
         'correctionAmount'   VALUE ln.correction_amount,
         'holdFlag'           VALUE ln.hold_flag,
         'breakdown'          VALUE ln.breakdown_json FORMAT JSON
         RETURNING CLOB)
       ORDER BY ln.line_no RETURNING CLOB)
       FROM oc_revenue_calc_line ln
      WHERE ln.calc_id = rc.calc_id)
   RETURNING CLOB)
  FROM oc_revenue_calc rc
 WHERE rc.calc_id = :id
    ]');

  ----------------------------------------------------------------
  -- GET /oc/revenue-calc/list -- list all
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc', p_pattern=>'list');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.revenuecalc',
    p_pattern      => 'list',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT calc_id, calc_number, customer_name, project_number,
             project_name, period_label, currency_code,
             total_calc_revenue, total_final_billing, status,
             created_by, created_on
        FROM oc_revenue_calc
       WHERE (:status IS NULL OR status = :status)
         AND (:customer_name IS NULL OR UPPER(customer_name) LIKE '%' || UPPER(:customer_name) || '%')
         AND (:project_number IS NULL OR project_number = :project_number)
       ORDER BY created_on DESC
    ]');

  ----------------------------------------------------------------
  -- POST /oc/revenue-calc/:id/volumes -- upsert accrued volumes
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc', p_pattern=>':id/volumes');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.revenuecalc',
    p_pattern     => ':id/volumes',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source      => q'[
DECLARE
  l_body CLOB := :body_text;
  l_cnt  NUMBER := 0;
BEGIN
  FOR v IN (
    SELECT line_id, accrued_volume
      FROM JSON_TABLE(l_body, '$.volumes[*]'
        COLUMNS (line_id        NUMBER PATH '$.lineId',
                 accrued_volume NUMBER PATH '$.accruedVolume'))) LOOP
    UPDATE oc_revenue_calc_line
       SET accrued_volume = v.accrued_volume
     WHERE line_id = v.line_id
       AND calc_id = :id;
    l_cnt := l_cnt + SQL%ROWCOUNT;
  END LOOP;
  COMMIT;
  HTP.P('{"updated":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  ----------------------------------------------------------------
  -- POST /oc/revenue-calc/:id/compute -- run PKG_OC_CALC
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc', p_pattern=>':id/compute');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.revenuecalc',
    p_pattern     => ':id/compute',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source      => q'[
DECLARE
  l_total  NUMBER;
  l_final  NUMBER;
BEGIN
  pkg_oc_calc.compute_calc(p_calc_id => :id);

  SELECT SUM(calculated_revenue), SUM(final_billing_amount)
    INTO l_total, l_final
    FROM oc_revenue_calc_line WHERE calc_id = :id;

  UPDATE oc_revenue_calc
     SET total_calc_revenue  = l_total,
         total_final_billing = l_final,
         updated_on          = SYSTIMESTAMP
   WHERE calc_id = :id;

  COMMIT;
  HTP.P('{"calcId":' || :id ||
        ',"totalCalcRevenue":' || NVL(TO_CHAR(l_total),'null') ||
        ',"totalFinalBilling":' || NVL(TO_CHAR(l_final),'null') || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  ----------------------------------------------------------------
  -- State transitions: Submit / ApproveL1 / FinalApprove / Reject
  ----------------------------------------------------------------
  FOR a IN (
    SELECT 'submit'          pattern, 'Submit'       action, 'Draft'                  from_st, 'PendingL1' to_st FROM dual UNION ALL
    SELECT 'approve-l1',     'ApproveL1',    'PendingL1',            'PendingL2'      FROM dual UNION ALL
    SELECT 'final-approve',  'FinalApprove', 'PendingL2',            'Posted'         FROM dual UNION ALL
    SELECT 'reject',         'Reject',       'PendingL1,PendingL2',  'Rejected'       FROM dual
  ) LOOP
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc',
      p_pattern => ':id/' || a.pattern);
    ORDS.DEFINE_HANDLER(
      p_module_name => 'oc.revenuecalc',
      p_pattern     => ':id/' || a.pattern,
      p_method      => 'POST',
      p_source_type => ORDS.source_type_plsql,
      p_mimes_allowed=> 'application/json',
      p_source      => q'[
DECLARE
  l_body     CLOB := :body_text;
  l_user     VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_comments VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
  l_erp      VARCHAR2(80)  := JSON_VALUE(l_body,'$.postedReference');
  l_prev     VARCHAR2(20);
  l_allowed  VARCHAR2(200) := ']' || a.from_st || q'[';
  l_to       VARCHAR2(20)  := ']' || a.to_st   || q'[';
  l_action   VARCHAR2(30)  := ']' || a.action  || q'[';
BEGIN
  SELECT status INTO l_prev FROM oc_revenue_calc
    WHERE calc_id = :id FOR UPDATE;

  IF INSTR(','||l_allowed||',' , ','||l_prev||',') = 0 THEN
    :status_code := 409;
    HTP.P('{"error":"invalid transition from ' || l_prev || ' via ' || l_action || '"}');
    RETURN;
  END IF;

  -- SOD enforcement
  IF l_action = 'ApproveL1' THEN
    DECLARE l_sub VARCHAR2(100);
    BEGIN
      SELECT submitted_by INTO l_sub FROM oc_revenue_calc WHERE calc_id = :id;
      IF l_sub IS NOT NULL AND UPPER(l_sub) = UPPER(l_user) THEN
        :status_code := 403;
        HTP.P('{"error":"SOD: L1 approver cannot equal submitter"}');
        RETURN;
      END IF;
    END;
  ELSIF l_action = 'FinalApprove' THEN
    DECLARE l_l1 VARCHAR2(100);
    BEGIN
      SELECT l1_approved_by INTO l_l1 FROM oc_revenue_calc WHERE calc_id = :id;
      IF l_l1 IS NOT NULL AND UPPER(l_l1) = UPPER(l_user) THEN
        :status_code := 403;
        HTP.P('{"error":"SOD: L2 approver cannot equal L1 approver"}');
        RETURN;
      END IF;
    END;
  END IF;

  UPDATE oc_revenue_calc
     SET status           = l_to,
         updated_by       = l_user,
         updated_on       = SYSTIMESTAMP,
         submitted_by     = CASE WHEN l_action='Submit'       THEN l_user ELSE submitted_by     END,
         submitted_on     = CASE WHEN l_action='Submit'       THEN SYSTIMESTAMP ELSE submitted_on END,
         l1_approved_by   = CASE WHEN l_action='ApproveL1'    THEN l_user ELSE l1_approved_by   END,
         l1_approved_on   = CASE WHEN l_action='ApproveL1'    THEN SYSTIMESTAMP ELSE l1_approved_on END,
         l2_approved_by   = CASE WHEN l_action='FinalApprove' THEN l_user ELSE l2_approved_by   END,
         l2_approved_on   = CASE WHEN l_action='FinalApprove' THEN SYSTIMESTAMP ELSE l2_approved_on END,
         posted_on        = CASE WHEN l_action='FinalApprove' THEN SYSTIMESTAMP ELSE posted_on  END,
         posted_reference = CASE WHEN l_action='FinalApprove' THEN l_erp ELSE posted_reference  END,
         rejection_reason = CASE WHEN l_action='Reject'       THEN l_comments ELSE rejection_reason END
   WHERE calc_id = :id;

  INSERT INTO oc_revenue_calc_approval (
    calc_id, action, prev_status, new_status, performed_by, comments)
  VALUES (:id, l_action, l_prev, l_to, l_user, l_comments);

  COMMIT;
  HTP.P('{"calcId":' || :id || ',"prevStatus":"' || l_prev ||
        '","status":"' || l_to || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
      ]');
  END LOOP;

  ----------------------------------------------------------------
  -- POST /oc/revenue-calc/:id/lines/:line_id/correct -- L2 correction
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc',
    p_pattern=>':id/lines/:line_id/correct');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.revenuecalc',
    p_pattern     => ':id/lines/:line_id/correct',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source      => q'[
DECLARE
  l_body   CLOB := :body_text;
  l_user   VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_amt    NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.correctionAmount'));
  l_cmt    VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
BEGIN
  UPDATE oc_revenue_calc_line
     SET correction_amount = l_amt,
         final_billing_amount = NVL(calculated_revenue,0) + NVL(l_amt,0)
   WHERE calc_id = :id AND line_id = :line_id;

  INSERT INTO oc_revenue_calc_approval (calc_id, action, prev_status, new_status, performed_by, comments)
    VALUES (:id, 'Correct', NULL, NULL, l_user,
            'line_id=' || :line_id || ' correction=' || l_amt ||
            CASE WHEN l_cmt IS NOT NULL THEN ' / ' || l_cmt END);

  COMMIT;
  HTP.P('{"lineId":' || :line_id || ',"correctionAmount":' || NVL(TO_CHAR(l_amt),'null') || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  ----------------------------------------------------------------
  -- POST /oc/revenue-calc/:id/lines/:line_id/hold -- toggle hold
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.revenuecalc',
    p_pattern=>':id/lines/:line_id/hold');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.revenuecalc',
    p_pattern     => ':id/lines/:line_id/hold',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source      => q'[
DECLARE
  l_body CLOB := :body_text;
  l_flag VARCHAR2(1) := NVL(JSON_VALUE(l_body,'$.holdFlag'),'Y');
  l_user VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
BEGIN
  UPDATE oc_revenue_calc_line
     SET hold_flag = l_flag
   WHERE calc_id = :id AND line_id = :line_id;

  INSERT INTO oc_revenue_calc_approval (calc_id, action, prev_status, new_status, performed_by, comments)
    VALUES (:id, CASE WHEN l_flag='Y' THEN 'Hold' ELSE 'ReleaseHold' END,
            NULL, NULL, l_user, 'line_id=' || :line_id);

  COMMIT;
  HTP.P('{"lineId":' || :line_id || ',"holdFlag":"' || l_flag || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  COMMIT;
END;
/


PROMPT ============================================================
PROMPT Verify modules
PROMPT ============================================================

SELECT name, uri_prefix, status
  FROM user_ords_modules
 WHERE name LIKE 'oc.%'
 ORDER BY name;

SELECT m.name, t.uri_template, h.method
  FROM user_ords_modules  m
  JOIN user_ords_templates t ON t.module_id = m.id
  JOIN user_ords_handlers  h ON h.template_id = t.id
 WHERE m.name LIKE 'oc.%'
 ORDER BY m.name, t.uri_template, h.method;

PROMPT >> 08_oc_ords_modules.sql complete.


--==============================================================
-- Rollback (commented).
--==============================================================
-- BEGIN
--   ORDS.DELETE_MODULE(p_module_name => 'oc.revenuecalc');
--   ORDS.DELETE_MODULE(p_module_name => 'oc.ratecard');
--   ORDS.DELETE_MODULE(p_module_name => 'oc.masters');
--   ORDS.DELETE_MODULE(p_module_name => 'oc.lov');
--   COMMIT;
-- END;
-- /
