--==============================================================
-- accrual/01_extend_project.sql
-- O2C Platform — Revenue Accrual: extend OC_PROJECT
--
-- Adds the columns the Accrual module needs to OC_PROJECT and
-- migrates OPPORTUNITY_ID from the legacy VARCHAR2 code to a
-- NUMBER FK on OC_OPPORTUNITIES_MASTER (same pattern already
-- applied to OC_RATE_CARD / OC_ESTIMATION in migrations/05).
--
-- Opportunity NAME is NOT stored on the project — it is derived
-- via join to OC_OPPORTUNITIES_MASTER in accrual/06 views.
--
-- BRD Reference: Table 1 — Project Master
-- Idempotent. Run as the ORDS-enabled schema.
-- Depends on: core/03_revenue_tables.sql (oc_project),
--             core/02_rate_card_header.sql (oc_rate_card),
--             core/01_master_tables.sql (oc_currency),
--             migrations/05_opportunity_master.sql (oc_opportunities_master)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/4] OC_PROJECT — migrate OPPORTUNITY_ID to NUMBER FK
PROMPT ============================================================

-- Rename legacy VARCHAR2 opportunity_id -> opportunity_id_legacy
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_project RENAME COLUMN opportunity_id TO opportunity_id_legacy';
  DBMS_OUTPUT.PUT_LINE('OC_PROJECT.OPPORTUNITY_ID renamed to OPPORTUNITY_ID_LEGACY.');
EXCEPTION WHEN OTHERS THEN
  -- ORA-00904 (already renamed) / ORA-01430 (does not exist) — safe to skip
  DBMS_OUTPUT.PUT_LINE('OPPORTUNITY_ID rename skipped (may already be renamed): ' || SQLERRM);
END;
/

-- Add NUMBER opportunity_id FK column
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_project ADD opportunity_id NUMBER';
  DBMS_OUTPUT.PUT_LINE('OC_PROJECT.OPPORTUNITY_ID (NUMBER) added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('OC_PROJECT.OPPORTUNITY_ID (NUMBER) already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [2/4] OC_PROJECT — add accrual columns
PROMPT ============================================================

DECLARE
  PROCEDURE add_col(p_ddl VARCHAR2, p_label VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_ddl;
    DBMS_OUTPUT.PUT_LINE('Added ' || p_label);
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = -1430 THEN
      DBMS_OUTPUT.PUT_LINE(p_label || ' already exists — skipped.');
    ELSE RAISE; END IF;
  END;
BEGIN
  add_col('ALTER TABLE oc_project ADD order_id           VARCHAR2(50 CHAR)',  'ORDER_ID');
  add_col('ALTER TABLE oc_project ADD contract_id        VARCHAR2(50 CHAR)',  'CONTRACT_ID');
  add_col('ALTER TABLE oc_project ADD rate_card_id       NUMBER',             'RATE_CARD_ID');
  add_col('ALTER TABLE oc_project ADD revenue_model      VARCHAR2(30)',       'REVENUE_MODEL');
  add_col('ALTER TABLE oc_project ADD currency_code      VARCHAR2(10 CHAR)',  'CURRENCY_CODE');
  add_col('ALTER TABLE oc_project ADD project_start_date DATE',              'PROJECT_START_DATE');
  add_col('ALTER TABLE oc_project ADD project_end_date   DATE',              'PROJECT_END_DATE');
END;
/

PROMPT ============================================================
PROMPT [3/4] OC_PROJECT — foreign keys
PROMPT ============================================================

DECLARE
  PROCEDURE add_fk(p_ddl VARCHAR2, p_label VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_ddl;
    DBMS_OUTPUT.PUT_LINE('Added FK ' || p_label);
  EXCEPTION WHEN OTHERS THEN
    -- ORA-02275 (FK already exists) / ORA-02264 (name in use)
    IF SQLCODE = -2275 OR SQLCODE = -2264 THEN
      DBMS_OUTPUT.PUT_LINE('FK ' || p_label || ' already exists — skipped.');
    ELSE RAISE; END IF;
  END;
BEGIN
  add_fk('ALTER TABLE oc_project ADD CONSTRAINT fk_oc_proj_opp '
       ||'FOREIGN KEY (opportunity_id) REFERENCES oc_opportunities_master(opportunity_id)', 'fk_oc_proj_opp');
  add_fk('ALTER TABLE oc_project ADD CONSTRAINT fk_oc_proj_rc '
       ||'FOREIGN KEY (rate_card_id) REFERENCES oc_rate_card(rate_card_id)', 'fk_oc_proj_rc');
  add_fk('ALTER TABLE oc_project ADD CONSTRAINT fk_oc_proj_ccy '
       ||'FOREIGN KEY (currency_code) REFERENCES oc_currency(currency_code)', 'fk_oc_proj_ccy');
END;
/

PROMPT ============================================================
PROMPT [4/4] OC_PROJECT — check constraints + index
PROMPT ============================================================

DECLARE
  PROCEDURE add_chk(p_ddl VARCHAR2, p_label VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_ddl;
    DBMS_OUTPUT.PUT_LINE('Added ' || p_label);
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = -2264 OR SQLCODE = -2261 THEN
      DBMS_OUTPUT.PUT_LINE(p_label || ' already exists — skipped.');
    ELSE RAISE; END IF;
  END;
BEGIN
  -- Values aligned with what the VBCS screens emit (T&M / Capacity /
  -- Milestone / Volume) plus the BRD label variants, to avoid insert
  -- failures from either source.
  add_chk(q'[ALTER TABLE oc_project ADD CONSTRAINT chk_oc_proj_rev_model
    CHECK (revenue_model IS NULL OR revenue_model IN
      ('Volume','Labor','T&M','Labor / T&M','Capacity','Milestone'))]', 'chk_oc_proj_rev_model');
  add_chk(q'[ALTER TABLE oc_project ADD CONSTRAINT chk_oc_proj_dates
    CHECK (project_end_date IS NULL OR project_start_date IS NULL
        OR project_end_date > project_start_date)]', 'chk_oc_proj_dates');
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_proj_opp ON oc_project(opportunity_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_proj_rc ON oc_project(rate_card_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

PROMPT ============================================================
PROMPT [5/5] OC_PROJECT — auto project_number (PRJ-YYYY-NNNN)
PROMPT ============================================================

-- Sequence + trigger generate PROJECT_NUMBER when not supplied. Existing
-- inserts (e.g. core seed) pass project_number explicitly, so the trigger
-- leaves them untouched.
BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_oc_project_num START WITH 1 INCREMENT BY 1 NOCACHE';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

CREATE OR REPLACE TRIGGER trg_oc_project_number
BEFORE INSERT ON oc_project
FOR EACH ROW
BEGIN
  IF :NEW.project_number IS NULL THEN
    :NEW.project_number := 'PRJ-' || TO_CHAR(SYSDATE,'YYYY') || '-' ||
      LPAD(seq_oc_project_num.NEXTVAL, 4, '0');
  END IF;
END;
/

PROMPT
PROMPT ============================================================
PROMPT accrual/01_extend_project complete.
PROMPT ============================================================
