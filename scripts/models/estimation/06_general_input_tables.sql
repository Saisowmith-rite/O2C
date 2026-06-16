--==============================================================
-- models/estimation/06_general_input_tables.sql
-- O2C Platform — Estimation: General Inputs
--
-- Creates:
--   OC_EST_GENERAL_INPUT    — per-year % factors (Year 0-7), NOT country-specific
--   OC_EST_GI_COUNTRY       — which countries are in scope for this estimation
--   OC_EST_GI_COUNTRY_COLA  — per-country, per-year COLA% and annual discount%
--
-- Year index bucketing (from BRD):
--   Month in transition period (≤ TRANSITION_END_DATE)     → YEAR_INDEX = 0
--   Months 1-12 after transition (or after START_DATE)      → YEAR_INDEX = 1
--   Months 13-24 after transition                          → YEAR_INDEX = 2
--   ... max YEAR_INDEX = 7
--
-- CONTRACTOR_COLA_PCT and ANNUAL_RATE_DISCOUNT_PCT are in OC_EST_GI_COUNTRY_COLA
-- (country-specific, per BRD) NOT in OC_EST_GENERAL_INPUT (which holds the
-- six non-country-specific percentage factors).
--
-- Idempotent. Depends on: 02_estimation_header, core/01_master_tables
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] OC_EST_GENERAL_INPUT
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_general_input (
      GI_ID               NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ESTIMATION_ID       NUMBER         NOT NULL,
      YEAR_INDEX          NUMBER(1)      NOT NULL,
      TRAVEL_PCT          NUMBER(6,3)    DEFAULT 0 NOT NULL,
      CONTINGENCY_PCT     NUMBER(6,3)    DEFAULT 0 NOT NULL,
      COMMISSIONS_PCT     NUMBER(6,3)    DEFAULT 0 NOT NULL,
      INNOVATION_FUND_PCT NUMBER(6,3)    DEFAULT 0 NOT NULL,
      MGMT_OVERHEADS_PCT  NUMBER(6,3)    DEFAULT 0 NOT NULL,
      SGA_COSTS_PCT       NUMBER(6,3)    DEFAULT 0 NOT NULL,
      CREATED_BY          VARCHAR2(100)  NOT NULL,
      CREATED_ON          TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY          VARCHAR2(100),
      UPDATED_ON          TIMESTAMP,
      CONSTRAINT fk_oc_egi_est     FOREIGN KEY (estimation_id)
        REFERENCES oc_estimation(estimation_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_egi_yr     CHECK (year_index BETWEEN 0 AND 7),
      CONSTRAINT chk_oc_egi_travel CHECK (travel_pct BETWEEN 0 AND 100),
      CONSTRAINT chk_oc_egi_cont   CHECK (contingency_pct BETWEEN 0 AND 100),
      CONSTRAINT chk_oc_egi_comm   CHECK (commissions_pct BETWEEN 0 AND 100),
      CONSTRAINT chk_oc_egi_innov  CHECK (innovation_fund_pct BETWEEN 0 AND 100),
      CONSTRAINT chk_oc_egi_mgmt   CHECK (mgmt_overheads_pct BETWEEN 0 AND 100),
      CONSTRAINT chk_oc_egi_sga    CHECK (sga_costs_pct BETWEEN 0 AND 100),
      CONSTRAINT uk_oc_egi_year    UNIQUE (estimation_id, year_index)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_est_general_input.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_general_input already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_egi_est ON oc_est_general_input(estimation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [2/3] OC_EST_GI_COUNTRY — country applicability
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_gi_country (
      GI_COUNTRY_ID NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ESTIMATION_ID NUMBER         NOT NULL,
      COUNTRY_ID    NUMBER         NOT NULL,
      CREATED_BY    VARCHAR2(100)  NOT NULL,
      CREATED_ON    TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
      CONSTRAINT fk_oc_egic_est     FOREIGN KEY (estimation_id)
        REFERENCES oc_estimation(estimation_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_egic_country FOREIGN KEY (country_id)
        REFERENCES oc_country(country_id),
      CONSTRAINT uk_oc_egic_key     UNIQUE (estimation_id, country_id)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_est_gi_country.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_gi_country already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_egic_est ON oc_est_gi_country(estimation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [3/3] OC_EST_GI_COUNTRY_COLA — per-country, per-year escalation
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_gi_country_cola (
      COLA_ID                  NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      GI_COUNTRY_ID            NUMBER         NOT NULL,
      YEAR_INDEX               NUMBER(1)      NOT NULL,
      CONTRACTOR_COLA_PCT      NUMBER(6,3)    DEFAULT 0 NOT NULL,
      ANNUAL_RATE_DISCOUNT_PCT NUMBER(6,3)    DEFAULT 0 NOT NULL,
      CREATED_BY               VARCHAR2(100)  NOT NULL,
      CREATED_ON               TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY               VARCHAR2(100),
      UPDATED_ON               TIMESTAMP,
      CONSTRAINT fk_oc_egicc_cty   FOREIGN KEY (gi_country_id)
        REFERENCES oc_est_gi_country(gi_country_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_egicc_yr   CHECK (year_index BETWEEN 0 AND 7),
      CONSTRAINT chk_oc_egicc_cola CHECK (contractor_cola_pct BETWEEN 0 AND 100),
      CONSTRAINT chk_oc_egicc_disc CHECK (annual_rate_discount_pct BETWEEN 0 AND 100),
      CONSTRAINT uk_oc_egicc_key   UNIQUE (gi_country_id, year_index)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_est_gi_country_cola.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_gi_country_cola already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE
  'CREATE INDEX ix_oc_egicc_cty ON oc_est_gi_country_cola(gi_country_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

PROMPT >> models/estimation/06_general_input_tables.sql complete.
PROMPT >> Tables: OC_EST_GENERAL_INPUT, OC_EST_GI_COUNTRY, OC_EST_GI_COUNTRY_COLA
