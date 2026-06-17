--==============================================================
-- migrations/04_fix_rls_handlers_full.sql
-- Fix both RLS ORDS handlers:
--
-- GET  :id/rls — add description, grade, city, client_interview
--                to SELECT (were missing, always returned null)
--
-- POST :id/rls/upsert — add description, city, client_interview,
--                       clientRoleId to JSON_TABLE + INSERT/UPDATE;
--                       auto-generate LINE_NO; derive role_name/grade
--                       from oc_corp_role_master when not supplied
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT [1/2] Patching GET :id/rls handler...

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/rls',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT r.line_id, r.estimation_id, r.line_no,
             r.role_id, r.role_name, r.grade, cr.role_code,
             r.description, r.client_role_id, r.resource_type,
             r.client_interview, r.billing_status,
             r.country_id, oc.country_name, r.city,
             r.resource_count,
             r.allocation_pct, r.billable_hrs_per_day, r.utilization_pct,
             r.bill_rate_per_hr, r.corp_rate_per_hr,
             r.cost_rate_per_hr, r.contractor_cost_per_hr,
             TO_CHAR(r.eff_start_date,      'YYYY-MM-DD') AS eff_start_date,
             TO_CHAR(r.transition_end_date, 'YYYY-MM-DD') AS transition_end_date,
             TO_CHAR(r.eff_end_date,        'YYYY-MM-DD') AS eff_end_date,
             r.is_active
        FROM oc_est_rls_line    r
        LEFT JOIN oc_corp_role_master cr ON r.role_id    = cr.role_id
        LEFT JOIN oc_country          oc ON r.country_id = oc.country_id
       WHERE r.estimation_id = :id AND r.is_active = 'Y'
       ORDER BY r.line_no
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Patched GET :id/rls handler.');
END;
/

PROMPT [2/2] Patching POST :id/rls/upsert handler...

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rls/upsert',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body    CLOB         := :body_text;
  l_user    VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_next_no NUMBER;
  l_cnt     NUMBER        := 0;
BEGIN
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_no              NUMBER        PATH '$.lineNo',
        role_id              NUMBER        PATH '$.roleId',
        role_name            VARCHAR2(200) PATH '$.roleName',
        grade                VARCHAR2(50)  PATH '$.grade',
        description          VARCHAR2(500) PATH '$.description',
        client_role_id       NUMBER        PATH '$.clientRoleId',
        resource_type        VARCHAR2(20)  PATH '$.resourceType',
        client_interview     CHAR(1)       PATH '$.clientInterview',
        billing_status       VARCHAR2(20)  PATH '$.billingStatus',
        country_id           NUMBER        PATH '$.countryId',
        city                 VARCHAR2(100) PATH '$.city',
        resource_count       NUMBER        PATH '$.resourceCount',
        allocation_pct       NUMBER        PATH '$.allocationPct',
        billable_hrs_per_day NUMBER        PATH '$.billableHrsPerDay',
        utilization_pct      NUMBER        PATH '$.utilizationPct',
        bill_rate_per_hr     NUMBER        PATH '$.billRatePerHr',
        corp_rate_per_hr     NUMBER        PATH '$.corpRatePerHr',
        cost_rate_per_hr     NUMBER        PATH '$.costRatePerHr',
        contractor_cost_per_hr NUMBER      PATH '$.contractorCostPerHr',
        eff_start_date       VARCHAR2(10)  PATH '$.effStartDate',
        transition_end_date  VARCHAR2(10)  PATH '$.transitionEndDate',
        eff_end_date         VARCHAR2(10)  PATH '$.effEndDate'
      )) jt
  ) LOOP
    /* Auto-generate line_no for new records */
    IF rec.line_no IS NULL THEN
      SELECT NVL(MAX(line_no), 0) + 1 INTO l_next_no
        FROM oc_est_rls_line WHERE estimation_id = :id;
    ELSE
      l_next_no := rec.line_no;
    END IF;

    MERGE INTO oc_est_rls_line dest
    USING (SELECT :id AS estimation_id, l_next_no AS line_no FROM DUAL) src
    ON (dest.estimation_id = src.estimation_id AND dest.line_no = src.line_no)
    WHEN MATCHED THEN UPDATE SET
      role_id              = NVL(rec.role_id,              dest.role_id),
      role_name            = NVL(rec.role_name,            dest.role_name),
      grade                = NVL(rec.grade,                dest.grade),
      description          = rec.description,
      client_role_id       = rec.client_role_id,
      resource_type        = NVL(rec.resource_type,        dest.resource_type),
      client_interview     = NVL(rec.client_interview,     dest.client_interview),
      billing_status       = NVL(rec.billing_status,       dest.billing_status),
      country_id           = NVL(rec.country_id,           dest.country_id),
      city                 = rec.city,
      resource_count       = NVL(rec.resource_count,       dest.resource_count),
      allocation_pct       = NVL(rec.allocation_pct,       dest.allocation_pct),
      billable_hrs_per_day = NVL(rec.billable_hrs_per_day, dest.billable_hrs_per_day),
      utilization_pct      = NVL(rec.utilization_pct,      dest.utilization_pct),
      bill_rate_per_hr     = NVL(rec.bill_rate_per_hr,     dest.bill_rate_per_hr),
      corp_rate_per_hr     = NVL(rec.corp_rate_per_hr,     dest.corp_rate_per_hr),
      cost_rate_per_hr     = NVL(rec.cost_rate_per_hr,     dest.cost_rate_per_hr),
      contractor_cost_per_hr = NVL(rec.contractor_cost_per_hr, dest.contractor_cost_per_hr),
      eff_start_date       = NVL(TO_DATE(rec.eff_start_date,'YYYY-MM-DD'),     dest.eff_start_date),
      transition_end_date  = TO_DATE(rec.transition_end_date,'YYYY-MM-DD'),
      eff_end_date         = TO_DATE(rec.eff_end_date,'YYYY-MM-DD'),
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, role_id, role_name, grade, description,
      client_role_id, resource_type, client_interview, billing_status,
      country_id, city,
      resource_count, allocation_pct, billable_hrs_per_day, utilization_pct,
      bill_rate_per_hr, corp_rate_per_hr, cost_rate_per_hr, contractor_cost_per_hr,
      eff_start_date, transition_end_date, eff_end_date, created_by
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
      TO_DATE(rec.eff_end_date,'YYYY-MM-DD'), l_user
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
  DBMS_OUTPUT.PUT_LINE('Patched POST :id/rls/upsert handler.');
END;
/

PROMPT >> migrations/04_fix_rls_handlers_full.sql complete.
