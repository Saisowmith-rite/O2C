--==============================================================
-- features/labor_rates_all_models/15_fix_uom_billable_hours_rc_scope.sql
-- O2C Platform — restore RC-scoped UOM Billable Hours handler
--
-- BUG: oc.ratecard :id/billable-hours (GET + POST) had two conflicting
-- definitions in the codebase:
--   1. scripts/models/volume/02_ords.sql (WRONG, now fixed at the source) —
--      read/wrote oc_billable_hours, a GLOBAL table keyed only by
--      country+uom, shared across every rate card using the same UOM.
--   2. scripts/cumulative_scripts/05_ords.sql — CORRECT, reads/writes
--      oc_rc_uom_billable, keyed by rate_card_id (what every other part of
--      the app expects: 08_ords_est_rc_bill_rate_lookup.sql,
--      07_ords_rc_labor_lines_sync.sql, 45_ords_recompute_labor_bill_rates.sql).
--
-- ORDS.DEFINE_HANDLER always replaces the prior handler for the same
-- pattern+method, so whichever script ran LAST in a given database wins.
-- Live-confirmed in SIT 2026-07-11: saving 168 hrs for India on
-- RC-2026-100135 landed in oc_billable_hours (global), leaving
-- oc_rc_uom_billable empty for that rate card — one RC's save was silently
-- overwriting the shared global value for every other RC on the same UOM.
--
-- FIX: run this file to make the correct, RC-scoped handler live again.
-- Idempotent — safe to re-run any time.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] Restore GET /oc/ratecards/:id/billable-hours (RC-scoped)
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/billable-hours');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => ':id/billable-hours', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT country, billable_hours
        FROM oc_rc_uom_billable
       WHERE rate_card_id = :id
       ORDER BY country
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Restored GET :id/billable-hours (oc_rc_uom_billable).');
END;
/

PROMPT ============================================================
PROMPT [2/2] Restore POST /oc/ratecards/:id/billable-hours (RC-scoped)
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => ':id/billable-hours', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body VARCHAR2(32767) := :body_text;
  l_user VARCHAR2(100)  := NVL(JSON_VALUE(l_body, '$.createdBy'), 'VBCS_USER');
BEGIN
  DELETE FROM oc_rc_uom_billable WHERE rate_card_id = :id;

  INSERT INTO oc_rc_uom_billable (rate_card_id, country, billable_hours, created_by)
  SELECT :id, j.country, j.billable_hours, l_user
    FROM JSON_TABLE(l_body, '$.entries[*]' COLUMNS (
      country        VARCHAR2(50) PATH '$.country',
      billable_hours NUMBER       PATH '$.billableHours'
    )) j
   WHERE j.country IS NOT NULL AND j.billable_hours > 0;

  COMMIT;
  HTP.P('{"status":"ok"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Restored POST :id/billable-hours (oc_rc_uom_billable).');
END;
/

PROMPT >> 15_fix_uom_billable_hours_rc_scope.sql complete.
PROMPT >> Next: re-enter and re-save UOM Billable Hours per rate card (the values that
PROMPT >> landed in the global oc_billable_hours table were never real per-RC overrides).
