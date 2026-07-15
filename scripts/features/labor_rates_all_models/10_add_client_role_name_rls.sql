--==============================================================
-- features/labor_rates_all_models/10_add_client_role_name_rls.sql
-- O2C Platform — RLS Client Role: store as free-text role_name
--
-- Problem: CLIENT_ROLE_ID (FK -> oc_corp_role_master) cannot hold
-- labour line role names (e.g. "Scrum master") because those come
-- from oc_rc_labor_line.role_name which uses a completely different
-- naming convention from oc_corp_role_master.role_name.
--
-- Fix:
--   1. Add CLIENT_ROLE_NAME VARCHAR2(200) to oc_est_rls_line.
--   2. Patch GET :id/rls to return client_role_name.
--   3. Patch POST :id/rls/upsert to:
--        - read clientRoleName from JSON body
--        - save to CLIENT_ROLE_NAME
--        - auto-match rc_labor_line_id by role_name (not role_catalogue_id)
--
-- Run after: 09_ords_est_rc_client_roles.sql (which is re-deployed
--            in this feature set to return role_name rows directly).
-- Idempotent.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] Add CLIENT_ROLE_NAME column to OC_EST_RLS_LINE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_est_rls_line ADD (CLIENT_ROLE_NAME VARCHAR2(200 CHAR))';
  DBMS_OUTPUT.PUT_LINE('Added CLIENT_ROLE_NAME.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('CLIENT_ROLE_NAME already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [2/3] Patch GET :id/rls — include client_role_name
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/rls',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT r.line_id, r.estimation_id, r.line_no,
             r.role_id, r.role_name, r.grade, cr.role_code,
             r.description,
             r.client_role_id, r.client_role_name,
             r.resource_type, r.client_interview, r.billing_status,
             r.country_id, oc.country_name, r.city,
             r.resource_count,
             r.allocation_pct, r.billable_hrs_per_day, r.utilization_pct,
             r.bill_rate_per_hr, r.base_bill_rate_per_hr,
             r.corp_rate_per_hr, r.cost_rate_per_hr, r.contractor_cost_per_hr,
             TO_CHAR(r.eff_start_date,      'YYYY-MM-DD') AS eff_start_date,
             TO_CHAR(r.transition_end_date, 'YYYY-MM-DD') AS transition_end_date,
             TO_CHAR(r.eff_end_date,        'YYYY-MM-DD') AS eff_end_date,
             r.is_active, r.rc_labor_line_id
        FROM oc_est_rls_line    r
        LEFT JOIN oc_corp_role_master cr ON r.role_id    = cr.role_id
        LEFT JOIN oc_country          oc ON r.country_id = oc.country_id
       WHERE r.estimation_id = :id AND r.is_active = 'Y'
       ORDER BY r.line_no
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Patched GET :id/rls.');
END;
/

PROMPT ============================================================
PROMPT [3/3] Patch POST :id/rls/upsert — save clientRoleName,
PROMPT        auto-match RC labour line by role_name
PROMPT ============================================================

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

  v_rc_id           NUMBER;
  v_disc_pct        NUMBER := 0;
  v_country_name    VARCHAR2(50);
  v_resolved_lbl_id NUMBER;
  v_base_rate       NUMBER;
  v_eff_bill_rate   NUMBER;
BEGIN
  pkg_oc_estimation.assert_editable(:id);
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
        client_role_name       VARCHAR2(200) PATH '$.clientRoleName',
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

    v_resolved_lbl_id := rec.rc_labor_line_id;
    v_base_rate       := NULL;
    v_eff_bill_rate   := rec.bill_rate_per_hr;
    v_country_name    := NULL;

    IF rec.country_id IS NOT NULL THEN
      BEGIN
        SELECT country_name INTO v_country_name
          FROM oc_country WHERE country_id = rec.country_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN v_country_name := NULL; END;
    END IF;

    IF v_rc_id IS NOT NULL AND v_country_name IS NOT NULL THEN
      IF v_resolved_lbl_id IS NULL AND rec.client_role_id IS NOT NULL THEN
        -- Legacy path: match by role_catalogue_id (old flow)
        BEGIN
          SELECT line_id, bill_rate_per_hour
            INTO v_resolved_lbl_id, v_base_rate
            FROM oc_rc_labor_line
           WHERE rate_card_id      = v_rc_id
             AND role_catalogue_id = rec.client_role_id
             AND country           = v_country_name;
        EXCEPTION WHEN NO_DATA_FOUND THEN NULL; END;
      END IF;

      IF v_resolved_lbl_id IS NULL AND rec.client_role_name IS NOT NULL THEN
        -- New path: match directly by role_name (free-text client role)
        BEGIN
          SELECT line_id, bill_rate_per_hour
            INTO v_resolved_lbl_id, v_base_rate
            FROM oc_rc_labor_line
           WHERE rate_card_id       = v_rc_id
             AND UPPER(role_name)   = UPPER(rec.client_role_name)
             AND UPPER(country)     = UPPER(v_country_name)
             AND ROWNUM             = 1;
        EXCEPTION WHEN NO_DATA_FOUND THEN NULL; END;
      END IF;

      IF v_resolved_lbl_id IS NOT NULL AND v_base_rate IS NULL THEN
        BEGIN
          SELECT bill_rate_per_hour INTO v_base_rate
            FROM oc_rc_labor_line WHERE line_id = v_resolved_lbl_id;
        EXCEPTION WHEN NO_DATA_FOUND THEN v_base_rate := NULL; END;
      END IF;
    END IF;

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
      client_role_name       = rec.client_role_name,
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
      client_role_id, client_role_name,
      resource_type, client_interview, billing_status,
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
      rec.description,
      rec.client_role_id, rec.client_role_name,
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
  DBMS_OUTPUT.PUT_LINE('Patched POST :id/rls/upsert.');
END;
/

PROMPT >> 10_add_client_role_name_rls.sql complete.
