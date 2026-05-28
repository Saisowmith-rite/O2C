--==============================================================
-- 21_add_line_effective_dates.sql
-- Adds EFFECTIVE_START_DATE and EFFECTIVE_END_DATE columns to
-- OC_RATE_CARD_LINE so each line can carry its own validity window.
--
-- Run in SQL Developer as the ORDS-enabled schema, then re-run
--   12_deploy_ratecard_module.sql
--   20_oc_ratecard_update.sql
-- so the ORDS handlers persist / return the new columns.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card_line ADD (
    EFFECTIVE_START_DATE  DATE,
    EFFECTIVE_END_DATE    DATE
  )';
  DBMS_OUTPUT.PUT_LINE('OK: line-level EFFECTIVE_START_DATE / EFFECTIVE_END_DATE added.');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1430 THEN
      DBMS_OUTPUT.PUT_LINE('Columns already exist (OK, skipping).');
    ELSE
      RAISE;
    END IF;
END;
/

SELECT column_name, data_type
  FROM user_tab_columns
 WHERE table_name = 'OC_RATE_CARD_LINE'
   AND column_name IN ('EFFECTIVE_START_DATE', 'EFFECTIVE_END_DATE')
 ORDER BY column_name;
