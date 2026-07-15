--==============================================================
-- migrations/61_accrual_confirm_honor_revenue_source.sql
-- O2C Platform — Confirm honors the Capacity revenue-source flag
--
-- Problem: POST accruals/:id/confirm (last re-defined in migrations/46) always
-- rolled up line revenue as COALESCE(volume_revenue, pq_revenue,
-- billable_hours x bill_rate_per_hr) regardless of oc_accrual_header
-- .revenue_source. For the Capacity model the PM can choose to recognise
-- revenue from Milestones instead of Time, but that choice never affected the
-- confirmed total.
--
-- Fix: re-define POST accruals/:id/confirm (staying version-aware, per mig 46) to
--   [1] optionally persist the incoming :revenueSource (TIME | MILESTONE),
--   [2] branch the confirmed total on the stored revenue_source:
--         TIME      -> SUM(oc_accrual_line.calculated_revenue)  (unchanged)
--         MILESTONE -> SUM(oc_accrual_milestone_snap.amount) for milestones
--                      DUE in the accrual's period month (matches the front-end
--                      capRecalcChain: only current-month milestones contribute).
--       For MILESTONE, total_milestone_revenue is set to the same figure.
--
-- Idempotent (redefines the handler). Depends on: migrations/46 (version-aware
-- confirm + oc_accrual_version), accrual/05 (oc_accrual_milestone_snap),
-- migrations/56 (milestone snapshot populated from the rate card).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Re-define POST accruals/:id/confirm — honor revenue_source
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/confirm', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE
        v_total NUMBER(18,2);
        v_mil   NUMBER(18,2);
        v_res   NUMBER;
        v_ver   NUMBER;
        v_src   VARCHAR2(20);
        v_py    NUMBER;
        v_pm    NUMBER;
        v_by    VARCHAR2(100) := NVL(:confirmedBy,'SYSTEM');
      BEGIN
        -- Persist the PM's revenue-source choice (Capacity radio) when supplied,
        -- so Confirm honors the current selection even without a prior Save Draft.
        IF :revenueSource IS NOT NULL THEN
          UPDATE oc_accrual_header
             SET revenue_source = :revenueSource
           WHERE accrual_id = :id
             AND status IN ('Draft','Pending Confirmation');
        END IF;

        SELECT revenue_source, period_year, period_month
          INTO v_src, v_py, v_pm
          FROM oc_accrual_header
         WHERE accrual_id = :id;

        -- Always refresh line-level revenue (Time basis + model overrides).
        UPDATE oc_accrual_line
           SET calculated_revenue =
                 COALESCE(volume_revenue, pq_revenue,
                          NVL(billable_hours,0) * NVL(bill_rate_per_hr,0))
         WHERE accrual_id = :id;

        IF v_src = 'MILESTONE' THEN
          -- Capacity, Milestone basis: recognise milestone amounts DUE this month.
          SELECT NVL(SUM(amount),0) INTO v_total
            FROM oc_accrual_milestone_snap
           WHERE accrual_id = :id
             AND due_date IS NOT NULL
             AND EXTRACT(YEAR  FROM due_date) = v_py
             AND EXTRACT(MONTH FROM due_date) = v_pm;
        ELSE
          SELECT NVL(SUM(calculated_revenue),0) INTO v_total
            FROM oc_accrual_line WHERE accrual_id = :id;
        END IF;

        UPDATE oc_accrual_header
           SET total_calc_revenue      = v_total,
               total_milestone_revenue = CASE WHEN v_src = 'MILESTONE'
                                              THEN v_total
                                              ELSE total_milestone_revenue END,
               status       = 'Confirmed',
               confirmed_by = v_by,
               confirmed_on = SYSTIMESTAMP,
               updated_by   = v_by
         WHERE accrual_id = :id AND status IN ('Draft','Pending Confirmation');
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Accrual not found or already confirmed"}');
          RETURN;
        END IF;

        SELECT total_milestone_revenue, total_resources INTO v_mil, v_res
          FROM oc_accrual_header WHERE accrual_id = :id;
        SELECT NVL(MAX(version_no),0)+1 INTO v_ver
          FROM oc_accrual_version WHERE accrual_id = :id;
        INSERT INTO oc_accrual_version
          (accrual_id, version_no, action, status, total_calc_revenue,
           total_milestone_revenue, total_resources, action_by)
        VALUES
          (:id, v_ver, 'Confirmed', 'Confirmed', v_total, v_mil, v_res, v_by);

        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || :id || ',"version":' || v_ver ||
              ',"revenueSource":"' || v_src ||
              '","totalCalcRevenue":' || v_total || ',"status":"Confirmed"}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST accruals/:id/confirm re-defined (honors revenue_source).');
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/61_accrual_confirm_honor_revenue_source complete.
PROMPT ============================================================
