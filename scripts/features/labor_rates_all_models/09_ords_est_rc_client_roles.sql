--==============================================================
-- features/labor_rates_all_models/09_ords_est_rc_client_roles.sql
-- O2C Platform — Estimation ORDS: RC client roles for RLS dialog
--
-- Adds GET :id/rc-client-roles handler under oc.estimation.
--
-- Returns the distinct corp roles (from oc_corp_role_master) whose
-- role_name appears in the labour lines of the estimation's linked
-- rate card.  The RLS "Client Role" dropdown should only show roles
-- that are actually configured on the rate card, not all corp roles.
--
-- Matching is case-insensitive on role_name (same as rc-bill-rate).
-- When the estimation has no linked rate card, or the rate card has
-- no labour lines, the response is an empty items array.
--
-- Response:
--   { "items": [
--       { "role_id": 3, "role_name": "Scrum master", "grade": "G5" },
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
      SELECT crm.role_id,
             crm.role_name,
             crm.grade
        FROM oc_corp_role_master crm
       WHERE UPPER(crm.role_name) IN (
               SELECT UPPER(lbl.role_name)
                 FROM oc_rc_labor_line lbl
                 JOIN oc_estimation    e   ON e.rate_card_id  = lbl.rate_card_id
                WHERE e.estimation_id = :id
                  AND lbl.role_name  IS NOT NULL
             )
       ORDER BY crm.role_name, crm.grade
    ]');
  COMMIT;
END;
/

PROMPT >> 09_ords_est_rc_client_roles.sql complete.
