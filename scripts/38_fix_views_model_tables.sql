--==============================================================
-- 38_fix_views_model_tables.sql
--
-- Fixes views that still reference the old oc_rate_card_line
-- table (renamed to oc_rc_vol_line in script 36).
--
-- Views updated:
--   [1] v_oc_rate_card_summary     -- line_count across all 4 model tables
--   [2] v_oc_catalogue_item_lock   -- items in vol + labor lines
--   [3] v_oc_catalogue_unit_lock   -- units in vol lines only
--
-- Run AFTER script 36.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1] Fix v_oc_rate_card_summary (line_count across all models)
PROMPT ============================================================

CREATE OR REPLACE VIEW v_oc_rate_card_summary AS
SELECT rc.rate_card_id,
       rc.rate_card_number,
       c.customer_name                                AS client_name,
       rc.opportunity_name,
       rc.currency_code,
       rc.contract_number,
       rc.status,
       rc.revenue_model,
       rc.created_by,
       rc.created_on,
       rc.updated_on,
       rc.effective_start_date,
       rc.effective_end_date,
       (SELECT COUNT(*) FROM oc_rc_vol_line           WHERE rate_card_id = rc.rate_card_id) +
       (SELECT COUNT(*) FROM oc_rc_labor_line         WHERE rate_card_id = rc.rate_card_id) +
       (SELECT COUNT(*) FROM oc_rc_capacity_milestone WHERE rate_card_id = rc.rate_card_id) +
       (SELECT COUNT(*) FROM oc_rc_milestone          WHERE rate_card_id = rc.rate_card_id)
         AS line_count
  FROM oc_rate_card rc
  LEFT JOIN oc_customer c ON c.customer_id = rc.client_id;

PROMPT v_oc_rate_card_summary recreated.

PROMPT ============================================================
PROMPT [2] Fix v_oc_catalogue_item_lock (vol + labor lines)
PROMPT ============================================================

CREATE OR REPLACE VIEW v_oc_catalogue_item_lock AS
SELECT i.item_id,
       i.item_name,
       i.description,
       i.status,
       CASE WHEN EXISTS (
         SELECT 1
           FROM oc_rc_vol_line rcl
           JOIN oc_rate_card   rc ON rc.rate_card_id = rcl.rate_card_id
          WHERE rcl.item_id = i.item_id
            AND rc.status <> 'Cancelled'
         UNION ALL
         SELECT 1
           FROM oc_rc_labor_line rcl
           JOIN oc_rate_card     rc ON rc.rate_card_id = rcl.rate_card_id
          WHERE rcl.item_id = i.item_id
            AND rc.status <> 'Cancelled'
       ) THEN 'Y' ELSE 'N' END   AS is_locked,
       i.created_by, i.created_on, i.updated_by, i.updated_on
  FROM oc_catalogue_item i;

PROMPT v_oc_catalogue_item_lock recreated.

PROMPT ============================================================
PROMPT [3] Fix v_oc_catalogue_unit_lock (vol lines only)
PROMPT ============================================================

CREATE OR REPLACE VIEW v_oc_catalogue_unit_lock AS
SELECT u.unit_id,
       u.unit_name,
       u.description,
       u.status,
       CASE WHEN EXISTS (
         SELECT 1
           FROM oc_rc_vol_line rcl
           JOIN oc_rate_card   rc ON rc.rate_card_id = rcl.rate_card_id
          WHERE rcl.unit_id = u.unit_id
            AND rc.status <> 'Cancelled'
       ) THEN 'Y' ELSE 'N' END   AS is_locked,
       u.created_by, u.created_on, u.updated_by, u.updated_on
  FROM oc_catalogue_unit u;

PROMPT v_oc_catalogue_unit_lock recreated.

PROMPT ============================================================
PROMPT DONE. Verify:
PROMPT   SELECT view_name, status FROM user_views
PROMPT    WHERE view_name IN (
PROMPT      'V_OC_RATE_CARD_SUMMARY',
PROMPT      'V_OC_CATALOGUE_ITEM_LOCK',
PROMPT      'V_OC_CATALOGUE_UNIT_LOCK');
PROMPT ============================================================
