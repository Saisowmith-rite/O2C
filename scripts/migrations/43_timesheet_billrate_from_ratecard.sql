--==============================================================
-- migrations/43_timesheet_billrate_from_ratecard.sql
-- O2C Platform — Source the timesheet bill rate from the rate card
--
-- bill_rate_per_hr should come from the rate card, matched by the resource's
-- CLIENT ROLE + COUNTRY, with the RitePulse-supplied rate as fallback.
-- Previously the import handler found the rate card via oc_project.rate_card_id
-- (null in practice) and only read the estimation, so it fell back to RitePulse.
--
-- Rates can live in EITHER place in this schema, so resolve in order:
--   1. oc_rc_labor_line   — rate card's own labor lines (role_catalogue/name + country name)
--   2. oc_est_rls_line    — the rate card's latest/Approved estimation (role + country_id)
--   3. RitePulse-supplied rate (existing v_rate)
--
-- Rate card is linked via the project's CLIENT + OPPORTUNITY (best version:
-- Approved, then highest version_no) — same chain as caps (migrations/42).
--
-- Bill rate drives revenue (trg_oc_tsh_audit keeps revenue = billable*rate), so:
--   [1] re-defines POST timesheet/import to resolve the rate this way
--   [2] backfills bill_rate_per_hr on existing DRAFT headers (Submitted rows
--       left untouched). The header trigger recomputes revenue on the UPDATE.
--
-- NOTE: where a rate card has no labor-line AND no estimation rate for the
-- resource's role+country (e.g. rate card 1), the RitePulse rate is kept —
-- there is nothing in the rate card to apply.
--
-- Idempotent. Depends on: migrations/37, 42, accrual/02, core (oc_project,
--   oc_rate_card), models/tm/03 (oc_rc_labor_line), estimation (oc_estimation,
--   oc_est_rls_line).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] Re-define POST timesheet/import — bill rate from rate card
PROMPT ============================================================

BEGIN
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
  v_billing  VARCHAR2(20);
  v_alloc    NUMBER;
  v_role     VARCHAR2(120);
  v_hpd      NUMBER;
  v_rc_id    NUMBER;
  v_rc_rate  NUMBER;
  v_id       NUMBER;
BEGIN
  v_billing := CASE LOWER(v_braw)
                 WHEN 'billable' THEN 'Billable'
                 WHEN 'non_billable' THEN 'Non-Billable'
                 WHEN 'non-billable' THEN 'Non-Billable'
                 ELSE 'Billable' END;

  -- Resolve the resource allocation (allocation_id, client role, hrs/day).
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

  -- Best rate card for this resource's project (client + opportunity).
  BEGIN
    SELECT rate_card_id INTO v_rc_id FROM (
      SELECT rc.rate_card_id
        FROM oc_resource_allocation ra
        JOIN oc_project p   ON p.project_id = ra.project_id
        JOIN oc_rate_card rc ON rc.client_id = p.customer_id
                            AND rc.opportunity_id = p.opportunity_id
       WHERE ra.allocation_id = v_alloc
       ORDER BY CASE WHEN rc.status='Approved' THEN 0 ELSE 1 END, rc.version_no DESC
    ) WHERE ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_rc_id := NULL; END;

  -- Rate = labor line (role+country) -> estimation RLS (role+country) -> RitePulse.
  IF v_rc_id IS NOT NULL THEN
    BEGIN
      SELECT bill_rate_per_hour INTO v_rc_rate FROM (
        SELECT ll.bill_rate_per_hour
          FROM oc_rc_labor_line ll
          JOIN oc_country ct ON ct.country_name = ll.country
          JOIN oc_resource_allocation ra ON ra.allocation_id = v_alloc
         WHERE ll.rate_card_id = v_rc_id
           AND ct.country_id = ra.country_id
           AND ( ll.role_catalogue_id = ra.client_role_id
              OR UPPER(ll.role_name) = UPPER(ra.client_role_name) )
           AND ll.bill_rate_per_hour IS NOT NULL
         ORDER BY ll.effective_start_date DESC NULLS LAST, ll.line_no DESC
      ) WHERE ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN v_rc_rate := NULL; END;

    IF v_rc_rate IS NULL THEN
      BEGIN
        SELECT bill_rate_per_hr INTO v_rc_rate FROM (
          SELECT rls.bill_rate_per_hr
            FROM oc_estimation e
            JOIN oc_est_rls_line rls ON rls.estimation_id = e.estimation_id
            JOIN oc_resource_allocation ra ON ra.allocation_id = v_alloc
           WHERE e.rate_card_id = v_rc_id
             AND rls.country_id = ra.country_id
             AND ( rls.client_role_id = ra.client_role_id
                OR UPPER(rls.role_name) = UPPER(ra.client_role_name) )
             AND rls.bill_rate_per_hr IS NOT NULL
           ORDER BY CASE WHEN e.status='Approved' THEN 0 ELSE 1 END,
                    CASE WHEN e.is_latest='Y' THEN 0 ELSE 1 END,
                    e.estimation_id DESC
        ) WHERE ROWNUM = 1;
      EXCEPTION WHEN NO_DATA_FOUND THEN v_rc_rate := NULL; END;
    END IF;
  END IF;
  v_rate := NVL(v_rc_rate, v_rate);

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
  DBMS_OUTPUT.PUT_LINE('POST timesheet/import re-defined (bill rate from rate card).');
