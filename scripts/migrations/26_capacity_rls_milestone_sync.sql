--==============================================================
-- migrations/26_capacity_rls_milestone_sync.sql
-- O2C Platform — Capacity + Milestone models: sync RC milestones from RLS
--
-- Adds POST :id/sync-milestones to the oc.estimation ORDS module.
--
-- When called for a Capacity or Milestone estimation:
--   1. Computes total billable revenue from all active RLS lines
--      using: SUM(bill_rate_per_hr * resource_count * billable_hrs_per_day
--                 * 22 * (utilization_pct/100) * contract_months_per_line)
--   2a. If RC milestones already exist → scale each fixed_amount
--       proportionally so the new total matches the RLS total.
--   2b. If no milestones exist → create one milestone per contract month
--       with an equal share (total / contract_months), rounding remainder
--       into the last month.
--   3. Calls pkg_oc_estimation.save_estimation to recompute PNL so
--      estimation KPIs immediately reflect the updated milestone amounts.
--
-- Skips silently (200 + { "skipped": true }) when:
--   • Model is not Capacity
--   • No rate_card_id linked
--   • Total computed RLS revenue is 0
--
-- Idempotent — re-running scales milestones to current RLS total.
-- Run as the ORDS-enabled schema owner.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] POST oc.estimation / :id/sync-milestones
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/sync-milestones'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Template :id/sync-milestones defined.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Template note: ' || SQLERRM);
END;
/

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/sync-milestones',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_est_id    NUMBER        := :id;
  l_user      VARCHAR2(100);
  l_rc_id     NUMBER;
  l_model     VARCHAR2(50);
  l_start     DATE;
  l_end       DATE;
  l_months    NUMBER;

  /* Computed from RLS */
  l_new_total NUMBER := 0;

  /* Current milestone state */
  l_old_total NUMBER := 0;
  l_m_count   NUMBER := 0;

  /* Per-month distribution helpers */
  l_per_month  NUMBER;
  l_remainder  NUMBER;
  l_ratio      NUMBER;
BEGIN
  l_user := NVL(JSON_VALUE(:body_text, '$.user'), 'system');

  -- 1. Fetch estimation header
  BEGIN
    SELECT rate_card_id, revenue_model,
           start_date, end_date
      INTO l_rc_id, l_model, l_start, l_end
      FROM oc_estimation
     WHERE estimation_id = l_est_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    :status_code := 404;
    HTP.P('{"error":"Estimation ' || l_est_id || ' not found"}');
    RETURN;
  END;

  -- 2. Only Capacity or Milestone with linked RC
  IF l_model NOT IN ('Capacity','Milestone') OR l_rc_id IS NULL OR l_start IS NULL OR l_end IS NULL THEN
    HTP.P('{"skipped":true,"reason":"Not Capacity/Milestone or missing RC / dates"}');
    RETURN;
  END IF;

  -- 3. Contract duration in full months (inclusive)
  l_months := GREATEST(1,
    ROUND(MONTHS_BETWEEN(TRUNC(l_end, 'MM'), TRUNC(l_start, 'MM'))) + 1
  );

  -- 4. Total billable revenue from active RLS lines
  --    Monthly rate = bill_rate_per_hr * resource_count * billable_hrs_per_day
  --                   * 22 working_days * (utilization_pct / 100)
  --    Multiply by the line's own span in months.
  SELECT NVL(SUM(
    NVL(bill_rate_per_hr, 0)
    * NVL(resource_count, 1)
    * NVL(billable_hrs_per_day, 8)
    * 22
    * (NVL(utilization_pct, 100) / 100)
    * GREATEST(1,
        ROUND(MONTHS_BETWEEN(
          TRUNC(eff_end_date,   'MM'),
          TRUNC(eff_start_date, 'MM')
        )) + 1
      )
  ), 0)
    INTO l_new_total
    FROM oc_est_rls_line
   WHERE estimation_id = l_est_id
     AND is_active = 'Y';

  -- Nothing to sync if no billable resources
  IF l_new_total <= 0 THEN
    HTP.P('{"skipped":true,"reason":"No RLS lines with bill rates"}');
    RETURN;
  END IF;

  -- 5. Existing non-cancelled milestones on the RC
  SELECT NVL(SUM(fixed_amount), 0), COUNT(*)
    INTO l_old_total, l_m_count
    FROM oc_rc_milestone
   WHERE rate_card_id   = l_rc_id
     AND accrual_status != 'Cancelled';

  -- 6a. No milestones → create one per contract month with equal share
  IF l_m_count = 0 THEN
    l_per_month := ROUND(l_new_total / l_months, 2);
    -- Absorb rounding into the last month
    l_remainder := ROUND(l_new_total - l_per_month * (l_months - 1), 2);

    FOR i IN 1 .. l_months LOOP
      INSERT INTO oc_rc_milestone (
        rate_card_id, line_no, milestone_name, target_date,
        fixed_amount, accrual_status
      ) VALUES (
        l_rc_id,
        i,
        'Month ' || i,
        ADD_MONTHS(TRUNC(l_start, 'MM'), i - 1),
        GREATEST(0.01,
          CASE WHEN i = l_months THEN l_remainder ELSE l_per_month END
        ),
        'Pending'
      );
    END LOOP;
    l_m_count := l_months;

  -- 6b. Milestones exist → scale proportionally to new total
  ELSE
    IF l_old_total = 0 THEN
      -- All milestones were zeroed out → distribute equally
      UPDATE oc_rc_milestone
         SET fixed_amount = GREATEST(0.01, ROUND(l_new_total / l_m_count, 2))
       WHERE rate_card_id   = l_rc_id
         AND accrual_status != 'Cancelled';
    ELSE
      l_ratio := l_new_total / l_old_total;
      UPDATE oc_rc_milestone
         SET fixed_amount = GREATEST(0.01, ROUND(fixed_amount * l_ratio, 2))
       WHERE rate_card_id   = l_rc_id
         AND accrual_status != 'Cancelled';
    END IF;
  END IF;

  COMMIT;

  -- 7. Recompute PNL so estimation KPIs reflect updated milestones
  pkg_oc_estimation.save_estimation(l_est_id, l_user);

  :status_code := 200;
  HTP.P('{"synced":' || l_m_count
     || ',"newTotal":' || l_new_total
     || ',"contractMonths":' || l_months || '}');

EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Handler POST :id/sync-milestones defined.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Handler error: ' || SQLERRM);
END;
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 26 complete.
PROMPT  POST /oc/estimations/:id/sync-milestones is live.
PROMPT  Call after any RLS add/remove on a Capacity or Milestone estimation.
PROMPT ============================================================
