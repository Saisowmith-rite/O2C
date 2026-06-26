--==============================================================
-- scripts/migrations/34_fix_proj_rev_model_check.sql
-- O2C Platform — realign OC_PROJECT.CHK_OC_PROJ_REV_MODEL
--
-- The create-project handler (and the VBCS Project Master dialog) emit
-- revenue_model = 'T&M', but an older deployment of CHK_OC_PROJ_REV_MODEL on
-- some schemas (e.g. o2c_uat) only allowed the rate-card label set, causing:
--
--   ORA-02290: check constraint (..."CHK_OC_PROJ_REV_MODEL") violated
--
-- accrual/01_extend_project.sql already defines the correct, wider set, but its
-- add_chk() skips the constraint when it already exists (ORA-02264) — so the
-- stale definition is never replaced. This migration drops and recreates it to
-- match the intended values (VBCS labels + BRD variants).
--
--   Allowed: Volume, Labor, T&M, Labor / T&M, Capacity, Milestone  (or NULL)
--
-- Idempotent. Run as the ORDS-enabled schema in SQL Developer.
-- Depends on: accrual/01_extend_project.sql (oc_project + revenue_model)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT
PROMPT [1/2] Drop existing CHK_OC_PROJ_REV_MODEL (if present)
PROMPT
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_project DROP CONSTRAINT chk_oc_proj_rev_model';
  DBMS_OUTPUT.PUT_LINE('  chk_oc_proj_rev_model dropped.');
EXCEPTION WHEN OTHERS THEN
  -- ORA-02443: constraint does not exist
  IF SQLCODE = -2443 THEN
    DBMS_OUTPUT.PUT_LINE('  chk_oc_proj_rev_model did not exist — nothing to drop.');
  ELSE RAISE; END IF;
END;
/

PROMPT
PROMPT [2/2] Recreate CHK_OC_PROJ_REV_MODEL with the full value set
PROMPT
BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_project ADD CONSTRAINT chk_oc_proj_rev_model
      CHECK (revenue_model IS NULL OR revenue_model IN
        ('Volume','Labor','T&M','Labor / T&M','Capacity','Milestone'))]';
  DBMS_OUTPUT.PUT_LINE('  chk_oc_proj_rev_model recreated.');
END;
/

PROMPT
PROMPT ============================================================
PROMPT 34_fix_proj_rev_model_check.sql complete.
PROMPT   OC_PROJECT.revenue_model now accepts 'T&M' (and the variants).
PROMPT ============================================================
