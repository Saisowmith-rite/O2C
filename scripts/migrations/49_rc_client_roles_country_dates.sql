--==============================================================
-- migrations/49_rc_client_roles_country_dates.sql
-- O2C Platform — Estimation ORDS: enrich RC client roles handler
--
-- Redefines GET /oc/estimations/:id/rc-client-roles to also return the
-- labour line's country and effective date window so the RLS "Add Resource"
-- dialog can filter the Client Role dropdown by the resource's selected
-- Country and effective dates:
--   - country                === selected Country
--   - effective_start_date  <= resource Effective Start Date
--   - effective_end_date    >= resource Effective End Date
--
-- Returns one row per labour line (no longer collapsed to role_name) so the
-- frontend has the per-line country/date context to filter against.
--
-- Idempotent: ORDS.DEFINE_HANDLER replaces the existing handler in place.
-- Depends on: models/estimation/09_ords.sql, features/.../03 (labour lines).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/rc-client-roles');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rc-client-roles', p_method => 'GET',
    p_source_type   => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT DISTINCT
             lbl.role_catalogue_id AS role_id,
             lbl.role_name         AS role_name,
             lbl.band_grade        AS grade,
             lbl.country           AS country,
             TO_CHAR(lbl.effective_start_date, 'YYYY-MM-DD') AS effective_start_date,
             TO_CHAR(lbl.effective_end_date,   'YYYY-MM-DD') AS effective_end_date
        FROM oc_rc_labor_line lbl
        JOIN oc_estimation    e   ON e.rate_card_id = lbl.rate_card_id
       WHERE e.estimation_id = :id
         AND lbl.role_name   IS NOT NULL
       ORDER BY lbl.role_name
    ]');
  COMMIT;
END;
/

PROMPT >> 49_rc_client_roles_country_dates.sql complete.
