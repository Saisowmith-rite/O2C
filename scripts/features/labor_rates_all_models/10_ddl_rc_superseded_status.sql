-- ================================================================
-- 10_ddl_rc_superseded_status.sql
-- O2C Platform — Add 'Superseded' to OC_RATE_CARD status values
--
-- Context: When a Volume estimation applies a uniform discount and
-- the linked RC is in PendingL1/PendingL2, a new Draft RC version
-- is created and the old one is set to 'Superseded' to prevent
-- approvers from acting on a stale version.
--
-- Changes:
--   1. Drop + recreate chk_oc_rc_status to include 'Superseded'
--   2. Add SUPERSEDED_BY column (self-referencing FK) for audit trail
--
-- Safe to re-run: uses IF SQLCODE = -2264 (constraint not found) guard.
-- Run before: 11_ords_est_apply_discount_v2.sql
-- ================================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] Add SUPERSEDED_BY column to OC_RATE_CARD
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE
    'ALTER TABLE oc_rate_card ADD (SUPERSEDED_BY NUMBER)';
  DBMS_OUTPUT.PUT_LINE('Added SUPERSEDED_BY column.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN  -- ORA-01430: column already exists
    DBMS_OUTPUT.PUT_LINE('SUPERSEDED_BY already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [2/2] Extend chk_oc_rc_status to include Superseded
PROMPT ============================================================

-- Drop existing constraint (ignore error if already dropped)
BEGIN
  EXECUTE IMMEDIATE
    'ALTER TABLE oc_rate_card DROP CONSTRAINT chk_oc_rc_status';
  DBMS_OUTPUT.PUT_LINE('Dropped chk_oc_rc_status.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2264 THEN  -- ORA-02264: constraint name does not exist
    DBMS_OUTPUT.PUT_LINE('chk_oc_rc_status not found — may have been dropped already.');
  ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rate_card ADD CONSTRAINT chk_oc_rc_status
      CHECK (status IN ('Draft','PendingL1','PendingL2','Approved',
                        'Rejected','Cancelled','Superseded'))
  ]';
  DBMS_OUTPUT.PUT_LINE('Recreated chk_oc_rc_status with Superseded.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('Constraint already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT >> 10_ddl_rc_superseded_status.sql complete.
PROMPT >> OC_RATE_CARD now accepts status = Superseded.
PROMPT >> SUPERSEDED_BY (NUMBER) column added for audit trail.
