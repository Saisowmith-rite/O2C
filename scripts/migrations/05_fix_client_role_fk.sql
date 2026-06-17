--==============================================================
-- migrations/05_fix_client_role_fk.sql
-- Fix CLIENT_ROLE_ID FK on OC_EST_RLS_LINE:
--   Was: REFERENCES oc_role_catalogue(role_id)
--   Now: REFERENCES oc_corp_role_master(role_id)
--
-- Reason: The "Client Role" UI dropdown sources from oc_corp_role_master.
--   Storing the selected role_id in client_role_id with the old FK caused
--   silent failures — corp master IDs don't exist in oc_role_catalogue.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT Dropping old FK fk_oc_erls_crole...

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_est_rls_line DROP CONSTRAINT fk_oc_erls_crole';
  DBMS_OUTPUT.PUT_LINE('Dropped fk_oc_erls_crole.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2443 THEN -- constraint does not exist
    DBMS_OUTPUT.PUT_LINE('fk_oc_erls_crole not found — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT Adding new FK fk_oc_erls_crole -> oc_corp_role_master...

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_est_rls_line
      ADD CONSTRAINT fk_oc_erls_crole
          FOREIGN KEY (client_role_id)
          REFERENCES oc_corp_role_master(role_id)
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_erls_crole -> oc_corp_role_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2261 THEN -- unique constraint violation (already exists)
    DBMS_OUTPUT.PUT_LINE('Constraint already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT >> migrations/05_fix_client_role_fk.sql complete.
