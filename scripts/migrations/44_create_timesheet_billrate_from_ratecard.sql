--==============================================================
-- migrations/44_create_timesheet_billrate_from_ratecard.sql
-- O2C Platform — Generate Timesheets: source bill rate from the rate card
--
-- "Generate Timesheets" posts to POST /oc/accrual/timesheet (createTimesheet),
-- which inserted :billRatePerHr verbatim from the resource allocation. Where
-- the allocation had no resolved rate, the header was created with NULL and the
-- grid rendered "$null". The "Sync Time" path (POST timesheet/import,
-- migrations/43) already resolves the rate from the rate card; this aligns the
-- Generate path to the same logic.
--
-- Rate resolution order (identical to migrations/43):
--   1. oc_rc_labor_line  — rate card's own labor lines (role + country name)
--   2. oc_est_rls_line   — the rate card's latest/Approved estimation (role + country_id)
--   3. :billRatePerHr    — caller-supplied rate (RitePulse / allocation) fallback
--
-- Rate card is linked via the project's CLIENT + OPPORTUNITY (best version:
-- Approved, then highest version_no) — same chain as caps (migrations/42) and
-- the import bill rate (migrations/43).
--
-- [1] re-defines POST timesheet (create header) to resolve the rate this way
-- [2] backfills bill_rate_per_hr on existing DRAFT headers that are still null
--     (Submitted rows left untouched). The header trigger recomputes revenue.
--
-- Idempotent. Depends on: migrations/42, 43, accrual/02, accrual/07, core
--   (oc_project, oc_rate_card), models/tm/03 (oc_rc_labor_line), estimation
--   (oc_estimation, oc_est_rls_line).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] Re-define POST timesheet (create header) — bill rate from rate card
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE
        v_alloc   NUMBER := :allocationId;
        v_rate    NUMBER := TO_NUMBER(:billRatePerHr);
        v_rc_id   NUMBER;
        v_rc_rate NUMBER;
        v_id      NUMBER;
      BEGIN
        -- Best rate card for this resource's project (client + opportunity).
        BEGIN
          SELECT rate_card_id INTO v_rc_id FROM (
            SELECT rc.rate_card_id
              FROM oc_resource_allocation ra
              JOIN oc_project p    ON p.project_id = ra.project_id
              JOIN oc_rate_card rc ON rc.client_id = p.customer_id
                                  AND rc.opportunity_id = p.opportunity_id
             WHERE ra.allocation_id = v_alloc
             ORDER BY CASE WHEN rc.status='Approved' THEN 0 ELSE 1 END, rc.version_no DESC
          ) WHERE ROWNUM = 1;
        EXCEPTION WHEN NO_DATA_FOUND THEN v_rc_id := NULL; END;

        -- Rate = labor line (role+country) -> estimation RLS (role+country) -> caller rate.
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

        INSERT INTO oc_timesheet_header
          (project_id, allocation_id, employee_id, employee_name, billing_status,
           period_year, period_month, working_days, cap_type, cap_hours, leave_hours,
           billable_hours, non_billable_hours, client_role, bill_rate_per_hr, status, created_by)
        VALUES
          (:projectId, :allocationId, :employeeId, :employeeName, :billingStatus,
           :periodYear, :periodMonth, :workingDays, :capType, :capHours, NVL(:leaveHours,0),
           NVL(:billableHours,0), NVL(:nonBillableHours,0), :clientRole, v_rate,
           'Draft', NVL(:createdBy,'SYSTEM'))
        RETURNING ts_header_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"tsHeaderId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Timesheet already exists for this resource and period"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST timesheet (create header) re-defined (bill rate from rate card).');
END;
/

PROMPT ============================================================
PROMPT [2/2] Backfill null bill_rate_per_hr on DRAFT headers (revenue recomputes)
PROMPT ============================================================

DECLARE
  v_updated NUMBER;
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
       AND h.bill_rate_per_hr IS NULL
  ) s
  ON (h.ts_header_id = s.ts_header_id)
  WHEN MATCHED THEN
    UPDATE SET h.bill_rate_per_hr = s.rate
    WHERE s.rate IS NOT NULL;
  v_updated := SQL%ROWCOUNT;

  DBMS_OUTPUT.PUT_LINE('Backfill: ' || v_updated || ' null-rate Draft header(s) re-rated from rate card.');
  COMMIT;
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/44_create_timesheet_billrate_from_ratecard complete.
PROMPT ============================================================
