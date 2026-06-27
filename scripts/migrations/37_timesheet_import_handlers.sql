--==============================================================
-- scripts/migrations/37_timesheet_import_handlers.sql
-- O2C Platform — RitePulse timesheet import handlers
--
--   POST /oc/accrual/timesheet/import
--        body: projectId, employeeId, employeeName, billingStatus,
--              periodYear, periodMonth, billRatePerHr,
--              billableHours, nonBillableHours, leaveHours, createdBy
--        Upserts OC_TIMESHEET_HEADER on (project_id, allocation_id,
--        period_year, period_month). allocation_id is resolved from
--        OC_RESOURCE_ALLOCATION by (project_id, employee_id) — so the
--        employee must already be allocated (run "Get Resources" first).
--
--   POST /oc/accrual/timesheet/lines/import/:headerId
--        body: entryDate, billableHours, nonBillableHours, isLeave,
--              remarks, createdBy
--        Upserts OC_TIMESHEET_LINE on (ts_header_id, entry_date). The
--        existing rollup trigger recomputes header billable/non-billable.
--
-- APEX-free (HTP.P). Idempotent. Run as the ORDS-enabled schema.
-- Depends on: accrual/04_timesheet, accrual/02_resource_allocation, 07 (module).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- ── POST timesheet/import  (header upsert) ───────────────────
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/import'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/import', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  v_body   CLOB          := :body_text;
  v_proj   NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.projectId'));
  v_emp_id VARCHAR2(50)  := JSON_VALUE(v_body,'$.employeeId');
  v_emp_nm VARCHAR2(200) := JSON_VALUE(v_body,'$.employeeName');
  v_braw   VARCHAR2(40)  := JSON_VALUE(v_body,'$.billingStatus');
  v_yr     NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.periodYear'));
  v_mo     NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.periodMonth'));
  v_rate   NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.billRatePerHr'));
  v_bhrs   NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.billableHours'));
  v_nbhrs  NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.nonBillableHours'));
  v_lv     NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.leaveHours'));
  v_by     VARCHAR2(100) := NVL(JSON_VALUE(v_body,'$.createdBy'),'RITEPULSE');
  v_billing VARCHAR2(20);
  v_alloc  NUMBER;
  v_id     NUMBER;
BEGIN
  v_billing := CASE LOWER(v_braw)
                 WHEN 'billable' THEN 'Billable'
                 WHEN 'non_billable' THEN 'Non-Billable'
                 WHEN 'non-billable' THEN 'Non-Billable'
                 ELSE 'Billable' END;

  BEGIN
    SELECT allocation_id INTO v_alloc FROM (
      SELECT allocation_id FROM oc_resource_allocation
       WHERE project_id = v_proj AND employee_id = v_emp_id
       ORDER BY allocation_id DESC
    ) WHERE ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_alloc := NULL; END;

  IF v_alloc IS NULL THEN
    :status_code := 400;
    HTP.P('{"error":"No resource allocation for employee ' || v_emp_id || ' — run Get Resources first"}');
    RETURN;
  END IF;

  UPDATE oc_timesheet_header
     SET employee_name      = v_emp_nm,
         billing_status     = v_billing,
         bill_rate_per_hr   = v_rate,
         billable_hours     = NVL(v_bhrs,0),
         non_billable_hours = NVL(v_nbhrs,0),
         leave_hours        = NVL(v_lv,0),
         updated_by         = v_by,
         updated_on         = SYSTIMESTAMP
   WHERE project_id  = v_proj AND allocation_id = v_alloc
     AND period_year = v_yr   AND period_month  = v_mo;

  IF SQL%ROWCOUNT = 0 THEN
    INSERT INTO oc_timesheet_header
      (project_id, allocation_id, employee_id, employee_name, billing_status,
       period_year, period_month, leave_hours, billable_hours, non_billable_hours,
       bill_rate_per_hr, status, created_by)
    VALUES
      (v_proj, v_alloc, v_emp_id, v_emp_nm, v_billing,
       v_yr, v_mo, NVL(v_lv,0), NVL(v_bhrs,0), NVL(v_nbhrs,0),
       v_rate, 'Draft', v_by)
    RETURNING ts_header_id INTO v_id;
    :status_code := 201;
  ELSE
    SELECT ts_header_id INTO v_id FROM oc_timesheet_header
     WHERE project_id=v_proj AND allocation_id=v_alloc
       AND period_year=v_yr AND period_month=v_mo;
    :status_code := 200;
  END IF;
  COMMIT;
  HTP.P('{"tsHeaderId":' || v_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, CHR(34), CHR(92)||CHR(34)) || '"}');
END;]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST timesheet/import handler defined.');
END;
/

-- ── POST timesheet/lines/import/:headerId  (line upsert) ─────
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/import/:headerId'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/import/:headerId', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  v_hdr  NUMBER        := :headerId;
  v_body CLOB          := :body_text;
  v_date VARCHAR2(10)  := JSON_VALUE(v_body,'$.entryDate');
  v_bh   NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.billableHours'));
  v_nbh  NUMBER        := TO_NUMBER(JSON_VALUE(v_body,'$.nonBillableHours'));
  v_lv   VARCHAR2(1)   := NVL(JSON_VALUE(v_body,'$.isLeave'),'N');
  v_rm   VARCHAR2(500) := JSON_VALUE(v_body,'$.remarks');
  v_by   VARCHAR2(100) := NVL(JSON_VALUE(v_body,'$.createdBy'),'RITEPULSE');
  v_id   NUMBER;
BEGIN
  UPDATE oc_timesheet_line
     SET billable_hours     = NVL(v_bh,0),
         non_billable_hours = NVL(v_nbh,0),
         is_leave           = v_lv,
         remarks            = v_rm,
         updated_by         = v_by,
         updated_on         = SYSTIMESTAMP
   WHERE ts_header_id = v_hdr AND entry_date = TO_DATE(v_date,'YYYY-MM-DD');

  IF SQL%ROWCOUNT = 0 THEN
    INSERT INTO oc_timesheet_line
      (ts_header_id, entry_date, billable_hours, non_billable_hours, is_leave, remarks, created_by)
    VALUES
      (v_hdr, TO_DATE(v_date,'YYYY-MM-DD'), NVL(v_bh,0), NVL(v_nbh,0), v_lv, v_rm, v_by)
    RETURNING ts_line_id INTO v_id;
    :status_code := 201;
  ELSE
    SELECT ts_line_id INTO v_id FROM oc_timesheet_line
     WHERE ts_header_id = v_hdr AND entry_date = TO_DATE(v_date,'YYYY-MM-DD');
    :status_code := 200;
  END IF;
  COMMIT;
  HTP.P('{"tsLineId":' || v_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, CHR(34), CHR(92)||CHR(34)) || '"}');
END;]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST timesheet/lines/import/:headerId handler defined.');
END;
/

PROMPT
PROMPT ============================================================
PROMPT 37_timesheet_import_handlers.sql complete.
PROMPT   POST /oc/accrual/timesheet/import
PROMPT   POST /oc/accrual/timesheet/lines/import/:headerId
PROMPT ============================================================
