--==============================================================
-- accrual/05_accrual.sql
-- O2C Platform — Revenue Accrual: Accrual Confirmation tables
--
-- OC_ACCRUAL_HEADER         — one per project per month
-- OC_ACCRUAL_LINE           — per-resource accrual detail
-- OC_ACCRUAL_MILESTONE_SNAP — milestone snapshot (Milestone/Capacity)
-- OC_ACCRUAL_BTG            — Balance-to-Go (Milestone)
--
-- BRD Reference: Table 5 (list) + Table 6 (detail)
-- Idempotent. Depends on: accrual/01-04, core (oc_currency, oc_rate_card),
--             models/milestone/01 (oc_rc_milestone)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/5] OC_ACCRUAL_HEADER — table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_accrual_header (
      ACCRUAL_ID              NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      PROJECT_ID              NUMBER             NOT NULL,
      RATE_CARD_ID            NUMBER,
      CUSTOMER_NAME           VARCHAR2(200 CHAR),
      CONTRACT_NUMBER         VARCHAR2(50 CHAR),
      PERIOD_YEAR             NUMBER(4)          NOT NULL,
      PERIOD_MONTH            NUMBER(2)          NOT NULL,
      PERIOD_LABEL            VARCHAR2(10 CHAR)  NOT NULL,
      REVENUE_MODEL           VARCHAR2(30)       NOT NULL,
      CURRENCY_CODE           VARCHAR2(10 CHAR),
      TOTAL_CALC_REVENUE      NUMBER(18,2),
      TOTAL_MILESTONE_REVENUE NUMBER(18,2),
      REVENUE_SOURCE          VARCHAR2(20),
      TOTAL_RESOURCES         NUMBER,
      STATUS                  VARCHAR2(20)       DEFAULT 'Draft' NOT NULL,
      CONFIRMED_BY            VARCHAR2(100),
      CONFIRMED_ON            TIMESTAMP,
      CREATED_BY              VARCHAR2(100)      NOT NULL,
      CREATED_ON              TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY              VARCHAR2(100),
      UPDATED_ON              TIMESTAMP,
      CONSTRAINT chk_oc_acr_status  CHECK (status IN ('Draft','Confirmed')),
      CONSTRAINT chk_oc_acr_rev_src CHECK (revenue_source IS NULL OR revenue_source IN ('TIME','MILESTONE')),
      CONSTRAINT chk_oc_acr_month   CHECK (period_month BETWEEN 1 AND 12),
      CONSTRAINT uk_oc_acr_period   UNIQUE (project_id, period_year, period_month),
      CONSTRAINT fk_oc_acr_proj     FOREIGN KEY (project_id)
        REFERENCES oc_project(project_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_acr_rc       FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id),
      CONSTRAINT fk_oc_acr_ccy      FOREIGN KEY (currency_code)
        REFERENCES oc_currency(currency_code)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_ACCRUAL_HEADER created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_ACCRUAL_HEADER already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_acr_proj   ON oc_accrual_header(project_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_acr_status ON oc_accrual_header(status)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

PROMPT ============================================================
PROMPT [2/5] OC_ACCRUAL_LINE — table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_accrual_line (
      ACCRUAL_LINE_ID    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ACCRUAL_ID         NUMBER             NOT NULL,
      ALLOCATION_ID      NUMBER             NOT NULL,
      EMPLOYEE_ID        VARCHAR2(50 CHAR)  NOT NULL,
      EMPLOYEE_NAME      VARCHAR2(200 CHAR) NOT NULL,
      BILLING_STATUS     VARCHAR2(20),
      CAP_TYPE           VARCHAR2(20 CHAR),
      CAP_HOURS          NUMBER(10,2),
      TOTAL_TS_HOURS     NUMBER(10,2)       DEFAULT 0 NOT NULL,
      BILLABLE_HOURS     NUMBER(10,2)       DEFAULT 0 NOT NULL,
      NON_BILLABLE_HOURS NUMBER(10,2)       DEFAULT 0 NOT NULL,
      CLIENT_ROLE        VARCHAR2(120 CHAR),
      COUNTRY            VARCHAR2(100 CHAR),
      BILL_RATE_PER_HR   NUMBER(18,4),
      CALCULATED_REVENUE NUMBER(18,2),
      VOLUME_TIER        VARCHAR2(80 CHAR),
      EFFECTIVE_RATE     NUMBER(18,4),
      VOLUME_REVENUE     NUMBER(18,2),
      PQ_REVENUE         NUMBER(18,2),
      CREATED_BY         VARCHAR2(100)      NOT NULL,
      CREATED_ON         TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY         VARCHAR2(100),
      UPDATED_ON         TIMESTAMP,
      CONSTRAINT uk_oc_acl_alloc  UNIQUE (accrual_id, allocation_id),
      CONSTRAINT fk_oc_acl_accr   FOREIGN KEY (accrual_id)
        REFERENCES oc_accrual_header(accrual_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_acl_alloc  FOREIGN KEY (allocation_id)
        REFERENCES oc_resource_allocation(allocation_id)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_ACCRUAL_LINE created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_ACCRUAL_LINE already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_acl_accrual ON oc_accrual_line(accrual_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

PROMPT ============================================================
PROMPT [3/5] OC_ACCRUAL_MILESTONE_SNAP — table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_accrual_milestone_snap (
      SNAP_ID        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ACCRUAL_ID     NUMBER             NOT NULL,
      MILESTONE_ID   NUMBER             NOT NULL,
      MILESTONE_NAME VARCHAR2(200 CHAR) NOT NULL,
      DUE_DATE       DATE,
      AMOUNT         NUMBER(18,2)       NOT NULL,
      IS_BILLED      CHAR(1)            DEFAULT 'N' NOT NULL,
      CREATED_BY     VARCHAR2(100)      NOT NULL,
      CREATED_ON     TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      CONSTRAINT chk_oc_ams_billed CHECK (is_billed IN ('Y','N')),
      CONSTRAINT uk_oc_ams_mile    UNIQUE (accrual_id, milestone_id),
      CONSTRAINT fk_oc_ams_accr    FOREIGN KEY (accrual_id)
        REFERENCES oc_accrual_header(accrual_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_ams_mile    FOREIGN KEY (milestone_id)
        REFERENCES oc_rc_milestone(milestone_id)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_ACCRUAL_MILESTONE_SNAP created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_ACCRUAL_MILESTONE_SNAP already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [4/5] OC_ACCRUAL_BTG — table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_accrual_btg (
      BTG_ID               NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ACCRUAL_ID           NUMBER             NOT NULL,
      TOTAL_EFFORT_HRS     NUMBER(12,2)       NOT NULL,
      EFFORT_TO_GO_HRS     NUMBER(12,2)       NOT NULL,
      PM_CONFIRMATION_NOTE VARCHAR2(1000 CHAR),
      CONFIRMED_BY         VARCHAR2(100),
      CONFIRMED_ON         TIMESTAMP,
      CREATED_BY           VARCHAR2(100)      NOT NULL,
      CREATED_ON           TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY           VARCHAR2(100),
      UPDATED_ON           TIMESTAMP,
      CONSTRAINT uk_oc_btg_accrual UNIQUE (accrual_id),
      CONSTRAINT fk_oc_btg_accr    FOREIGN KEY (accrual_id)
        REFERENCES oc_accrual_header(accrual_id) ON DELETE CASCADE
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_ACCRUAL_BTG created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_ACCRUAL_BTG already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [5/5] OC_ACCRUAL_HEADER — audit trigger
PROMPT ============================================================

CREATE OR REPLACE TRIGGER trg_oc_acr_audit
BEFORE INSERT OR UPDATE ON oc_accrual_header
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    :NEW.created_on := NVL(:NEW.created_on, SYSTIMESTAMP);
  ELSE
    :NEW.updated_on := SYSTIMESTAMP;
    :NEW.created_on := :OLD.created_on;
    :NEW.created_by := :OLD.created_by;
  END IF;
END;
/

PROMPT
PROMPT ============================================================
PROMPT accrual/05_accrual complete.
PROMPT ============================================================
