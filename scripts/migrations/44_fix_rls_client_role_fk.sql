--==============================================================
-- migrations/44_fix_rls_client_role_fk.sql
-- O2C Platform — Fix RLS client_role_id FK target
--
-- The "Client Role" on an RLS line is the role as the CLIENT sees
-- it — sourced from the rate card's role catalogue (oc_role_catalogue),
-- NOT from the internal corporate role master (oc_corp_role_master).
--
-- The original FK_OC_ERLS_CROLE was incorrectly pointing to
-- oc_corp_role_master, causing ORA-02291 when saving RLS lines whose
-- client_role_id came from oc_role_catalogue (e.g. Capacity model).
--
-- This migration:
--   1. Checks for orphaned rows (safety check)
--   2. Drops the wrong FK
--   3. Recreates it pointing to oc_role_catalogue(role_id)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- Safety check: any existing client_role_id values that are NOT in
-- oc_role_catalogue would block the new FK.  Inspect before proceeding.
DECLARE
  v_orphan NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_orphan
    FROM oc_est_rls_line
   WHERE client_role_id IS NOT NULL
     AND client_role_id NOT IN (SELECT role_id FROM oc_role_catalogue);

  IF v_orphan > 0 THEN
    DBMS_OUTPUT.PUT_LINE('WARNING: ' || v_orphan ||
      ' oc_est_rls_line rows have client_role_id values not in oc_role_catalogue.');
    DBMS_OUTPUT.PUT_LINE('Resolve orphaned rows before adding the new FK.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Safety check passed — no orphaned client_role_id values.');
  END IF;
END;
/

-- Drop old FK (referenced oc_corp_role_master — wrong target)
ALTER TABLE oc_est_rls_line DROP CONSTRAINT fk_oc_erls_crole;

-- Recreate FK pointing to oc_role_catalogue (correct target)
ALTER TABLE oc_est_rls_line
  ADD CONSTRAINT fk_oc_erls_crole
      FOREIGN KEY (client_role_id)
      REFERENCES oc_role_catalogue(role_id);

COMMIT;

PROMPT >> 44_fix_rls_client_role_fk.sql complete.
