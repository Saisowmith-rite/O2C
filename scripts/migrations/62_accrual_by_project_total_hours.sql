--==============================================================
-- migrations/62_accrual_by_project_total_hours.sql
-- O2C Platform — add total_hours to GET accruals/by-project/:projectId
--
-- The BTG "Actual till previous month" row (BTG BRD) needs each prior month's
-- ACTUAL timesheet hours. The accrual lines carry total_ts_hours, but the
-- by-project feed (migrations/47) returned headers only. This re-defines that
-- handler to also return total_hours = Σ oc_accrual_line.total_ts_hours per
-- accrual, so the Accrual Detail BTG can sum prior-month actual hours without
-- fetching every accrual's lines.
--
-- Idempotent (ORDS.DEFINE_HANDLER replaces in place). Additive column only —
-- existing consumers (e.g. Estimation Lite accrual-status map) are unaffected.
-- Depends on: migrations/47 (by-project handler), accrual/05 (oc_accrual_line).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Re-define GET accruals/by-project/:projectId (+ total_hours)
PROMPT ============================================================
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/by-project/:projectId'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/by-project/:projectId', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT a.accrual_id, a.accrual_number, p.project_number, a.period_year, a.period_month,
             a.period_label, a.revenue_model, a.currency_code, a.status,
             a.total_calc_revenue, a.total_milestone_revenue, a.total_resources,
             (SELECT NVL(SUM(l.total_ts_hours),0)
                FROM oc_accrual_line l WHERE l.accrual_id = a.accrual_id) AS total_hours,
             a.confirmed_by,
             TO_CHAR(a.confirmed_on,'YYYY-MM-DD"T"HH24:MI:SS') AS confirmed_on
        FROM oc_accrual_header a
        JOIN oc_project p ON p.project_id = a.project_id
       WHERE a.project_id = :projectId
       ORDER BY a.period_year DESC, a.period_month DESC
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET accruals/by-project/:projectId re-defined (+ total_hours).');
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/62_accrual_by_project_total_hours complete.
PROMPT ============================================================
