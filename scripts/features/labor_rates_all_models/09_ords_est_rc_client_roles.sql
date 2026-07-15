--==============================================================
-- features/labor_rates_all_models/09_ords_est_rc_client_roles.sql
-- O2C Platform — Estimation ORDS: RC client roles for RLS dialog
--
-- Replaces GET :id/rc-client-roles handler under oc.estimation.
--
-- Returns distinct roles from oc_rc_labor_line for the estimation's
-- linked rate card — using role_catalogue_id as the dropdown value,
-- since oc_est_rls_line.client_role_id FK now references
-- oc_role_catalogue(role_id)  (see migration 44_fix_rls_client_role_fk).
--
-- Field names match what buildClientRoleOptionsChain.js (RLS page)
-- already reads: role_id, role_name, grade, country, effective_start_date,
-- effective_end_date.
--
-- Response:
--   { "items": [
--       { "role_id": 32, "role_name": "Business Analyst", "grade": null },
--       ...
--     ] }
--
-- When the estimation has no linked rate card, or the rate card has
-- no labour lines, the response is an empty items array — the RLS
-- dialog loadRlsChain fallback will show all corp master roles instead.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/rc-client-roles'
  );

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rc-client-roles',
    p_method        => 'GET',
    p_source_type   => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT lbl.role_catalogue_id                              AS role_id,
             lbl.role_name                                      AS role_name,
             lbl.band_grade                                     AS grade,
             c.country_id                                       AS country_id,
             lbl.country                                        AS country,
             TO_CHAR(lbl.effective_start_date, 'YYYY-MM-DD')   AS effective_start_date,
             TO_CHAR(lbl.effective_end_date,   'YYYY-MM-DD')   AS effective_end_date
        FROM oc_rc_labor_line lbl
        JOIN oc_estimation    e ON e.rate_card_id  = lbl.rate_card_id
        LEFT JOIN oc_country  c ON UPPER(c.country_name) = UPPER(lbl.country)
       WHERE e.estimation_id = :id
         AND lbl.role_name   IS NOT NULL
       ORDER BY lbl.role_name
    ]');
  COMMIT;
END;
/

PROMPT >> 09_ords_est_rc_client_roles.sql complete.
