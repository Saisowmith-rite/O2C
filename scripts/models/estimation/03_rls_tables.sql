--==============================================================
-- models/estimation/03_rls_tables.sql
-- O2C Platform — Estimation: Resource Loading Sheet
--
-- Creates:
--   OC_EST_RLS_LINE    — one row per role assignment on the RLS
--   OC_EST_RLS_MONTHLY — monthly headcount (auto-computed or user override)
--
-- HC formula (BRD):
--   HC = resource_count * (days_worked / days_in_month) * (allocation_pct / 100)
--   IS_OVERRIDE = 'Y' when user manually edits a month's HC.
--   HC must not exceed RESOURCE_COUNT.
--
-- Idempotent. Depends on: 02_estimation_header, 01_master_tables,
--                         core/01_master_tables, models/tm/01_role_catalogue
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] OC_EST_RLS_LINE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_rls_line (
      LINE_ID                NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ESTIMATION_ID          NUMBER             NOT NULL,
      LINE_NO                NUMBER             NOT NULL,
      ROLE_ID                NUMBER             NOT NULL,
      ROLE_NAME              VARCHAR2(200 CHAR) NOT NULL,
      GRADE                  VARCHAR2(50  CHAR),
      DESCRIPTION            VARCHAR2(500 CHAR),
      CLIENT_ROLE_ID         NUMBER,
      RESOURCE_TYPE          VARCHAR2(20)       NOT NULL,
      CLIENT_INTERVIEW       CHAR(1)            DEFAULT 'N' NOT NULL,
      BILLING_STATUS         VARCHAR2(20)       NOT NULL,
      COUNTRY_ID             NUMBER             NOT NULL,
      CITY                   VARCHAR2(100 CHAR),
      RESOURCE_COUNT         NUMBER             NOT NULL,
      ALLOCATION_PCT         NUMBER(5,2)        DEFAULT 100 NOT NULL,
      BILLABLE_HRS_PER_DAY   NUMBER(4,2)        DEFAULT 8   NOT NULL,
      UTILIZATION_PCT        NUMBER(5,2)        DEFAULT 100 NOT NULL,
      BILL_RATE_PER_HR       NUMBER(18,4),
      CORP_RATE_PER_HR       NUMBER(18,4),
      COST_RATE_PER_HR       NUMBER(18,4),
      CONTRACTOR_COST_PER_HR NUMBER(18,4),
      EFF_START_DATE         DATE               NOT NULL,
      TRANSITION_END_DATE    DATE,
      EFF_END_DATE           DATE               NOT NULL,
      IS_ACTIVE              CHAR(1)            DEFAULT 'Y' NOT NULL,
      CREATED_BY             VARCHAR2(100)      NOT NULL,
      CREATED_ON             TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY             VARCHAR2(100),
      UPDATED_ON             TIMESTAMP,
      CONSTRAINT fk_oc_erls_est     FOREIGN KEY (estimation_id)
        REFERENCES oc_estimation(estimation_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_erls_role    FOREIGN KEY (role_id)
        REFERENCES oc_corp_role_master(role_id),
      CONSTRAINT fk_oc_erls_crole   FOREIGN KEY (client_role_id)
        REFERENCES oc_corp_role_master(role_id),
      CONSTRAINT fk_oc_erls_country FOREIGN KEY (country_id)
        REFERENCES oc_country(country_id),
      CONSTRAINT chk_oc_erls_rtype  CHECK (resource_type IN ('Employee','Contractor')),
      CONSTRAINT chk_oc_erls_intv   CHECK (client_interview IN ('Y','N')),
      CONSTRAINT chk_oc_erls_bill   CHECK (billing_status IN ('Billable','Non-Billable')),
      CONSTRAINT chk_oc_erls_active CHECK (is_active IN ('Y','N')),
      CONSTRAINT chk_oc_erls_alloc  CHECK (allocation_pct BETWEEN 0 AND 100),
      CONSTRAINT chk_oc_erls_util   CHECK (utilization_pct BETWEEN 0 AND 100),
      CONSTRAINT chk_oc_erls_bh     CHECK (billable_hrs_per_day > 0
                                       AND billable_hrs_per_day <= 24),
      CONSTRAINT chk_oc_erls_rc     CHECK (resource_count > 0),
      CONSTRAINT chk_oc_erls_dates  CHECK (eff_end_date >= eff_start_date),
      CONSTRAINT uk_oc_erls_lineno  UNIQUE (estimation_id, line_no)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_est_rls_line.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_rls_line already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_erls_est     ON oc_est_rls_line(estimation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_erls_role    ON oc_est_rls_line(role_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_erls_country ON oc_est_rls_line(country_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [2/2] OC_EST_RLS_MONTHLY
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_rls_monthly (
      MONTHLY_ID   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      LINE_ID      NUMBER         NOT NULL,
      PERIOD_YEAR  NUMBER(4)      NOT NULL,
      PERIOD_MONTH NUMBER(2)      NOT NULL,
      MONTH_INDEX  NUMBER         NOT NULL,
      HEADCOUNT    NUMBER(8,4)    DEFAULT 0 NOT NULL,
      IS_OVERRIDE  CHAR(1)        DEFAULT 'N' NOT NULL,
      CREATED_BY   VARCHAR2(100)  NOT NULL,
      CREATED_ON   TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY   VARCHAR2(100),
      UPDATED_ON   TIMESTAMP,
      CONSTRAINT fk_oc_erlsm_line   FOREIGN KEY (line_id)
        REFERENCES oc_est_rls_line(line_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_erlsm_month CHECK (period_month BETWEEN 1 AND 12),
      CONSTRAINT chk_oc_erlsm_year  CHECK (period_year > 2000),
      CONSTRAINT chk_oc_erlsm_hc    CHECK (headcount >= 0),
      CONSTRAINT chk_oc_erlsm_ovrd  CHECK (is_override IN ('Y','N')),
      CONSTRAINT uk_oc_erlsm_period UNIQUE (line_id, period_year, period_month)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_est_rls_monthly.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_rls_monthly already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_erlsm_line ON oc_est_rls_monthly(line_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

PROMPT >> models/estimation/03_rls_tables.sql complete.
PROMPT >> Tables: OC_EST_RLS_LINE, OC_EST_RLS_MONTHLY