END;
/

PROMPT ============================================================
PROMPT [2/2] Backfill bill_rate_per_hr on DRAFT headers (revenue recomputes)
PROMPT ============================================================

DECLARE
  v_updated NUMBER;
  v_skipped NUMBER;
BEGIN
  MERGE INTO oc_timesheet_header h
  USING (
    SELECT h.ts_header_id,
           NVL(
             -- (1) rate card labor line by role + country
             (SELECT ll.bill_rate_per_hour
                FROM oc_rc_labor_line ll
                JOIN oc_country ct ON ct.country_name = ll.country
               WHERE ll.rate_card_id = rc.rate_card_id
                 AND ct.country_id = ra.country_id
                 AND ( ll.role_catalogue_id = ra.client_role_id
                    OR UPPER(ll.role_name) = UPPER(ra.client_role_name) )
                 AND ll.bill_rate_per_hour IS NOT NULL
                 AND ROWNUM = 1),
             -- (2) latest/Approved estimation RLS line by role + country
             (SELECT rls.bill_rate_per_hr
                FROM oc_estimation e
                JOIN oc_est_rls_line rls ON rls.estimation_id = e.estimation_id
               WHERE e.rate_card_id = rc.rate_card_id
                 AND rls.country_id = ra.country_id
                 AND ( rls.client_role_id = ra.client_role_id
                    OR UPPER(rls.role_name) = UPPER(ra.client_role_name) )
                 AND rls.bill_rate_per_hr IS NOT NULL
                 AND e.estimation_id = (
                       SELECT estimation_id FROM (
                         SELECT estimation_id FROM oc_estimation
                          WHERE rate_card_id = rc.rate_card_id
                          ORDER BY CASE WHEN status='Approved' THEN 0 ELSE 1 END,
                                   CASE WHEN is_latest='Y' THEN 0 ELSE 1 END,
                                   estimation_id DESC)
                       WHERE ROWNUM = 1)
                 AND ROWNUM = 1)
           ) AS rate
      FROM oc_timesheet_header h
      JOIN oc_resource_allocation ra ON ra.allocation_id = h.allocation_id
      JOIN oc_project p ON p.project_id = h.project_id
      JOIN (
        SELECT client_id, opportunity_id, rate_card_id,
               ROW_NUMBER() OVER (PARTITION BY client_id, opportunity_id
                 ORDER BY CASE WHEN status='Approved' THEN 0 ELSE 1 END, version_no DESC) rrn
          FROM oc_rate_card
      ) rc ON rc.client_id = p.customer_id
          AND rc.opportunity_id = p.opportunity_id
          AND rc.rrn = 1
     WHERE h.status = 'Draft'
  ) s
  ON (h.ts_header_id = s.ts_header_id)
  WHEN MATCHED THEN
    UPDATE SET h.bill_rate_per_hr = s.rate
    WHERE s.rate IS NOT NULL;
  v_updated := SQL%ROWCOUNT;

  SELECT COUNT(*) INTO v_skipped FROM oc_timesheet_header WHERE status <> 'Draft';
  DBMS_OUTPUT.PUT_LINE('Backfill: ' || v_updated || ' Draft header(s) re-rated from rate card; '
    || v_skipped || ' non-Draft header(s) left untouched.');
  COMMIT;
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/43_timesheet_billrate_from_ratecard complete.
PROMPT ============================================================
</content>
