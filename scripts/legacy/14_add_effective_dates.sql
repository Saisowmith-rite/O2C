--==============================================================
-- 14_add_effective_dates.sql
-- Adds EFFECTIVE_START_DATE and EFFECTIVE_END_DATE columns
-- to OC_RATE_CARD, and updates the summary view.
--
-- Run in SQL Developer as the ORDS-enabled schema.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT STEP 1: Add columns to OC_RATE_CARD
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card ADD (
    EFFECTIVE_START_DATE  DATE,
    EFFECTIVE_END_DATE    DATE
  )';
  DBMS_OUTPUT.PUT_LINE('OK: EFFECTIVE_START_DATE and EFFECTIVE_END_DATE columns added.');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1430 THEN
      DBMS_OUTPUT.PUT_LINE('Columns already exist (OK, skipping).');
    ELSE
      RAISE;
    END IF;
END;
/


PROMPT ============================================================
PROMPT STEP 2: Recreate V_OC_RATE_CARD_SUMMARY with new columns
PROMPT ============================================================

CREATE OR REPLACE VIEW v_oc_rate_card_summary AS
SELECT rc.rate_card_id,
       rc.rate_card_number,
       rc.client_name,
       rc.opportunity_name,
       rc.currency_code,
       rc.contract_number,
       rc.status,
       rc.created_by,
       rc.created_on,
       rc.updated_on,
       TO_CHAR(rc.effective_start_date, 'DD-Mon-YYYY') AS effective_start_date,
       TO_CHAR(rc.effective_end_date,   'DD-Mon-YYYY') AS effective_end_date,
       (SELECT COUNT(*) FROM oc_rate_card_line l
         WHERE l.rate_card_id = rc.rate_card_id) AS line_count
  FROM oc_rate_card rc;

PROMPT >> View V_OC_RATE_CARD_SUMMARY recreated with effective date columns.


PROMPT ============================================================
PROMPT STEP 3: Verify
PROMPT ============================================================

SELECT column_name, data_type
  FROM user_tab_columns
 WHERE table_name = 'OC_RATE_CARD'
   AND column_name IN ('EFFECTIVE_START_DATE', 'EFFECTIVE_END_DATE')
 ORDER BY column_name;

PROMPT ============================================================
PROMPT DONE. Now re-run 12_deploy_ratecard_module.sql (updated)
PROMPT to deploy the updated ORDS handlers.
PROMPT ============================================================
