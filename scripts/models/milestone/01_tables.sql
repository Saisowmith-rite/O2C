--==============================================================
-- models/milestone/01_tables.sql
-- O2C Platform — Milestone / Capacity Model Table
--
-- Creates: OC_RC_MILESTONE
--   Shared line table for both revenue models:
--     Milestone (FPP) — percent_of_total based
--     Capacity  (FCP) — fixed_amount based
--
-- Idempotent. Depends on: core/02_rate_card_header.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] OC_RC_MILESTONE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_milestone (
      MILESTONE_ID        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID        NUMBER              NOT NULL,
      LINE_NO             NUMBER              NOT NULL,
      MILESTONE_NAME      VARCHAR2(200 CHAR)  NOT NULL,
      TARGET_DATE         DATE,
      FIXED_AMOUNT        NUMBER(18,2),
      PERCENT_OF_TOTAL    NUMBER(6,3),
      SIGN_OFF_DEFINITION VARCHAR2(500 CHAR),
      IMPACT              VARCHAR2(500 CHAR),
      ACCRUAL_STATUS      VARCHAR2(20)        DEFAULT 'Pending' NOT NULL,
      CREATED_BY          VARCHAR2(100)       NOT NULL,
      CREATED_ON          TIMESTAMP           DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY          VARCHAR2(100),
      UPDATED_ON          TIMESTAMP,
      CONSTRAINT fk_oc_ms_rc      FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT uk_oc_ms_lineno  UNIQUE (rate_card_id, line_no),
      CONSTRAINT chk_oc_ms_accrual CHECK (accrual_status IN
        ('Pending','Accrued','Billed','Cancelled')),
      CONSTRAINT chk_oc_ms_pct    CHECK (percent_of_total IS NULL
        OR (percent_of_total > 0 AND percent_of_total <= 100)),
      CONSTRAINT chk_oc_ms_amount CHECK (fixed_amount IS NULL OR fixed_amount > 0)
    )]';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_ms_rc ON oc_rc_milestone(rate_card_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_milestone.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_milestone already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> models/milestone/01_tables.sql complete.
PROMPT >> Table: OC_RC_MILESTONE (shared by Milestone/FPP and Capacity/FCP)
