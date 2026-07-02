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
--   1. Checks for orphaned rows (informational — NOVALIDATE below means
--      this does not block the migration, since environments may already
--      have RLS rows saved under the old (wrong) corp_role_master IDs).
--   2. Drops the wrong FK
--   3. Recreates it pointing to oc_role_catalogue(role_id), NOVALIDATE —
--      enforced for all new/changed rows going forward, without requiring
--      a backfill of historical data first.
--
-- Idempotent. Safe to re-run.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- Informational only: existing client_role_id values that are NOT in
-- oc_role_catalogue. NOVALIDATE (below) means these are left as-is —
-- they simply won't re-validate against the new FK until resaved.
DECLARE
  v_orphan NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_orphan
    FROM oc_est_rls_line
   WHERE client_role_id IS NOT NULL
     AND client_role_id NOT IN (SELECT role_id FROM oc_role_catalogue);

  IF v_orphan > 0 THEN
    DBMS_OUTPUT.PUT_LINE('NOTE: ' || v_orphan ||
      ' existing oc_est_rls_line rows have client_role_id values not in oc_role_catalogue ' ||
      '(saved under the old corp_role_master FK). Left as-is — NOVALIDATE does not require a backfill.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Safety check passed — no orphaned client_role_id values.');
  END IF;
END;
/

-- Drop old FK (referenced oc_corp_role_master — wrong target), if present
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_est_rls_line DROP CONSTRAINT fk_oc_erls_crole';
  DBMS_OUTPUT.PUT_LINE('Dropped old fk_oc_erls_crole.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('DROP CONSTRAINT note: ' || SQLERRM);
END;
/

-- Recreate FK pointing to oc_role_catalogue (correct target), NOVALIDATE
BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_est_rls_line
      ADD CONSTRAINT fk_oc_erls_crole
          FOREIGN KEY (client_role_id)
          REFERENCES oc_role_catalogue(role_id)
          NOVALIDATE]';
  DBMS_OUTPUT.PUT_LINE('Recreated fk_oc_erls_crole -> oc_role_catalogue(role_id), NOVALIDATE.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_erls_crole already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

COMMIT;

PROMPT >> 44_fix_rls_client_role_fk.sql complete.
