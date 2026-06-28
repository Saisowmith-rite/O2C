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
  v_role   VARCHAR2(120);
  v_hpd    NUMBER;
  v_rc_id    NUMBER;
  v_est_id   NUMBER;
  v_rls_bill NUMBER;
  v_rls_role VARCHAR2(200);
  v_id     NUMBER;
BEGIN
  v_billing := CASE LOWER(v_braw)
                 WHEN 'billable' THEN 'Billable'
                 WHEN 'non_billable' THEN 'Non-Billable'
                 WHEN 'non-billable' THEN 'Non-Billable'
                 ELSE 'Billable' END;

  -- Resolve the resource allocation (for allocation_id) and pull the client role
  -- + billable hours/day from it — RitePulse's timesheet feed has neither.
  BEGIN
    SELECT allocation_id, client_role_name, billable_hrs_per_day
      INTO v_alloc, v_role, v_hpd
    FROM (
      SELECT allocation_id, client_role_name, billable_hrs_per_day
        FROM oc_resource_allocation
       WHERE project_id = v_proj AND employee_id = v_emp_id
       ORDER BY allocation_id DESC
    ) WHERE ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_alloc := NULL; END;

  IF v_alloc IS NULL THEN
    :status_code := 400;
    HTP.P('{"error":"No resource allocation for employee ' || v_emp_id || ' — run Get Resources first"}');
    RETURN;
  END IF;

  -- bill rate + client role from the project's ESTIMATION (RLS line), matched by
  -- the resource's client role. Falls back to the RitePulse bill rate /
  -- allocation role when the estimation has no matching line.
  BEGIN
    SELECT rate_card_id INTO v_rc_id FROM oc_project WHERE project_id = v_proj;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_rc_id := NULL; END;
  IF v_rc_id IS NOT NULL THEN
    BEGIN
      SELECT estimation_id INTO v_est_id FROM (
        SELECT estimation_id FROM oc_estimation
         WHERE rate_card_id = v_rc_id
         ORDER BY CASE WHEN status = 'Approved' THEN 0 ELSE 1 END,
                  CASE WHEN is_latest = 'Y' THEN 0 ELSE 1 END,
                  estimation_id DESC
      ) WHERE ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN v_est_id := NULL; END;
  END IF;
  IF v_est_id IS NOT NULL THEN
    BEGIN
      SELECT erls.bill_rate_per_hr, crm.role_name
        INTO v_rls_bill, v_rls_role
        FROM oc_est_rls_line erls
        LEFT JOIN oc_corp_role_master crm ON crm.role_id = erls.client_role_id
       WHERE erls.estimation_id = v_est_id
         AND ( UPPER(crm.role_name)  = UPPER(v_role)
            OR UPPER(erls.role_name) = UPPER(v_role) )
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN NULL; END;
  END IF;
  v_rate := NVL(v_rls_bill, v_rate);
  v_role := NVL(v_rls_role, v_role);

  UPDATE oc_timesheet_header
     SET employee_name      = v_emp_nm,
         billing_status     = v_billing,
         bill_rate_per_hr   = v_rate,
         client_role        = v_role,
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
       bill_rate_per_hr, client_role, status, created_by)
    VALUES
      (v_proj, v_alloc, v_emp_id, v_emp_nm, v_billing,
       v_yr, v_mo, NVL(v_lv,0), NVL(v_bhrs,0), NVL(v_nbhrs,0),
       v_rate, v_role, 'Draft', v_by)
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

-- ── GET timesheet/:projectId/:year/:month  (re-defined to add last_synced_on) ──
-- Adds LAST_SYNCED_ON = the most recent touch (updated_on, else created_on) so
-- the Timesheet header can show when the data was last synced from RitePulse.
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/:projectId/:year/:month', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ts_header_id, project_id, allocation_id, employee_id, employee_name,
             billing_status, period_year, period_month, working_days, cap_type, cap_hours,
             leave_hours, billable_hours, non_billable_hours, total_hours, client_role,
             bill_rate_per_hr, revenue, status,
             TO_CHAR(NVL(updated_on, created_on), 'YYYY-MM-DD"T"HH24:MI:SS') AS last_synced_on
        FROM oc_timesheet_header
       WHERE project_id = :projectId AND period_year = :year AND period_month = :month
       ORDER BY employee_name
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET timesheet/:projectId/:year/:month re-defined (with last_synced_on).');
END;
/

PROMPT
PROMPT ============================================================
PROMPT 37_timesheet_import_handlers.sql complete.
PROMPT   POST /oc/accrual/timesheet/import
PROMPT   POST /oc/accrual/timesheet/lines/import/:headerId
PROMPT ============================================================
