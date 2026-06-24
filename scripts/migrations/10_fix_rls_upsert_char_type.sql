--==============================================================
-- migrations/10_fix_rls_upsert_char_type.sql
-- O2C Platform — Fix two ORDS handlers in oc.estimation
--
-- Fix 1 (upsert): Oracle JSON_TABLE does not support CHAR type.
--   CHAR(1) → VARCHAR2(1) for client_interview.
--   Also adds rc_labor_line_id column (added post-initial build).
--
-- Fix 2 (seed-from-rc): Populate corp_rate_per_hr by matching
--   corp role name + country from oc_corp_rate_master.
--   Also sets role_id via name-match instead of placeholder.
--
-- Idempotent.  Run as the ORDS-enabled schema in SQL Developer.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Fix 1: POST oc.estimation / :id/rls/upsert
PROMPT         CHAR(1) -> VARCHAR2(1) + add rc_labor_line_id
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rls/upsert',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body    CLOB          := :body_text;
  l_user    VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_next_no NUMBER;
  l_cnt     NUMBER        := 0;
BEGIN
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
    /* Resolve line_no: prefer line_id lookup (PK) over client-sent line_no */
    IF rec.line_id IS NOT NULL THEN
      BEGIN
        SELECT line_no INTO l_next_no
          FROM oc_est_rls_line
         WHERE line_id = rec.line_id AND estimation_id = :id;
      EXCEPTION WHEN NO_DATA_FOUND THEN l_next_no := NULL;
      END;
    END IF;
    IF l_next_no IS NULL THEN
      IF rec.line_no IS NULL THEN
        SELECT NVL(MAX(line_no), 0) + 1 INTO l_next_no
          FROM oc_est_rls_line WHERE estimation_id = :id;
      ELSE
        l_next_no := rec.line_no;
      END IF;
    END IF;

    MERGE INTO oc_est_rls_line dest
    USING (SELECT :id AS estimation_id, l_next_no AS line_no FROM DUAL) src
    ON (dest.estimation_id = src.estimation_id AND dest.line_no = src.line_no)
    WHEN MATCHED THEN UPDATE SET
      role_id                = NVL(rec.role_id,                dest.role_id),
      role_name              = NVL(rec.role_name,              dest.role_name),
      grade                  = NVL(rec.grade,                  dest.grade),
      description            = rec.description,
      client_role_id         = rec.client_role_id,
      resource_type          = NVL(rec.resource_type,          dest.resource_type),
      client_interview       = NVL(rec.client_interview,       dest.client_interview),
      billing_status         = NVL(rec.billing_status,         dest.billing_status),
      country_id             = NVL(rec.country_id,             dest.country_id),
      city                   = rec.city,
      resource_count         = NVL(rec.resource_count,         dest.resource_count),
      allocation_pct         = NVL(rec.allocation_pct,         dest.allocation_pct),
      billable_hrs_per_day   = NVL(rec.billable_hrs_per_day,   dest.billable_hrs_per_day),
      utilization_pct        = NVL(rec.utilization_pct,        dest.utilization_pct),
      bill_rate_per_hr       = NVL(rec.bill_rate_per_hr,       dest.bill_rate_per_hr),
      corp_rate_per_hr       = NVL(rec.corp_rate_per_hr,       dest.corp_rate_per_hr),
      cost_rate_per_hr       = NVL(rec.cost_rate_per_hr,       dest.cost_rate_per_hr),
      contractor_cost_per_hr = NVL(rec.contractor_cost_per_hr, dest.contractor_cost_per_hr),
      eff_start_date         = NVL(TO_DATE(rec.eff_start_date,'YYYY-MM-DD'),    dest.eff_start_date),
      transition_end_date    = TO_DATE(rec.transition_end_date,'YYYY-MM-DD'),
      eff_end_date           = TO_DATE(rec.eff_end_date,'YYYY-MM-DD'),
      rc_labor_line_id       = NVL(rec.rc_labor_line_id, dest.rc_labor_line_id),
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, role_id, role_name, grade, description,
      client_role_id, resource_type, client_interview, billing_status,
      country_id, city,
      resource_count, allocation_pct, billable_hrs_per_day, utilization_pct,
      bill_rate_per_hr, corp_rate_per_hr, cost_rate_per_hr, contractor_cost_per_hr,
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
      rec.bill_rate_per_hr, rec.corp_rate_per_hr, rec.cost_rate_per_hr, rec.contractor_cost_per_hr,
      TO_DATE(rec.eff_start_date,'YYYY-MM-DD'),
      TO_DATE(rec.transition_end_date,'YYYY-MM-DD'),
      TO_DATE(rec.eff_end_date,'YYYY-MM-DD'),
      rec.rc_labor_line_id, l_user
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
  DBMS_OUTPUT.PUT_LINE('Fix 1 applied: upsert handler — VARCHAR2(1) + rc_labor_line_id.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Fix 1 error: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT Fix 2: POST oc.estimation / :id/rls/seed-from-rc
PROMPT         Populate corp_rate_per_hr via role-name match
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rls/seed-from-rc',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body           CLOB          := :body_text;
  l_user           VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'), 'system');
  l_def_count      NUMBER        := NVL(TO_NUMBER(JSON_VALUE(l_body,'$.defaultResourceCount')), 1);
  l_def_bill_st    VARCHAR2(20)  := NVL(JSON_VALUE(l_body,'$.defaultBillingStatus'),  'Billable');
  l_def_res_type   VARCHAR2(20)  := NVL(JSON_VALUE(l_body,'$.defaultResourceType'),   'Employee');
  l_def_country_id NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.defaultCountryId'));

  l_rc_id    NUMBER;
  l_model    VARCHAR2(30);
  l_start    DATE;
  l_end      DATE;
  l_cnt      NUMBER := 0;
  l_cty_id   NUMBER;
  l_crole_id NUMBER;
  l_crate    NUMBER;
BEGIN
  SELECT rate_card_id, model, start_date, end_date
    INTO l_rc_id, l_model, l_start, l_end
    FROM oc_estimation
   WHERE estimation_id = :id;

  IF l_model != 'Labor / T&M' THEN
    :status_code := 400;
    HTP.P('{"error":"seed-from-rc is only valid for Labor / T&M estimations"}');
    RETURN;
  END IF;

  IF l_rc_id IS NULL THEN
    BEGIN
      SELECT rc.rate_card_id INTO l_rc_id
        FROM oc_rate_card rc
        JOIN oc_estimation est ON est.estimation_id = :id
       WHERE rc.client_id        = est.client_id
         AND rc.opportunity_name = est.opportunity_name
         AND rc.revenue_model    = 'Labor / T&M'
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN NULL;
    END;
  END IF;

  IF l_rc_id IS NULL THEN
    :status_code := 400;
    HTP.P('{"error":"Estimation has no linked rate card"}');
    RETURN;
  END IF;

  FOR ll IN (
    SELECT line_id AS rc_labor_line_id,
           role_catalogue_id,
           role_name, band_grade, country,
           bill_rate_per_hour,
           uom, uom_bill_rate,
           NVL(effective_start_date, l_start) AS eff_start,
           NVL(effective_end_date,   l_end)   AS eff_end
      FROM oc_rc_labor_line
     WHERE rate_card_id = l_rc_id
     ORDER BY line_no
  ) LOOP
    /* Resolve country */
    IF l_def_country_id IS NOT NULL THEN
      l_cty_id := l_def_country_id;
    ELSE
      BEGIN
        SELECT country_id INTO l_cty_id
          FROM oc_country
         WHERE UPPER(country_name) = UPPER(ll.country) AND ROWNUM = 1;
      EXCEPTION WHEN NO_DATA_FOUND THEN l_cty_id := NULL;
      END;
    END IF;

    /* Match corp role by name; fall back to any active role */
    BEGIN
      SELECT role_id INTO l_crole_id
        FROM oc_corp_role_master
       WHERE UPPER(role_name) = UPPER(ll.role_name)
         AND status = 'Active' AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      BEGIN
        SELECT MIN(role_id) INTO l_crole_id
          FROM oc_corp_role_master WHERE status = 'Active';
      EXCEPTION WHEN NO_DATA_FOUND THEN l_crole_id := NULL;
      END;
    END;

    /* Corp cost rate for this role + country */
    BEGIN
      SELECT cost_per_hr INTO l_crate
        FROM oc_corp_rate_master
       WHERE role_id    = l_crole_id
         AND country_id = l_cty_id
         AND status     = 'Active'
         AND (effective_end_date IS NULL OR effective_end_date >= TRUNC(SYSDATE))
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      l_crate := NULL;
    END;

    MERGE INTO oc_est_rls_line dest
    USING (SELECT :id AS eid, ll.rc_labor_line_id AS llid FROM DUAL) src
    ON (dest.estimation_id = src.eid AND dest.rc_labor_line_id = src.llid
        AND dest.is_active = 'Y')
    WHEN MATCHED THEN UPDATE SET
      role_id              = l_crole_id,
      role_name            = ll.role_name,
      corp_rate_per_hr     = l_crate,
      bill_rate_per_hr     = ll.bill_rate_per_hour,
      country_id           = l_cty_id,
      eff_start_date       = ll.eff_start,
      eff_end_date         = ll.eff_end,
      updated_by           = l_user,
      updated_on           = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, role_id, role_name, grade,
      client_role_id, resource_type, billing_status,
      country_id, resource_count, allocation_pct,
      billable_hrs_per_day, utilization_pct,
      bill_rate_per_hr, corp_rate_per_hr,
      eff_start_date, eff_end_date,
      rc_labor_line_id, created_by
    ) VALUES (
      :id,
      (SELECT NVL(MAX(line_no), 0) + 1 FROM oc_est_rls_line WHERE estimation_id = :id),
      l_crole_id,
      ll.role_name,
      ll.band_grade,
      ll.role_catalogue_id,
      l_def_res_type,
      l_def_bill_st,
      l_cty_id,
      l_def_count,
      100, 8, 100,
      ll.bill_rate_per_hour, l_crate,
      ll.eff_start, ll.eff_end,
      ll.rc_labor_line_id, l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;

  COMMIT;
  :status_code := 201;
  HTP.P('{"seeded":' || l_cnt || ',"estimationId":' || :id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Fix 2 applied: seed-from-rc — corp_rate_per_hr + role_id by name match.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Fix 2 error: ' || SQLERRM);
END;
/


PROMPT
PROMPT ============================================================
PROMPT  Migration 10 complete.
PROMPT  Fix 1: :id/rls/upsert      — VARCHAR2(1), rc_labor_line_id
PROMPT  Fix 2: :id/rls/seed-from-rc — corp_rate_per_hr + role_id
PROMPT ============================================================
