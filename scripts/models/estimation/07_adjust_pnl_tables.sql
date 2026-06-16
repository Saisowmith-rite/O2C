--==============================================================
-- models/estimation/07_adjust_pnl_tables.sql
-- O2C Platform — Estimation: Revenue Adjustment + P&L Snapshot
--
-- Creates:
--   OC_EST_ADJUST_REVENUE — single total revenue adjustment per estimation
--   OC_EST_PNL_MONTHLY    — complete monthly P&L snapshot
--
-- OC_EST_ADJUST_REVENUE is ONE ROW PER ESTIMATION (UNIQUE on estimation_id).
-- The user enters a desired total adjusted revenue; DISCOUNT_PCT is computed.
-- APPLY_UNIFORMLY = Y means the user confirmed applying that % to all RC rates.
-- GROSS_REVENUE is NOT stored here — it is read from OC_EST_PNL_MONTHLY.
--
-- OC_EST_PNL_MONTHLY is regenerated (MERGE / delete+insert) by pkg_oc_estimation
-- at three trigger points: Save, Submit, and each Approve step.
--
-- Idempotent. Depends on: 02_estimation_header
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] OC_EST_ADJUST_REVENUE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_adjust_revenue (
      ADJ_ID           NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ESTIMATION_ID    NUMBER         NOT NULL,
      ADJUSTED_REVENUE NUMBER(18,2),
      DISCOUNT_PCT     NUMBER(6,3),
      APPLY_UNIFORMLY  CHAR(1),
      UPDATED_BY       VARCHAR2(100),
      UPDATED_ON       TIMESTAMP,
      CONSTRAINT fk_oc_ear_est     FOREIGN KEY (estimation_id)
        REFERENCES oc_estimation(estimation_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_ear_unif   CHECK (apply_uniformly IS NULL
        OR apply_uniformly IN ('Y','N')),
      CONSTRAINT chk_oc_ear_disc   CHECK (discount_pct IS NULL
        OR discount_pct BETWEEN 0 AND 100),
      CONSTRAINT uk_oc_ear_est     UNIQUE (estimation_id)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_est_adjust_revenue.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_adjust_revenue already exists — skipped.');
  ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [2/2] OC_EST_PNL_MONTHLY
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_pnl_monthly (
      PNL_ID                 NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ESTIMATION_ID          NUMBER         NOT NULL,
      PERIOD_YEAR            NUMBER(4)      NOT NULL,
      PERIOD_MONTH           NUMBER(2)      NOT NULL,
      MONTH_INDEX            NUMBER         NOT NULL,
      -- Volume / staffing metrics
      HEADCOUNT_TOTAL        NUMBER(8,4)    DEFAULT 0 NOT NULL,
      BILLED_HRS             NUMBER(12,2)   DEFAULT 0 NOT NULL,
      WORKING_HRS            NUMBER(12,2)   DEFAULT 0 NOT NULL,
      -- Revenue streams
      LABOR_REVENUE          NUMBER(18,2)   DEFAULT 0 NOT NULL,
      VOLUME_REVENUE         NUMBER(18,2)   DEFAULT 0 NOT NULL,
      FIXED_REVENUE          NUMBER(18,2)   DEFAULT 0 NOT NULL,
      OTHER_REVENUE_TOTAL    NUMBER(18,2)   DEFAULT 0 NOT NULL,
      -- Revenue after discount
      GROSS_REVENUE          NUMBER(18,2)   DEFAULT 0 NOT NULL,
      DISCOUNT               NUMBER(18,2)   DEFAULT 0 NOT NULL,
      NET_REVENUE            NUMBER(18,2)   DEFAULT 0 NOT NULL,
      -- Direct costs
      RESOURCE_COST          NUMBER(18,2)   DEFAULT 0 NOT NULL,
      OTHER_DIRECT_LABOR     NUMBER(18,2)   DEFAULT 0 NOT NULL,
      OTHER_DIRECT_NON_LABOR NUMBER(18,2)   DEFAULT 0 NOT NULL,
      TOTAL_DIRECT_COST      NUMBER(18,2)   DEFAULT 0 NOT NULL,
      DIRECT_GM              NUMBER(18,2)   DEFAULT 0 NOT NULL,
      -- Other costs (from General Inputs %)
      TRAVEL_COST            NUMBER(18,2)   DEFAULT 0 NOT NULL,
      CONTINGENCY_COST       NUMBER(18,2)   DEFAULT 0 NOT NULL,
      COMMISSION_COST        NUMBER(18,2)   DEFAULT 0 NOT NULL,
      INNOVATION_COST        NUMBER(18,2)   DEFAULT 0 NOT NULL,
      MGMT_OVERHEAD          NUMBER(18,2)   DEFAULT 0 NOT NULL,
      -- Margin lines
      GROSS_MARGIN           NUMBER(18,2)   DEFAULT 0 NOT NULL,
      SGA_COST               NUMBER(18,2)   DEFAULT 0 NOT NULL,
      TOTAL_COST             NUMBER(18,2)   DEFAULT 0 NOT NULL,
      OPERATING_MARGIN       NUMBER(18,2)   DEFAULT 0 NOT NULL,
      -- Audit
      COMPUTED_BY            VARCHAR2(100)  NOT NULL,
      COMPUTED_ON            TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
      CONSTRAINT fk_oc_epnl_est     FOREIGN KEY (estimation_id)
        REFERENCES oc_estimation(estimation_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_epnl_month  CHECK (period_month BETWEEN 1 AND 12),
      CONSTRAINT chk_oc_epnl_year   CHECK (period_year > 2000),
      CONSTRAINT uk_oc_epnl_period  UNIQUE (estimation_id, period_year, period_month)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_est_pnl_monthly.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_pnl_monthly already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_epnl_est ON oc_est_pnl_monthly(estimation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

PROMPT >> models/estimation/07_adjust_pnl_tables.sql complete.
PROMPT >> Tables: OC_EST_ADJUST_REVENUE, OC_EST_PNL_MONTHLY
