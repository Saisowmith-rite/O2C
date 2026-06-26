--==============================================================
-- features/labor_rates_all_models/01_add_base_bill_rate.sql
-- O2C Platform — Add BASE_BILL_RATE_PER_HR to OC_EST_RLS_LINE
--
-- Adds the immutable anchor column that stores the pre-discount
-- rate card bill rate. BILL_RATE_PER_HR becomes the effective
-- (post-discount) rate; BASE_BILL_RATE_PER_HR never changes once
-- set, allowing correct recomputation when discount is revised.
--
-- Idempotent. Safe to re-run.
-- Depends on: models/estimation/03_rls_tables.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] ADD BASE_BILL_RATE_PER_HR to OC_EST_RLS_LINE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE
    'ALTER TABLE oc_est_rls_line ADD base_bill_rate_per_hr NUMBER(18,4)';
  DBMS_OUTPUT.PUT_LINE('Added base_bill_rate_per_hr to oc_est_rls_line.');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1430 THEN  -- ORA-01430: column already exists
      DBMS_OUTPUT.PUT_LINE('base_bill_rate_per_hr already exists — skipped.');
    ELSE
      RAISE;
    END IF;
END;
/

COMMIT;

PROMPT >> 01_add_base_bill_rate.sql complete.
