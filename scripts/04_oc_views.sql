--==============================================================
-- 04_oc_views.sql
-- OC Volume Billing -- Views
-- Depends on: 01, 02, 03
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/4] V_OC_CATALOGUE_ITEM_LOCK -- item lock-flag (RULE-M08)
PROMPT ============================================================

-- IS_LOCKED = 'Y' when item is referenced by any non-Cancelled Rate Card
CREATE OR REPLACE VIEW v_oc_catalogue_item_lock AS
SELECT i.item_id,
       i.item_name,
       i.description,
       i.status,
       CASE WHEN EXISTS (
         SELECT 1
           FROM oc_rate_card_line rcl
           JOIN oc_rate_card      rc ON rc.rate_card_id = rcl.rate_card_id
          WHERE rcl.item_id = i.item_id
            AND rc.status <> 'Cancelled'
       ) THEN 'Y' ELSE 'N' END   AS is_locked,
       i.created_by, i.created_on, i.updated_by, i.updated_on
  FROM oc_catalogue_item i;


PROMPT ============================================================
PROMPT [2/4] V_OC_CATALOGUE_UNIT_LOCK -- unit lock-flag (RULE-M08)
PROMPT ============================================================

CREATE OR REPLACE VIEW v_oc_catalogue_unit_lock AS
SELECT u.unit_id,
       u.unit_name,
       u.description,
       u.status,
       CASE WHEN EXISTS (
         SELECT 1
           FROM oc_rate_card_line rcl
           JOIN oc_rate_card      rc ON rc.rate_card_id = rcl.rate_card_id
          WHERE rcl.unit_id = u.unit_id
            AND rc.status <> 'Cancelled'
       ) THEN 'Y' ELSE 'N' END   AS is_locked,
       u.created_by, u.created_on, u.updated_by, u.updated_on
  FROM oc_catalogue_unit u;


PROMPT ============================================================
PROMPT [3/4] V_OC_PROJECT_WITH_RC -- projects with approved RC
PROMPT ============================================================

-- Feeds the Project LOV on Revenue Calculation (PAGE-VB-T4).
-- Only projects with at least one Approved Rate Card.
CREATE OR REPLACE VIEW v_oc_project_with_rc AS
SELECT p.project_id,
       p.project_number,
       p.project_name,
       p.customer_id,
       c.customer_name,
       rc.rate_card_id      AS approved_rate_card_id,
       rc.rate_card_number  AS approved_rate_card_number,
       rc.currency_code
  FROM oc_project     p
  JOIN oc_customer    c  ON c.customer_id = p.customer_id
  JOIN oc_rate_card   rc ON rc.client_id   = p.customer_id
                         AND rc.status      = 'Approved'
 WHERE p.status = 'Active';


PROMPT ============================================================
PROMPT [4/4] V_OC_RATE_CARD_SUMMARY -- Rate Card list view
PROMPT ============================================================

-- Feeds the Rate Card list page (PAGE-VB-T1)
CREATE OR REPLACE VIEW v_oc_rate_card_summary AS
SELECT rc.rate_card_id,
       rc.rate_card_number,
       c.customer_name                           AS client_name,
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
       (SELECT COUNT(*) FROM oc_rate_card_line l
         WHERE l.rate_card_id = rc.rate_card_id) AS line_count
  FROM oc_rate_card rc
  LEFT JOIN oc_customer  c  ON c.customer_id = rc.client_id;


PROMPT >> 04_oc_views.sql complete.

--==============================================================
-- Rollback (commented).
--==============================================================
-- DROP VIEW v_oc_rate_card_summary;
-- DROP VIEW v_oc_project_with_rc;
-- DROP VIEW v_oc_catalogue_unit_lock;
-- DROP VIEW v_oc_catalogue_item_lock;
