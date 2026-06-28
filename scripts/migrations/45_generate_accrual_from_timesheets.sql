--==============================================================
-- migrations/45_generate_accrual_from_timesheets.sql
-- O2C Platform — Generate the Revenue Accrual from submitted timesheets
--
-- The Accrual Confirmation list (v_oc_accrual_list) is built from
-- oc_accrual_header, and the detail grids from oc_accrual_line. Nothing in the
-- app created either: POST accruals (createAccrual) was never called, and no
-- process rolled submitted timesheets up into accrual lines — so the list was
-- always empty.
--
-- This adds POST /oc/accrual/accruals/generate (operationId generateAccrual):
-- for a project + period it UPSERTS the Draft accrual header and REBUILDS its
-- per-resource lines from that period's SUBMITTED timesheet headers. The
-- timesheet Submit action calls it, so accruals appear once timesheets are
-- submitted. POST accruals/:id/confirm then aggregates + locks (unchanged).
--
-- Revenue (this version): T&M — calculated_revenue = billable_hours x
-- bill_rate_per_hr. Capacity / Milestone / Volume model-specific rules are
-- left for a later pass (their override columns volume_revenue / pq_revenue
-- stay null; the confirm handler already falls back to billable x rate).
--
-- A Confirmed accrual is never regenerated (returns 409). Idempotent: re-running
-- on a Draft accrual rebuilds its lines.
--
-- Depends on: accrual/05 (oc_accrual_header/line), accrual/04 (oc_timesheet_header),
--   accrual/02 (oc_resource_allocation), core (v_oc_project_header, oc_country).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT POST accruals/generate — build accrual header + lines from timesheets
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/generate');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/generate', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE
        v_proj   NUMBER        := :projectId;
        v_yr     NUMBER        := :periodYear;
        v_mo     NUMBER        := :periodMonth;
        v_by     VARCHAR2(100) := NVL(:createdBy,'SYSTEM');
        v_label  VARCHAR2(10);
        v_h      v_oc_project_header%ROWTYPE;
        v_id     NUMBER;
        v_status VARCHAR2(20);
        v_lines  NUMBER := 0;
        v_total  NUMBER(18,2) := 0;
      BEGIN
        v_label := INITCAP(TO_CHAR(TO_DATE(v_mo,'MM'),'Mon')) || '-' || v_yr;

        SELECT * INTO v_h FROM v_oc_project_header WHERE project_id = v_proj;

        -- Existing accrual for this project + period?
        BEGIN
          SELECT accrual_id, status INTO v_id, v_status
            FROM oc_accrual_header
           WHERE project_id = v_proj AND period_year = v_yr AND period_month = v_mo;
        EXCEPTION WHEN NO_DATA_FOUND THEN v_id := NULL; END;

        IF v_id IS NOT NULL AND v_status = 'Confirmed' THEN
          :status_code := 409;
          HTP.P('{"error":"Accrual already confirmed for this period; cannot regenerate","accrualId":' || v_id || '}');
          RETURN;
        END IF;

        IF v_id IS NULL THEN
          INSERT INTO oc_accrual_header
            (project_id, rate_card_id, customer_name, contract_number, period_year, period_month,
             period_label, revenue_model, currency_code, revenue_source, status, created_by)
          VALUES
            (v_proj, v_h.rate_card_id, v_h.customer_name, v_h.contract_id, v_yr, v_mo,
             v_label, v_h.revenue_model, v_h.currency_code, 'TIME', 'Draft', v_by)
          RETURNING accrual_id INTO v_id;
        ELSE
          UPDATE oc_accrual_header
             SET rate_card_id    = v_h.rate_card_id,
                 customer_name   = v_h.customer_name,
                 contract_number = v_h.contract_id,
                 revenue_model   = v_h.revenue_model,
                 currency_code   = v_h.currency_code,
                 revenue_source  = 'TIME',
                 updated_by      = v_by,
                 updated_on      = SYSTIMESTAMP
           WHERE accrual_id = v_id;
          DELETE FROM oc_accrual_line WHERE accrual_id = v_id;
        END IF;

        -- Rebuild per-resource lines from this period's SUBMITTED timesheets.
        INSERT INTO oc_accrual_line
          (accrual_id, allocation_id, employee_id, employee_name, billing_status,
           cap_type, cap_hours, total_ts_hours, billable_hours, non_billable_hours,
           client_role, country, bill_rate_per_hr, calculated_revenue, created_by)
        SELECT v_id, t.allocation_id, t.employee_id, t.employee_name, t.billing_status,
               t.cap_type, t.cap_hours,
               NVL(t.total_hours, NVL(t.billable_hours,0) + NVL(t.non_billable_hours,0)),
               NVL(t.billable_hours,0), NVL(t.non_billable_hours,0),
               t.client_role, ct.country_name, t.bill_rate_per_hr,
               NVL(t.billable_hours,0) * NVL(t.bill_rate_per_hr,0),
               v_by
          FROM oc_timesheet_header t
          JOIN oc_resource_allocation ra ON ra.allocation_id = t.allocation_id
          LEFT JOIN oc_country ct ON ct.country_id = ra.country_id
         WHERE t.project_id  = v_proj
           AND t.period_year = v_yr AND t.period_month = v_mo
           AND t.status = 'Submitted';
        v_lines := SQL%ROWCOUNT;

        SELECT NVL(SUM(calculated_revenue),0) INTO v_total
          FROM oc_accrual_line WHERE accrual_id = v_id;

        UPDATE oc_accrual_header
           SET total_resources    = v_lines,
               total_calc_revenue = v_total,
               updated_by         = v_by,
               updated_on         = SYSTIMESTAMP
         WHERE accrual_id = v_id;

        COMMIT;
        :status_code := 200;
        HTP.P('{"accrualId":' || v_id || ',"lines":' || v_lines || ',"totalCalcRevenue":' || v_total || '}');
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"Project not found for accrual generation"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST accruals/generate defined (accrual from submitted timesheets).');
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/45_generate_accrual_from_timesheets complete.
PROMPT ============================================================
