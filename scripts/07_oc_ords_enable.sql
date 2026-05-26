--==============================================================
-- 07_oc_ords_enable.sql
-- OC Volume Billing -- ORDS auto-REST enablement for OC_ tables/views
-- Run as: CLEANSERITE
--
-- Pre-req: schema is already ORDS-enabled.
-- Effect:  each table gets auto-REST at
--          http://<host>:8080/ords/cleanserite/<alias>/
-- Custom business endpoints (LOVs, nested rate card, compute,
-- state transitions) are in 08_oc_ords_modules.sql.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] ORDS.ENABLE_OBJECT -- OC tables and views
PROMPT ============================================================

DECLARE
  PROCEDURE enable_tbl(p_object VARCHAR2, p_alias VARCHAR2) IS
  BEGIN
    ORDS.ENABLE_OBJECT(
      p_enabled        => TRUE,
      p_schema         => 'CLEANSERITE',
      p_object         => p_object,
      p_object_type    => 'TABLE',
      p_object_alias   => p_alias,
      p_auto_rest_auth => FALSE
    );
    DBMS_OUTPUT.PUT_LINE('  enabled TABLE  ' || p_object || ' -> ' || p_alias);
  END;

  PROCEDURE enable_view(p_object VARCHAR2, p_alias VARCHAR2) IS
  BEGIN
    ORDS.ENABLE_OBJECT(
      p_enabled        => TRUE,
      p_schema         => 'CLEANSERITE',
      p_object         => p_object,
      p_object_type    => 'VIEW',
      p_object_alias   => p_alias,
      p_auto_rest_auth => FALSE
    );
    DBMS_OUTPUT.PUT_LINE('  enabled VIEW   ' || p_object || ' -> ' || p_alias);
  END;
BEGIN
  ----------------------------------------------------------------
  -- Master Data (Part A)
  ----------------------------------------------------------------
  enable_tbl('OC_CUSTOMER_GROUP',          'oc_customer_groups');
  enable_tbl('OC_CUSTOMER',                'oc_customers');
  enable_tbl('OC_COUNTRY',                 'oc_countries');
  enable_tbl('OC_CURRENCY',                'oc_currencies');
  enable_tbl('OC_CONVERSION_FACTOR',       'oc_conversion_factors');
  enable_tbl('OC_CATALOGUE_ITEM',          'oc_catalogue_items');
  enable_tbl('OC_CATALOGUE_UNIT',          'oc_catalogue_units');

  ----------------------------------------------------------------
  -- Rate Card (T1)
  ----------------------------------------------------------------
  enable_tbl('OC_RATE_CARD',               'oc_rate_cards');
  enable_tbl('OC_RATE_CARD_LINE',          'oc_rate_card_lines');
  enable_tbl('OC_RATE_CARD_SLAB',          'oc_rate_card_slabs');
  enable_tbl('OC_RATE_CARD_TIER',          'oc_rate_card_tiers');
  enable_tbl('OC_RATE_CARD_APPROVAL',      'oc_rate_card_approvals');
  enable_tbl('OC_RATE_CARD_HISTORY',       'oc_rate_card_history');

  ----------------------------------------------------------------
  -- Revenue Calculation (T2) + Project stub
  ----------------------------------------------------------------
  enable_tbl('OC_PROJECT',                 'oc_projects');
  enable_tbl('OC_REVENUE_CALC',            'oc_revenue_calcs');
  enable_tbl('OC_REVENUE_CALC_LINE',       'oc_revenue_calc_lines');
  enable_tbl('OC_REVENUE_CALC_APPROVAL',   'oc_revenue_calc_approvals');

  ----------------------------------------------------------------
  -- Views (read-only consumption by UI)
  ----------------------------------------------------------------
  enable_view('V_OC_CATALOGUE_ITEM_LOCK',  'oc_items_with_lock');
  enable_view('V_OC_CATALOGUE_UNIT_LOCK',  'oc_units_with_lock');
  enable_view('V_OC_PROJECT_WITH_RC',      'oc_projects_with_approved_rc');
  enable_view('V_OC_RATE_CARD_SUMMARY',    'oc_rate_card_summary');

  COMMIT;
END;
/


PROMPT ============================================================
PROMPT [2/2] Verify ORDS mapping
PROMPT ============================================================

-- Query the ORDS metadata to confirm enablement.
-- Column names vary across ORDS versions; this uses the
-- ORDS_METADATA catalog which is available in ORDS 22+.
-- If this SELECT fails, the enablement above still succeeded —
-- just verify with a curl smoke-test instead.

SELECT parsing_object  AS object_name,
       object_type     AS type
  FROM user_ords_enabled_objects
 WHERE parsing_object LIKE 'OC\_%'      ESCAPE '\'
    OR parsing_object LIKE 'V\_OC\_%'   ESCAPE '\'
 ORDER BY object_type, parsing_object;

PROMPT >> 07_oc_ords_enable.sql complete.
PROMPT >> Smoke test (run from shell):
PROMPT >>   curl -s "http://129.153.17.160:8080/ords/cleanserite/oc_catalogue_items/" | jq '.count'
PROMPT >>   curl -s "http://129.153.17.160:8080/ords/cleanserite/oc_customers/"       | jq '.count'


--==============================================================
-- Rollback (commented).
--==============================================================
-- BEGIN
--   FOR r IN (SELECT parsing_object, object_type FROM user_ords_enabled_objects
--              WHERE parsing_object LIKE 'OC\_%'    ESCAPE '\'
--                 OR parsing_object LIKE 'V\_OC\_%' ESCAPE '\') LOOP
--     ORDS.ENABLE_OBJECT(
--       p_enabled     => FALSE,
--       p_schema      => 'CLEANSERITE',
--       p_object      => r.parsing_object,
--       p_object_type => r.object_type);
--   END LOOP;
--   COMMIT;
-- END;
-- /
