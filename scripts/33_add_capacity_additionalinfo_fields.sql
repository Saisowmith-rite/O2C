--==============================================================
-- 33_add_capacity_additionalinfo_fields.sql
--
-- Adds new columns to support:
--   1. Capacity/Milestone header fields on OC_RATE_CARD
--   2. Additional Info tab fields on OC_RATE_CARD
--   3. Capacity/Milestone line fields on OC_RATE_CARD_LINE
--
-- Safe to re-run: all ALTER TABLE steps guard against ORA-01430
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1] Capacity/Milestone header fields on OC_RATE_CARD
PROMPT ============================================================

DECLARE
  PROCEDURE add_col(p_col VARCHAR2, p_ddl VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_ddl;
    DBMS_OUTPUT.PUT_LINE('OK: oc_rate_card.' || p_col || ' added.');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = -1430 THEN
        DBMS_OUTPUT.PUT_LINE('oc_rate_card.' || p_col || ' already exists (OK).');
      ELSE RAISE;
      END IF;
  END;
BEGIN
  add_col('uom',
    'ALTER TABLE oc_rate_card ADD (uom VARCHAR2(30 CHAR))');

  add_col('estimated_revenue',
    'ALTER TABLE oc_rate_card ADD (estimated_revenue NUMBER(18,2))');

  add_col('contract_start_date',
    'ALTER TABLE oc_rate_card ADD (contract_start_date DATE)');

  add_col('contract_end_date',
    'ALTER TABLE oc_rate_card ADD (contract_end_date DATE)');
END;
/

PROMPT ============================================================
PROMPT [2] Additional Info fields on OC_RATE_CARD
PROMPT ============================================================

DECLARE
  PROCEDURE add_col(p_col VARCHAR2, p_ddl VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_ddl;
    DBMS_OUTPUT.PUT_LINE('OK: oc_rate_card.' || p_col || ' added.');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = -1430 THEN
        DBMS_OUTPUT.PUT_LINE('oc_rate_card.' || p_col || ' already exists (OK).');
      ELSE RAISE;
      END IF;
  END;
BEGIN
  -- Flat Discount
  add_col('flat_discount_onsite',
    'ALTER TABLE oc_rate_card ADD (flat_discount_onsite NUMBER(6,2))');
  add_col('flat_discount_offshore',
    'ALTER TABLE oc_rate_card ADD (flat_discount_offshore NUMBER(6,2))');

  -- Volume Discount
  add_col('vol_discount_type',
    q'[ALTER TABLE oc_rate_card ADD (vol_discount_type VARCHAR2(30 CHAR) DEFAULT 'Flat Rate')]');
  add_col('vol_flat_discount',
    'ALTER TABLE oc_rate_card ADD (vol_flat_discount NUMBER(6,2))');
  add_col('vol_slab_entries',
    'ALTER TABLE oc_rate_card ADD (vol_slab_entries CLOB)');

  -- Capped Hours
  add_col('capped_hours_onsite',
    'ALTER TABLE oc_rate_card ADD (capped_hours_onsite NUMBER(10,2))');
  add_col('capped_hours_offshore',
    'ALTER TABLE oc_rate_card ADD (capped_hours_offshore NUMBER(10,2))');

  -- COLA
  add_col('cola_entries',
    'ALTER TABLE oc_rate_card ADD (cola_entries CLOB)');

  -- Billing Cap
  add_col('billing_cap_period',
    q'[ALTER TABLE oc_rate_card ADD (billing_cap_period VARCHAR2(20 CHAR) DEFAULT 'Month')]');
  add_col('billing_cap_day_amt',
    'ALTER TABLE oc_rate_card ADD (billing_cap_day_amt NUMBER(18,2))');
  add_col('billing_cap_week_amt',
    'ALTER TABLE oc_rate_card ADD (billing_cap_week_amt NUMBER(18,2))');
  add_col('billing_cap_fortnight_amt',
    'ALTER TABLE oc_rate_card ADD (billing_cap_fortnight_amt NUMBER(18,2))');
  add_col('billing_cap_month_amt',
    'ALTER TABLE oc_rate_card ADD (billing_cap_month_amt NUMBER(18,2))');
  add_col('billing_cap_year_amt',
    'ALTER TABLE oc_rate_card ADD (billing_cap_year_amt NUMBER(18,2))');

  -- Overtime & Shift
  add_col('overtime_applicable',
    q'[ALTER TABLE oc_rate_card ADD (overtime_applicable VARCHAR2(3 CHAR) DEFAULT 'No')]');
  add_col('shift_applicable',
    q'[ALTER TABLE oc_rate_card ADD (shift_applicable VARCHAR2(3 CHAR) DEFAULT 'No')]');
END;
/

PROMPT ============================================================
PROMPT [3] Capacity/Milestone line fields on OC_RATE_CARD_LINE
PROMPT ============================================================

DECLARE
  PROCEDURE add_col(p_col VARCHAR2, p_ddl VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_ddl;
    DBMS_OUTPUT.PUT_LINE('OK: oc_rate_card_line.' || p_col || ' added.');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = -1430 THEN
        DBMS_OUTPUT.PUT_LINE('oc_rate_card_line.' || p_col || ' already exists (OK).');
      ELSE RAISE;
      END IF;
  END;
BEGIN
  add_col('country',
    'ALTER TABLE oc_rate_card_line ADD (country VARCHAR2(50 CHAR))');
  add_col('sign_off_definition',
    'ALTER TABLE oc_rate_card_line ADD (sign_off_definition VARCHAR2(2000 CHAR))');
  add_col('impact',
    'ALTER TABLE oc_rate_card_line ADD (impact VARCHAR2(2000 CHAR))');
END;
/

PROMPT ============================================================
PROMPT [4] Add JSON CHECK constraints for CLOB columns (optional)
PROMPT ============================================================

DECLARE
  PROCEDURE add_ck(p_name VARCHAR2, p_ddl VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_ddl;
    DBMS_OUTPUT.PUT_LINE('OK: constraint ' || p_name || ' added.');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE IN (-2264, -2261) THEN
        DBMS_OUTPUT.PUT_LINE('Constraint ' || p_name || ' already exists (OK).');
      ELSE RAISE;
      END IF;
  END;
BEGIN
  add_ck('chk_oc_rc_vol_slab_json',
    q'[ALTER TABLE oc_rate_card ADD CONSTRAINT chk_oc_rc_vol_slab_json
       CHECK (vol_slab_entries IS JSON)]');
  add_ck('chk_oc_rc_cola_json',
    q'[ALTER TABLE oc_rate_card ADD CONSTRAINT chk_oc_rc_cola_json
       CHECK (cola_entries IS JSON)]');
END;
/

COMMIT;

PROMPT ============================================================
PROMPT DONE. Verify with:
PROMPT   SELECT column_name, data_type FROM user_tab_columns
PROMPT     WHERE table_name = 'OC_RATE_CARD'
PROMPT     ORDER BY column_id;
PROMPT ============================================================
