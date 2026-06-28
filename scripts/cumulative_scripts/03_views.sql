--==============================================================
-- cumulative_scripts/03_views.sql
-- All views (CREATE OR REPLACE). Run AFTER 01_tables.sql and 02_packages.sql.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- ============================================================
-- SOURCE: core/04_views.sql
-- ============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/4] V_OC_CATALOGUE_ITEM_LOCK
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
       ) THEN 'Y' ELSE 'N' END   AS is_locked,
       i.created_by, i.created_on, i.updated_by, i.updated_on
  FROM oc_catalogue_item i;


PROMPT ============================================================
PROMPT [2/4] V_OC_CATALOGUE_UNIT_LOCK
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


PROMPT ============================================================
PROMPT [3/4] V_OC_PROJECT_WITH_RC
PROMPT ============================================================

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
  JOIN oc_rate_card   rc ON rc.client_id  = p.customer_id
                         AND rc.status    = 'Approved'
 WHERE p.status = 'Active';


PROMPT ============================================================
PROMPT [4/4] V_OC_RATE_CARD_SUMMARY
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
       rc.version_no,
       rc.uom,
       rc.created_by,
       rc.created_on,
       rc.updated_on,
       rc.effective_start_date,
       rc.effective_end_date,
       (SELECT COUNT(*) FROM oc_rc_vol_line   WHERE rate_card_id = rc.rate_card_id) +
       (SELECT COUNT(*) FROM oc_rc_labor_line WHERE rate_card_id = rc.rate_card_id) +
       (SELECT COUNT(*) FROM oc_rc_milestone  WHERE rate_card_id = rc.rate_card_id)
         AS line_count
  FROM oc_rate_card rc
  LEFT JOIN oc_customer c ON c.customer_id = rc.client_id;


PROMPT >> core/04_views.sql complete.
PROMPT >> Note: views reference model tables. If model tables do not yet
PROMPT >>       exist this script will fail. Run after models/volume/01_tables.sql
PROMPT >>       and models/tm/03_labor_lines.sql.

-- ============================================================
-- SOURCE: migrations/12_rate_card_id_on_estimation.sql  [v_oc_rate_card_summary CREATE OR REPLACE VIEW only]
-- ============================================================
CREATE OR REPLACE VIEW v_oc_rate_card_summary AS
SELECT rc.rate_card_id,
       rc.rate_card_number,
       c.customer_name                                AS client_name,
       rc.opportunity_name,
       rc.opportunity_id,
       rc.currency_code,
       rc.contract_number,
       rc.status,
       rc.revenue_model,
       rc.version_no,
       rc.uom,
       rc.created_by,
       rc.created_on,
       rc.updated_on,
       rc.effective_start_date,
       rc.effective_end_date,
       (SELECT COUNT(*) FROM oc_rc_vol_line   WHERE rate_card_id = rc.rate_card_id) +
       (SELECT COUNT(*) FROM oc_rc_labor_line WHERE rate_card_id = rc.rate_card_id) +
       (SELECT COUNT(*) FROM oc_rc_milestone  WHERE rate_card_id = rc.rate_card_id)
         AS line_count
  FROM oc_rate_card rc
  LEFT JOIN oc_customer c ON c.customer_id = rc.client_id;
/

-- ============================================================
-- SOURCE: accrual/06_accrual_views.sql
-- ============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/4] V_OC_PROJECT_HEADER
PROMPT ============================================================

CREATE OR REPLACE VIEW v_oc_project_header AS
SELECT p.project_id,
       p.project_number,
       p.project_name,
       c.customer_id,
       c.customer_name,
       p.opportunity_id,
       o.opportunity_name,
       p.order_id,
       p.contract_id,
       p.revenue_model,
       p.currency_code,
       p.project_start_date,
       p.project_end_date,
       p.rate_card_id,
       rc.rate_card_number,
       p.status
  FROM oc_project p
  JOIN oc_customer c            ON c.customer_id = p.customer_id
  LEFT JOIN oc_opportunities_master o ON o.opportunity_id = p.opportunity_id
  LEFT JOIN oc_rate_card rc     ON rc.rate_card_id = p.rate_card_id;
/

PROMPT ============================================================
PROMPT [2/4] V_OC_RESOURCE_ALLOCATION
PROMPT ============================================================

CREATE OR REPLACE VIEW v_oc_resource_allocation AS
SELECT ra.allocation_id,
       ra.resource_number,
       ra.project_id,
       ra.employee_name,
       ra.employee_id,
       ra.org_designation,
       ra.allocation_start,
       ra.allocation_end,
       ra.billing_status,
       ra.resource_type,
       ra.country_id,
       co.country_name,
       ra.client_role_id,
       ra.client_role_name,
       ra.grade,
       ra.skill,
       ra.corp_cost_per_hr,
       ra.bill_rate_per_hr,
       ra.rate_currency,
       ra.billable_hrs_per_day,
       ra.allocation_pct,
       ra.status
  FROM oc_resource_allocation ra
  LEFT JOIN oc_country co ON co.country_id = ra.country_id
 WHERE ra.status = 'Active';
/

PROMPT ============================================================
PROMPT [3/4] V_OC_ACCRUAL_LIST
PROMPT ============================================================

-- Surfaces every BRD Table 5 field. Column aliases match what the
-- Accrual List screen binds to (project_id is the display project
-- NUMBER, model/client/opportunity/contract are the screen labels).
CREATE OR REPLACE VIEW v_oc_accrual_list AS
SELECT a.accrual_id,
       p.project_number,
       p.project_name,
       a.customer_name,
       o.opportunity_name,
       a.revenue_model,
       a.contract_number,
       a.currency_code,
       a.status,
       a.period_label,
       a.period_year,
       a.period_month,
       a.total_calc_revenue,
       a.total_milestone_revenue
  FROM oc_accrual_header a
  JOIN oc_project p             ON p.project_id = a.project_id
  LEFT JOIN oc_opportunities_master o ON o.opportunity_id = p.opportunity_id;
/

PROMPT ============================================================
PROMPT [4/4] V_OC_ACCRUAL_DETAIL
PROMPT ============================================================

CREATE OR REPLACE VIEW v_oc_accrual_detail AS
SELECT l.accrual_line_id,
       l.accrual_id,
       l.allocation_id,
       l.employee_id,
       l.employee_name,
       l.billing_status,
       l.cap_type,
       l.cap_hours,
       l.total_ts_hours,
       l.billable_hours,
       l.non_billable_hours,
       l.client_role,
       l.country,
       l.bill_rate_per_hr,
       l.calculated_revenue,
       l.volume_tier,
       l.effective_rate,
       l.volume_revenue,
       l.pq_revenue
  FROM oc_accrual_line l;
/

PROMPT
PROMPT ============================================================
PROMPT accrual/06_accrual_views complete.
PROMPT ============================================================

-- ============================================================
-- SOURCE: migrations/38_country_location_map.sql  [view only]
-- (appended 2026-06-27 — session sync)
-- Resolves EVERY active country to a location_type (default 'Onsite').
-- ============================================================
CREATE OR REPLACE VIEW v_oc_country_location AS
SELECT ct.country_id,
       ct.country_name,
       ct.country_code,
       ct.continent,
       NVL(m.location_type, 'Onsite') AS location_type
  FROM oc_country ct
  LEFT JOIN oc_country_location_map m
    ON m.country_id = ct.country_id
   AND m.status = 'Active'
 WHERE ct.status = 'Active';
/
