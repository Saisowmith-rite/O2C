--==============================================================
-- 35_allow_null_milestone_line_fields.sql
--
-- Makes ITEM_ID, UNIT_ID, and RATE_TYPE nullable on
-- OC_RATE_CARD_LINE so Capacity/Milestone model lines
-- (which have no catalogue item, unit, or rate type) can be saved.
--
-- Also relaxes the related CHECK constraints to allow NULL.
-- Safe to re-run.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1] Drop constraints that enforce NOT NULL indirectly
PROMPT ============================================================

DECLARE
  PROCEDURE drop_ck(p_name VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card_line DROP CONSTRAINT ' || p_name;
    DBMS_OUTPUT.PUT_LINE('Dropped: ' || p_name);
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE IN (-2443, -2011) THEN
      DBMS_OUTPUT.PUT_LINE(p_name || ' not found (OK).');
    ELSE RAISE;
    END IF;
  END;
BEGIN
  drop_ck('chk_oc_rcl_rate_type');
  drop_ck('chk_oc_rcl_db_slab');
  drop_ck('chk_oc_rcl_db_fields');
END;
/

PROMPT ============================================================
PROMPT [2] Make ITEM_ID, UNIT_ID, RATE_TYPE nullable
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card_line MODIFY item_id  NUMBER NULL';
  DBMS_OUTPUT.PUT_LINE('item_id -> nullable.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('item_id modify skipped: ' || SQLERRM);
END;
/

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card_line MODIFY unit_id  NUMBER NULL';
  DBMS_OUTPUT.PUT_LINE('unit_id -> nullable.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('unit_id modify skipped: ' || SQLERRM);
END;
/

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card_line MODIFY rate_type VARCHAR2(30 CHAR) NULL';
  DBMS_OUTPUT.PUT_LINE('rate_type -> nullable.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('rate_type modify skipped: ' || SQLERRM);
END;
/

PROMPT ============================================================
PROMPT [3] Recreate CHECK constraints allowing NULL
PROMPT ============================================================

DECLARE
  PROCEDURE add_ck(p_name VARCHAR2, p_ddl VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_ddl;
    DBMS_OUTPUT.PUT_LINE('Added: ' || p_name);
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE IN (-2264, -2261) THEN
      DBMS_OUTPUT.PUT_LINE(p_name || ' already exists (OK).');
    ELSE RAISE;
    END IF;
  END;
BEGIN
  -- rate_type: valid values OR NULL (for Capacity/Milestone milestones)
  add_ck('chk_oc_rcl_rate_type',
    q'[ALTER TABLE oc_rate_card_line ADD CONSTRAINT chk_oc_rcl_rate_type
       CHECK (rate_type IS NULL OR rate_type IN
         ('Flat','Slab Incremental','Slab Bulk','Fixed Amount'))]');

  -- slab rule: only applies when rate_type is not null
  add_ck('chk_oc_rcl_db_slab',
    q'[ALTER TABLE oc_rate_card_line ADD CONSTRAINT chk_oc_rcl_db_slab
       CHECK (deadband_applicable = 'No'
           OR rate_type IS NULL
           OR rate_type NOT IN ('Slab Incremental','Slab Bulk'))]');

  -- deadband fields rule: only when deadband is Yes and rate_type is set
  add_ck('chk_oc_rcl_db_fields',
    q'[ALTER TABLE oc_rate_card_line ADD CONSTRAINT chk_oc_rcl_db_fields
       CHECK (deadband_applicable = 'No'
           OR rate_type IS NULL
           OR (deadband_type IS NOT NULL AND baseline_volume > 0))]');
END;
/

COMMIT;

PROMPT ============================================================
PROMPT DONE. Verify:
PROMPT   SELECT column_name, nullable FROM user_tab_columns
PROMPT    WHERE table_name='OC_RATE_CARD_LINE'
PROMPT      AND column_name IN ('ITEM_ID','UNIT_ID','RATE_TYPE');
PROMPT ============================================================
