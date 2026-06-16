--==============================================================
-- core/patch_currency_fk.sql
-- O2C Platform — Currency Referential Integrity (existing DB)
--
-- Adds FK constraints and date-range CHECKs to tables that
-- already exist on deployed databases.
--
-- Uses ENABLE NOVALIDATE so existing rows are not rechecked
-- (avoids blocking if legacy data has stale currency codes).
-- New rows are enforced immediately after this patch runs.
--
-- Safe to run multiple times (idempotent).
-- Depends on: oc_currency, oc_conversion_factor, oc_rate_card
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/5] FK: oc_conversion_factor.currency_from → oc_currency
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_conversion_factor
      ADD CONSTRAINT fk_oc_cf_from FOREIGN KEY (currency_from)
          REFERENCES oc_currency(currency_code)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_cf_from.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_cf_from already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/5] FK: oc_conversion_factor.currency_to → oc_currency
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_conversion_factor
      ADD CONSTRAINT fk_oc_cf_to FOREIGN KEY (currency_to)
          REFERENCES oc_currency(currency_code)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_cf_to.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_cf_to already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [3/5] CHECK: oc_conversion_factor effective date range
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_conversion_factor
      ADD CONSTRAINT chk_oc_cf_dates
          CHECK (effective_end_date IS NULL OR effective_end_date > effective_start_date)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added chk_oc_cf_dates.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264) THEN
    DBMS_OUTPUT.PUT_LINE('chk_oc_cf_dates already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [4/5] FK: oc_rate_card.currency_code → oc_currency
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rate_card
      ADD CONSTRAINT fk_oc_rc_currency FOREIGN KEY (currency_code)
          REFERENCES oc_currency(currency_code)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_rc_currency.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_rc_currency already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [5/5] CHECKs: oc_rate_card date ranges
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rate_card
      ADD CONSTRAINT chk_oc_rc_contract_dates
          CHECK (contract_end_date IS NULL OR contract_end_date > contract_start_date)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added chk_oc_rc_contract_dates.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('chk_oc_rc_contract_dates already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rate_card
      ADD CONSTRAINT chk_oc_rc_eff_dates
          CHECK (effective_end_date IS NULL OR effective_end_date > effective_start_date)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added chk_oc_rc_eff_dates.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('chk_oc_rc_eff_dates already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> core/patch_currency_fk.sql complete.
PROMPT >> Added: fk_oc_cf_from, fk_oc_cf_to, chk_oc_cf_dates,
PROMPT >>        fk_oc_rc_currency, chk_oc_rc_contract_dates, chk_oc_rc_eff_dates
