--==============================================================
-- scripts/migrations/35_resource_import_handler.sql
-- O2C Platform — RitePulse resource import handler
--
-- POST /oc/accrual/projects/:id/resources/import
--   :id  = oc_project.project_id (numeric PK)
--   body = one RitePulse resource_allocation_line_item (camelCased)
--
-- Accepts the RitePulse-shaped fields by NAME and resolves everything from
-- the O2C masters, per the agreed mapping (docs/ritepulse_resource_sync_mapping.md):
--   * org_designation   = roleName
--   * country_id        ← oc_country (by name)
--   * corp_role_id      ← oc_corp_role_master (by role_name + grade)
--   * corp_cost_per_hr  ← oc_corp_rate_master (role_id + country_id + currency,
--                         Active, effective today); fallback = body corpCostApi
--   * bill_rate_per_hr  ← project's rate card: oc_rc_labor_line (role_name+country)
--                         uom_bill_rate / billable_hours  (override then global),
--                         mirroring features/.../08_ords_est_rc_bill_rate_lookup.sql
--   * billing_status / resource_type — normalized to the table's allowed casing
--
-- HTP.P responses (APEX-free). Idempotent: DEFINE_HANDLER replaces in place.
-- Depends on: accrual/02_resource_allocation, models/estimation/01_master_tables,
--             core rate-card + billable-hours tables, migrations/20 (rate_card_id).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'projects/:id/resources/import');
  EXCEPTION WHEN OTHERS THEN NULL; END;

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.accrual',
    p_pattern       => 'projects/:id/resources/import',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  v_body        CLOB          := :body_text;
  v_proj        NUMBER        := :id;
  v_emp_name    VARCHAR2(200) := JSON_VALUE(v_body, '$.employeeName');
  v_emp_id      VARCHAR2(100) := JSON_VALUE(v_body, '$.employeeId');
  v_role_name   VARCHAR2(200) := JSON_VALUE(v_body, '$.roleName');
  v_grade       VARCHAR2(50)  := JSON_VALUE(v_body, '$.grade');
  v_skill       VARCHAR2(400) := JSON_VALUE(v_body, '$.skill');
  v_country_nm  VARCHAR2(100) := JSON_VALUE(v_body, '$.country');
  v_currency    VARCHAR2(10)  := JSON_VALUE(v_body, '$.currency');
  v_billing_raw VARCHAR2(40)  := JSON_VALUE(v_body, '$.billingStatus');
  v_restype_raw VARCHAR2(40)  := JSON_VALUE(v_body, '$.resourceType');
  v_start       VARCHAR2(10)  := JSON_VALUE(v_body, '$.allocationStart');
  v_end         VARCHAR2(10)  := JSON_VALUE(v_body, '$.allocationEnd');
  v_hrs_day     NUMBER        := TO_NUMBER(JSON_VALUE(v_body, '$.billableHrsPerDay'));
  v_alloc_pct   NUMBER        := TO_NUMBER(JSON_VALUE(v_body, '$.allocationPct'));
  v_corp_api    NUMBER        := TO_NUMBER(JSON_VALUE(v_body, '$.corpCostApi'));
  v_by          VARCHAR2(100) := NVL(JSON_VALUE(v_body, '$.createdBy'), 'RITEPULSE');

  v_billing     VARCHAR2(20);
  v_restype     VARCHAR2(20);
  v_country_id  NUMBER;
  v_corp_role   NUMBER;
  v_corp_cost   NUMBER;
  v_rc_id       NUMBER;
  v_uom_rate    NUMBER;
  v_uom         VARCHAR2(30);
  v_bh          NUMBER;
  v_bill_rate   NUMBER;
  v_id          NUMBER;
