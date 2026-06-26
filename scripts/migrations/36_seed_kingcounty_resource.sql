--==============================================================
-- scripts/migrations/36_seed_kingcounty_resource.sql
-- O2C Platform — demo seed: one resource line for king county
--
-- Inserts a single OC_RESOURCE_ALLOCATION row for project
-- PRJ-2026-1002 (king county), India, using one of the RitePulse
-- king county resources. resource_number is auto-stamped by
-- trg_oc_alloc_number (RES-NNN). Idempotent: skips if the same
-- (project, employee, start date) already exists.
--
-- Dev/demo only. Run as the ORDS-enabled schema.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

DECLARE
  v_proj  NUMBER;
  v_ctry  NUMBER;
  v_cnt   NUMBER;
BEGIN
  SELECT project_id INTO v_proj FROM oc_project WHERE project_number = 'PRJ-2026-1002';
  SELECT country_id INTO v_ctry FROM oc_country  WHERE UPPER(country_name) = 'INDIA';

  SELECT COUNT(*) INTO v_cnt
    FROM oc_resource_allocation
   WHERE project_id = v_proj AND employee_id = 'RI2914'
     AND allocation_start = DATE '2026-06-01';

  IF v_cnt > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Seed already present — skipped.');
    RETURN;
  END IF;

  INSERT INTO oc_resource_allocation (
    project_id, employee_name, employee_id, org_designation, role_name,
    allocation_start, allocation_end, billing_status, resource_type, country_id,
    client_role_name, grade, skill, corp_cost_per_hr, bill_rate_per_hr,
    rate_currency, billable_hrs_per_day, allocation_pct, status, created_by)
  VALUES (
    v_proj, 'Venkata bhaskar Reddy Sangana', 'RI2914', 'Developer', 'Developer',
    DATE '2026-06-01', DATE '2026-06-30', 'Billable', 'Employee', v_ctry,
    'Developer', 'L2', 'Python, Java', 20, 50,
    'USD', 5, 100, 'Active', 'SEED');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Seeded 1 resource line for PRJ-2026-1002.');
END;
/
