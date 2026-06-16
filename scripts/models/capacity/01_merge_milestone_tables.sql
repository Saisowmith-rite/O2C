--==============================================================
-- models/capacity/01_merge_milestone_tables.sql
-- O2C Platform — Merge oc_rc_capacity_milestone → oc_rc_milestone
--
-- FCP and FPP milestones share the same structure.
-- oc_rc_milestone becomes the single table for both models.
-- oc_rc_capacity_milestone is migrated and dropped.
--
-- Idempotent. Safe to run if already migrated.
-- Depends on: models/milestone/01_tables.sql (oc_rc_milestone must exist)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] Migrate oc_rc_capacity_milestone → oc_rc_milestone
PROMPT ============================================================

DECLARE
  l_src NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_src FROM user_tables WHERE table_name = 'OC_RC_CAPACITY_MILESTONE';
  IF l_src = 0 THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_capacity_milestone does not exist — skipped.');
    RETURN;
  END IF;

  -- Table exists: run migration dynamically so Oracle does not attempt to
  -- parse the reference to oc_rc_capacity_milestone at compile time.
  EXECUTE IMMEDIATE '
    DECLARE
      l_dup   NUMBER;
      l_moved NUMBER := 0;
    BEGIN
      FOR r IN (SELECT * FROM oc_rc_capacity_milestone) LOOP
        SELECT COUNT(*) INTO l_dup
          FROM oc_rc_milestone
         WHERE rate_card_id = r.rate_card_id AND line_no = r.line_no;
        IF l_dup = 0 THEN
          INSERT INTO oc_rc_milestone (
            rate_card_id, line_no, milestone_name, target_date,
            fixed_amount, sign_off_definition, impact,
            percent_of_total, accrual_status,
            created_by, created_on, updated_by, updated_on)
          VALUES (
            r.rate_card_id, r.line_no, r.milestone_name, r.target_date,
            r.fixed_amount, r.sign_off_definition, r.impact,
            r.percent_of_total, r.accrual_status,
            r.created_by, r.created_on, r.updated_by, r.updated_on);
          l_moved := l_moved + 1;
        END IF;
      END LOOP;
      COMMIT;
      DBMS_OUTPUT.PUT_LINE(''Migrated '' || l_moved || '' rows to oc_rc_milestone.'');
    END;';
END;
/


PROMPT ============================================================
PROMPT [2/2] Drop oc_rc_capacity_milestone
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE oc_rc_capacity_milestone CASCADE CONSTRAINTS';
  DBMS_OUTPUT.PUT_LINE('Dropped oc_rc_capacity_milestone.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -942 THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_capacity_milestone does not exist — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> models/capacity/01_merge_milestone_tables.sql complete.
