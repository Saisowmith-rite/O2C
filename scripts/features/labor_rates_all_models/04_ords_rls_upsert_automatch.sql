--==============================================================
-- features/labor_rates_all_models/04_ords_rls_upsert_automatch.sql
-- O2C Platform — Estimation ORDS: RLS upsert with RC auto-match
--
-- Replaces the existing oc.estimation :id/rls/upsert handler.
--
-- Changes vs existing handler:
--   1. Auto-resolves RC_LABOR_LINE_ID from the linked rate card
--      on (rate_card_id, client_role_id, country) for all models
--      when not explicitly provided in the request body.
--   2. Sets BASE_BILL_RATE_PER_HR = OC_RC_LABOR_LINE.BILL_RATE_PER_HOUR
--      (the immutable pre-discount anchor).
--   3. Sets BILL_RATE_PER_HR = base × (1 - discount%) using any
--      existing discount saved in OC_EST_ADJUST_REVENUE.
--   4. Falls back gracefully: if no rate card / no matching labour
--      line, uses the rate passed in the request body unchanged.
--
-- Depends on: 01_add_base_bill_rate.sql, 03_ords_rc_labor_lines_all_models.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- ORDS.DEFINE_HANDLER upserts (replaces if already exists) — no explicit delete needed.

-- ================================================================
-- RLS UPSERT  POST /oc/estimations/:id/rls/upsert
-- Body: {"user":"...", "lines":[{lineNo, roleId, roleName, grade,
--   clientRoleId, resourceType, billingStatus, countryId,
--   resourceCount, allocationPct, billableHrsPerDay, utilizationPct,
--   billRatePerHr, corpRatePerHr, costRatePerHr, contractorCostPerHr,
--   effStartDate, transitionEndDate, effEndDate,
--   rcLaborLineId},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/rls/upsert');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/rls/upsert', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body    CLOB          := :body_text;
  l_user    VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_next_no NUMBER;
  l_cnt     NUMBER        := 0;

  -- Rate card auto-match
  v_rc_id           NUMBER;
  v_disc_pct        NUMBER := 0;
  v_country_name    VARCHAR2(50);
  v_resolved_lbl_id NUMBER;
  v_base_rate       NUMBER;
  v_eff_bill_rate   NUMBER;
BEGIN
  -- Fetch rate card and existing discount once for the estimation
  BEGIN
    SELECT rate_card_id INTO v_rc_id
      FROM oc_estimation WHERE estimation_id = :id;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_rc_id := NULL; END;

  BEGIN
    SELECT NVL(discount_pct, 0) INTO v_disc_pct
      FROM oc_est_adjust_revenue WHERE estimation_id = :id;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_disc_pct := 0; END;

  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_id                NUMBER        PATH '$.lineId',
        line_no                NUMBER        PATH '$.lineNo',
        role_id                NUMBER        PATH '$.roleId',
        role_name              VARCHAR2(200) PATH '$.roleName',
        grade                  VARCHAR2(50)  PATH '$.grade',
        description            VARCHAR2(500) PATH '$.description',
        client_role_id         NUMBER        PATH '$.clientRoleId',
        resource_type          VARCHAR2(20)  PATH '$.resourceType',
        client_interview       VARCHAR2(1)   PATH '$.clientInterview',
        billing_status         VARCHAR2(20)  PATH '$.billingStatus',
        country_id             NUMBER        PATH '$.countryId',
        city                   VARCHAR2(100) PATH '$.city',
        resource_count         NUMBER        PATH '$.resourceCount',
        allocation_pct         NUMBER        PATH '$.allocationPct',
        billable_hrs_per_day   NUMBER        PATH '$.billableHrsPerDay',
        utilization_pct        NUMBER        PATH '$.utilizationPct',
        bill_rate_per_hr       NUMBER        PATH '$.billRatePerHr',
        corp_rate_per_hr       NUMBER        PATH '$.corpRatePerHr',
        cost_rate_per_hr       NUMBER        PATH '$.costRatePerHr',
        contractor_cost_per_hr NUMBER        PATH '$.contractorCostPerHr',
        eff_start_date         VARCHAR2(10)  PATH '$.effStartDate',
        transition_end_date    VARCHAR2(10)  PATH '$.transitionEndDate',
        eff_end_date           VARCHAR2(10)  PATH '$.effEndDate',
        rc_labor_line_id       NUMBER        PATH '$.rcLaborLineId'
      )) jt
  ) LOOP
    /* Resolve line_no: prefer line_id (PK) over client-sent line_no */
    l_next_no := NULL;
    IF rec.line_id IS NOT NULL THEN
      BEGIN
        SELECT line_no INTO l_next_no
          FROM oc_est_rls_line
         WHERE line_id = rec.line_id AND estimation_id = :id;
      EXCEPTION WHEN NO_DATA_FOUND THEN l_next_no := NULL; END;
    END IF;
    IF l_next_no IS NULL THEN
      IF rec.line_no IS NULL THEN
        SELECT NVL(MAX(line_no), 0) + 1 INTO l_next_no
          FROM oc_est_rls_line WHERE estimation_id = :id;
      ELSE
        l_next_no := rec.line_no;
      END IF;
    END IF;

    /* ---- RC Labour Line auto-match --------------------------------
       Priority:
         1. Explicit rcLaborLineId in request → use it
         2. No explicit id → try auto-match on (rate_card_id, client_role_id, country)
         3. Neither matches → use bill rate from request body unchanged
    ----------------------------------------------------------------*/
    v_resolved_lbl_id := rec.rc_labor_line_id;
    v_base_rate       := NULL;
    v_eff_bill_rate   := rec.bill_rate_per_hr;

    IF v_rc_id IS NOT NULL AND rec.client_role_id IS NOT NULL AND rec.country_id IS NOT NULL THEN
      -- Resolve country name for the labour line lookup
      BEGIN
        SELECT country_name INTO v_country_name
          FROM oc_country WHERE country_id = rec.country_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN v_country_name := NULL; END;

      IF v_resolved_lbl_id IS NULL AND v_country_name IS NOT NULL THEN
        -- Auto-match: one row guaranteed by app-layer uniqueness on (rc, role, country)
        BEGIN
          SELECT line_id, bill_rate_per_hour
            INTO v_resolved_lbl_id, v_base_rate
            FROM oc_rc_labor_line
           WHERE rate_card_id      = v_rc_id
             AND role_catalogue_id = rec.client_role_id
             AND country           = v_country_name;
        EXCEPTION WHEN NO_DATA_FOUND THEN
          v_resolved_lbl_id := NULL; v_base_rate := NULL;
        END;
      ELSIF v_resolved_lbl_id IS NOT NULL THEN
        -- Explicit id provided: just look up the base rate
        BEGIN
          SELECT bill_rate_per_hour INTO v_base_rate
            FROM oc_rc_labor_line WHERE line_id = v_resolved_lbl_id;
        EXCEPTION WHEN NO_DATA_FOUND THEN v_base_rate := NULL; END;
      END IF;
    END IF;

    -- Compute effective bill rate: base × (1 - existing_discount%)
    IF v_base_rate IS NOT NULL THEN
      v_eff_bill_rate := ROUND(v_base_rate * (1 - v_disc_pct / 100), 4);
    END IF;

    MERGE INTO oc_est_rls_line dest
    USING (SELECT :id AS estimation_id, l_next_no AS line_no FROM DUAL) src
    ON (dest.estimation_id = src.estimation_id AND dest.line_no = src.line_no)
    WHEN MATCHED THEN UPDATE SET
      role_id                = NVL(rec.role_id,              dest.role_id),
      role_name              = NVL(rec.role_name,            dest.role_name),
      grade                  = NVL(rec.grade,                dest.grade),
      description            = rec.description,
      client_role_id         = rec.client_role_id,
      resource_type          = NVL(rec.resource_type,        dest.resource_type),
      client_interview       = NVL(rec.client_interview,     dest.client_interview),
      billing_status         = NVL(rec.billing_status,       dest.billing_status),
      country_id             = NVL(rec.country_id,           dest.country_id),
      city                   = rec.city,
      resource_count         = NVL(rec.resource_count,       dest.resource_count),
      allocation_pct         = NVL(rec.allocation_pct,       dest.allocation_pct),
      billable_hrs_per_day   = NVL(rec.billable_hrs_per_day, dest.billable_hrs_per_day),
      utilization_pct        = NVL(rec.utilization_pct,      dest.utilization_pct),
      bill_rate_per_hr       = NVL(v_eff_bill_rate,          dest.bill_rate_per_hr),
      base_bill_rate_per_hr  = NVL(v_base_rate,              dest.base_bill_rate_per_hr),
      corp_rate_per_hr       = NVL(rec.corp_rate_per_hr,     dest.corp_rate_per_hr),
      cost_rate_per_hr       = NVL(rec.cost_rate_per_hr,     dest.cost_rate_per_hr),
      contractor_cost_per_hr = NVL(rec.contractor_cost_per_hr, dest.contractor_cost_per_hr),
      eff_start_date         = NVL(TO_DATE(rec.eff_start_date,'YYYY-MM-DD'), dest.eff_start_date),
      transition_end_date    = TO_DATE(rec.transition_end_date,'YYYY-MM-DD'),
      eff_end_date           = TO_DATE(rec.eff_end_date,'YYYY-MM-DD'),
      rc_labor_line_id       = NVL(v_resolved_lbl_id,        dest.rc_labor_line_id),
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, role_id, role_name, grade, description,
      client_role_id, resource_type, client_interview, billing_status,
      country_id, city,
      resource_count, allocation_pct, billable_hrs_per_day, utilization_pct,
      bill_rate_per_hr, base_bill_rate_per_hr,
      corp_rate_per_hr, cost_rate_per_hr, contractor_cost_per_hr,
      eff_start_date, transition_end_date, eff_end_date,
      rc_labor_line_id, created_by
    ) VALUES (
      :id, l_next_no, rec.role_id,
      NVL(rec.role_name, (SELECT role_name FROM oc_corp_role_master WHERE role_id = rec.role_id)),
      NVL(rec.grade,     (SELECT grade     FROM oc_corp_role_master WHERE role_id = rec.role_id)),
      rec.description, rec.client_role_id,
      rec.resource_type, NVL(rec.client_interview,'N'), rec.billing_status,
      rec.country_id, rec.city,
      NVL(rec.resource_count,1), NVL(rec.allocation_pct,100),
      NVL(rec.billable_hrs_per_day,8), NVL(rec.utilization_pct,100),
      v_eff_bill_rate, v_base_rate,
      rec.corp_rate_per_hr, rec.cost_rate_per_hr, rec.contractor_cost_per_hr,
      TO_DATE(rec.eff_start_date,'YYYY-MM-DD'),
      TO_DATE(rec.transition_end_date,'YYYY-MM-DD'),
      TO_DATE(rec.eff_end_date,'YYYY-MM-DD'),
      v_resolved_lbl_id, l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT;
  :status_code := 201;
  HTP.P('{"upserted":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

PROMPT >> 04_ords_rls_upsert_automatch.sql complete.
