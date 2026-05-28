--==============================================================
-- core/03_revenue_tables.sql
-- O2C Platform — Revenue Calculation Tables
--
-- Creates: OC_PROJECT, OC_REVENUE_CALC, OC_REVENUE_CALC_LINE,
--          OC_REVENUE_CALC_APPROVAL
--
-- Shared engine used by all revenue models.
-- OC_REVENUE_CALC_LINE.rate_card_line_id FK to oc_rc_vol_line
-- is added in models/volume/01_tables.sql (table must exist first).
--
-- Depends on: core/01_master_tables.sql, core/02_rate_card_header.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/4] OC_PROJECT
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_project (
      PROJECT_ID      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      PROJECT_NUMBER  VARCHAR2(40 CHAR)  NOT NULL,
      PROJECT_NAME    VARCHAR2(200 CHAR) NOT NULL,
      CUSTOMER_ID     NUMBER,
      OPPORTUNITY_ID  VARCHAR2(50 CHAR),
      STATUS          VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY      VARCHAR2(100),
      CREATED_ON      TIMESTAMP          DEFAULT SYSTIMESTAMP,
      UPDATED_BY      VARCHAR2(100),
      UPDATED_ON      TIMESTAMP,
      CONSTRAINT uk_oc_proj_num    UNIQUE (project_number),
      CONSTRAINT fk_oc_proj_cust   FOREIGN KEY (customer_id)
        REFERENCES oc_customer(customer_id),
      CONSTRAINT chk_oc_proj_status CHECK (status IN ('Active','Inactive','Closed'))
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [2/4] OC_REVENUE_CALC — calculation header
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_revenue_calc (
      CALC_ID               NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      CALC_NUMBER           VARCHAR2(40 CHAR),                   -- auto RCV-YYYY-NNNNNN
      CUSTOMER_ID           NUMBER            NOT NULL,
      PROJECT_ID            NUMBER            NOT NULL,
      RATE_CARD_ID          NUMBER            NOT NULL,
      PERIOD_LABEL          VARCHAR2(10 CHAR) NOT NULL,          -- MMM-YYYY e.g. Jan-2026
      PERIOD_YEAR           NUMBER(4)         NOT NULL,
      PERIOD_MONTH          NUMBER(2)         NOT NULL,
      CURRENCY_CODE         VARCHAR2(10 CHAR),
      TOTAL_CALC_REVENUE    NUMBER(18,2),
      TOTAL_FINAL_BILLING   NUMBER(18,2),
      STATUS                VARCHAR2(20)      DEFAULT 'Draft' NOT NULL,
      CREATED_BY            VARCHAR2(100)     NOT NULL,
      CREATED_ON            TIMESTAMP         DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY            VARCHAR2(100),
      UPDATED_ON            TIMESTAMP,
      SUBMITTED_BY          VARCHAR2(100),
      SUBMITTED_ON          TIMESTAMP,
      L1_APPROVED_BY        VARCHAR2(100),
      L1_APPROVED_ON        TIMESTAMP,
      L2_APPROVED_BY        VARCHAR2(100),
      L2_APPROVED_ON        TIMESTAMP,
      POSTED_ON             TIMESTAMP,
      POSTED_REFERENCE      VARCHAR2(80 CHAR),
      REJECTION_REASON      VARCHAR2(500 CHAR),
      CONSTRAINT chk_oc_calc_status CHECK (status IN
        ('Draft','PendingL1','PendingL2','Posted','Rejected')),
      CONSTRAINT fk_oc_calc_cust FOREIGN KEY (customer_id)
        REFERENCES oc_customer(customer_id),
      CONSTRAINT fk_oc_calc_proj FOREIGN KEY (project_id)
        REFERENCES oc_project(project_id),
      CONSTRAINT fk_oc_calc_rc FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id)
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE UNIQUE INDEX uk_oc_calc_posted_unique
      ON oc_revenue_calc(project_id, period_label,
           CASE WHEN status = 'Posted' THEN 1 ELSE NULL END)
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_calc_cust   ON oc_revenue_calc(customer_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_calc_proj   ON oc_revenue_calc(project_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_calc_period ON oc_revenue_calc(period_year, period_month)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_calc_status ON oc_revenue_calc(status)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_calc_rc     ON oc_revenue_calc(rate_card_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_oc_calc_num START WITH 100001 INCREMENT BY 1 NOCACHE';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_oc_calc_number
BEFORE INSERT ON oc_revenue_calc
FOR EACH ROW
BEGIN
  IF :NEW.calc_number IS NULL THEN
    :NEW.calc_number :=
      'RCV-' || TO_CHAR(SYSDATE,'YYYY') || '-' || seq_oc_calc_num.NEXTVAL;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [3/4] OC_REVENUE_CALC_LINE — per-line results
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_revenue_calc_line (
      LINE_ID              NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      CALC_ID              NUMBER             NOT NULL,
      RATE_CARD_LINE_ID    NUMBER             NOT NULL,
      LINE_NO              NUMBER             NOT NULL,
      RATE_TYPE            VARCHAR2(30 CHAR),
      BASELINE_VOLUME      NUMBER(18,4),
      UPPER_BOUNDARY       NUMBER(18,4),
      LOWER_BOUNDARY       NUMBER(18,4),
      ACCRUED_VOLUME       NUMBER(18,4)       DEFAULT 0 NOT NULL,
      CALCULATED_REVENUE   NUMBER(18,2),
      FINAL_BILLING_AMOUNT NUMBER(18,2),
      MBG_OVERRIDE_FLAG    VARCHAR2(1)        DEFAULT 'N',
      ZONE_LABEL           VARCHAR2(80 CHAR),
      BREAKDOWN_JSON       CLOB,
      CORRECTION_AMOUNT    NUMBER(18,2),
      HOLD_FLAG            VARCHAR2(1)        DEFAULT 'N',
      CREATED_BY           VARCHAR2(100)      NOT NULL,
      CREATED_ON           TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY           VARCHAR2(100),
      UPDATED_ON           TIMESTAMP,
      CONSTRAINT fk_oc_rcl_calc_hdr  FOREIGN KEY (calc_id)
        REFERENCES oc_revenue_calc(calc_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_rcl_calc_vol     CHECK (accrued_volume   >= 0),
      CONSTRAINT chk_oc_rcl_calc_mbgflag CHECK (mbg_override_flag IN ('Y','N')),
      CONSTRAINT chk_oc_rcl_calc_hold    CHECK (hold_flag         IN ('Y','N'))
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE UNIQUE INDEX uk_oc_calc_line_no ON oc_revenue_calc_line(calc_id, line_no)
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_calc_line_rc ON oc_revenue_calc_line(rate_card_line_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/


PROMPT ============================================================
PROMPT [4/4] OC_REVENUE_CALC_APPROVAL — workflow audit trail
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_revenue_calc_approval (
      APPROVAL_ID   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      CALC_ID       NUMBER             NOT NULL,
      ACTION        VARCHAR2(30 CHAR)  NOT NULL,
      PREV_STATUS   VARCHAR2(20),
      NEW_STATUS    VARCHAR2(20),
      PERFORMED_BY  VARCHAR2(100)      NOT NULL,
      PERFORMED_ON  TIMESTAMP          DEFAULT SYSTIMESTAMP,
      COMMENTS      VARCHAR2(1000 CHAR),
      CONSTRAINT fk_oc_calc_appr_hdr FOREIGN KEY (calc_id)
        REFERENCES oc_revenue_calc(calc_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_calc_appr_action CHECK (action IN
        ('Submit','ApproveL1','ApproveL2','Correct','Hold','ReleaseHold',
         'FinalApprove','PostERP','Reject'))
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_calc_appr_hdr ON oc_revenue_calc_approval(calc_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/


PROMPT >> core/03_revenue_tables.sql complete.
PROMPT >> Tables: OC_PROJECT, OC_REVENUE_CALC, OC_REVENUE_CALC_LINE,
PROMPT >>         OC_REVENUE_CALC_APPROVAL
