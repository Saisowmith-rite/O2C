--==============================================================
-- core/08_date_format.sql
-- O2C Platform — Date Format Config Table + Seed
--
-- Creates: OC_DATE_FORMAT
--   Stores available display date formats and which one is active.
--   Exactly one row has IS_ACTIVE = 'Y' at any time.
--   Activated via PUT /oc/date-format/:format_id/activate.
--
-- Idempotent. Depends on: nothing.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] OC_DATE_FORMAT
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_date_format (
      FORMAT_ID      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      FORMAT_KEY     VARCHAR2(50  CHAR) NOT NULL,
      FORMAT_LABEL   VARCHAR2(100 CHAR) NOT NULL,
      FORMAT_DISPLAY VARCHAR2(100 CHAR),
      IS_ACTIVE      VARCHAR2(1)        DEFAULT 'N' NOT NULL,
      CREATED_BY     VARCHAR2(100)      NOT NULL,
      CREATED_ON     TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      CONSTRAINT uk_oc_df_key    UNIQUE (format_key),
      CONSTRAINT chk_oc_df_active CHECK (is_active IN ('Y','N'))
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_date_format.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_date_format already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/2] Seed date formats (default active: DD-MON-YYYY)
PROMPT ============================================================

DECLARE
  l_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_cnt FROM oc_date_format;
  IF l_cnt > 0 THEN
    DBMS_OUTPUT.PUT_LINE('oc_date_format already has data (' || l_cnt || ' rows) — seed skipped.');
    RETURN;
  END IF;

  INSERT INTO oc_date_format (format_key, format_label, format_display, is_active, created_by)
  VALUES ('DD-MON-YYYY', 'DD-Mon-YYYY', TO_CHAR(SYSDATE, 'DD-Mon-YYYY'), 'Y', 'SEED');
  INSERT INTO oc_date_format (format_key, format_label, format_display, is_active, created_by)
  VALUES ('DD/MM/YYYY',  'DD/MM/YYYY',  TO_CHAR(SYSDATE, 'DD/MM/YYYY'),  'N', 'SEED');
  INSERT INTO oc_date_format (format_key, format_label, format_display, is_active, created_by)
  VALUES ('MM/DD/YYYY',  'MM/DD/YYYY',  TO_CHAR(SYSDATE, 'MM/DD/YYYY'),  'N', 'SEED');
  INSERT INTO oc_date_format (format_key, format_label, format_display, is_active, created_by)
  VALUES ('YYYY-MM-DD',  'YYYY-MM-DD',  TO_CHAR(SYSDATE, 'YYYY-MM-DD'),  'N', 'SEED');
  INSERT INTO oc_date_format (format_key, format_label, format_display, is_active, created_by)
  VALUES ('DD-MM-YYYY',  'DD-MM-YYYY',  TO_CHAR(SYSDATE, 'DD-MM-YYYY'),  'N', 'SEED');

  DBMS_OUTPUT.PUT_LINE('Seeded 5 date formats (DD-MON-YYYY active).');
END;
/

COMMIT;

PROMPT >> core/08_date_format.sql complete.
PROMPT >> Table: OC_DATE_FORMAT (5 formats seeded, DD-MON-YYYY active)
