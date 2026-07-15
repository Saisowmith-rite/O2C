--==============================================================
-- accrual/06_accrual_views.sql
-- O2C Platform — Revenue Accrual: read views
--
-- V_OC_PROJECT_HEADER    — project header for Res Alloc / Timesheet / Accrual
-- V_OC_RESOURCE_ALLOCATION — resource lines grid
-- V_OC_ACCRUAL_LIST      — accrual confirmation list page
-- V_OC_ACCRUAL_DETAIL    — accrual detail per-resource grid
--
-- Opportunity name is DERIVED from OC_OPPORTUNITIES_MASTER (not stored
-- on the project / accrual tables).
--
-- Idempotent (CREATE OR REPLACE VIEW). Depends on: accrual/01-05.
--==============================================================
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
