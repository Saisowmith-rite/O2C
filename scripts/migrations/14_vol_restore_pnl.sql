--==============================================================
-- migrations/14_vol_restore_pnl.sql
-- O2C Platform — Volume page DB restore + PnL recompute endpoints
--
-- Adds two ORDS handlers to the oc.estimation module:
--
--   [1] GET  :id/vol-monthly
--       Returns all monthly volume rows for every active vol-line
--       of the estimation. Used by loadVolumeChain.js to restore
--       previously-saved volumes on page entry.
--
--   [2] POST :id/compute-pnl
--       Calls pkg_oc_estimation.save_estimation which runs compute_pnl
--       and stamps updated_on. Called by saveVolumesChain.js after
--       volumes are persisted so KPI cards reflect the new volumes.
--
-- Run as the ORDS-enabled schema in SQL Developer.
-- Idempotent: re-running replaces handlers safely.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] GET :id/vol-monthly
PROMPT        Returns all monthly volume rows for all active vol-lines
PROMPT        keyed by rate_card_line_id so JS can restore the grid.
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/vol-monthly',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT vl.rate_card_line_id,
             m.line_id,
             m.period_year,
             m.period_month,
             m.est_volume
        FROM oc_est_vol_monthly m
        JOIN oc_est_vol_line    vl ON vl.line_id = m.line_id
       WHERE vl.estimation_id = :id
         AND vl.is_active     = 'Y'
       ORDER BY m.line_id, m.period_year, m.period_month
    ]'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET :id/vol-monthly defined.');
END;
/

PROMPT ============================================================
PROMPT [2/2] POST :id/compute-pnl
PROMPT        Calls pkg_oc_estimation.save_estimation which runs
PROMPT        compute_pnl (including VOL_REV) and stamps updated_on.
PROMPT        Body: { "user": "someone@example.com" }
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/compute-pnl');

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/compute-pnl',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_user VARCHAR2(200) := NVL(JSON_VALUE(:body_text, '$.user'), 'system');
BEGIN
  pkg_oc_estimation.save_estimation(:id, l_user);
  :status_code := 200;
  HTP.P('{"status":"ok"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST :id/compute-pnl defined.');
END;
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 14 complete.
PROMPT
PROMPT  New endpoints (module: oc.estimation):
PROMPT
PROMPT  operationId     HTTP  ORDS pattern
PROMPT  --------------  ----  ---------------------------
PROMPT  getVolMonthly   GET   :id/vol-monthly
PROMPT  computePnl      POST  :id/compute-pnl
PROMPT
PROMPT  NEXT: Register both endpoints in the VBCS service catalog
PROMPT  (VBCS IDE → Services → oc_estimation → + Endpoint):
PROMPT
PROMPT  getVolMonthly  GET  {+baseUrl}/{id}/vol-monthly
PROMPT  computePnl     POST {+baseUrl}/{id}/compute-pnl
PROMPT ============================================================
