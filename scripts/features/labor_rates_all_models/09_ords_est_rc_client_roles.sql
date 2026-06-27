--==============================================================
-- features/labor_rates_all_models/09_ords_est_rc_client_roles.sql
-- O2C Platform — Estimation ORDS: RC client roles for RLS dialog
--
-- Adds GET :id/rc-client-roles handler under oc.estimation.
--
-- Returns the distinct role_name values from the labour lines of
-- the estimation's linked rate card.  The RLS "Client Role" dropdown
-- shows only roles actually configured on the rate card.
--
-- NOTE: role_id is returned as the same string as role_name so that
-- the frontend ADP uses { value: role_name, label: role_name } — the
-- client role is now stored as a free-text name, not a numeric FK.
--
-- When the estimation has no linked rate card, or the rate card has
-- no labour lines, the response is an empty items array.
--
-- Response:
--   { "items": [
--       { "role_id": "Scrum master", "role_name": "Scrum master", "grade": null },
--       ...
--     ] }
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
             lbl.role_name        AS role_id,
             lbl.role_name        AS role_name,
             CAST(NULL AS VARCHAR2(10)) AS grade
        FROM oc_rc_labor_line lbl
        JOIN oc_estimation    e   ON e.rate_card_id = lbl.rate_card_id
       WHERE e.estimation_id = :id
         AND lbl.role_name   IS NOT NULL
       ORDER BY lbl.role_name
    ]');
  COMMIT;
END;
/

PROMPT >> 09_ords_est_rc_client_roles.sql complete.
