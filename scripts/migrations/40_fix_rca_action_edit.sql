--==============================================================
-- migrations/40_fix_rca_action_edit.sql
-- O2C Platform — Allow 'Edit' in oc_rate_card_approval.action
--
-- The rate-card :id/update handler logs an audit row with action='Edit'
-- (models/volume/02_ords.sql), but chk_oc_rca_action only permits
-- ('Submit','ApproveL1','ApproveL2','Reject','Cancel','Copy') on schemas
-- where legacy/20_oc_ratecard_update.sql's constraint extension never ran
-- (e.g. O2C_UAT) — so POST /oc/ratecards/:id/update fails with ORA-02290.
--
-- This re-adds the constraint INCLUDING 'Edit'. Idempotent (drops first).
-- Depends on: core/02 (oc_rate_card_approval).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] Extend chk_oc_rca_action to include 'Edit'
PROMPT ============================================================

DECLARE
  e_not_found EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_not_found, -2443);  -- constraint does not exist
BEGIN
  BEGIN
    EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card_approval DROP CONSTRAINT chk_oc_rca_action';
  EXCEPTION WHEN e_not_found THEN NULL;
  END;
  EXECUTE IMMEDIATE q'[ALTER TABLE oc_rate_card_approval ADD CONSTRAINT chk_oc_rca_action
    CHECK (action IN ('Submit','ApproveL1','ApproveL2','Reject','Cancel','Copy','Edit'))]';
  DBMS_OUTPUT.PUT_LINE('chk_oc_rca_action now allows Edit.');
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/40_fix_rca_action_edit complete.
PROMPT ============================================================
</content>
