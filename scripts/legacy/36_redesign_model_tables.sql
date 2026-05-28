--==============================================================
-- 36_redesign_model_tables.sql
--
-- Replaces the generic oc_rate_card_line with model-specific
-- child tables, one per revenue model.
--
-- Changes:
--   [1] Rename: oc_rate_card_line  -> oc_rc_vol_line
--               oc_rate_card_slab  -> oc_rc_vol_slab
--               oc_rate_card_tier  -> oc_rc_vol_tier
--   [2] Clean up oc_rc_vol_line: drop non-Volume columns
--       (country, sign_off_definition, impact) added by script 33,
--       restore NOT NULL on item_id / unit_id / rate_type (reverts
--       script 35), recreate original CHECK constraints.
--   [3] Create oc_rc_labor_line    (Labor / T&M — flat, no slabs)
--   [4] Create oc_rc_capacity_milestone  (Capacity milestones)
--   [5] Create oc_rc_milestone           (Milestone milestones)
--
-- Supersedes script 35 (allow_null_milestone_line_fields).
-- Safe to re-run.
-- Run BEFORE script 37.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1] Rename vol-model tables
PROMPT ============================================================

DECLARE
  v_c NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_c FROM user_tables WHERE table_name = 'OC_RATE_CARD_LINE';
  IF v_c > 0 THEN
    EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card_line RENAME TO oc_rc_vol_line';
    DBMS_OUTPUT.PUT_LINE('Renamed oc_rate_card_line -> oc_rc_vol_line.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('oc_rate_card_line not found — rename skipped (already done).');
  END IF;
END;
/

DECLARE
  v_c NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_c FROM user_tables WHERE table_name = 'OC_RATE_CARD_SLAB';
  IF v_c > 0 THEN
    EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card_slab RENAME TO oc_rc_vol_slab';
    DBMS_OUTPUT.PUT_LINE('Renamed oc_rate_card_slab -> oc_rc_vol_slab.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('oc_rate_card_slab not found — rename skipped (already done).');
  END IF;
END;
/

DECLARE
  v_c NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_c FROM user_tables WHERE table_name = 'OC_RATE_CARD_TIER';
  IF v_c > 0 THEN
    EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card_tier RENAME TO oc_rc_vol_tier';
    DBMS_OUTPUT.PUT_LINE('Renamed oc_rate_card_tier -> oc_rc_vol_tier.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('oc_rate_card_tier not found — rename skipped (already done).');
  END IF;
END;
/

PROMPT ============================================================
PROMPT [2] Clean up oc_rc_vol_line
PROMPT ============================================================

-- 2a. Drop non-Volume columns added by script 33 (OK if already absent)
DECLARE
  PROCEDURE drop_col(p_col VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE 'ALTER TABLE oc_rc_vol_line DROP COLUMN ' || p_col;
    DBMS_OUTPUT.PUT_LINE('Dropped oc_rc_vol_line.' || p_col);
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = -904 THEN
      DBMS_OUTPUT.PUT_LINE('oc_rc_vol_line.' || p_col || ' not found (OK).');
    ELSE RAISE;
    END IF;
  END;
BEGIN
  drop_col('country');
  drop_col('sign_off_definition');
  drop_col('impact');
END;
/

-- 2b. Drop check constraints (script-35 nullable variants or originals)
DECLARE
  PROCEDURE drop_ck(p_name VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE 'ALTER TABLE oc_rc_vol_line DROP CONSTRAINT ' || p_name;
    DBMS_OUTPUT.PUT_LINE('Dropped constraint: ' || p_name);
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

-- 2c. Restore NOT NULL on item_id, unit_id, rate_type (reverts script 35)
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rc_vol_line MODIFY item_id NUMBER NOT NULL';
  DBMS_OUTPUT.PUT_LINE('item_id restored to NOT NULL.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('item_id modify skipped: ' || SQLERRM);
END;
/

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rc_vol_line MODIFY unit_id NUMBER NOT NULL';
  DBMS_OUTPUT.PUT_LINE('unit_id restored to NOT NULL.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('unit_id modify skipped: ' || SQLERRM);
END;
/

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rc_vol_line MODIFY rate_type VARCHAR2(30 CHAR) NOT NULL';
  DBMS_OUTPUT.PUT_LINE('rate_type restored to NOT NULL.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('rate_type modify skipped: ' || SQLERRM);
END;
/

-- 2d. Recreate original CHECK constraints (NOT-NULL safe versions)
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
  add_ck('chk_oc_rcl_rate_type',
    q'[ALTER TABLE oc_rc_vol_line ADD CONSTRAINT chk_oc_rcl_rate_type
       CHECK (rate_type IN ('Flat','Slab Incremental','Slab Bulk','Fixed Amount'))]');

  add_ck('chk_oc_rcl_db_slab',
    q'[ALTER TABLE oc_rc_vol_line ADD CONSTRAINT chk_oc_rcl_db_slab
       CHECK (deadband_applicable = 'No'
           OR rate_type NOT IN ('Slab Incremental','Slab Bulk'))]');

  add_ck('chk_oc_rcl_db_fields',
    q'[ALTER TABLE oc_rc_vol_line ADD CONSTRAINT chk_oc_rcl_db_fields
       CHECK (deadband_applicable = 'No'
           OR (deadband_type IS NOT NULL AND baseline_volume > 0
               AND upside_pct > 0 AND downside_pct > 0))]');
END;
/

COMMIT;

PROMPT ============================================================
PROMPT [3] Create oc_rc_labor_line  (Labor / T&M)
PROMPT ============================================================

DECLARE
  v_c NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_c FROM user_tables WHERE table_name = 'OC_RC_LABOR_LINE';
  IF v_c = 0 THEN
    EXECUTE IMMEDIATE q'[
      CREATE TABLE oc_rc_labor_line (
        LINE_ID              NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
        RATE_CARD_ID         NUMBER             NOT NULL,
        LINE_NO              NUMBER             NOT NULL,
        ITEM_ID              NUMBER             NOT NULL,
        COUNTRY              VARCHAR2(50  CHAR) NOT NULL,
        RATE                 NUMBER(18,4),
        EFFECTIVE_START_DATE DATE,
        EFFECTIVE_END_DATE   DATE,
        CREATED_BY           VARCHAR2(100)      NOT NULL,
        CREATED_ON           TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
        UPDATED_BY           VARCHAR2(100),
        UPDATED_ON           TIMESTAMP,
        CONSTRAINT fk_oc_lbl_hdr  FOREIGN KEY (rate_card_id)
          REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
        CONSTRAINT fk_oc_lbl_item FOREIGN KEY (item_id)
          REFERENCES oc_catalogue_item(item_id)
      )]';
    EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uk_oc_lbl_lineno ON oc_rc_labor_line(rate_card_id, line_no)';
    EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_lbl_item ON oc_rc_labor_line(item_id)';
    DBMS_OUTPUT.PUT_LINE('Created oc_rc_labor_line.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('oc_rc_labor_line already exists — skipped.');
  END IF;
END;
/

PROMPT ============================================================
PROMPT [4] Create oc_rc_capacity_milestone  (Capacity milestones)
PROMPT ============================================================

DECLARE
  v_c NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_c FROM user_tables WHERE table_name = 'OC_RC_CAPACITY_MILESTONE';
  IF v_c = 0 THEN
    EXECUTE IMMEDIATE q'[
      CREATE TABLE oc_rc_capacity_milestone (
        MILESTONE_ID         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
        RATE_CARD_ID         NUMBER             NOT NULL,
        LINE_NO              NUMBER             NOT NULL,
        MILESTONE_NAME       VARCHAR2(500 CHAR) NOT NULL,
        TARGET_DATE          DATE,
        FIXED_AMOUNT         NUMBER(18,4),
        SIGN_OFF_DEFINITION  VARCHAR2(2000 CHAR),
        IMPACT               VARCHAR2(2000 CHAR),
        PERCENT_OF_TOTAL     NUMBER(5,2),
        ACCRUAL_STATUS       VARCHAR2(50  CHAR),
        CREATED_BY           VARCHAR2(100)      NOT NULL,
        CREATED_ON           TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
        UPDATED_BY           VARCHAR2(100),
        UPDATED_ON           TIMESTAMP,
        CONSTRAINT fk_oc_cpm_hdr FOREIGN KEY (rate_card_id)
          REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE
      )]';
    EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uk_oc_cpm_lineno ON oc_rc_capacity_milestone(rate_card_id, line_no)';
    DBMS_OUTPUT.PUT_LINE('Created oc_rc_capacity_milestone.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('oc_rc_capacity_milestone already exists — skipped.');
  END IF;
END;
/

PROMPT ============================================================
PROMPT [5] Create oc_rc_milestone  (Milestone model milestones)
PROMPT ============================================================

DECLARE
  v_c NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_c FROM user_tables WHERE table_name = 'OC_RC_MILESTONE';
  IF v_c = 0 THEN
    EXECUTE IMMEDIATE q'[
      CREATE TABLE oc_rc_milestone (
        MILESTONE_ID         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
        RATE_CARD_ID         NUMBER             NOT NULL,
        LINE_NO              NUMBER             NOT NULL,
        MILESTONE_NAME       VARCHAR2(500 CHAR) NOT NULL,
        TARGET_DATE          DATE,
        FIXED_AMOUNT         NUMBER(18,4),
        SIGN_OFF_DEFINITION  VARCHAR2(2000 CHAR),
        IMPACT               VARCHAR2(2000 CHAR),
        PERCENT_OF_TOTAL     NUMBER(5,2),
        ACCRUAL_STATUS       VARCHAR2(50  CHAR),
        CREATED_BY           VARCHAR2(100)      NOT NULL,
        CREATED_ON           TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
        UPDATED_BY           VARCHAR2(100),
        UPDATED_ON           TIMESTAMP,
        CONSTRAINT fk_oc_ms_hdr FOREIGN KEY (rate_card_id)
          REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE
      )]';
    EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uk_oc_ms_lineno ON oc_rc_milestone(rate_card_id, line_no)';
    DBMS_OUTPUT.PUT_LINE('Created oc_rc_milestone.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('oc_rc_milestone already exists — skipped.');
  END IF;
END;
/

COMMIT;

PROMPT ============================================================
PROMPT DONE. Verify:
PROMPT   SELECT table_name FROM user_tables
PROMPT    WHERE table_name IN (
PROMPT      'OC_RC_VOL_LINE','OC_RC_VOL_SLAB','OC_RC_VOL_TIER',
PROMPT      'OC_RC_LABOR_LINE','OC_RC_CAPACITY_MILESTONE','OC_RC_MILESTONE')
PROMPT    ORDER BY table_name;
PROMPT ============================================================
