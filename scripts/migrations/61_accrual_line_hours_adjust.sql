--==============================================================
-- migrations/61_accrual_line_hours_adjust.sql
-- O2C Platform — persist per-resource Billable / Non-Billable hour
-- adjustments on the accrual (Capacity & T&M "Save Draft").
--
-- The Accrual Detail lets the PM re-split a resource's Total TS Hours between
-- Billable and Non-Billable (Total stays fixed). Until now nothing persisted
-- the split — accrual lines were only ever (re)generated from timesheets, and
-- Save Draft wrote the header only, so the adjustment was lost on reload and
-- never fed the confirmed revenue.
--
-- Adds POST accruals/:id/lines/adjust — batch:
--   { updatedBy, items:[{ accrualLineId, billableHours, nonBillableHours }] }
-- For each line it stores the new split and re-derives calculated_revenue
-- (billable_hours × bill_rate_per_hr). Scoped to the given accrual id so one
-- accrual cannot rewrite another's lines. Total is NOT altered.
--
-- Idempotent (ORDS.DEFINE_HANDLER replaces in place).
-- Depends on: accrual/05 (oc_accrual_line), accrual/07 (oc.accrual module).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT -- POST accruals/:id/lines/adjust (batch billable/non-billable split)
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/lines/adjust');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.accrual', p_pattern => 'accruals/:id/lines/adjust', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body  CLOB := :body_text;
  l_actor VARCHAR2(100) := NVL(JSON_VALUE(l_body, '$.updatedBy'), 'VBCS_USER');
  l_cnt   PLS_INTEGER := 0;
BEGIN
  FOR r IN (
    SELECT accrual_line_id, billable_hours, non_billable_hours
      FROM JSON_TABLE(l_body, '$.items[*]' COLUMNS (
             accrual_line_id    NUMBER PATH '$.accrualLineId',
             billable_hours     NUMBER PATH '$.billableHours',
             non_billable_hours NUMBER PATH '$.nonBillableHours'))
  ) LOOP
    UPDATE oc_accrual_line
       SET billable_hours     = NVL(r.billable_hours, billable_hours),
           non_billable_hours = NVL(r.non_billable_hours, non_billable_hours),
           calculated_revenue = NVL(r.billable_hours, billable_hours) * NVL(bill_rate_per_hr, 0),
           updated_by         = l_actor,
           updated_on         = SYSTIMESTAMP
     WHERE accrual_line_id = r.accrual_line_id
       AND accrual_id      = :id;
    l_cnt := l_cnt + SQL%ROWCOUNT;
  END LOOP;
  COMMIT;
  :status_code := 200;
  HTP.P('{"updated":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST accruals/:id/lines/adjust defined.');
END;
/

PROMPT >> 61_accrual_line_hours_adjust.sql complete.
