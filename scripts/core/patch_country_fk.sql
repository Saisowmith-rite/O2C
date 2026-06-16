--==============================================================
-- core/patch_country_fk.sql
-- O2C Platform — Country Referential Integrity (existing DB)
--
-- Adds FK constraints to the five T&M tables that store country
-- as free text, plus the UNIQUE + date CHECK on oc_rc_tm_cola.
--
-- Uses ENABLE NOVALIDATE for FKs so existing rows with non-
-- canonical country values are not blocked. New rows enforced.
--
-- IMPORTANT — COLA UNIQUE constraint:
--   The UNIQUE on (rate_card_id, country, effective_from) will
--   FAIL if duplicate rows already exist on the live DB.
--   Run the duplicate check query below before executing:
--
--   SELECT rate_card_id, country, effective_from, COUNT(*)
--     FROM oc_rc_tm_cola
--    GROUP BY rate_card_id, country, effective_from
--   HAVING COUNT(*) > 1;
--
--   If rows are returned, remove duplicates before running
--   this patch, then re-run.
--
-- Safe to run multiple times (idempotent).
-- Depends on: oc_country, oc_role_catalogue, oc_billable_hours,
--             oc_rc_labor_line, oc_rc_tm_cola, oc_rc_uom_billable
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/7] FK: oc_role_catalogue.country → oc_country
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_role_catalogue
      ADD CONSTRAINT fk_oc_rcat_country FOREIGN KEY (country)
          REFERENCES oc_country(country_name)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_rcat_country.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_rcat_country already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/7] FK: oc_billable_hours.country → oc_country
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_billable_hours
      ADD CONSTRAINT fk_oc_bh_country FOREIGN KEY (country)
          REFERENCES oc_country(country_name)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_bh_country.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_bh_country already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [3/7] FK: oc_rc_labor_line.country → oc_country
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rc_labor_line
      ADD CONSTRAINT fk_oc_lbl_country FOREIGN KEY (country)
          REFERENCES oc_country(country_name)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_lbl_country.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_lbl_country already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [4/7] FK: oc_rc_tm_cola.country → oc_country
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rc_tm_cola
      ADD CONSTRAINT fk_oc_cola_country FOREIGN KEY (country)
          REFERENCES oc_country(country_name)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_cola_country.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_cola_country already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [5/7] FK: oc_rc_uom_billable.country → oc_country
PROMPT        (skipped if table does not yet exist)
PROMPT ============================================================

DECLARE
  l_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_cnt
    FROM user_tables WHERE table_name = 'OC_RC_UOM_BILLABLE';

  IF l_cnt = 0 THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_uom_billable does not exist — skipped (run models/tm/06_uom_billable_per_rc.sql first).');
    RETURN;
  END IF;

  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rc_uom_billable
      ADD CONSTRAINT fk_oc_rub_country FOREIGN KEY (country)
          REFERENCES oc_country(country_name)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_rub_country.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_rub_country already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [6/7] UNIQUE: oc_rc_tm_cola (rate_card_id, country, effective_from)
PROMPT        Fails if duplicate rows exist — see header comment.
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rc_tm_cola
      ADD CONSTRAINT uk_oc_cola UNIQUE (rate_card_id, country, effective_from)
  ]';
  DBMS_OUTPUT.PUT_LINE('Added uk_oc_cola.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('uk_oc_cola already exists — skipped.');
  ELSE RAISE; -- includes ORA-02299 (duplicate values found)
  END IF;
END;
/


PROMPT ============================================================
PROMPT [7/7] CHECK: oc_rc_tm_cola effective date range
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rc_tm_cola
      ADD CONSTRAINT chk_oc_cola_dates
          CHECK (effective_to IS NULL OR effective_to > effective_from)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added chk_oc_cola_dates.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('chk_oc_cola_dates already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> core/patch_country_fk.sql complete.
PROMPT >> Added: fk_oc_rcat_country, fk_oc_bh_country, fk_oc_lbl_country,
PROMPT >>        fk_oc_cola_country, fk_oc_rub_country,
PROMPT >>        uk_oc_cola, chk_oc_cola_dates
