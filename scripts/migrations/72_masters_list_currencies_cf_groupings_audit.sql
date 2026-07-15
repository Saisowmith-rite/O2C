--==============================================================
-- migrations/72_masters_list_currencies_cf_groupings_audit.sql
--
-- Same defect class as migration 71 (Countries / Units / Items):
-- the Currencies, Conversion Factors, Item Grouping and Customer
-- Audit History pages read ORDS auto-REST collections
-- (/oc_currencies/, /oc_conversion_factors/, /oc_item_groupings/,
-- /oc_customer_audit/), which always page at 25 rows. The Customer
-- Audit page is visibly broken already (~178 rows: only the OLDEST
-- 25 return, so entries after mid-June never show); the other three
-- break as soon as their tables pass 25 rows.
--
-- Fix — module GET endpoints with items_per_page 0:
--
--   GET /oc/masters/currencies
--   GET /oc/masters/conversion-factors
--   GET /oc/masters/item-groupings
--   GET /oc/masters/customer-audit     (ordered newest-first)
--   GET /oc/ratecards/:id/approvals    (full approval trail per card;
--       the Approval History page and rate card detail used the
--       auto-REST /oc_rate_card_approvals/ collection with a q filter
--       and default 25-row cap)
--
-- The VBCS service catalog re-points the existing operations to
-- these paths.
--
-- Depends on: core/ords/03_ords_masters.sql (oc.masters module),
--             models/volume/02_ords.sql (oc.ratecard module),
--             migrations/55 (oc_customer_audit table)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/5] GET /oc/masters/currencies
PROMPT ============================================================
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

PROMPT ============================================================
PROMPT [2/5] GET /oc/masters/conversion-factors
PROMPT ============================================================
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

PROMPT ============================================================
PROMPT [3/5] GET /oc/masters/item-groupings
PROMPT ============================================================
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

PROMPT ============================================================
PROMPT [4/5] GET /oc/masters/customer-audit  (newest first)
PROMPT ============================================================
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

PROMPT ============================================================
PROMPT [5/5] GET /oc/ratecards/:id/approvals  (full approval trail)
PROMPT ============================================================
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

PROMPT ============================================================
PROMPT Verify — all five should list a GET row
PROMPT ============================================================
SELECT m.name AS module_name, t.uri_template, h.method
  FROM user_ords_modules m
  JOIN user_ords_templates t ON t.module_id = m.id
  JOIN user_ords_handlers  h ON h.template_id = t.id
 WHERE ( ( m.name = 'oc.masters'
           AND t.uri_template IN ('currencies', 'conversion-factors', 'item-groupings', 'customer-audit') )
      OR ( m.name = 'oc.ratecard' AND t.uri_template = ':id/approvals' ) )
   AND h.method = 'GET'
 ORDER BY m.name, t.uri_template;

PROMPT Done — migration 72 complete.
