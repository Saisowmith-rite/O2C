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
