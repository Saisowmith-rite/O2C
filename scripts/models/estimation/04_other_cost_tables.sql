--==============================================================
-- models/estimation/04_other_cost_tables.sql
-- O2C Platform — Estimation: Other Cost / Revenue
--
-- Creates:
--   OC_EST_OTHER_COST         — one header line per cost or revenue entry
--   OC_EST_OTHER_COST_MONTHLY — monthly amounts per line
--
-- P&L routing by CATEGORY:
--   Other Cost - Labor     → OC_EST_PNL_MONTHLY.OTHER_DIRECT_LABOR
--   Other Cost Non-Labor   → OC_EST_PNL_MONTHLY.OTHER_DIRECT_NON_LABOR
--   Other Revenue          → OC_EST_PNL_MONTHLY.OTHER_REVENUE_TOTAL
--
-- Idempotent. Depends on: 02_estimation_header, 01_master_tables
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] OC_EST_OTHER_COST
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_other_cost (
      COST_ID       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ESTIMATION_ID NUMBER             NOT NULL,
      LINE_NO       NUMBER             NOT NULL,
      CATEGORY      VARCHAR2(50  CHAR) NOT NULL,
      COST_TYPE_ID  NUMBER             NOT NULL,
      VENDOR_NAME   VARCHAR2(200 CHAR),
      DESCRIPTION   VARCHAR2(500 CHAR),
      IS_ACTIVE     CHAR(1)            DEFAULT 'Y' NOT NULL,
      CREATED_BY    VARCHAR2(100)      NOT NULL,
      CREATED_ON    TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY    VARCHAR2(100),
      UPDATED_ON    TIMESTAMP,
      CONSTRAINT fk_oc_eoc_est     FOREIGN KEY (estimation_id)
        REFERENCES oc_estimation(estimation_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_eoc_type    FOREIGN KEY (cost_type_id)
        REFERENCES oc_est_cost_type(cost_type_id),
      CONSTRAINT chk_oc_eoc_cat    CHECK (category IN
        ('Other Cost - Labor','Other Cost Non-Labor','Other Revenue')),
      CONSTRAINT chk_oc_eoc_active CHECK (is_active IN ('Y','N')),
      CONSTRAINT uk_oc_eoc_lineno  UNIQUE (estimation_id, line_no)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_est_other_cost.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_other_cost already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_eoc_est  ON oc_est_other_cost(estimation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_eoc_type ON oc_est_other_cost(cost_type_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [2/2] OC_EST_OTHER_COST_MONTHLY
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_other_cost_monthly (
      MONTHLY_ID   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      COST_ID      NUMBER         NOT NULL,
      PERIOD_YEAR  NUMBER(4)      NOT NULL,
      PERIOD_MONTH NUMBER(2)      NOT NULL,
      MONTH_INDEX  NUMBER         NOT NULL,
      AMOUNT       NUMBER(18,2)   DEFAULT 0 NOT NULL,
      CREATED_BY   VARCHAR2(100)  NOT NULL,
      CREATED_ON   TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY   VARCHAR2(100),
      UPDATED_ON   TIMESTAMP,
      CONSTRAINT fk_oc_eocm_cost   FOREIGN KEY (cost_id)
        REFERENCES oc_est_other_cost(cost_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_eocm_month CHECK (period_month BETWEEN 1 AND 12),
      CONSTRAINT chk_oc_eocm_year  CHECK (period_year > 2000),
      CONSTRAINT chk_oc_eocm_amt   CHECK (amount >= 0),
      CONSTRAINT uk_oc_eocm_period UNIQUE (cost_id, period_year, period_month)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_est_other_cost_monthly.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_other_cost_monthly already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_eocm_cost ON oc_est_other_cost_monthly(cost_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

PROMPT >> models/estimation/04_other_cost_tables.sql complete.
PROMPT >> Tables: OC_EST_OTHER_COST, OC_EST_OTHER_COST_MONTHLY
