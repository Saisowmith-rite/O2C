--==============================================================
-- migrations/53_timesheet_status_values.sql
-- O2C Platform — widen OC_TIMESHEET_HEADER status domain
--
-- The approver flow flips a Submitted timesheet to 'Approved' (locked) or
-- 'Rejected' (owner may edit + resubmit). The original CHK_OC_TSH_STATUS only
-- allowed ('Draft','Submitted'), so approve/reject failed with ORA-02290.
--
-- Re-defines the check to allow: Draft, Submitted, Approved, Rejected.
-- Idempotent: drops the existing constraint (if present) then re-adds it.
-- Depends on: accrual/04_timesheet.sql (oc_timesheet_header).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT -- Drop the old status check (ignore if absent)
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_timesheet_header DROP CONSTRAINT chk_oc_tsh_status';
  DBMS_OUTPUT.PUT_LINE('chk_oc_tsh_status dropped.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2443 THEN DBMS_OUTPUT.PUT_LINE('chk_oc_tsh_status not present — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT -- Re-add with the full approver-flow status domain
BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_timesheet_header ADD CONSTRAINT chk_oc_tsh_status
      CHECK (status IN ('Draft','Submitted','Approved','Rejected'))]';
  DBMS_OUTPUT.PUT_LINE('chk_oc_tsh_status re-added (Draft/Submitted/Approved/Rejected).');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2264 THEN DBMS_OUTPUT.PUT_LINE('chk_oc_tsh_status already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT >> 53_timesheet_status_values.sql complete.
