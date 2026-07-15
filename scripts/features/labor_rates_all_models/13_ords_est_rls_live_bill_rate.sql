--==============================================================
-- features/labor_rates_all_models/13_ords_est_rls_live_bill_rate.sql
-- O2C Platform — Estimation ORDS: Live bill rate in RLS GET
--
-- GET /oc/estimations/:id/rls
--
-- Change: bill_rate_per_hr now reads LIVE from oc_rc_labor_line.
--
-- Priority order (COALESCE), Billable lines only:
--   1. ll.bill_rate_per_hour  — exact RC labour line via rc_labor_line_id FK
--   2. Correlated subquery    — matches oc_rc_labor_line.role_catalogue_id
--                               directly to r.client_role_id (both reference
--                               oc_role_catalogue — see migration 44).
--                               ROWNUM=1 picks first when multiple lines exist.
--   3. r.bill_rate_per_hr     — stored fallback (no RC link, no role match)
--
-- Non-Billable lines always display 0, regardless of the above lookup or
-- whatever happens to be stored in r.bill_rate_per_hr — compute_pnl (see
-- pkg_estimation) already ignores bill_rate_per_hr entirely for any line
-- where billing_status != 'Billable', so 0 is the only value consistent
-- with the revenue calc. Before this fix, the live rate-card lookup ran
-- unconditionally, so a Non-Billable resource whose role still matched an
-- RC labour line displayed that RC rate instead of 0 (revenue was still
-- correct — only the on-screen bill rate column was wrong).
--
-- Safe to re-run: DEFINE_HANDLER replaces existing handler.
-- Depends on: scripts/models/estimation/09_ords.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/rls',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source      => q'[
      SELECT r.line_id, r.estimation_id, r.line_no,
             r.role_id, r.role_name, r.grade, cr.role_code,
             r.description, r.client_role_id, r.client_role_name, r.resource_type,
             r.client_interview, r.billing_status,
             r.country_id, oc.country_name, r.city,
             r.resource_count,
             r.allocation_pct, r.billable_hrs_per_day, r.utilization_pct,
             CASE
               WHEN r.billing_status = 'Billable' THEN
                 COALESCE(
                   ll.bill_rate_per_hour,
                   (SELECT lbl.bill_rate_per_hour
                      FROM oc_rc_labor_line lbl
                     WHERE lbl.rate_card_id      = (SELECT rate_card_id FROM oc_estimation WHERE estimation_id = r.estimation_id)
                       AND lbl.role_catalogue_id = r.client_role_id
                       AND lbl.bill_rate_per_hour > 0
                       AND ROWNUM = 1),
                   r.bill_rate_per_hr
                 )
               ELSE 0
             END AS bill_rate_per_hr,
             r.base_bill_rate_per_hr,
             r.corp_rate_per_hr,
             r.cost_rate_per_hr, r.contractor_cost_per_hr,
             TO_CHAR(r.eff_start_date,      'YYYY-MM-DD') AS eff_start_date,
             TO_CHAR(r.transition_end_date, 'YYYY-MM-DD') AS transition_end_date,
             TO_CHAR(r.eff_end_date,        'YYYY-MM-DD') AS eff_end_date,
             r.rc_labor_line_id,
             TO_CHAR(ll.effective_start_date, 'YYYY-MM-DD') AS rc_line_effective_start,
             TO_CHAR(ll.effective_end_date,   'YYYY-MM-DD') AS rc_line_effective_end,
             ll.uom,
             ll.uom_bill_rate,
             r.is_active
        FROM oc_est_rls_line    r
        LEFT JOIN oc_corp_role_master cr ON r.role_id          = cr.role_id
        LEFT JOIN oc_country          oc ON r.country_id       = oc.country_id
        LEFT JOIN oc_rc_labor_line    ll ON r.rc_labor_line_id = ll.line_id
       WHERE r.estimation_id = :id AND r.is_active = 'Y'
       ORDER BY r.line_no
    ]');
  COMMIT;
END;
/

PROMPT >> 13_ords_est_rls_live_bill_rate.sql complete.
