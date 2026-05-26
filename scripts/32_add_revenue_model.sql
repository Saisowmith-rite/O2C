--==============================================================
-- 32_add_revenue_model.sql
-- Adds REVENUE_MODEL to OC_RATE_CARD.
-- Allowed values: 'Volume', 'Labor / T&M', 'Capacity', 'Milestone'
-- Default 'Volume' backfills all existing rows safely.
-- Safe to re-run: each step is guarded against duplicates.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] ADD REVENUE_MODEL column to OC_RATE_CARD
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE
    q'[ALTER TABLE oc_rate_card ADD (
      REVENUE_MODEL VARCHAR2(30 CHAR) DEFAULT 'Volume' NOT NULL
    )]';
  DBMS_OUTPUT.PUT_LINE('OK: oc_rate_card.revenue_model added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('oc_rate_card.revenue_model already exists (OK).');
  ELSE RAISE;
  END IF;
END;
/

PROMPT ============================================================
PROMPT [2/3] ADD CHECK constraint on REVENUE_MODEL
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE
    q'[ALTER TABLE oc_rate_card ADD CONSTRAINT chk_oc_rc_rev_model
       CHECK (revenue_model IN ('Volume','Labor / T&M','Capacity','Milestone'))]';
  DBMS_OUTPUT.PUT_LINE('OK: chk_oc_rc_rev_model constraint added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('chk_oc_rc_rev_model already exists (OK).');
  ELSE RAISE;
  END IF;
END;
/

PROMPT ============================================================
PROMPT [3/3] RECREATE V_OC_RATE_CARD_SUMMARY to expose revenue_model
PROMPT ============================================================

CREATE OR REPLACE VIEW v_oc_rate_card_summary AS
SELECT rc.rate_card_id,
       rc.rate_card_number,
       c.customer_name                           AS client_name,
       rc.opportunity_name,
       rc.currency_code,
       rc.contract_number,
       rc.status,
       rc.revenue_model,
       rc.created_by,
       rc.created_on,
       rc.updated_on,
       rc.effective_start_date,
       rc.effective_end_date,
       (SELECT COUNT(*) FROM oc_rate_card_line l
         WHERE l.rate_card_id = rc.rate_card_id) AS line_count
  FROM oc_rate_card rc
  LEFT JOIN oc_customer  c  ON c.customer_id = rc.client_id;

PROMPT >> View recreated.
COMMIT;

PROMPT ============================================================
PROMPT DONE. Verify:
PROMPT   SELECT rate_card_id, revenue_model FROM oc_rate_card ORDER BY 1;
PROMPT ============================================================
