--==============================================================
-- scripts/migrations/33_project_number_autogen.sql
-- O2C Platform — auto-generate OC_PROJECT.PROJECT_NUMBER
--
-- OC_PROJECT.PROJECT_NUMBER is NOT NULL + UNIQUE but had no default or
-- trigger, so inserts that don't supply it (the oc.accrual create-project
-- handler) fail with:
--
--   ORA-01400: cannot insert NULL into ("...". "OC_PROJECT"."PROJECT_NUMBER")
--
-- The seed rows (PRJ-OC-0001, …) were inserted with explicit numbers. This
-- adds a sequence + BEFORE INSERT trigger that stamps PROJECT_NUMBER when the
-- caller leaves it NULL, mirroring trg_oc_calc_number on OC_REVENUE_CALC
-- (core/03_revenue_tables.sql).
--
--   Format: PRJ-<YYYY>-<seq>   e.g. PRJ-2026-1001
--
-- A user-supplied PROJECT_NUMBER (if ever passed) is left untouched.
-- Idempotent. Run as the ORDS-enabled schema in SQL Developer.
-- Depends on: core/03_revenue_tables.sql (oc_project)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT
PROMPT [1/2] Sequence seq_oc_project_num
PROMPT
BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_oc_project_num START WITH 1001 INCREMENT BY 1 NOCACHE';
  DBMS_OUTPUT.PUT_LINE('  seq_oc_project_num created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('  seq_oc_project_num already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT
PROMPT [2/2] Trigger trg_oc_project_number
PROMPT
CREATE OR REPLACE TRIGGER trg_oc_project_number
BEFORE INSERT ON oc_project
FOR EACH ROW
BEGIN
  IF :NEW.project_number IS NULL THEN
    :NEW.project_number :=
      'PRJ-' || TO_CHAR(SYSDATE,'YYYY') || '-' || seq_oc_project_num.NEXTVAL;
  END IF;
END;
/

PROMPT
PROMPT ============================================================
PROMPT 33_project_number_autogen.sql complete.
PROMPT   OC_PROJECT.PROJECT_NUMBER now auto-fills as PRJ-<YYYY>-<seq>.
PROMPT ============================================================