BEGIN
  -- Normalize enums to the table's allowed casing
  v_billing := CASE LOWER(v_billing_raw)
                 WHEN 'billable' THEN 'Billable'
                 WHEN 'non_billable' THEN 'Non-Billable'
                 WHEN 'non-billable' THEN 'Non-Billable'
                 ELSE INITCAP(v_billing_raw) END;
  v_restype := CASE LOWER(v_restype_raw)
                 WHEN 'employee' THEN 'Employee'
                 WHEN 'contractor' THEN 'Contractor'
                 ELSE INITCAP(v_restype_raw) END;

  -- country name -> id
  BEGIN
    SELECT country_id INTO v_country_id
      FROM oc_country WHERE UPPER(country_name) = UPPER(v_country_nm) AND ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_country_id := NULL; END;

  -- corp role (by name + grade)
  BEGIN
    SELECT role_id INTO v_corp_role
      FROM oc_corp_role_master
     WHERE UPPER(role_name) = UPPER(v_role_name)
       AND UPPER(grade)     = UPPER(v_grade) AND ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_corp_role := NULL; END;

  -- corp cost/hr from corp rate master (fallback to API value)
  BEGIN
    SELECT cost_per_hr INTO v_corp_cost
      FROM oc_corp_rate_master
     WHERE role_id       = v_corp_role
       AND country_id    = v_country_id
       AND currency_code = v_currency
       AND status        = 'Active'
       AND SYSDATE BETWEEN effective_start_date AND NVL(effective_end_date, SYSDATE)
       AND ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_corp_cost := v_corp_api; END;
  IF v_corp_cost IS NULL THEN v_corp_cost := v_corp_api; END IF;

  -- bill rate/hr from the project's rate card (uom_bill_rate / billable hours)
  BEGIN
    SELECT rate_card_id INTO v_rc_id FROM oc_project WHERE project_id = v_proj;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_rc_id := NULL; END;

  IF v_rc_id IS NOT NULL AND v_country_nm IS NOT NULL THEN
    BEGIN
      SELECT uom_bill_rate, uom INTO v_uom_rate, v_uom
        FROM oc_rc_labor_line
       WHERE rate_card_id     = v_rc_id
         AND UPPER(role_name) = UPPER(v_role_name)
         AND UPPER(country)   = UPPER(v_country_nm)
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN v_uom_rate := NULL; END;

    IF NVL(v_uom_rate,0) > 0 THEN
      -- rate-card-specific override first
      BEGIN
        SELECT billable_hours INTO v_bh
          FROM oc_rc_uom_billable
         WHERE rate_card_id   = v_rc_id
           AND LOWER(country) = LOWER(v_country_nm) AND ROWNUM = 1;
      EXCEPTION WHEN NO_DATA_FOUND THEN v_bh := NULL; END;
      -- global fallback (most recent active)
      IF v_bh IS NULL THEN
        BEGIN
          SELECT billable_hours INTO v_bh
            FROM oc_billable_hours
           WHERE LOWER(country) = LOWER(v_country_nm)
             AND LOWER(uom)     = LOWER(v_uom)
             AND status         = 'Active'
             AND effective_from = (SELECT MAX(effective_from) FROM oc_billable_hours
                                    WHERE LOWER(country)=LOWER(v_country_nm)
                                      AND LOWER(uom)=LOWER(v_uom) AND status='Active');
        EXCEPTION WHEN NO_DATA_FOUND THEN v_bh := NULL; END;
      END IF;
      IF NVL(v_bh,0) > 0 THEN v_bill_rate := ROUND(v_uom_rate / v_bh, 4); END IF;
    END IF;
  END IF;

  -- Upsert on the natural key (project_id, employee_id, allocation_start) so
  -- re-running "Get Resources" refreshes existing rows instead of failing on
  -- the unique constraint.
  UPDATE oc_resource_allocation
     SET employee_name        = v_emp_name,
         org_designation      = v_role_name,
         corp_role_id         = v_corp_role,
         role_name            = v_role_name,
         allocation_end       = TO_DATE(v_end,'YYYY-MM-DD'),
         billing_status       = v_billing,
         resource_type        = v_restype,
         country_id           = v_country_id,
         client_role_name     = v_role_name,
         grade                = v_grade,
         skill                = v_skill,
         corp_cost_per_hr     = v_corp_cost,
         bill_rate_per_hr     = v_bill_rate,
         rate_currency        = v_currency,
         billable_hrs_per_day = NVL(v_hrs_day,8),
         allocation_pct       = NVL(v_alloc_pct,100),
         updated_by           = v_by,
         updated_on           = SYSTIMESTAMP
   WHERE project_id       = v_proj
     AND employee_id      = v_emp_id
     AND allocation_start = TO_DATE(v_start,'YYYY-MM-DD');

  IF SQL%ROWCOUNT = 0 THEN
    INSERT INTO oc_resource_allocation
      (project_id, employee_name, employee_id, org_designation, corp_role_id, role_name,
       allocation_start, allocation_end, billing_status, resource_type, country_id,
       client_role_id, client_role_name, grade, skill, corp_cost_per_hr, bill_rate_per_hr,
       rate_currency, billable_hrs_per_day, allocation_pct, status, created_by)
    VALUES
      (v_proj, v_emp_name, v_emp_id, v_role_name, v_corp_role, v_role_name,
       TO_DATE(v_start,'YYYY-MM-DD'), TO_DATE(v_end,'YYYY-MM-DD'), v_billing, v_restype, v_country_id,
       NULL, v_role_name, v_grade, v_skill, v_corp_cost, v_bill_rate,
       v_currency, NVL(v_hrs_day,8), NVL(v_alloc_pct,100), 'Active', v_by)
    RETURNING allocation_id INTO v_id;
    :status_code := 201;
  ELSE
    SELECT allocation_id INTO v_id
      FROM oc_resource_allocation
     WHERE project_id = v_proj AND employee_id = v_emp_id
       AND allocation_start = TO_DATE(v_start,'YYYY-MM-DD');
    :status_code := 200;
  END IF;
  COMMIT;
  HTP.P('{"allocationId":' || v_id ||
        ',"corpCostPerHr":' || NVL(TO_CHAR(v_corp_cost),'null') ||
        ',"billRatePerHr":' || NVL(TO_CHAR(v_bill_rate),'null') || '}');
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM, CHR(34), CHR(92)||CHR(34)) || '"}');
END;]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST projects/:id/resources/import handler defined.');
END;
/

PROMPT
PROMPT ============================================================
PROMPT 35_resource_import_handler.sql complete.
PROMPT   POST /oc/accrual/projects/:id/resources/import
PROMPT ============================================================
