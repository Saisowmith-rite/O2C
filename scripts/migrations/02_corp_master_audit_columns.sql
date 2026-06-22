--==============================================================
-- migrations/02_corp_master_audit_columns.sql
-- O2C Platform — Add audit columns to corp master tables
--
-- Adds CREATED_BY, UPDATED_BY, UPDATED_ON to:
--   OC_CORP_ROLE_MASTER
--   OC_CORP_RATE_MASTER
--
-- Idempotent — catches ORA-01430 (column already exists).
-- Run as the ORDS-enabled schema in SQL Developer.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/6] OC_CORP_ROLE_MASTER — CREATED_BY
PROMPT ============================================================
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_corp_role_master ADD (CREATED_BY VARCHAR2(100))';
  DBMS_OUTPUT.PUT_LINE('Added CREATED_BY to oc_corp_role_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('CREATED_BY already exists on oc_corp_role_master — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT
PROMPT [2/6] OC_CORP_ROLE_MASTER — UPDATED_BY
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_corp_role_master ADD (UPDATED_BY VARCHAR2(100))';
  DBMS_OUTPUT.PUT_LINE('Added UPDATED_BY to oc_corp_role_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('UPDATED_BY already exists on oc_corp_role_master — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT
PROMPT [3/6] OC_CORP_ROLE_MASTER — UPDATED_ON
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_corp_role_master ADD (UPDATED_ON TIMESTAMP)';
  DBMS_OUTPUT.PUT_LINE('Added UPDATED_ON to oc_corp_role_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('UPDATED_ON already exists on oc_corp_role_master — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT
PROMPT [4/6] OC_CORP_RATE_MASTER — CREATED_BY
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_corp_rate_master ADD (CREATED_BY VARCHAR2(100))';
  DBMS_OUTPUT.PUT_LINE('Added CREATED_BY to oc_corp_rate_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('CREATED_BY already exists on oc_corp_rate_master — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT
PROMPT [5/6] OC_CORP_RATE_MASTER — UPDATED_BY
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_corp_rate_master ADD (UPDATED_BY VARCHAR2(100))';
  DBMS_OUTPUT.PUT_LINE('Added UPDATED_BY to oc_corp_rate_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('UPDATED_BY already exists on oc_corp_rate_master — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT
PROMPT [6/6] OC_CORP_RATE_MASTER — UPDATED_ON
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_corp_rate_master ADD (UPDATED_ON TIMESTAMP)';
  DBMS_OUTPUT.PUT_LINE('Added UPDATED_ON to oc_corp_rate_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('UPDATED_ON already exists on oc_corp_rate_master — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 02 complete.
PROMPT  OC_CORP_ROLE_MASTER: CREATED_BY, UPDATED_BY, UPDATED_ON
PROMPT  OC_CORP_RATE_MASTER: CREATED_BY, UPDATED_BY, UPDATED_ON
PROMPT ============================================================
