--==============================================================
-- cumulative_scripts/01_tables.sql
-- O2C Platform — Cumulative DDL (AUTO-CONSOLIDATED, do not hand-edit)
--
-- Purpose: All tables, sequences, triggers, indexes, and
--          constraints/ALTERs in dependency order, concatenated
--          verbatim from the individual source scripts.
--
-- This file was auto-consolidated by joining the original scripts
-- in install order. Each source segment is preceded by a SOURCE
-- banner. Split segments include only the listed statement types.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- ============================================================
-- SOURCE: core/01_master_tables.sql
-- ============================================================

--==============================================================
-- core/01_master_tables.sql
-- O2C Platform — Master Data Tables
--
-- Creates: OC_CUSTOMER_GROUP, OC_CUSTOMER, OC_COUNTRY,
--          OC_CURRENCY, OC_CONVERSION_FACTOR,
--          OC_CATALOGUE_ITEM, OC_CATALOGUE_UNIT
--
-- All statements are idempotent (EXCEPTION -955 guard).
-- Depends on: nothing
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/7] OC_CUSTOMER_GROUP
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_customer_group (
      GROUP_ID    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      GROUP_NAME  VARCHAR2(200 CHAR) NOT NULL,
      STATUS      VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY  VARCHAR2(100)      NOT NULL,
      CREATED_ON  TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY  VARCHAR2(100),
      UPDATED_ON  TIMESTAMP,
      CONSTRAINT chk_oc_cg_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT uk_oc_cg_name    UNIQUE (group_name)
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [2/7] OC_CUSTOMER
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_customer (
      CUSTOMER_ID         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      GROUP_ID            NUMBER             NOT NULL,
      CUSTOMER_NAME       VARCHAR2(200 CHAR) NOT NULL,
      CUSTOMER_CODE       VARCHAR2(20 CHAR)  NOT NULL,
      EFFECTIVE_DATE      DATE,
      EFFECTIVE_END_DATE  DATE,
      STATUS              VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY     VARCHAR2(100)      NOT NULL,
      CREATED_ON     TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY     VARCHAR2(100),
      UPDATED_ON     TIMESTAMP,
      CONSTRAINT chk_oc_cust_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT uk_oc_cust_code    UNIQUE (customer_code),
      CONSTRAINT uk_oc_cust_name    UNIQUE (customer_name),
      CONSTRAINT fk_oc_cust_group   FOREIGN KEY (group_id)
        REFERENCES oc_customer_group(group_id)
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_cust_group ON oc_customer(group_id)';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [3/7] OC_COUNTRY
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_country (
      COUNTRY_ID      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      CONTINENT       VARCHAR2(50 CHAR)  NOT NULL,
      COUNTRY_NAME    VARCHAR2(100 CHAR) NOT NULL,
      COUNTRY_CODE    VARCHAR2(10 CHAR)  NOT NULL,
      EFFECTIVE_DATE  DATE,
      STATUS          VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY      VARCHAR2(100)      NOT NULL,
      CREATED_ON      TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY      VARCHAR2(100),
      UPDATED_ON      TIMESTAMP,
      CONSTRAINT chk_oc_ctry_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT uk_oc_ctry_code   UNIQUE (country_code),
      CONSTRAINT uk_oc_ctry_name   UNIQUE (country_name)
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [4/7] OC_CURRENCY
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_currency (
      CURRENCY_ID    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      COUNTRY_ID     NUMBER             NOT NULL,
      CURRENCY_CODE  VARCHAR2(10 CHAR)  NOT NULL,
      STATUS         VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY     VARCHAR2(100)      NOT NULL,
      CREATED_ON     TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY     VARCHAR2(100),
      UPDATED_ON     TIMESTAMP,
      CONSTRAINT chk_oc_cur_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT uk_oc_cur_code   UNIQUE (currency_code),
      CONSTRAINT fk_oc_cur_ctry  FOREIGN KEY (country_id)
        REFERENCES oc_country(country_id)
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_cur_ctry ON oc_currency(country_id)';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [5/7] OC_CONVERSION_FACTOR
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_conversion_factor (
      CONVERSION_ID         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      CURRENCY_FROM         VARCHAR2(10 CHAR) NOT NULL,
      CURRENCY_TO           VARCHAR2(10 CHAR) NOT NULL,
      EFFECTIVE_START_DATE  DATE              NOT NULL,
      EFFECTIVE_END_DATE    DATE,
      MULTIPLIER_RATE       NUMBER(18,6)      NOT NULL,
      DIVISOR               NUMBER(18,6)      DEFAULT 1 NOT NULL,
      STATUS                VARCHAR2(20)      DEFAULT 'Active' NOT NULL,
      CREATED_BY            VARCHAR2(100)     NOT NULL,
      CREATED_ON            TIMESTAMP         DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY            VARCHAR2(100),
      UPDATED_ON            TIMESTAMP,
      CONSTRAINT chk_oc_cf_status   CHECK (status IN ('Active','Inactive')),
      CONSTRAINT chk_oc_cf_dates    CHECK (effective_end_date IS NULL
                                        OR effective_end_date > effective_start_date),
      CONSTRAINT fk_oc_cf_from      FOREIGN KEY (currency_from)
        REFERENCES oc_currency(currency_code),
      CONSTRAINT fk_oc_cf_to        FOREIGN KEY (currency_to)
        REFERENCES oc_currency(currency_code)
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_cf_from ON oc_conversion_factor(currency_from)';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_cf_to ON oc_conversion_factor(currency_to)';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [6/7] OC_CATALOGUE_ITEM  (Volume Billing items)
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_catalogue_item (
      ITEM_ID           NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ITEM_NAME         VARCHAR2(150 CHAR) NOT NULL,
      DESCRIPTION       VARCHAR2(500 CHAR),
      ITEM_GROUPING_ID  NUMBER,
      UNIT_ID           NUMBER,
      EFFECTIVE_DATE    DATE,
      STATUS            VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY        VARCHAR2(100)      NOT NULL,
      CREATED_ON        TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY        VARCHAR2(100),
      UPDATED_ON        TIMESTAMP,
      CONSTRAINT chk_oc_item_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT uk_oc_item_name   UNIQUE (item_name)
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [7/7] OC_CATALOGUE_UNIT  (Volume Billing units)
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_catalogue_unit (
      UNIT_ID         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      UNIT_NAME       VARCHAR2(100 CHAR) NOT NULL,
      DESCRIPTION     VARCHAR2(500 CHAR),
      EFFECTIVE_DATE  DATE,
      STATUS          VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY      VARCHAR2(100)      NOT NULL,
      CREATED_ON      TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY      VARCHAR2(100),
      UPDATED_ON      TIMESTAMP,
      CONSTRAINT chk_oc_unit_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT uk_oc_unit_name   UNIQUE (unit_name)
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [8/8] OC_ITEM_GROUPING  (Item grouping master)
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_item_grouping (
      GROUPING_ID     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      GROUPING_NAME   VARCHAR2(150 CHAR) NOT NULL,
      DESCRIPTION     VARCHAR2(500 CHAR),
      EFFECTIVE_DATE  DATE,
      STATUS          VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY      VARCHAR2(100)      NOT NULL,
      CREATED_ON      TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY      VARCHAR2(100),
      UPDATED_ON      TIMESTAMP,
      CONSTRAINT chk_oc_ig_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT uk_oc_ig_name    UNIQUE (grouping_name)
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

-- FK: catalogue item -> item grouping  (added after both tables exist)
BEGIN
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_item_grouping ON oc_catalogue_item(item_grouping_id)';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_catalogue_item ADD CONSTRAINT fk_oc_item_grouping
      FOREIGN KEY (item_grouping_id) REFERENCES oc_item_grouping(grouping_id)
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2275 THEN NULL; ELSE RAISE; END IF;
END;
/

-- FK + UNIQUE: catalogue item -> unit (a unit may be tagged to at most one item)
BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_catalogue_item ADD CONSTRAINT fk_oc_item_unit
      FOREIGN KEY (unit_id) REFERENCES oc_catalogue_unit(unit_id)
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2275 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_catalogue_item ADD CONSTRAINT uk_oc_item_unit UNIQUE (unit_id)
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2261, -2264, -955, -1442, -2260) THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT >> core/01_master_tables.sql complete.
PROMPT >> Tables: OC_CUSTOMER_GROUP, OC_CUSTOMER, OC_COUNTRY, OC_CURRENCY,
PROMPT >>         OC_CONVERSION_FACTOR, OC_CATALOGUE_ITEM, OC_CATALOGUE_UNIT,
PROMPT >>         OC_ITEM_GROUPING

-- ============================================================
-- SOURCE: core/02_rate_card_header.sql
-- ============================================================

--==============================================================
-- core/02_rate_card_header.sql
-- O2C Platform — Rate Card Header + Approval/History Tables
--
-- Creates: OC_RATE_CARD, OC_RATE_CARD_APPROVAL, OC_RATE_CARD_HISTORY
--
-- Clean final state — incorporates all legacy patches:
--   02 (base), 14 (effective dates), 26 (remove client_name),
--   30 (audit cols already in base), 32 (revenue_model),
--   33 (uom + estimated_revenue + contract dates)
--
-- Note: OC_RATE_CARD_LINE / SLAB / TIER are Volume-model-specific
-- and live in models/volume/01_tables.sql.
--
-- Depends on: core/01_master_tables.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] OC_RATE_CARD — header
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rate_card (
      RATE_CARD_ID          NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_NUMBER      VARCHAR2(40 CHAR),                    -- auto RC-YYYY-NNNNNN
      CLIENT_ID             NUMBER             NOT NULL,          -- FK -> OC_CUSTOMER
      OPPORTUNITY_NAME      VARCHAR2(125 CHAR) NOT NULL,
      OPPORTUNITY_ID        VARCHAR2(50 CHAR),
      CURRENCY_CODE         VARCHAR2(10 CHAR)  NOT NULL,
      CONTRACT_NUMBER       VARCHAR2(40 CHAR),
      REVENUE_MODEL         VARCHAR2(30)       DEFAULT 'Volume' NOT NULL,
      UOM                   VARCHAR2(20 CHAR),                    -- Hourly/Daily/Weekly/Fortnightly/Monthly/Yearly
      ESTIMATED_REVENUE     NUMBER(18,2),
      CONTRACT_START_DATE   DATE,
      CONTRACT_END_DATE     DATE,
      EFFECTIVE_START_DATE  DATE,
      EFFECTIVE_END_DATE    DATE,
      STATUS                VARCHAR2(20)       DEFAULT 'Draft' NOT NULL,
      VERSION_NO            NUMBER             DEFAULT 1 NOT NULL,
      SUBMITTED_BY          VARCHAR2(100),
      SUBMITTED_ON          TIMESTAMP,
      L1_APPROVED_BY        VARCHAR2(100),
      L1_APPROVED_ON        TIMESTAMP,
      L2_APPROVED_BY        VARCHAR2(100),
      L2_APPROVED_ON        TIMESTAMP,
      CANCELLED_BY          VARCHAR2(100),
      CANCELLED_ON          TIMESTAMP,
      REJECTION_REASON      VARCHAR2(500 CHAR),
      CREATED_BY            VARCHAR2(100)      NOT NULL,
      CREATED_ON            TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY            VARCHAR2(100),
      UPDATED_ON            TIMESTAMP,
      CONSTRAINT chk_oc_rc_status CHECK (status IN
        ('Draft','PendingL1','PendingL2','Approved','Rejected','Cancelled')),
      CONSTRAINT chk_oc_rc_rev_model CHECK (revenue_model IN
        ('Volume','Labor / T&M','Capacity','Milestone')),
      CONSTRAINT chk_oc_rc_uom CHECK (uom IS NULL OR uom IN
        ('Hourly','Daily','Weekly','Fortnightly','Monthly','Yearly')),
      CONSTRAINT chk_oc_rc_contract_dates CHECK (contract_end_date IS NULL
                                               OR contract_end_date > contract_start_date),
      CONSTRAINT chk_oc_rc_eff_dates CHECK (effective_end_date IS NULL
                                          OR effective_end_date > effective_start_date),
      CONSTRAINT fk_oc_rc_client FOREIGN KEY (client_id)
        REFERENCES oc_customer(customer_id),
      CONSTRAINT fk_oc_rc_currency FOREIGN KEY (currency_code)
        REFERENCES oc_currency(currency_code)
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rc_client ON oc_rate_card(client_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rc_status ON oc_rate_card(status)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rc_opp ON oc_rate_card(opportunity_name)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rc_model ON oc_rate_card(revenue_model)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

-- Sequence + trigger for human-readable RC-YYYY-NNNNNN
BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_oc_rate_card_num START WITH 100001 INCREMENT BY 1 NOCACHE';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_oc_rc_number
BEFORE INSERT ON oc_rate_card
FOR EACH ROW
BEGIN
  IF :NEW.rate_card_number IS NULL THEN
    :NEW.rate_card_number :=
      'RC-' || TO_CHAR(SYSDATE,'YYYY') || '-' || seq_oc_rate_card_num.NEXTVAL;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/3] OC_RATE_CARD_APPROVAL — workflow audit trail
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rate_card_approval (
      APPROVAL_ID   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID  NUMBER             NOT NULL,
      ACTION        VARCHAR2(20 CHAR)  NOT NULL,
      PREV_STATUS   VARCHAR2(20),
      NEW_STATUS    VARCHAR2(20),
      PERFORMED_BY  VARCHAR2(100)      NOT NULL,
      PERFORMED_ON  TIMESTAMP          DEFAULT SYSTIMESTAMP,
      COMMENTS      VARCHAR2(1000 CHAR),
      CONSTRAINT fk_oc_rca_hdr FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_rca_action CHECK (action IN
        ('Submit','ApproveL1','ApproveL2','Reject','Cancel','Copy','Edit'))
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rca_hdr ON oc_rate_card_approval(rate_card_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/


PROMPT ============================================================
PROMPT [3/3] OC_RATE_CARD_HISTORY — version snapshot on approval
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rate_card_history (
      HISTORY_ID    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID  NUMBER             NOT NULL,
      VERSION_NO    NUMBER             NOT NULL,
      SNAPSHOT_JSON CLOB,
      CREATED_BY    VARCHAR2(100)      NOT NULL,
      CREATED_ON    TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      CONSTRAINT fk_oc_rch_hdr FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rch_hdr ON oc_rate_card_history(rate_card_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/


PROMPT >> core/02_rate_card_header.sql complete.
PROMPT >> Tables: OC_RATE_CARD, OC_RATE_CARD_APPROVAL, OC_RATE_CARD_HISTORY

-- ============================================================
-- SOURCE: core/03_revenue_tables.sql
-- ============================================================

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

-- ============================================================
-- SOURCE: core/06_auth.sql  [DDL only: CREATE TABLE oc_users, oc_sessions, oc_invites]
-- ============================================================

CREATE TABLE oc_users (
  USER_ID        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  EMAIL          VARCHAR2(255)  NOT NULL,
  PASSWORD_HASH  VARCHAR2(128),
  FULL_NAME      VARCHAR2(200)  NOT NULL,
  ROLE           VARCHAR2(50)   DEFAULT 'PM' NOT NULL,
  STATUS         VARCHAR2(20)   DEFAULT 'Invited' NOT NULL,
  CREATED_ON     TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT uk_oc_users_email UNIQUE (email),
  CONSTRAINT chk_oc_users_role   CHECK (role IN ('Admin','PM','PMO','Rate Card Approver','Finance')),
  CONSTRAINT chk_oc_users_status CHECK (status IN ('Active','Inactive','Invited'))
);

CREATE TABLE oc_sessions (
  SESSION_ID  NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  USER_ID     NUMBER         NOT NULL,
  TOKEN       VARCHAR2(64)   NOT NULL,
  CREATED_ON  TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  EXPIRES_ON  TIMESTAMP      NOT NULL,
  CONSTRAINT uk_oc_sessions_token UNIQUE (token),
  CONSTRAINT fk_oc_sessions_user  FOREIGN KEY (user_id) REFERENCES oc_users(user_id)
);

CREATE TABLE oc_invites (
  INVITE_ID     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  USER_ID       NUMBER         NOT NULL,
  INVITE_TOKEN  VARCHAR2(64)   NOT NULL,
  CREATED_ON    TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  EXPIRES_ON    TIMESTAMP      NOT NULL,
  USED          CHAR(1)        DEFAULT 'N',
  CONSTRAINT uk_oc_invites_token UNIQUE (invite_token),
  CONSTRAINT fk_oc_invites_user  FOREIGN KEY (user_id) REFERENCES oc_users(user_id),
  CONSTRAINT chk_oc_invites_used CHECK (used IN ('Y','N'))
);

-- token columns already indexed by their UNIQUE constraints above

-- ============================================================
-- SOURCE: core/08_date_format.sql  [CREATE TABLE oc_date_format only]
-- ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_date_format (
      FORMAT_ID      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      FORMAT_KEY     VARCHAR2(50  CHAR) NOT NULL,
      FORMAT_LABEL   VARCHAR2(100 CHAR) NOT NULL,
      FORMAT_DISPLAY VARCHAR2(100 CHAR),
      IS_ACTIVE      VARCHAR2(1)        DEFAULT 'N' NOT NULL,
      CREATED_BY     VARCHAR2(100)      NOT NULL,
      CREATED_ON     TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      CONSTRAINT uk_oc_df_key    UNIQUE (format_key),
      CONSTRAINT chk_oc_df_active CHECK (is_active IN ('Y','N'))
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_date_format.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_date_format already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/

-- ============================================================
-- SOURCE: models/volume/01_tables.sql
-- ============================================================

--==============================================================
-- models/volume/01_tables.sql
-- O2C Platform — Volume Billing Model Tables
--
-- Creates:
--   OC_RC_VOL_LINE          — rate card lines (item/unit/rate-type)
--   OC_RC_VOL_SLAB          — volume slabs (Slab Incr/Bulk)
--   OC_RC_VOL_TIER          — ARC/RRC deadband tiers
--   OC_RC_VOL_LINE_LOCATION — multi-select locations per line (FK -> OC_COUNTRY)
--
-- Also adds the deferred FK:
--   OC_REVENUE_CALC_LINE.rate_card_line_id → OC_RC_VOL_LINE(line_id)
--
-- Final state from legacy: 02, patches 14, 21, 30, 36.
-- Idempotent. Depends on: core/01-03.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/4] OC_RC_VOL_LINE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_vol_line (
      LINE_ID              NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID         NUMBER             NOT NULL,
      LINE_NO              NUMBER             NOT NULL,
      ITEM_ID              NUMBER             NOT NULL,
      UNIT_ID              NUMBER             NOT NULL,
      RATE_TYPE            VARCHAR2(30  CHAR) NOT NULL,
      RATE                 NUMBER(18,4),
      FIXED_AMOUNT         NUMBER(18,4),
      MBG_APPLICABLE       VARCHAR2(3)        DEFAULT 'No' NOT NULL,
      MBG_AMOUNT           NUMBER(18,4),
      DEADBAND_APPLICABLE  VARCHAR2(3)        DEFAULT 'No' NOT NULL,
      DEADBAND_TYPE        VARCHAR2(30  CHAR),
      BASELINE_VOLUME      NUMBER(18,4),
      UPSIDE_PCT           NUMBER(5,2),
      DOWNSIDE_PCT         NUMBER(5,2),
      ARC_UNIT_RATE        NUMBER(18,4),
      RRC_UNIT_RATE        NUMBER(18,4),
      REVENUE_CALC_FROM    VARCHAR2(30  CHAR),
      QUARTERLY_ADHOC      VARCHAR2(3)        DEFAULT 'No',
      EFFECTIVE_START_DATE DATE,
      EFFECTIVE_END_DATE   DATE,
      LOCATION             VARCHAR2(1000 CHAR),                  -- comma-joined country names
      CREATED_BY           VARCHAR2(100)      NOT NULL,
      CREATED_ON           TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY           VARCHAR2(100),
      UPDATED_ON           TIMESTAMP,
      CONSTRAINT fk_oc_rcl_hdr  FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_rcl_item FOREIGN KEY (item_id)
        REFERENCES oc_catalogue_item(item_id),
      CONSTRAINT fk_oc_rcl_unit FOREIGN KEY (unit_id)
        REFERENCES oc_catalogue_unit(unit_id),
      CONSTRAINT chk_oc_rcl_rate_type CHECK (rate_type IN
        ('Flat','Slab Incremental','Slab Bulk','Fixed Amount')),
      CONSTRAINT chk_oc_rcl_mbg_flag  CHECK (mbg_applicable     IN ('Yes','No')),
      CONSTRAINT chk_oc_rcl_db_flag   CHECK (deadband_applicable IN ('Yes','No')),
      CONSTRAINT chk_oc_rcl_db_type   CHECK (deadband_type IS NULL OR deadband_type IN
        ('Flat','Tier Based','Tier Range Based')),
      CONSTRAINT chk_oc_rcl_mbg_amt   CHECK (mbg_applicable = 'No' OR mbg_amount > 0),
      CONSTRAINT chk_oc_rcl_db_slab   CHECK (
        deadband_applicable = 'No'
        OR rate_type NOT IN ('Slab Incremental','Slab Bulk')),
      CONSTRAINT chk_oc_rcl_db_fields CHECK (
        deadband_applicable = 'No'
        OR (deadband_type IS NOT NULL AND baseline_volume > 0
            AND upside_pct > 0 AND downside_pct > 0)),
      CONSTRAINT chk_oc_rcl_qa_flag   CHECK (quarterly_adhoc IS NULL
        OR quarterly_adhoc IN ('Yes','No')),
      CONSTRAINT chk_oc_rcl_rev_from  CHECK (revenue_calc_from IS NULL
        OR revenue_calc_from IN ('Baseline Volume','Deadband Volume'))
    )]';
  EXECUTE IMMEDIATE
    'CREATE UNIQUE INDEX uk_oc_rcl_lineno ON oc_rc_vol_line(rate_card_id, line_no)';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_rcl_item ON oc_rc_vol_line(item_id)';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_rcl_unit ON oc_rc_vol_line(unit_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_vol_line.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_vol_line already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/4] OC_RC_VOL_SLAB
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_vol_slab (
      SLAB_ID      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      LINE_ID      NUMBER        NOT NULL,
      SLAB_NO      NUMBER        NOT NULL,
      VOLUME_FROM  NUMBER(18,4)  NOT NULL,
      VOLUME_TO    NUMBER(18,4),
      SLAB_RATE    NUMBER(18,4)  NOT NULL,
      CREATED_BY   VARCHAR2(100) NOT NULL,
      CREATED_ON   TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY   VARCHAR2(100),
      UPDATED_ON   TIMESTAMP,
      CONSTRAINT fk_oc_slab_line FOREIGN KEY (line_id)
        REFERENCES oc_rc_vol_line(line_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_slab_range
        CHECK (volume_to IS NULL OR volume_to > volume_from)
    )]';
  EXECUTE IMMEDIATE
    'CREATE UNIQUE INDEX uk_oc_slab_no ON oc_rc_vol_slab(line_id, slab_no)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_vol_slab.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_vol_slab already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [3/4] OC_RC_VOL_TIER
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_vol_tier (
      TIER_ID               NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      LINE_ID               NUMBER        NOT NULL,
      DIRECTION             VARCHAR2(3)   NOT NULL,
      TIER_NO               NUMBER        NOT NULL,
      TIER_LABEL            VARCHAR2(30 CHAR)  NOT NULL,
      UNIT_RATE_CHANGE_PCT  NUMBER(6,2)   NOT NULL,
      TIER_UNIT_RATE        NUMBER(18,4),
      TIER_AMOUNT           NUMBER(18,4),
      VOLUME_FROM           NUMBER(18,4),
      VOLUME_TO             NUMBER(18,4),
      CREATED_BY            VARCHAR2(100) NOT NULL,
      CREATED_ON            TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY            VARCHAR2(100),
      UPDATED_ON            TIMESTAMP,
      CONSTRAINT fk_oc_tier_line FOREIGN KEY (line_id)
        REFERENCES oc_rc_vol_line(line_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_tier_dir CHECK (direction IN ('ARC','RRC'))
    )]';
  EXECUTE IMMEDIATE
    'CREATE UNIQUE INDEX uk_oc_tier_no ON oc_rc_vol_tier(line_id, direction, tier_no)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_vol_tier.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_vol_tier already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [4/5] OC_RC_VOL_LINE_LOCATION — multi-select locations per line
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_vol_line_location (
      LINE_LOCATION_ID NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      LINE_ID          NUMBER        NOT NULL,
      COUNTRY_ID       NUMBER        NOT NULL,
      CREATED_BY       VARCHAR2(100) NOT NULL,
      CREATED_ON       TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
      CONSTRAINT fk_oc_rcll_line    FOREIGN KEY (line_id)
        REFERENCES oc_rc_vol_line(line_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_rcll_country FOREIGN KEY (country_id)
        REFERENCES oc_country(country_id)
    )]';
  EXECUTE IMMEDIATE
    'CREATE UNIQUE INDEX uk_oc_rcll_line_ctry ON oc_rc_vol_line_location(line_id, country_id)';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_rcll_country ON oc_rc_vol_line_location(country_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_vol_line_location.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_vol_line_location already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [5/5] Deferred FK: OC_REVENUE_CALC_LINE → OC_RC_VOL_LINE
PROMPT ============================================================

-- rate_card_line_id in core/03 has no FK (model tables didn't exist yet).
-- Vol model is the first to define a line table so we add it here.
BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_revenue_calc_line
      ADD CONSTRAINT fk_oc_rcline_volline
          FOREIGN KEY (rate_card_line_id)
          REFERENCES oc_rc_vol_line(line_id)]';
  DBMS_OUTPUT.PUT_LINE('Added FK fk_oc_rcline_volline.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('FK fk_oc_rcline_volline already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> models/volume/01_tables.sql complete.

-- ============================================================
-- SOURCE: models/tm/01_role_catalogue.sql
-- ============================================================

--==============================================================
-- models/tm/01_role_catalogue.sql
-- O2C Platform — T&M Role Catalogue
--
-- Creates: OC_ROLE_CATALOGUE
--   Client-specific role definitions used on T&M rate cards.
--   Stores role name and band/grade — no country, no pricing.
--   Pricing (UOM + bill rate) lives on OC_RC_LABOR_LINE.
--
-- Idempotent. Depends on: core/01_master_tables (OC_CUSTOMER).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] OC_ROLE_CATALOGUE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_role_catalogue (
      ROLE_ID      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      CUSTOMER_ID  NUMBER             NOT NULL,
      ROLE_NAME    VARCHAR2(200 CHAR) NOT NULL,
      BAND_GRADE   VARCHAR2(100 CHAR),
      COUNTRY      VARCHAR2(50  CHAR),
      SKILL_TAGS   VARCHAR2(500 CHAR),
      DESCRIPTION  VARCHAR2(1000 CHAR),
      STATUS       VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY   VARCHAR2(100)      NOT NULL,
      CREATED_ON   TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY   VARCHAR2(100),
      UPDATED_ON   TIMESTAMP,
      CONSTRAINT fk_oc_rc_cust      FOREIGN KEY (customer_id)
        REFERENCES oc_customer(customer_id),
      CONSTRAINT fk_oc_rcat_country FOREIGN KEY (country)
        REFERENCES oc_country(country_name),
      CONSTRAINT chk_oc_rcat_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT uk_oc_rc_role      UNIQUE (customer_id, role_name, band_grade)
    )]';
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rc_cust ON oc_role_catalogue(customer_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_role_catalogue.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_role_catalogue already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> models/tm/01_role_catalogue.sql complete.

-- ============================================================
-- SOURCE: models/tm/02_billable_hours.sql  [CREATE TABLE only]
-- ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_billable_hours (
      BH_ID          NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      COUNTRY        VARCHAR2(50 CHAR)  NOT NULL,
      UOM            VARCHAR2(30 CHAR)  NOT NULL,
      BILLABLE_HOURS NUMBER(8,4)        NOT NULL,
      EFFECTIVE_FROM DATE               DEFAULT DATE '2020-01-01' NOT NULL,
      EFFECTIVE_TO   DATE,
      STATUS         VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY     VARCHAR2(100)      NOT NULL,
      CREATED_ON     TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY     VARCHAR2(100),
      UPDATED_ON     TIMESTAMP,
      CONSTRAINT fk_oc_bh_country  FOREIGN KEY (country)
        REFERENCES oc_country(country_name),
      CONSTRAINT chk_oc_bh_uom    CHECK (uom IN
        ('Hourly','Daily','Weekly','Fortnightly','Monthly','Yearly')),
      CONSTRAINT chk_oc_bh_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT chk_oc_bh_hours  CHECK (billable_hours > 0),
      CONSTRAINT uk_oc_bh         UNIQUE (country, uom, effective_from)
    )]';
  DBMS_OUTPUT.PUT_LINE('Created oc_billable_hours.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_billable_hours already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/

-- ============================================================
-- SOURCE: models/tm/03_labor_lines.sql
-- ============================================================

--==============================================================
-- models/tm/03_labor_lines.sql
-- O2C Platform — T&M Labor Line Table (redesigned)
--
-- Replaces legacy oc_rc_labor_line (item_id + country + rate).
-- New design: role-catalogue-based, UOM-aware, per-hour rate.
--
-- Creates: OC_RC_LABOR_LINE
--   One row per role per country per RC.
--   BILL_RATE_PER_HOUR = UOM_BILL_RATE / billable_hours(country, uom).
--
-- Idempotent. Depends on: core/02, models/tm/01, models/tm/02.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] OC_RC_LABOR_LINE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_labor_line (
      LINE_ID              NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID         NUMBER             NOT NULL,
      LINE_NO              NUMBER             NOT NULL,
      ROLE_CATALOGUE_ID    NUMBER             NOT NULL,
      ROLE_NAME            VARCHAR2(200 CHAR) NOT NULL,
      BAND_GRADE           VARCHAR2(100 CHAR),
      COUNTRY              VARCHAR2(50  CHAR) NOT NULL,
      UOM                  VARCHAR2(30  CHAR) NOT NULL,
      UOM_BILL_RATE        NUMBER(18,4)       NOT NULL,
      BILL_RATE_PER_HOUR   NUMBER(18,4),
      EFFECTIVE_START_DATE DATE,
      EFFECTIVE_END_DATE   DATE,
      CREATED_BY           VARCHAR2(100)      NOT NULL,
      CREATED_ON           TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY           VARCHAR2(100),
      UPDATED_ON           TIMESTAMP,
      CONSTRAINT fk_oc_lbl_hdr     FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_lbl_role    FOREIGN KEY (role_catalogue_id)
        REFERENCES oc_role_catalogue(role_id),
      CONSTRAINT fk_oc_lbl_country FOREIGN KEY (country)
        REFERENCES oc_country(country_name),
      CONSTRAINT chk_oc_lbl_uom    CHECK (uom IN
        ('Hourly','Daily','Weekly','Fortnightly','Monthly','Yearly')),
      CONSTRAINT chk_oc_lbl_rate   CHECK (uom_bill_rate > 0)
    )]';
  EXECUTE IMMEDIATE
    'CREATE UNIQUE INDEX uk_oc_lbl_lineno ON oc_rc_labor_line(rate_card_id, line_no)';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_lbl_role ON oc_rc_labor_line(role_catalogue_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_labor_line.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_labor_line already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> models/tm/03_labor_lines.sql complete.

-- ============================================================
-- SOURCE: models/tm/04_additional_info.sql
-- ============================================================

--==============================================================
-- models/tm/04_additional_info.sql
-- O2C Platform — T&M Additional Info Tables
--
-- Creates:
--   OC_RC_TM_INFO      — one per T&M RC (scope, SLA, notes)
--   OC_RC_TM_COLA      — per country per period COLA escalation
--   OC_RC_TM_DISCOUNT  — volume discount slabs
--
-- Idempotent. Depends on: core/02, models/tm/03.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] OC_RC_TM_INFO
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_tm_info (
      INFO_ID             NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID        NUMBER              NOT NULL,
      SCOPE_OF_WORK       VARCHAR2(4000 CHAR),
      SLA_TERMS           VARCHAR2(4000 CHAR),
      PAYMENT_TERMS       VARCHAR2(500  CHAR),
      NOTICE_PERIOD_DAYS  NUMBER(5),
      GOVERNING_LAW       VARCHAR2(200  CHAR),
      NOTES               VARCHAR2(4000 CHAR),
      CREATED_BY          VARCHAR2(100)       NOT NULL,
      CREATED_ON          TIMESTAMP           DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY          VARCHAR2(100),
      UPDATED_ON          TIMESTAMP,
      CONSTRAINT fk_oc_tmi_hdr FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT uk_oc_tmi_rc  UNIQUE (rate_card_id)
    )]';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_tm_info.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_tm_info already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/3] OC_RC_TM_COLA
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_tm_cola (
      COLA_ID       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID  NUMBER             NOT NULL,
      COUNTRY       VARCHAR2(50  CHAR) NOT NULL,
      COLA_PCT      NUMBER(6,3)        NOT NULL,
      EFFECTIVE_FROM DATE              NOT NULL,
      EFFECTIVE_TO   DATE,
      NOTES         VARCHAR2(1000 CHAR),
      CREATED_BY    VARCHAR2(100)      NOT NULL,
      CREATED_ON    TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY    VARCHAR2(100),
      UPDATED_ON    TIMESTAMP,
      CONSTRAINT fk_oc_cola_hdr     FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_cola_country FOREIGN KEY (country)
        REFERENCES oc_country(country_name),
      CONSTRAINT chk_oc_cola_pct    CHECK (cola_pct >= 0),
      CONSTRAINT chk_oc_cola_dates  CHECK (effective_to IS NULL
                                        OR effective_to > effective_from),
      CONSTRAINT uk_oc_cola         UNIQUE (rate_card_id, country, effective_from)
    )]';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_cola_rc ON oc_rc_tm_cola(rate_card_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_tm_cola.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_tm_cola already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [3/3] OC_RC_TM_DISCOUNT
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_tm_discount (
      DISCOUNT_ID   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID  NUMBER       NOT NULL,
      SLAB_NO       NUMBER       NOT NULL,
      HOURS_FROM    NUMBER(10,2) NOT NULL,
      HOURS_TO      NUMBER(10,2),
      DISCOUNT_PCT  NUMBER(6,3)  NOT NULL,
      CREATED_BY    VARCHAR2(100) NOT NULL,
      CREATED_ON    TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY    VARCHAR2(100),
      UPDATED_ON    TIMESTAMP,
      CONSTRAINT fk_oc_disc_hdr   FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_disc_pct  CHECK (discount_pct >= 0 AND discount_pct <= 100),
      CONSTRAINT chk_oc_disc_hrs  CHECK (hours_to IS NULL OR hours_to > hours_from),
      CONSTRAINT uk_oc_disc_slab  UNIQUE (rate_card_id, slab_no)
    )]';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_disc_rc ON oc_rc_tm_discount(rate_card_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_tm_discount.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_tm_discount already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> models/tm/04_additional_info.sql complete.

-- ============================================================
-- SOURCE: models/tm/05_restructure_additional_info.sql  [CREATE TABLE blocks only (oc_rc_info, oc_rc_cola, oc_rc_discount)]
-- ============================================================

PROMPT ============================================================
PROMPT [1/3] OC_RC_INFO
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_info (
      INFO_ID                   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID              NUMBER         NOT NULL,
      -- Flat Discount
      FLAT_DISCOUNT_ONSITE      NUMBER(6,3),
      FLAT_DISCOUNT_OFFSHORE    NUMBER(6,3),
      -- Volume Discount
      VOL_DISCOUNT_APPLICABLE   VARCHAR2(3)    DEFAULT 'No'  NOT NULL,
      DISCOUNT_FREQUENCY        VARCHAR2(20),
      VOL_DISCOUNT_TYPE         VARCHAR2(30)   DEFAULT 'Flat Rate',
      VOL_FLAT_DISCOUNT         NUMBER(6,3),
      -- Capped Hours
      CAPPED_HOURS_ONSITE       NUMBER(10,2),
      CAPPED_HOURS_OFFSHORE     NUMBER(10,2),
      -- Billing Cap (one per RC, period driven by UOM)
      BILLING_CAP_PERIOD        VARCHAR2(20),
      BILLING_CAP_DAY_AMT       NUMBER(18,4),
      BILLING_CAP_WEEK_AMT      NUMBER(18,4),
      BILLING_CAP_FORTNIGHT_AMT NUMBER(18,4),
      BILLING_CAP_MONTH_AMT     NUMBER(18,4),
      BILLING_CAP_YEAR_AMT      NUMBER(18,4),
      -- Allowances
      OVERTIME_APPLICABLE       VARCHAR2(3)    DEFAULT 'No'  NOT NULL,
      SHIFT_APPLICABLE          VARCHAR2(3)    DEFAULT 'No'  NOT NULL,
      LEAVE_LOSS_COVERAGE       VARCHAR2(3)    DEFAULT 'No'  NOT NULL,
      -- Audit
      CREATED_BY                VARCHAR2(100)  NOT NULL,
      CREATED_ON                TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY                VARCHAR2(100),
      UPDATED_ON                TIMESTAMP,
      CONSTRAINT fk_oc_rci_hdr   FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT uk_oc_rci_rc    UNIQUE (rate_card_id),
      CONSTRAINT chk_oc_rci_vda  CHECK (vol_discount_applicable IN ('Yes','No')),
      CONSTRAINT chk_oc_rci_df   CHECK (discount_frequency IN ('Quarterly','Half-yearly','Yearly')),
      CONSTRAINT chk_oc_rci_vdt  CHECK (vol_discount_type IN ('Flat Rate','Slab Incremental','Slab Bulk')),
      CONSTRAINT chk_oc_rci_bcp  CHECK (billing_cap_period IN ('Day','Week','Fortnight','Month','Year')),
      CONSTRAINT chk_oc_rci_ot   CHECK (overtime_applicable IN ('Yes','No')),
      CONSTRAINT chk_oc_rci_sh   CHECK (shift_applicable IN ('Yes','No')),
      CONSTRAINT chk_oc_rci_llc  CHECK (leave_loss_coverage IN ('Yes','No'))
    )]';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_info.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_info already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/3] OC_RC_COLA
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_cola (
      COLA_ID       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID  NUMBER             NOT NULL,
      COUNTRY       VARCHAR2(50  CHAR) NOT NULL,
      COLA_PCT      NUMBER(6,3)        NOT NULL,
      DESCRIPTION   VARCHAR2(500 CHAR),
      FROM_DATE     DATE               NOT NULL,
      TO_DATE       DATE,
      CREATED_BY    VARCHAR2(100)      NOT NULL,
      CREATED_ON    TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY    VARCHAR2(100),
      UPDATED_ON    TIMESTAMP,
      CONSTRAINT fk_oc_cola2_hdr  FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_cola2_pct CHECK (cola_pct >= 0),
      CONSTRAINT chk_oc_cola2_dt  CHECK (to_date IS NULL OR to_date > from_date)
    )]';
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_cola2_rc ON oc_rc_cola(rate_card_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_cola.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_cola already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [3/3] OC_RC_DISCOUNT
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_discount (
      DISCOUNT_ID   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID  NUMBER        NOT NULL,
      SLAB_NO       NUMBER        NOT NULL,
      REVENUE_FROM  NUMBER(18,4)  NOT NULL,
      REVENUE_TO    NUMBER(18,4),
      DISCOUNT_PCT  NUMBER(6,3)   NOT NULL,
      CREATED_BY    VARCHAR2(100) NOT NULL,
      CREATED_ON    TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY    VARCHAR2(100),
      UPDATED_ON    TIMESTAMP,
      CONSTRAINT fk_oc_disc2_hdr  FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_disc2_pct CHECK (discount_pct >= 0 AND discount_pct <= 100),
      CONSTRAINT chk_oc_disc2_rev CHECK (revenue_to IS NULL OR revenue_to > revenue_from),
      CONSTRAINT uk_oc_disc2_slab UNIQUE (rate_card_id, slab_no)
    )]';
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_disc2_rc ON oc_rc_discount(rate_card_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_discount.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_discount already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/

-- ============================================================
-- SOURCE: models/tm/06_uom_billable_per_rc.sql
-- ============================================================

--==============================================================
-- models/tm/06_uom_billable_per_rc.sql
-- O2C Platform — Per-RC UOM Billable Hours
--
-- Creates: OC_RC_UOM_BILLABLE
--   One row per (rate_card_id, country).
--   Stores the billable hours for the UOM declared on the
--   parent rate card header (oc_rate_card.uom).
--   Used by the T&M calc engine to convert UOM bill rates
--   into a per-hour equivalent.
--
-- Assumption: all labor lines on a T&M rate card share the
--   same UOM as the rate card header. Mixed-UOM rate cards
--   are treated as invalid business data (deferred to a
--   future data-model trench if required).
--
-- Idempotent. Depends on: core/01_master_tables (oc_country),
--                         core/02_rate_card_header (oc_rate_card)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] OC_RC_UOM_BILLABLE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_uom_billable (
      UOM_BILLABLE_ID  NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID     NUMBER            NOT NULL,
      COUNTRY          VARCHAR2(50 CHAR) NOT NULL,
      BILLABLE_HOURS   NUMBER(10,4)      NOT NULL,
      CREATED_BY       VARCHAR2(100)     NOT NULL,
      CREATED_ON       TIMESTAMP         DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY       VARCHAR2(100),
      UPDATED_ON       TIMESTAMP,
      CONSTRAINT fk_oc_rub_hdr        FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_rub_country    FOREIGN KEY (country)
        REFERENCES oc_country(country_name),
      CONSTRAINT uk_oc_rub_rc_country UNIQUE (rate_card_id, country),
      CONSTRAINT chk_oc_rub_hours     CHECK (billable_hours > 0)
    )]';
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rub_rc ON oc_rc_uom_billable(rate_card_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_uom_billable.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_uom_billable already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> models/tm/06_uom_billable_per_rc.sql complete.
PROMPT >> Table: OC_RC_UOM_BILLABLE
PROMPT >> ORDS endpoints (/oc/ratecards/:id/billable-hours) defined in models/volume/02_ords.sql

-- ============================================================
-- SOURCE: models/milestone/01_tables.sql
-- ============================================================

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

-- ============================================================
-- SOURCE: models/estimation/01_master_tables.sql  [CREATE TABLE blocks only]
-- ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_corp_role_master (
      ROLE_ID          NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ROLE_CODE        VARCHAR2(20  CHAR) NOT NULL,
      ROLE_NAME        VARCHAR2(200 CHAR) NOT NULL,
      GRADE            VARCHAR2(50  CHAR) NOT NULL,
      SKILLS           VARCHAR2(500 CHAR),
      SKILL_COMPLEXITY VARCHAR2(20  CHAR),
      STATUS           VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY       VARCHAR2(100)      NOT NULL,
      CREATED_ON       TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY       VARCHAR2(100),
      UPDATED_ON       TIMESTAMP,
      CONSTRAINT chk_oc_crm_status  CHECK (status IN ('Active','Inactive')),
      CONSTRAINT chk_oc_crm_complex CHECK (skill_complexity IS NULL
        OR skill_complexity IN ('Basic','Intermediate','Advanced')),
      CONSTRAINT uk_oc_crm_code     UNIQUE (role_code),
      CONSTRAINT uk_oc_crm_name     UNIQUE (role_name, grade)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_corp_role_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_corp_role_master already exists — skipped.');
  ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [2/3] OC_CORP_RATE_MASTER
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_corp_rate_master (
      RATE_ID              NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ROLE_ID              NUMBER             NOT NULL,
      COUNTRY_ID           NUMBER             NOT NULL,
      CURRENCY_CODE        VARCHAR2(10  CHAR) NOT NULL,
      COST_PER_MONTH       NUMBER(18,4)       NOT NULL,
      COST_PER_HR          NUMBER(18,4)       NOT NULL,
      MARGIN_PCT           NUMBER(5,2),
      REVENUE_RATE_PER_HR  NUMBER(18,4),
      EFFECTIVE_START_DATE DATE               NOT NULL,
      EFFECTIVE_END_DATE   DATE,
      STATUS               VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY           VARCHAR2(100)      NOT NULL,
      CREATED_ON           TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY           VARCHAR2(100),
      UPDATED_ON           TIMESTAMP,
      CONSTRAINT fk_oc_crat_role    FOREIGN KEY (role_id)
        REFERENCES oc_corp_role_master(role_id),
      CONSTRAINT fk_oc_crat_country FOREIGN KEY (country_id)
        REFERENCES oc_country(country_id),
      CONSTRAINT fk_oc_crat_ccy     FOREIGN KEY (currency_code)
        REFERENCES oc_currency(currency_code),
      CONSTRAINT chk_oc_crat_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT chk_oc_crat_cost   CHECK (cost_per_month > 0 AND cost_per_hr > 0),
      CONSTRAINT chk_oc_crat_dates  CHECK (effective_end_date IS NULL
        OR effective_end_date > effective_start_date),
      CONSTRAINT uk_oc_crat_key     UNIQUE (role_id, country_id, effective_start_date)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_corp_rate_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_corp_rate_master already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_crat_role    ON oc_corp_rate_master(role_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_crat_country ON oc_corp_rate_master(country_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [3/3] OC_EST_COST_TYPE — LOV + seed data
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_cost_type (
      COST_TYPE_ID  NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      CATEGORY      VARCHAR2(50  CHAR) NOT NULL,
      TYPE_NAME     VARCHAR2(100 CHAR) NOT NULL,
      STATUS        VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY    VARCHAR2(100)      NOT NULL,
      CREATED_ON    TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      CONSTRAINT chk_oc_ect_cat    CHECK (category IN
        ('Other Cost - Labor','Other Cost Non-Labor','Other Revenue')),
      CONSTRAINT chk_oc_ect_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT uk_oc_ect_name    UNIQUE (category, type_name)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_est_cost_type.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_cost_type already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

-- ============================================================
-- SOURCE: models/estimation/02_estimation_header.sql
-- ============================================================

--==============================================================
-- models/estimation/02_estimation_header.sql
-- O2C Platform — Estimation: Header + Approval + History
--
-- Creates:
--   OC_ESTIMATION          — estimation header (mirrors OC_RATE_CARD pattern)
--   OC_ESTIMATION_APPROVAL — workflow audit trail
--   OC_ESTIMATION_HISTORY  — JSON snapshots on approval
--   seq_oc_estimation_num  — sequence for EST-YYYY-NNNNNN numbers
--   trg_oc_est_number      — trigger to auto-populate ESTIMATION_NUMBER
--
-- Versioning: V0.001 (first draft) → copy → V0.002... → V1.000 (first approval)
--             → copy → V1.001 → V2.000 (second approval) etc.
--
-- Idempotent. Depends on: core/01_master_tables, core/02_rate_card_header,
--                         models/estimation/01_master_tables
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] OC_ESTIMATION — header
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_estimation (
      ESTIMATION_ID         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ESTIMATION_NUMBER     VARCHAR2(40  CHAR),
      ESTIMATION_NAME       VARCHAR2(200 CHAR) NOT NULL,
      CLIENT_ID             NUMBER             NOT NULL,
      OPPORTUNITY_NAME      VARCHAR2(200 CHAR) NOT NULL,
      OPPORTUNITY_ID        VARCHAR2(50  CHAR),
      CONTRACT_NUMBER       VARCHAR2(40  CHAR),
      PROJECT_ID            NUMBER,
      MODEL                 VARCHAR2(30  CHAR) NOT NULL,
      CURRENCY_CODE         VARCHAR2(10  CHAR) NOT NULL,
      RATE_CARD_ID          NUMBER,
      START_DATE            DATE               NOT NULL,
      END_DATE              DATE               NOT NULL,
      TRANSITION_END_DATE   DATE,
      VERSION_NO            VARCHAR2(10  CHAR) DEFAULT 'V0.001' NOT NULL,
      IS_LATEST             CHAR(1)            DEFAULT 'Y'      NOT NULL,
      PARENT_ESTIMATION_ID  NUMBER,
      STATUS                VARCHAR2(20)       DEFAULT 'Draft'  NOT NULL,
      SUBMITTED_BY          VARCHAR2(100),
      SUBMITTED_ON          TIMESTAMP,
      L1_APPROVED_BY        VARCHAR2(100),
      L1_APPROVED_ON        TIMESTAMP,
      L2_APPROVED_BY        VARCHAR2(100),
      L2_APPROVED_ON        TIMESTAMP,
      CANCELLED_BY          VARCHAR2(100),
      CANCELLED_ON          TIMESTAMP,
      REJECTION_REASON      VARCHAR2(500 CHAR),
      NOTES                 VARCHAR2(4000 CHAR),
      CREATED_BY            VARCHAR2(100)      NOT NULL,
      CREATED_ON            TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY            VARCHAR2(100),
      UPDATED_ON            TIMESTAMP,
      CONSTRAINT fk_oc_est_client   FOREIGN KEY (client_id)
        REFERENCES oc_customer(customer_id),
      CONSTRAINT fk_oc_est_ccy      FOREIGN KEY (currency_code)
        REFERENCES oc_currency(currency_code),
      CONSTRAINT fk_oc_est_rc       FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id),
      CONSTRAINT fk_oc_est_parent   FOREIGN KEY (parent_estimation_id)
        REFERENCES oc_estimation(estimation_id),
      CONSTRAINT chk_oc_est_model   CHECK (model IN
        ('Volume','Labor / T&M','Capacity','Milestone')),
      CONSTRAINT chk_oc_est_status  CHECK (status IN
        ('Draft','PendingL1','PendingL2','Approved','Rejected','Cancelled')),
      CONSTRAINT chk_oc_est_latest  CHECK (is_latest IN ('Y','N')),
      CONSTRAINT chk_oc_est_dates   CHECK (end_date >= start_date),
      CONSTRAINT chk_oc_est_trans   CHECK (transition_end_date IS NULL
        OR (transition_end_date > start_date AND transition_end_date <= end_date))
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_estimation.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_estimation already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_est_client ON oc_estimation(client_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_est_status ON oc_estimation(status)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_est_model ON oc_estimation(model)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_est_parent ON oc_estimation(parent_estimation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_est_rc ON oc_estimation(rate_card_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

-- Sequence + trigger for EST-YYYY-NNNNNN (mirrors trg_oc_rc_number pattern)
BEGIN
  EXECUTE IMMEDIATE
    'CREATE SEQUENCE seq_oc_estimation_num START WITH 100001 INCREMENT BY 1 NOCACHE';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_oc_est_number
BEFORE INSERT ON oc_estimation
FOR EACH ROW
BEGIN
  IF :NEW.estimation_number IS NULL THEN
    :NEW.estimation_number :=
      'EST-' || TO_CHAR(SYSDATE, 'YYYY') || '-' || seq_oc_estimation_num.NEXTVAL;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/3] OC_ESTIMATION_APPROVAL — workflow audit trail
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_estimation_approval (
      APPROVAL_ID   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ESTIMATION_ID NUMBER             NOT NULL,
      ACTION        VARCHAR2(20  CHAR) NOT NULL,
      PREV_STATUS   VARCHAR2(20),
      NEW_STATUS    VARCHAR2(20),
      PERFORMED_BY  VARCHAR2(100)      NOT NULL,
      PERFORMED_ON  TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      COMMENTS      VARCHAR2(1000 CHAR),
      CONSTRAINT fk_oc_esta_hdr    FOREIGN KEY (estimation_id)
        REFERENCES oc_estimation(estimation_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_esta_action CHECK (action IN
        ('Submit','ApproveL1','ApproveL2','Reject','Cancel','Copy'))
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_estimation_approval.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_estimation_approval already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_esta_hdr ON oc_estimation_approval(estimation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [3/3] OC_ESTIMATION_HISTORY — version snapshots on approval
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_estimation_history (
      HISTORY_ID    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ESTIMATION_ID NUMBER             NOT NULL,
      VERSION_NO    VARCHAR2(10  CHAR) NOT NULL,
      SNAPSHOT_JSON CLOB,
      CREATED_BY    VARCHAR2(100)      NOT NULL,
      CREATED_ON    TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      CONSTRAINT fk_oc_esth_hdr FOREIGN KEY (estimation_id)
        REFERENCES oc_estimation(estimation_id) ON DELETE CASCADE
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_estimation_history.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_estimation_history already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_esth_hdr ON oc_estimation_history(estimation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

PROMPT >> models/estimation/02_estimation_header.sql complete.
PROMPT >> Tables: OC_ESTIMATION, OC_ESTIMATION_APPROVAL, OC_ESTIMATION_HISTORY
PROMPT >> Sequence: seq_oc_estimation_num  Trigger: trg_oc_est_number

-- ============================================================
-- SOURCE: models/estimation/03_rls_tables.sql
-- ============================================================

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

-- ============================================================
-- SOURCE: models/estimation/04_other_cost_tables.sql
-- ============================================================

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

-- ============================================================
-- SOURCE: models/estimation/05_vol_tables.sql
-- ============================================================

--==============================================================
-- models/estimation/05_vol_tables.sql
-- O2C Platform — Estimation: Volume Lines (Volume model only)
--
-- Creates:
--   OC_EST_VOL_LINE    — volume line items linked to RC billing config
--   OC_EST_VOL_MONTHLY — monthly estimated volume and computed revenue
--
-- Design decision: Billing configuration (rate type, slabs, deadband, MBG)
-- is NOT snapshotted here. It is read from OC_RC_VOL_LINE / SLAB / TIER at
-- calculation time via pkg_oc_calc.compute_line. RATE_CARD_LINE_ID NOT NULL
-- is the sole link — the approved, version-locked RC is the source of truth.
--
-- EST_REVENUE is computed server-side and stored at Save/Submit/Approve.
-- Actual volume and actual revenue are never populated in estimation.
--
-- Idempotent. Depends on: 02_estimation_header, core/01_master_tables,
--                         models/volume/01_tables
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] OC_EST_VOL_LINE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_vol_line (
      LINE_ID           NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ESTIMATION_ID     NUMBER         NOT NULL,
      LINE_NO           NUMBER         NOT NULL,
      ITEM_ID           NUMBER         NOT NULL,
      UNIT_ID           NUMBER         NOT NULL,
      RATE_CARD_LINE_ID NUMBER         NOT NULL,
      IS_ACTIVE         CHAR(1)        DEFAULT 'Y' NOT NULL,
      CREATED_BY        VARCHAR2(100)  NOT NULL,
      CREATED_ON        TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY        VARCHAR2(100),
      UPDATED_ON        TIMESTAMP,
      CONSTRAINT fk_oc_evol_est     FOREIGN KEY (estimation_id)
        REFERENCES oc_estimation(estimation_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_evol_item    FOREIGN KEY (item_id)
        REFERENCES oc_catalogue_item(item_id),
      CONSTRAINT fk_oc_evol_unit    FOREIGN KEY (unit_id)
        REFERENCES oc_catalogue_unit(unit_id),
      CONSTRAINT fk_oc_evol_rcl     FOREIGN KEY (rate_card_line_id)
        REFERENCES oc_rc_vol_line(line_id),
      CONSTRAINT chk_oc_evol_active CHECK (is_active IN ('Y','N')),
      CONSTRAINT uk_oc_evol_lineno  UNIQUE (estimation_id, line_no)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_est_vol_line.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_vol_line already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_evol_est ON oc_est_vol_line(estimation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_evol_rcl ON oc_est_vol_line(rate_card_line_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [2/2] OC_EST_VOL_MONTHLY
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_vol_monthly (
      MONTHLY_ID   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      LINE_ID      NUMBER         NOT NULL,
      PERIOD_YEAR  NUMBER(4)      NOT NULL,
      PERIOD_MONTH NUMBER(2)      NOT NULL,
      MONTH_INDEX  NUMBER         NOT NULL,
      EST_VOLUME   NUMBER(18,4),
      EST_REVENUE  NUMBER(18,2),
      CREATED_BY   VARCHAR2(100)  NOT NULL,
      CREATED_ON   TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY   VARCHAR2(100),
      UPDATED_ON   TIMESTAMP,
      CONSTRAINT fk_oc_evolm_line   FOREIGN KEY (line_id)
        REFERENCES oc_est_vol_line(line_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_evolm_month CHECK (period_month BETWEEN 1 AND 12),
      CONSTRAINT chk_oc_evolm_year  CHECK (period_year > 2000),
      CONSTRAINT chk_oc_evolm_vol   CHECK (est_volume IS NULL OR est_volume >= 0),
      CONSTRAINT uk_oc_evolm_period UNIQUE (line_id, period_year, period_month)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_est_vol_monthly.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_vol_monthly already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_evolm_line ON oc_est_vol_monthly(line_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

PROMPT >> models/estimation/05_vol_tables.sql complete.
PROMPT >> Tables: OC_EST_VOL_LINE, OC_EST_VOL_MONTHLY

-- ============================================================
-- SOURCE: models/estimation/06_general_input_tables.sql
-- ============================================================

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

-- ============================================================
-- SOURCE: models/estimation/07_adjust_pnl_tables.sql
-- ============================================================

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

-- ============================================================
-- SOURCE: core/patch_country_fk.sql
-- ============================================================

--==============================================================
-- core/patch_country_fk.sql
-- O2C Platform — Country Referential Integrity (existing DB)
--
-- Adds FK constraints to the five T&M tables that store country
-- as free text, plus the UNIQUE + date CHECK on oc_rc_tm_cola.
--
-- Uses ENABLE NOVALIDATE for FKs so existing rows with non-
-- canonical country values are not blocked. New rows enforced.
--
-- IMPORTANT — COLA UNIQUE constraint:
--   The UNIQUE on (rate_card_id, country, effective_from) will
--   FAIL if duplicate rows already exist on the live DB.
--   Run the duplicate check query below before executing:
--
--   SELECT rate_card_id, country, effective_from, COUNT(*)
--     FROM oc_rc_tm_cola
--    GROUP BY rate_card_id, country, effective_from
--   HAVING COUNT(*) > 1;
--
--   If rows are returned, remove duplicates before running
--   this patch, then re-run.
--
-- Safe to run multiple times (idempotent).
-- Depends on: oc_country, oc_role_catalogue, oc_billable_hours,
--             oc_rc_labor_line, oc_rc_tm_cola, oc_rc_uom_billable
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/7] FK: oc_role_catalogue.country → oc_country
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_role_catalogue
      ADD CONSTRAINT fk_oc_rcat_country FOREIGN KEY (country)
          REFERENCES oc_country(country_name)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_rcat_country.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_rcat_country already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/7] FK: oc_billable_hours.country → oc_country
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_billable_hours
      ADD CONSTRAINT fk_oc_bh_country FOREIGN KEY (country)
          REFERENCES oc_country(country_name)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_bh_country.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_bh_country already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [3/7] FK: oc_rc_labor_line.country → oc_country
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rc_labor_line
      ADD CONSTRAINT fk_oc_lbl_country FOREIGN KEY (country)
          REFERENCES oc_country(country_name)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_lbl_country.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_lbl_country already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [4/7] FK: oc_rc_tm_cola.country → oc_country
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rc_tm_cola
      ADD CONSTRAINT fk_oc_cola_country FOREIGN KEY (country)
          REFERENCES oc_country(country_name)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_cola_country.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_cola_country already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [5/7] FK: oc_rc_uom_billable.country → oc_country
PROMPT        (skipped if table does not yet exist)
PROMPT ============================================================

DECLARE
  l_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_cnt
    FROM user_tables WHERE table_name = 'OC_RC_UOM_BILLABLE';

  IF l_cnt = 0 THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_uom_billable does not exist — skipped (run models/tm/06_uom_billable_per_rc.sql first).');
    RETURN;
  END IF;

  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rc_uom_billable
      ADD CONSTRAINT fk_oc_rub_country FOREIGN KEY (country)
          REFERENCES oc_country(country_name)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_rub_country.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_rub_country already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [6/7] UNIQUE: oc_rc_tm_cola (rate_card_id, country, effective_from)
PROMPT        Fails if duplicate rows exist — see header comment.
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rc_tm_cola
      ADD CONSTRAINT uk_oc_cola UNIQUE (rate_card_id, country, effective_from)
  ]';
  DBMS_OUTPUT.PUT_LINE('Added uk_oc_cola.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('uk_oc_cola already exists — skipped.');
  ELSE RAISE; -- includes ORA-02299 (duplicate values found)
  END IF;
END;
/


PROMPT ============================================================
PROMPT [7/7] CHECK: oc_rc_tm_cola effective date range
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rc_tm_cola
      ADD CONSTRAINT chk_oc_cola_dates
          CHECK (effective_to IS NULL OR effective_to > effective_from)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added chk_oc_cola_dates.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('chk_oc_cola_dates already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> core/patch_country_fk.sql complete.
PROMPT >> Added: fk_oc_rcat_country, fk_oc_bh_country, fk_oc_lbl_country,
PROMPT >>        fk_oc_cola_country, fk_oc_rub_country,
PROMPT >>        uk_oc_cola, chk_oc_cola_dates

-- ============================================================
-- SOURCE: core/patch_currency_fk.sql
-- ============================================================

--==============================================================
-- core/patch_currency_fk.sql
-- O2C Platform — Currency Referential Integrity (existing DB)
--
-- Adds FK constraints and date-range CHECKs to tables that
-- already exist on deployed databases.
--
-- Uses ENABLE NOVALIDATE so existing rows are not rechecked
-- (avoids blocking if legacy data has stale currency codes).
-- New rows are enforced immediately after this patch runs.
--
-- Safe to run multiple times (idempotent).
-- Depends on: oc_currency, oc_conversion_factor, oc_rate_card
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/5] FK: oc_conversion_factor.currency_from → oc_currency
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_conversion_factor
      ADD CONSTRAINT fk_oc_cf_from FOREIGN KEY (currency_from)
          REFERENCES oc_currency(currency_code)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_cf_from.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_cf_from already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/5] FK: oc_conversion_factor.currency_to → oc_currency
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_conversion_factor
      ADD CONSTRAINT fk_oc_cf_to FOREIGN KEY (currency_to)
          REFERENCES oc_currency(currency_code)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_cf_to.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_cf_to already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [3/5] CHECK: oc_conversion_factor effective date range
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_conversion_factor
      ADD CONSTRAINT chk_oc_cf_dates
          CHECK (effective_end_date IS NULL OR effective_end_date > effective_start_date)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added chk_oc_cf_dates.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264) THEN
    DBMS_OUTPUT.PUT_LINE('chk_oc_cf_dates already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [4/5] FK: oc_rate_card.currency_code → oc_currency
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rate_card
      ADD CONSTRAINT fk_oc_rc_currency FOREIGN KEY (currency_code)
          REFERENCES oc_currency(currency_code)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_rc_currency.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('fk_oc_rc_currency already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [5/5] CHECKs: oc_rate_card date ranges
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rate_card
      ADD CONSTRAINT chk_oc_rc_contract_dates
          CHECK (contract_end_date IS NULL OR contract_end_date > contract_start_date)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added chk_oc_rc_contract_dates.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('chk_oc_rc_contract_dates already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rate_card
      ADD CONSTRAINT chk_oc_rc_eff_dates
          CHECK (effective_end_date IS NULL OR effective_end_date > effective_start_date)
          ENABLE NOVALIDATE
  ]';
  DBMS_OUTPUT.PUT_LINE('Added chk_oc_rc_eff_dates.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('chk_oc_rc_eff_dates already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> core/patch_currency_fk.sql complete.
PROMPT >> Added: fk_oc_cf_from, fk_oc_cf_to, chk_oc_cf_dates,
PROMPT >>        fk_oc_rc_currency, chk_oc_rc_contract_dates, chk_oc_rc_eff_dates

-- ============================================================
-- SOURCE: core/patch_customer_effective_end_date.sql  [ALTER TABLE ADD column only]
-- ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_customer ADD (EFFECTIVE_END_DATE DATE)';
  DBMS_OUTPUT.PUT_LINE('Column EFFECTIVE_END_DATE added to OC_CUSTOMER.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('EFFECTIVE_END_DATE already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/

-- ============================================================
-- SOURCE: core/patch_location_line.sql
-- ============================================================

--==============================================================
-- core/patch_location_line.sql
-- O2C Platform — Multi-Location support on Volume rate-card lines
--
-- Adds a LOCATION column to oc_rc_vol_line so a Volume rate-card
-- line can carry one or more country names (stored as a
-- comma-joined string, e.g. "Australia,India"). The value is
-- written/read by the oc.ratecard ORDS module
-- (models/volume/02_ords.sql). The Location field is only exposed
-- in the UI for the Volume revenue model, so only the Volume line
-- table needs the column.
--
-- Idempotent: safe to run repeatedly. Run this on an EXISTING /
-- live DB that you are NOT wiping. (A full reinstall via
-- install_all.sql already creates the column from the base DDL in
-- models/volume/01_tables.sql.)
--
-- Run order: BEFORE re-running models/volume/02_ords.sql (the ORDS
-- handlers reference the LOCATION column, so it must exist first).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT  Add LOCATION column to oc_rc_vol_line
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rc_vol_line ADD LOCATION VARCHAR2(1000 CHAR)';
  DBMS_OUTPUT.PUT_LINE('Added LOCATION column to oc_rc_vol_line.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN                         -- ORA-01430: column already exists
    DBMS_OUTPUT.PUT_LINE('LOCATION already exists on oc_rc_vol_line — skipped.');
  ELSE
    RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> core/patch_location_line.sql complete.
PROMPT >> Added: LOCATION column to oc_rc_vol_line

-- ============================================================
-- SOURCE: core/patch_uom_billable_per_rc.sql  [CREATE TABLE + CREATE INDEX only]
-- ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_uom_billable (
      UOM_BILLABLE_ID  NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID     NUMBER           NOT NULL,
      COUNTRY          VARCHAR2(50 CHAR) NOT NULL,
      BILLABLE_HOURS   NUMBER(10,4)     NOT NULL,
      CREATED_BY       VARCHAR2(100)    NOT NULL,
      CREATED_ON       TIMESTAMP        DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY       VARCHAR2(100),
      UPDATED_ON       TIMESTAMP,
      CONSTRAINT fk_oc_rub_hdr        FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT uk_oc_rub_rc_country UNIQUE (rate_card_id, country),
      CONSTRAINT chk_oc_rub_hours     CHECK (billable_hours > 0)
    )]';
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rub_rc ON oc_rc_uom_billable(rate_card_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_uom_billable.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_uom_billable already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/

-- ============================================================
-- SOURCE: migrations/02_corp_master_audit_columns.sql
-- ============================================================

--==============================================================
-- migrations/02_corp_master_audit_columns.sql
-- O2C Platform — Add audit columns to corp master tables
--
-- Adds CREATED_BY, UPDATED_BY, UPDATED_ON to:
--   OC_CORP_ROLE_MASTER
--   OC_CORP_RATE_MASTER
--
-- Idempotent — catches ORA-01430 (column already exists).
-- Run as the ORDS-enabled schema in SQL Developer.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/6] OC_CORP_ROLE_MASTER — CREATED_BY
PROMPT ============================================================
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_corp_role_master ADD (CREATED_BY VARCHAR2(100))';
  DBMS_OUTPUT.PUT_LINE('Added CREATED_BY to oc_corp_role_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('CREATED_BY already exists on oc_corp_role_master — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT
PROMPT [2/6] OC_CORP_ROLE_MASTER — UPDATED_BY
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_corp_role_master ADD (UPDATED_BY VARCHAR2(100))';
  DBMS_OUTPUT.PUT_LINE('Added UPDATED_BY to oc_corp_role_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('UPDATED_BY already exists on oc_corp_role_master — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT
PROMPT [3/6] OC_CORP_ROLE_MASTER — UPDATED_ON
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_corp_role_master ADD (UPDATED_ON TIMESTAMP)';
  DBMS_OUTPUT.PUT_LINE('Added UPDATED_ON to oc_corp_role_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('UPDATED_ON already exists on oc_corp_role_master — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT
PROMPT [4/6] OC_CORP_RATE_MASTER — CREATED_BY
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_corp_rate_master ADD (CREATED_BY VARCHAR2(100))';
  DBMS_OUTPUT.PUT_LINE('Added CREATED_BY to oc_corp_rate_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('CREATED_BY already exists on oc_corp_rate_master — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT
PROMPT [5/6] OC_CORP_RATE_MASTER — UPDATED_BY
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_corp_rate_master ADD (UPDATED_BY VARCHAR2(100))';
  DBMS_OUTPUT.PUT_LINE('Added UPDATED_BY to oc_corp_rate_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('UPDATED_BY already exists on oc_corp_rate_master — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT
PROMPT [6/6] OC_CORP_RATE_MASTER — UPDATED_ON
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_corp_rate_master ADD (UPDATED_ON TIMESTAMP)';
  DBMS_OUTPUT.PUT_LINE('Added UPDATED_ON to oc_corp_rate_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('UPDATED_ON already exists on oc_corp_rate_master — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 02 complete.
PROMPT  OC_CORP_ROLE_MASTER: CREATED_BY, UPDATED_BY, UPDATED_ON
PROMPT  OC_CORP_RATE_MASTER: CREATED_BY, UPDATED_BY, UPDATED_ON
PROMPT ============================================================

-- ============================================================
-- SOURCE: migrations/05_opportunity_master.sql  [DDL only: CREATE TABLE + indexes + ALTER/FK on oc_rate_card and oc_estimation]
-- ============================================================

-- ============================================================
-- [1/6] OC_OPPORTUNITIES_MASTER — master table
-- ============================================================
PROMPT
PROMPT [1/6] OC_OPPORTUNITIES_MASTER — create table
PROMPT

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_opportunities_master (
      OPPORTUNITY_ID    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      OPPORTUNITY_NAME  VARCHAR2(200 CHAR) NOT NULL,
      CLIENT_ID         NUMBER             NOT NULL,
      STATUS            VARCHAR2(20)       DEFAULT 'Open' NOT NULL,
      CREATED_BY        VARCHAR2(100),
      CREATED_ON        TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY        VARCHAR2(100),
      UPDATED_ON        TIMESTAMP,
      CONSTRAINT uq_opp_name   UNIQUE (opportunity_name),
      CONSTRAINT chk_opp_status CHECK (status IN ('Open','Won','Lost')),
      CONSTRAINT fk_opp_client  FOREIGN KEY (client_id)
        REFERENCES oc_customer(customer_id)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_OPPORTUNITIES_MASTER created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_OPPORTUNITIES_MASTER already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_opp_client ON oc_opportunities_master(client_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_opp_status ON oc_opportunities_master(status)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

-- ============================================================
-- [2/6] OC_RATE_CARD — rename legacy OPPORTUNITY_ID, add NUMBER FK
-- ============================================================
PROMPT
PROMPT [2/6] OC_RATE_CARD — rename opportunity_id VARCHAR2 to legacy column
PROMPT

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card RENAME COLUMN opportunity_id TO opportunity_id_legacy';
  DBMS_OUTPUT.PUT_LINE('OC_RATE_CARD.OPPORTUNITY_ID renamed to OPPORTUNITY_ID_LEGACY.');
EXCEPTION WHEN OTHERS THEN
  -- ORA-00904: column already renamed; ORA-01430: column doesn't exist
  DBMS_OUTPUT.PUT_LINE('OPPORTUNITY_ID rename skipped (may already be renamed): ' || SQLERRM);
END;
/

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card ADD opportunity_id NUMBER';
  DBMS_OUTPUT.PUT_LINE('OC_RATE_CARD.OPPORTUNITY_ID (NUMBER) column added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('OC_RATE_CARD.OPPORTUNITY_ID (NUMBER) already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rate_card ADD CONSTRAINT fk_oc_rc_opp
      FOREIGN KEY (opportunity_id) REFERENCES oc_opportunities_master(opportunity_id)
  ]';
  DBMS_OUTPUT.PUT_LINE('FK fk_oc_rc_opp added on OC_RATE_CARD.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2275 OR SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('FK fk_oc_rc_opp already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rc_opp_id ON oc_rate_card(opportunity_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

-- ============================================================
-- [3/6] OC_ESTIMATION — rename legacy OPPORTUNITY_ID, add NUMBER FK
-- ============================================================
PROMPT
PROMPT [3/6] OC_ESTIMATION — rename opportunity_id VARCHAR2 to legacy column
PROMPT

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_estimation RENAME COLUMN opportunity_id TO opportunity_id_legacy';
  DBMS_OUTPUT.PUT_LINE('OC_ESTIMATION.OPPORTUNITY_ID renamed to OPPORTUNITY_ID_LEGACY.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('OPPORTUNITY_ID rename skipped (may already be renamed): ' || SQLERRM);
END;
/

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_estimation ADD opportunity_id NUMBER';
  DBMS_OUTPUT.PUT_LINE('OC_ESTIMATION.OPPORTUNITY_ID (NUMBER) column added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('OC_ESTIMATION.OPPORTUNITY_ID (NUMBER) already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_estimation ADD CONSTRAINT fk_oc_est_opp
      FOREIGN KEY (opportunity_id) REFERENCES oc_opportunities_master(opportunity_id)
  ]';
  DBMS_OUTPUT.PUT_LINE('FK fk_oc_est_opp added on OC_ESTIMATION.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2275 OR SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('FK fk_oc_est_opp already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_est_opp_id ON oc_estimation(opportunity_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

-- ============================================================
-- SOURCE: migrations/05_fix_client_role_fk.sql
-- ============================================================

--==============================================================
-- migrations/05_fix_client_role_fk.sql
-- Fix CLIENT_ROLE_ID FK on OC_EST_RLS_LINE:
--   Was: REFERENCES oc_role_catalogue(role_id)
--   Now: REFERENCES oc_corp_role_master(role_id)
--
-- Reason: The "Client Role" UI dropdown sources from oc_corp_role_master.
--   Storing the selected role_id in client_role_id with the old FK caused
--   silent failures — corp master IDs don't exist in oc_role_catalogue.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT Dropping old FK fk_oc_erls_crole...

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_est_rls_line DROP CONSTRAINT fk_oc_erls_crole';
  DBMS_OUTPUT.PUT_LINE('Dropped fk_oc_erls_crole.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2443 THEN -- constraint does not exist
    DBMS_OUTPUT.PUT_LINE('fk_oc_erls_crole not found — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT Adding new FK fk_oc_erls_crole -> oc_corp_role_master...

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_est_rls_line
      ADD CONSTRAINT fk_oc_erls_crole
          FOREIGN KEY (client_role_id)
          REFERENCES oc_corp_role_master(role_id)
  ]';
  DBMS_OUTPUT.PUT_LINE('Added fk_oc_erls_crole -> oc_corp_role_master.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2261 THEN -- unique constraint violation (already exists)
    DBMS_OUTPUT.PUT_LINE('Constraint already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT >> migrations/05_fix_client_role_fk.sql complete.

-- ============================================================
-- SOURCE: migrations/11_ocr_ords_v2.sql  [ALTER TABLE statements only]
-- ============================================================

BEGIN
  EXECUTE IMMEDIATE
    'ALTER TABLE oc_est_other_cost ADD cost_type VARCHAR2(100 CHAR)';
  DBMS_OUTPUT.PUT_LINE('Added cost_type column.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('cost_type column already exists — skipped.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('ADD COLUMN error: ' || SQLERRM);
  END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE
    'ALTER TABLE oc_est_other_cost MODIFY cost_type_id NUMBER NULL';
  DBMS_OUTPUT.PUT_LINE('Made cost_type_id nullable.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('MODIFY nullable note: ' || SQLERRM);
END;
/

-- ============================================================
-- SOURCE: migrations/12_rate_card_id_on_estimation.sql  [ALTER TABLE blocks only -- NONE present in source (view + ORDS only); nothing to include]
-- ============================================================

-- (No ALTER TABLE / CREATE TABLE DDL exists in this source file;
--  it contains only a CREATE OR REPLACE VIEW and ORDS handlers,
--  which are intentionally excluded. Nothing to include here.)

-- ============================================================
-- SOURCE: migrations/20_ords_opportunities.sql  [ALTER TABLE block only (add rate_card_id)]
-- ============================================================

PROMPT -- Step 1: Add RATE_CARD_ID column (idempotent)
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_opportunities_master ADD (rate_card_id NUMBER)';
  DBMS_OUTPUT.PUT_LINE('  rate_card_id column added.');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1430 THEN
      DBMS_OUTPUT.PUT_LINE('  rate_card_id column already exists — skipped.');
    ELSE
      RAISE;
    END IF;
END;
/
COMMIT;
/

-- ============================================================
-- SOURCE: migrations/26_item_grouping.sql  [DDL only: CREATE TABLE oc_item_grouping, ALTER ADD column, CREATE INDEX, FK ALTER]
-- ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_item_grouping (
      GROUPING_ID     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      GROUPING_NAME   VARCHAR2(150 CHAR) NOT NULL,
      DESCRIPTION     VARCHAR2(500 CHAR),
      EFFECTIVE_DATE  DATE,
      STATUS          VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY      VARCHAR2(100)      NOT NULL,
      CREATED_ON      TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY      VARCHAR2(100),
      UPDATED_ON      TIMESTAMP,
      CONSTRAINT chk_oc_ig_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT uk_oc_ig_name    UNIQUE (grouping_name)
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [2/6] OC_CATALOGUE_ITEM.ITEM_GROUPING_ID column + FK
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_catalogue_item ADD (item_grouping_id NUMBER)';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN NULL; ELSE RAISE; END IF;  -- column already exists
END;
/

BEGIN
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_item_grouping ON oc_catalogue_item(item_grouping_id)';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_catalogue_item ADD CONSTRAINT fk_oc_item_grouping
      FOREIGN KEY (item_grouping_id) REFERENCES oc_item_grouping(grouping_id)
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2275 THEN NULL; ELSE RAISE; END IF;  -- fk already exists
END;
/

-- ============================================================
-- SOURCE: migrations/26_tm_estimation_wiring.sql  [ALTER TABLE (add RC_LABOR_LINE_ID FK) + CREATE INDEX only]
-- ============================================================

BEGIN
  EXECUTE IMMEDIATE
    'ALTER TABLE oc_est_rls_line ADD (
       RC_LABOR_LINE_ID NUMBER,
       CONSTRAINT fk_oc_erls_labor_line
         FOREIGN KEY (rc_labor_line_id)
         REFERENCES oc_rc_labor_line(line_id)
     )';
  DBMS_OUTPUT.PUT_LINE('Added rc_labor_line_id to oc_est_rls_line.');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1430 THEN   -- ORA-01430: column already exists
      DBMS_OUTPUT.PUT_LINE('rc_labor_line_id already present — skipped.');
    ELSE
      RAISE;
    END IF;
END;
/

BEGIN EXECUTE IMMEDIATE
  'CREATE INDEX ix_oc_erls_labor_line ON oc_est_rls_line(rc_labor_line_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

-- ============================================================
-- SOURCE: migrations/27_item_unit_link.sql  [CREATE/ALTER DDL only: UNIT_ID column + FK + UNIQUE]
-- ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_catalogue_item ADD (unit_id NUMBER)';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN NULL; ELSE RAISE; END IF;  -- column already exists
END;
/

PROMPT ============================================================
PROMPT [2/4] FK + UNIQUE (unit exclusive to one item)
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_catalogue_item ADD CONSTRAINT fk_oc_item_unit
      FOREIGN KEY (unit_id) REFERENCES oc_catalogue_unit(unit_id)
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2275 THEN NULL; ELSE RAISE; END IF;  -- fk already exists
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_catalogue_item ADD CONSTRAINT uk_oc_item_unit UNIQUE (unit_id)
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2261, -2264, -955, -1442, -2260) THEN NULL; ELSE RAISE; END IF;  -- uk already exists
END;
/

-- ============================================================
-- SOURCE: migrations/30_vol_line_locations.sql  [CREATE TABLE oc_est_vol_line_location... (oc_rc_vol_line_location) + index only]
-- ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_vol_line_location (
      LINE_LOCATION_ID NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      LINE_ID          NUMBER        NOT NULL,
      COUNTRY_ID       NUMBER        NOT NULL,
      CREATED_BY       VARCHAR2(100) NOT NULL,
      CREATED_ON       TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
      CONSTRAINT fk_oc_rcll_line    FOREIGN KEY (line_id)
        REFERENCES oc_rc_vol_line(line_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_rcll_country FOREIGN KEY (country_id)
        REFERENCES oc_country(country_id)
    )]';
  EXECUTE IMMEDIATE
    'CREATE UNIQUE INDEX uk_oc_rcll_line_ctry ON oc_rc_vol_line_location(line_id, country_id)';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_rcll_country ON oc_rc_vol_line_location(country_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_vol_line_location.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_vol_line_location already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

-- ============================================================
-- SOURCE: accrual/01_extend_project.sql
-- ============================================================

--==============================================================
-- accrual/01_extend_project.sql
-- O2C Platform — Revenue Accrual: extend OC_PROJECT
--
-- Adds the columns the Accrual module needs to OC_PROJECT and
-- migrates OPPORTUNITY_ID from the legacy VARCHAR2 code to a
-- NUMBER FK on OC_OPPORTUNITIES_MASTER (same pattern already
-- applied to OC_RATE_CARD / OC_ESTIMATION in migrations/05).
--
-- Opportunity NAME is NOT stored on the project — it is derived
-- via join to OC_OPPORTUNITIES_MASTER in accrual/06 views.
--
-- BRD Reference: Table 1 — Project Master
-- Idempotent. Run as the ORDS-enabled schema.
-- Depends on: core/03_revenue_tables.sql (oc_project),
--             core/02_rate_card_header.sql (oc_rate_card),
--             core/01_master_tables.sql (oc_currency),
--             migrations/05_opportunity_master.sql (oc_opportunities_master)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/4] OC_PROJECT — migrate OPPORTUNITY_ID to NUMBER FK
PROMPT ============================================================

-- Rename legacy VARCHAR2 opportunity_id -> opportunity_id_legacy
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_project RENAME COLUMN opportunity_id TO opportunity_id_legacy';
  DBMS_OUTPUT.PUT_LINE('OC_PROJECT.OPPORTUNITY_ID renamed to OPPORTUNITY_ID_LEGACY.');
EXCEPTION WHEN OTHERS THEN
  -- ORA-00904 (already renamed) / ORA-01430 (does not exist) — safe to skip
  DBMS_OUTPUT.PUT_LINE('OPPORTUNITY_ID rename skipped (may already be renamed): ' || SQLERRM);
END;
/

-- Add NUMBER opportunity_id FK column
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_project ADD opportunity_id NUMBER';
  DBMS_OUTPUT.PUT_LINE('OC_PROJECT.OPPORTUNITY_ID (NUMBER) added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('OC_PROJECT.OPPORTUNITY_ID (NUMBER) already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [2/4] OC_PROJECT — add accrual columns
PROMPT ============================================================

DECLARE
  PROCEDURE add_col(p_ddl VARCHAR2, p_label VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_ddl;
    DBMS_OUTPUT.PUT_LINE('Added ' || p_label);
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = -1430 THEN
      DBMS_OUTPUT.PUT_LINE(p_label || ' already exists — skipped.');
    ELSE RAISE; END IF;
  END;
BEGIN
  add_col('ALTER TABLE oc_project ADD order_id           VARCHAR2(50 CHAR)',  'ORDER_ID');
  add_col('ALTER TABLE oc_project ADD contract_id        VARCHAR2(50 CHAR)',  'CONTRACT_ID');
  add_col('ALTER TABLE oc_project ADD rate_card_id       NUMBER',             'RATE_CARD_ID');
  add_col('ALTER TABLE oc_project ADD revenue_model      VARCHAR2(30)',       'REVENUE_MODEL');
  add_col('ALTER TABLE oc_project ADD currency_code      VARCHAR2(10 CHAR)',  'CURRENCY_CODE');
  add_col('ALTER TABLE oc_project ADD project_start_date DATE',              'PROJECT_START_DATE');
  add_col('ALTER TABLE oc_project ADD project_end_date   DATE',              'PROJECT_END_DATE');
END;
/

PROMPT ============================================================
PROMPT [3/4] OC_PROJECT — foreign keys
PROMPT ============================================================

DECLARE
  PROCEDURE add_fk(p_ddl VARCHAR2, p_label VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_ddl;
    DBMS_OUTPUT.PUT_LINE('Added FK ' || p_label);
  EXCEPTION WHEN OTHERS THEN
    -- ORA-02275 (FK already exists) / ORA-02264 (name in use)
    IF SQLCODE = -2275 OR SQLCODE = -2264 THEN
      DBMS_OUTPUT.PUT_LINE('FK ' || p_label || ' already exists — skipped.');
    ELSE RAISE; END IF;
  END;
BEGIN
  add_fk('ALTER TABLE oc_project ADD CONSTRAINT fk_oc_proj_opp '
       ||'FOREIGN KEY (opportunity_id) REFERENCES oc_opportunities_master(opportunity_id)', 'fk_oc_proj_opp');
  add_fk('ALTER TABLE oc_project ADD CONSTRAINT fk_oc_proj_rc '
       ||'FOREIGN KEY (rate_card_id) REFERENCES oc_rate_card(rate_card_id)', 'fk_oc_proj_rc');
  add_fk('ALTER TABLE oc_project ADD CONSTRAINT fk_oc_proj_ccy '
       ||'FOREIGN KEY (currency_code) REFERENCES oc_currency(currency_code)', 'fk_oc_proj_ccy');
END;
/

PROMPT ============================================================
PROMPT [4/4] OC_PROJECT — check constraints + index
PROMPT ============================================================

DECLARE
  PROCEDURE add_chk(p_ddl VARCHAR2, p_label VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_ddl;
    DBMS_OUTPUT.PUT_LINE('Added ' || p_label);
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = -2264 OR SQLCODE = -2261 THEN
      DBMS_OUTPUT.PUT_LINE(p_label || ' already exists — skipped.');
    ELSE RAISE; END IF;
  END;
BEGIN
  -- Values aligned with what the VBCS screens emit (T&M / Capacity /
  -- Milestone / Volume) plus the BRD label variants, to avoid insert
  -- failures from either source.
  add_chk(q'[ALTER TABLE oc_project ADD CONSTRAINT chk_oc_proj_rev_model
    CHECK (revenue_model IS NULL OR revenue_model IN
      ('Volume','Labor','T&M','Labor / T&M','Capacity','Milestone'))]', 'chk_oc_proj_rev_model');
  add_chk(q'[ALTER TABLE oc_project ADD CONSTRAINT chk_oc_proj_dates
    CHECK (project_end_date IS NULL OR project_start_date IS NULL
        OR project_end_date > project_start_date)]', 'chk_oc_proj_dates');
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_proj_opp ON oc_project(opportunity_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_proj_rc ON oc_project(rate_card_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

PROMPT ============================================================
PROMPT [5/5] OC_PROJECT — auto project_number (PRJ-YYYY-NNNN)
PROMPT ============================================================

-- Sequence + trigger generate PROJECT_NUMBER when not supplied. Existing
-- inserts (e.g. core seed) pass project_number explicitly, so the trigger
-- leaves them untouched.
BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_oc_project_num START WITH 1 INCREMENT BY 1 NOCACHE';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

CREATE OR REPLACE TRIGGER trg_oc_project_number
BEFORE INSERT ON oc_project
FOR EACH ROW
BEGIN
  IF :NEW.project_number IS NULL THEN
    :NEW.project_number := 'PRJ-' || TO_CHAR(SYSDATE,'YYYY') || '-' ||
      LPAD(seq_oc_project_num.NEXTVAL, 4, '0');
  END IF;
END;
/

PROMPT
PROMPT ============================================================
PROMPT accrual/01_extend_project complete.
PROMPT ============================================================

-- ============================================================
-- SOURCE: accrual/02_resource_allocation.sql
-- ============================================================

--==============================================================
-- accrual/02_resource_allocation.sql
-- O2C Platform — Revenue Accrual: OC_RESOURCE_ALLOCATION
--
-- One row per employee allocated to one project for a date range
-- with billing attributes. Maps to BRD Table 2 (Resource Allocation).
--
-- BRD Reference: Table 2 — Resource Allocation
-- Idempotent. Run as the ORDS-enabled schema.
-- Depends on: accrual/01_extend_project.sql, core master tables,
--             models/estimation/01 (oc_corp_role_master),
--             models/tm/01 (oc_role_catalogue)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/4] OC_RESOURCE_ALLOCATION — table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_resource_allocation (
      ALLOCATION_ID        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RESOURCE_NUMBER      VARCHAR2(40 CHAR)  NOT NULL,
      PROJECT_ID           NUMBER             NOT NULL,
      EMPLOYEE_NAME        VARCHAR2(200 CHAR) NOT NULL,
      EMPLOYEE_ID          VARCHAR2(50 CHAR)  NOT NULL,
      ORG_DESIGNATION      VARCHAR2(120 CHAR),
      CORP_ROLE_ID         NUMBER,
      ROLE_NAME            VARCHAR2(200 CHAR),
      ALLOCATION_START     DATE               NOT NULL,
      ALLOCATION_END       DATE               NOT NULL,
      BILLING_STATUS       VARCHAR2(20)       NOT NULL,
      RESOURCE_TYPE        VARCHAR2(20)       NOT NULL,
      COUNTRY_ID           NUMBER             NOT NULL,
      CLIENT_ROLE_ID       NUMBER,
      CLIENT_ROLE_NAME     VARCHAR2(120 CHAR),
      GRADE                VARCHAR2(50 CHAR),
      SKILL                VARCHAR2(200 CHAR),
      CORP_COST_PER_HR     NUMBER(18,4),
      BILL_RATE_PER_HR     NUMBER(18,4),
      RATE_CURRENCY        VARCHAR2(10 CHAR),
      BILLABLE_HRS_PER_DAY NUMBER(4,2)        DEFAULT 8 NOT NULL,
      ALLOCATION_PCT       NUMBER(5,2)        DEFAULT 100 NOT NULL,
      STATUS               VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY           VARCHAR2(100)      NOT NULL,
      CREATED_ON           TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY           VARCHAR2(100),
      UPDATED_ON           TIMESTAMP,
      CONSTRAINT uk_oc_alloc_resnum    UNIQUE (resource_number),
      CONSTRAINT uk_oc_alloc_emp_proj  UNIQUE (project_id, employee_id, allocation_start),
      CONSTRAINT chk_oc_alloc_billing  CHECK (billing_status IN ('Billable','Non-Billable')),
      CONSTRAINT chk_oc_alloc_restype  CHECK (resource_type IN ('Employee','Contractor')),
      CONSTRAINT chk_oc_alloc_status   CHECK (status IN ('Active','Inactive')),
      CONSTRAINT chk_oc_alloc_dates    CHECK (allocation_end >= allocation_start),
      CONSTRAINT chk_oc_alloc_pct      CHECK (allocation_pct BETWEEN 0 AND 100),
      CONSTRAINT fk_oc_alloc_proj      FOREIGN KEY (project_id)
        REFERENCES oc_project(project_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_alloc_country   FOREIGN KEY (country_id)
        REFERENCES oc_country(country_id),
      CONSTRAINT fk_oc_alloc_corprole  FOREIGN KEY (corp_role_id)
        REFERENCES oc_corp_role_master(role_id),
      CONSTRAINT fk_oc_alloc_clientrole FOREIGN KEY (client_role_id)
        REFERENCES oc_role_catalogue(role_id),
      CONSTRAINT fk_oc_alloc_ccy       FOREIGN KEY (rate_currency)
        REFERENCES oc_currency(currency_code)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_RESOURCE_ALLOCATION created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_RESOURCE_ALLOCATION already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [2/4] OC_RESOURCE_ALLOCATION — indexes
PROMPT ============================================================

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_alloc_proj    ON oc_resource_allocation(project_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_alloc_emp     ON oc_resource_allocation(employee_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_alloc_country ON oc_resource_allocation(country_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

PROMPT ============================================================
PROMPT [3/4] OC_RESOURCE_ALLOCATION — sequence for RES-NNN
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_oc_alloc_num START WITH 1 INCREMENT BY 1 NOCACHE';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

PROMPT ============================================================
PROMPT [4/4] OC_RESOURCE_ALLOCATION — triggers
PROMPT ============================================================

CREATE OR REPLACE TRIGGER trg_oc_alloc_number
BEFORE INSERT ON oc_resource_allocation
FOR EACH ROW
BEGIN
  IF :NEW.resource_number IS NULL THEN
    :NEW.resource_number := 'RES-' || TO_CHAR(seq_oc_alloc_num.NEXTVAL, 'FM000');
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_oc_alloc_audit
BEFORE INSERT OR UPDATE ON oc_resource_allocation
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
PROMPT accrual/02_resource_allocation complete.
PROMPT ============================================================

-- ============================================================
-- SOURCE: accrual/03_client_calendar.sql
-- ============================================================

--==============================================================
-- accrual/03_client_calendar.sql
-- O2C Platform — Revenue Accrual: OC_CLIENT_CALENDAR
--
-- Working / non-working days per client + location, used to
-- compute working days for capacity hours and timesheet checks.
-- Opportunity (when needed) is referenced through the project,
-- not stored as text here.
--
-- BRD Reference: Table 3 — Client Calendar
-- Idempotent. Depends on: core master tables (oc_customer, oc_country)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] OC_CLIENT_CALENDAR — table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_client_calendar (
      CALENDAR_ID    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      CUSTOMER_ID    NUMBER             NOT NULL,
      OPPORTUNITY_ID NUMBER,
      COUNTRY_ID     NUMBER             NOT NULL,
      CAL_MONTH      NUMBER(2)          NOT NULL,
      CAL_YEAR       NUMBER(4)          NOT NULL,
      CAL_DATE       DATE               NOT NULL,
      DAY_OF_WEEK    VARCHAR2(10 CHAR),
      IS_WORKDAY     CHAR(1)            NOT NULL,
      DESCRIPTION    VARCHAR2(200 CHAR),
      CREATED_BY     VARCHAR2(100)      NOT NULL,
      CREATED_ON     TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY     VARCHAR2(100),
      UPDATED_ON     TIMESTAMP,
      CONSTRAINT chk_oc_cal_workday CHECK (is_workday IN ('Y','N')),
      CONSTRAINT chk_oc_cal_month   CHECK (cal_month BETWEEN 1 AND 12),
      CONSTRAINT uk_oc_cal_date     UNIQUE (customer_id, country_id, cal_date),
      CONSTRAINT fk_oc_cal_cust     FOREIGN KEY (customer_id)
        REFERENCES oc_customer(customer_id),
      CONSTRAINT fk_oc_cal_country  FOREIGN KEY (country_id)
        REFERENCES oc_country(country_id),
      CONSTRAINT fk_oc_cal_opp      FOREIGN KEY (opportunity_id)
        REFERENCES oc_opportunities_master(opportunity_id)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_CLIENT_CALENDAR created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_CLIENT_CALENDAR already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [2/3] OC_CLIENT_CALENDAR — indexes
PROMPT ============================================================

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_cal_cust ON oc_client_calendar(customer_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_cal_ym ON oc_client_calendar(cal_year, cal_month)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

PROMPT ============================================================
PROMPT [3/3] OC_CLIENT_CALENDAR — trigger
PROMPT ============================================================

CREATE OR REPLACE TRIGGER trg_oc_cal_audit
BEFORE INSERT OR UPDATE ON oc_client_calendar
FOR EACH ROW
BEGIN
  IF :NEW.day_of_week IS NULL AND :NEW.cal_date IS NOT NULL THEN
    :NEW.day_of_week := RTRIM(TO_CHAR(:NEW.cal_date, 'Day', 'NLS_DATE_LANGUAGE=ENGLISH'));
  END IF;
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
PROMPT accrual/03_client_calendar complete.
PROMPT ============================================================

-- ============================================================
-- SOURCE: accrual/04_timesheet.sql
-- ============================================================

--==============================================================
-- accrual/04_timesheet.sql
-- O2C Platform — Revenue Accrual: Timesheet
--
-- OC_TIMESHEET_HEADER  = monthly summary per resource per project.
-- OC_TIMESHEET_LINE    = daily detail (T&M day-level adjustments).
-- TRG_OC_TSH_TOTALS rolls daily lines up to the header.
--
-- BRD Reference: Table 4 — Timesheet
-- Idempotent. Depends on: accrual/01, accrual/02 (oc_resource_allocation)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/5] OC_TIMESHEET_HEADER — table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_timesheet_header (
      TS_HEADER_ID       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      PROJECT_ID         NUMBER             NOT NULL,
      ALLOCATION_ID      NUMBER             NOT NULL,
      EMPLOYEE_ID        VARCHAR2(50 CHAR)  NOT NULL,
      EMPLOYEE_NAME      VARCHAR2(200 CHAR) NOT NULL,
      BILLING_STATUS     VARCHAR2(20)       NOT NULL,
      PERIOD_YEAR        NUMBER(4)          NOT NULL,
      PERIOD_MONTH       NUMBER(2)          NOT NULL,
      WORKING_DAYS       NUMBER(3),
      CAP_TYPE           VARCHAR2(20 CHAR),
      CAP_HOURS          NUMBER(10,2),
      LEAVE_HOURS        NUMBER(10,2)       DEFAULT 0,
      BILLABLE_HOURS     NUMBER(10,2)       DEFAULT 0 NOT NULL,
      NON_BILLABLE_HOURS NUMBER(10,2)       DEFAULT 0 NOT NULL,
      TOTAL_HOURS        NUMBER(10,2)       DEFAULT 0 NOT NULL,
      CLIENT_ROLE        VARCHAR2(120 CHAR),
      BILL_RATE_PER_HR   NUMBER(18,4),
      REVENUE            NUMBER(18,2),
      STATUS             VARCHAR2(20)       DEFAULT 'Draft' NOT NULL,
      CREATED_BY         VARCHAR2(100)      NOT NULL,
      CREATED_ON         TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY         VARCHAR2(100),
      UPDATED_ON         TIMESTAMP,
      CONSTRAINT chk_oc_tsh_status  CHECK (status IN ('Draft','Submitted','Approved','Rejected')),  -- migrations/53
      CONSTRAINT chk_oc_tsh_month   CHECK (period_month BETWEEN 1 AND 12),
      CONSTRAINT uk_oc_tsh_period   UNIQUE (project_id, allocation_id, period_year, period_month),
      CONSTRAINT fk_oc_tsh_proj     FOREIGN KEY (project_id)
        REFERENCES oc_project(project_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_tsh_alloc    FOREIGN KEY (allocation_id)
        REFERENCES oc_resource_allocation(allocation_id) ON DELETE CASCADE
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_TIMESHEET_HEADER created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_TIMESHEET_HEADER already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_tsh_proj  ON oc_timesheet_header(project_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_tsh_alloc ON oc_timesheet_header(allocation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

PROMPT ============================================================
PROMPT [2/5] OC_TIMESHEET_LINE — table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_timesheet_line (
      TS_LINE_ID         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      TS_HEADER_ID       NUMBER             NOT NULL,
      ENTRY_DATE         DATE               NOT NULL,
      BILLABLE_HOURS     NUMBER(5,2)        DEFAULT 0 NOT NULL,
      NON_BILLABLE_HOURS NUMBER(5,2)        DEFAULT 0 NOT NULL,
      IS_LEAVE           CHAR(1)            DEFAULT 'N' NOT NULL,
      REMARKS            VARCHAR2(500 CHAR),
      CREATED_BY         VARCHAR2(100)      NOT NULL,
      CREATED_ON         TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY         VARCHAR2(100),
      UPDATED_ON         TIMESTAMP,
      CONSTRAINT chk_oc_tsl_leave CHECK (is_leave IN ('Y','N')),
      CONSTRAINT uk_oc_tsl_date   UNIQUE (ts_header_id, entry_date),
      CONSTRAINT fk_oc_tsl_header FOREIGN KEY (ts_header_id)
        REFERENCES oc_timesheet_header(ts_header_id) ON DELETE CASCADE
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_TIMESHEET_LINE created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_TIMESHEET_LINE already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [3/5] OC_TIMESHEET_HEADER — audit trigger
PROMPT ============================================================

CREATE OR REPLACE TRIGGER trg_oc_tsh_audit
BEFORE INSERT OR UPDATE ON oc_timesheet_header
FOR EACH ROW
BEGIN
  -- Keep total + revenue consistent at the header level
  :NEW.total_hours := NVL(:NEW.billable_hours,0) + NVL(:NEW.non_billable_hours,0) + NVL(:NEW.leave_hours,0);
  IF :NEW.bill_rate_per_hr IS NOT NULL THEN
    :NEW.revenue := NVL(:NEW.billable_hours,0) * :NEW.bill_rate_per_hr;
  END IF;
  IF INSERTING THEN
    :NEW.created_on := NVL(:NEW.created_on, SYSTIMESTAMP);
  ELSE
    :NEW.updated_on := SYSTIMESTAMP;
    :NEW.created_on := :OLD.created_on;
    :NEW.created_by := :OLD.created_by;
  END IF;
END;
/

PROMPT ============================================================
PROMPT [4/5] OC_TIMESHEET_LINE — audit trigger
PROMPT ============================================================

CREATE OR REPLACE TRIGGER trg_oc_tsl_audit
BEFORE INSERT OR UPDATE ON oc_timesheet_line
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

PROMPT ============================================================
PROMPT [5/5] OC_TIMESHEET_LINE — rollup to header
PROMPT ============================================================

-- Rolls daily line hours up to the parent header after any line change.
-- Uses a statement-level trigger over the affected header set to avoid
-- mutating-table issues; recomputes from the lines each time.
CREATE OR REPLACE TRIGGER trg_oc_tsh_totals
FOR INSERT OR UPDATE OR DELETE ON oc_timesheet_line
COMPOUND TRIGGER
  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_ids t_ids;

  PROCEDURE remember(p_id NUMBER) IS
  BEGIN
    IF p_id IS NOT NULL THEN
      g_ids(p_id) := p_id;
    END IF;
  END;

AFTER EACH ROW IS
BEGIN
  IF INSERTING OR UPDATING THEN remember(:NEW.ts_header_id); END IF;
  IF UPDATING  OR DELETING  THEN remember(:OLD.ts_header_id); END IF;
END AFTER EACH ROW;

AFTER STATEMENT IS
  v_id NUMBER;
BEGIN
  v_id := g_ids.FIRST;
  WHILE v_id IS NOT NULL LOOP
    UPDATE oc_timesheet_header h
       SET (h.billable_hours, h.non_billable_hours) =
           (SELECT NVL(SUM(l.billable_hours),0), NVL(SUM(l.non_billable_hours),0)
              FROM oc_timesheet_line l
             WHERE l.ts_header_id = h.ts_header_id)
     WHERE h.ts_header_id = v_id;
    v_id := g_ids.NEXT(v_id);
  END LOOP;
END AFTER STATEMENT;
END trg_oc_tsh_totals;
/

PROMPT
PROMPT ============================================================
PROMPT accrual/04_timesheet complete.
PROMPT ============================================================

-- ============================================================
-- SOURCE: accrual/05_accrual.sql
-- ============================================================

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
      ACCRUAL_NUMBER          VARCHAR2(60 CHAR),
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
      CONSTRAINT chk_oc_acr_status  CHECK (status IN ('Draft','Confirmed','Pending Confirmation')),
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

-- OC_ACCRUAL_VERSION — Confirm/Reopen version history [migrations/46]
BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_accrual_version (
      VERSION_ID              NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ACCRUAL_ID              NUMBER             NOT NULL,
      VERSION_NO              NUMBER             NOT NULL,
      ACTION                  VARCHAR2(30 CHAR)  NOT NULL,
      STATUS                  VARCHAR2(30 CHAR),
      TOTAL_CALC_REVENUE      NUMBER(18,2),
      TOTAL_MILESTONE_REVENUE NUMBER(18,2),
      TOTAL_RESOURCES         NUMBER,
      ACTION_BY               VARCHAR2(100 CHAR),
      ACTION_ON               TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
      CONSTRAINT uk_oc_acrv_ver UNIQUE (accrual_id, version_no),
      CONSTRAINT fk_oc_acrv_acr FOREIGN KEY (accrual_id)
        REFERENCES oc_accrual_header(accrual_id) ON DELETE CASCADE
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_ACCRUAL_VERSION created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_ACCRUAL_VERSION already exists — skipped.');
  ELSE RAISE; END IF;
END;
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



-- ============================================================
-- SOURCE: migrations/32_opportunity_code.sql  [DDL: opportunity_code column + trigger + backfill + unique index]
-- (appended 2026-06-26 — session sync)
-- ============================================================

-- ============================================================
-- [1/5] Add OPPORTUNITY_CODE column (idempotent)
-- ============================================================
PROMPT
PROMPT [1/5] OC_OPPORTUNITIES_MASTER — add OPPORTUNITY_CODE column
PROMPT

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_opportunities_master ADD (opportunity_code VARCHAR2(30))';
  DBMS_OUTPUT.PUT_LINE('  opportunity_code column added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('  opportunity_code column already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

-- ============================================================
-- [2/5] BEFORE INSERT trigger — stamp OPP-<ISO date>-<NNNNN>
-- ============================================================
PROMPT
PROMPT [2/5] Trigger trg_opp_code_bi
PROMPT

CREATE OR REPLACE TRIGGER trg_opp_code_bi
  BEFORE INSERT ON oc_opportunities_master
  FOR EACH ROW
  WHEN (NEW.opportunity_code IS NULL)
DECLARE
  v_dt   DATE;
  v_day  VARCHAR2(10);
  v_seq  NUMBER;
BEGIN
  -- Anchor the code to the row's creation date (falls back to "now").
  v_dt  := TRUNC(NVL(:NEW.created_on, SYSTIMESTAMP));
  v_day := TO_CHAR(v_dt, 'YYYY-MM-DD');

  -- Next per-day sequence = max existing tail (+1) for this date.
  SELECT NVL(MAX(TO_NUMBER(SUBSTR(opportunity_code, -5))), 0) + 1
    INTO v_seq
    FROM oc_opportunities_master
   WHERE opportunity_code LIKE 'OPP-' || v_day || '-%';

  :NEW.opportunity_code := 'OPP-' || v_day || '-' || LPAD(v_seq, 5, '0');
END;
/

-- ============================================================
-- [3/5] Backfill existing rows (only those without a code)
-- ============================================================
PROMPT
PROMPT [3/5] Backfill existing OPPORTUNITY_CODE values
PROMPT

BEGIN
  FOR r IN (
    SELECT opportunity_id,
           'OPP-' || TO_CHAR(created_on, 'YYYY-MM-DD') || '-' ||
           LPAD(ROW_NUMBER() OVER (PARTITION BY TRUNC(created_on)
                                   ORDER BY opportunity_id), 5, '0') AS code
      FROM oc_opportunities_master
     WHERE opportunity_code IS NULL
  ) LOOP
    UPDATE oc_opportunities_master
       SET opportunity_code = r.code
     WHERE opportunity_id = r.opportunity_id;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('  Backfill complete: ' || SQL%ROWCOUNT || ' rows in final batch.');
  COMMIT;
END;
/

-- Enforce uniqueness now that all rows are populated (idempotent).
BEGIN
  EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uq_opp_code ON oc_opportunities_master(opportunity_code)';
  DBMS_OUTPUT.PUT_LINE('  uq_opp_code unique index created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('  uq_opp_code already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

-- ============================================================
-- SOURCE: migrations/38_country_location_map.sql  [DDL only]
-- (appended 2026-06-27 — session sync)
-- OC_COUNTRY_LOCATION_MAP + audit trigger; OC_TIMESHEET_HEADER.LOCATION_TYPE
-- column + derivation trigger. View -> 03_views, seed -> 04_seed, ORDS ->
-- 05_ords. Backfill UPDATE omitted (no-op on a fresh DB).
-- ============================================================
BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_country_location_map (
      MAP_ID         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      COUNTRY_ID     NUMBER        NOT NULL,
      LOCATION_TYPE  VARCHAR2(20)  NOT NULL,
      STATUS         VARCHAR2(20)  DEFAULT 'Active' NOT NULL,
      CREATED_BY     VARCHAR2(100) NOT NULL,
      CREATED_ON     TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY     VARCHAR2(100),
      UPDATED_ON     TIMESTAMP,
      CONSTRAINT uk_oc_clm_country UNIQUE (country_id),
      CONSTRAINT chk_oc_clm_type   CHECK (location_type IN ('Onsite','Offshore')),
      CONSTRAINT chk_oc_clm_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT fk_oc_clm_country FOREIGN KEY (country_id)
        REFERENCES oc_country(country_id)
    )]';
  DBMS_OUTPUT.PUT_LINE('OC_COUNTRY_LOCATION_MAP created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('OC_COUNTRY_LOCATION_MAP already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_oc_clm_audit
BEFORE INSERT OR UPDATE ON oc_country_location_map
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

BEGIN
  EXECUTE IMMEDIATE
    'ALTER TABLE oc_timesheet_header ADD (location_type VARCHAR2(20))';
  DBMS_OUTPUT.PUT_LINE('Added oc_timesheet_header.location_type.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('oc_timesheet_header.location_type already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

-- Derive location_type AND the rate card's matching cap on insert, from the
-- allocation's country -> location map -> project's rate card. Both set only
-- when not supplied (explicit payload wins). [migrations/38 + 39]
CREATE OR REPLACE TRIGGER trg_oc_tsh_location
BEFORE INSERT ON oc_timesheet_header
FOR EACH ROW
DECLARE
  v_loc  VARCHAR2(20);
  v_on   NUMBER;
  v_off  NUMBER;
BEGIN
  BEGIN
    SELECT NVL(m.location_type, 'Onsite'),
           ci.capped_hours_onsite,
           ci.capped_hours_offshore
      INTO v_loc, v_on, v_off
      FROM oc_resource_allocation ra
      LEFT JOIN oc_country_location_map m
        ON m.country_id = ra.country_id
       AND m.status = 'Active'
      LEFT JOIN oc_project p ON p.project_id = ra.project_id
      -- Rate card is linked by client + opportunity (best version), not a
      -- direct project.rate_card_id. [migrations/42]
      LEFT JOIN (
        SELECT client_id, opportunity_id, rate_card_id,
               ROW_NUMBER() OVER (PARTITION BY client_id, opportunity_id
                 ORDER BY CASE WHEN status='Approved' THEN 0 ELSE 1 END, version_no DESC) rn
          FROM oc_rate_card
      ) rc ON rc.client_id = p.customer_id
          AND rc.opportunity_id = p.opportunity_id
          AND rc.rn = 1
      LEFT JOIN oc_rc_info ci ON ci.rate_card_id = rc.rate_card_id
     WHERE ra.allocation_id = :NEW.allocation_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    v_loc := 'Onsite'; v_on := NULL; v_off := NULL;
  END;

  IF :NEW.location_type IS NULL THEN
    :NEW.location_type := v_loc;
  END IF;

  IF :NEW.cap_hours IS NULL THEN
    :NEW.cap_hours := CASE :NEW.location_type
                        WHEN 'Offshore' THEN v_off
                        ELSE v_on
                      END;
    IF :NEW.cap_hours IS NOT NULL AND :NEW.cap_type IS NULL THEN
      :NEW.cap_type := :NEW.location_type;
    END IF;
  END IF;
END;
/

--==============================================================
-- Manually appended (session sync) — fold into ordered positions
-- on a future re-consolidation, then drop these tail appends.
--==============================================================

-- ── SOURCE: migrations/51_opportunity_order_id.sql (DDL) ──
-- ORDER_ID column on the opportunity master (format <CUSTOMER_CODE><DDMMYYYY><NNN>).
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_opportunities_master ADD (order_id VARCHAR2(60))';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN NULL;  -- column already exists
  ELSE RAISE; END IF;
END;
/

-- ── SOURCE: migrations/52_estimation_lite.sql (tables) ──
-- Estimation Lite: header + month grid (Milestone month-by-month estimation / BTG feeder).
BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_lite_header (
      est_lite_id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ref              VARCHAR2(40)  NOT NULL,
      client_id        NUMBER,
      client_name      VARCHAR2(200),
      opportunity_id   NUMBER,
      opportunity_code VARCHAR2(60),
      opportunity_name VARCHAR2(200),
      project_id       NUMBER,
      project_number   VARCHAR2(60),
      project_name     VARCHAR2(200),
      revenue_model    VARCHAR2(30)  DEFAULT 'Milestone',
      currency_code    VARCHAR2(10),
      est_start_date   DATE,
      est_end_date     DATE,
      version          VARCHAR2(20)  DEFAULT 'v0.1',
      status           VARCHAR2(20)  DEFAULT 'Draft',
      created_by       VARCHAR2(100),
      created_on       TIMESTAMP     DEFAULT SYSTIMESTAMP,
      updated_by       VARCHAR2(100),
      updated_on       TIMESTAMP,
      CONSTRAINT uk_est_lite_ref UNIQUE (ref)
    )]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_lite_month (
      line_id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      est_lite_id  NUMBER NOT NULL,
      period_year  NUMBER,
      period_month NUMBER,
      efforts      NUMBER,
      cost_per_hr  NUMBER,
      rate_per_hr  NUMBER,
      CONSTRAINT fk_est_lite_month FOREIGN KEY (est_lite_id)
        REFERENCES oc_est_lite_header (est_lite_id) ON DELETE CASCADE
    )]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

-- ── SOURCE: migrations/59_opportunity_dates.sql (DDL) ──
-- Opportunity effective start/end dates on the opportunity master.
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_opportunities_master ADD (opportunity_start_date DATE, opportunity_end_date DATE)';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN NULL; ELSE RAISE; END IF;
END;
/

-- ============================================================
-- SOURCE: migrations/60_milestone_billing_confirmation.sql (2026-07-01)
-- Milestone billing-confirmation columns on the Rate Card milestone.
-- ============================================================
DECLARE
  PROCEDURE add_col(p_ddl VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_ddl;
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = -1430 THEN NULL; ELSE RAISE; END IF;
  END;
BEGIN
  add_col('ALTER TABLE oc_rc_milestone ADD (billed_on DATE)');
  add_col('ALTER TABLE oc_rc_milestone ADD (billed_by VARCHAR2(100))');
END;
/

-- ============================================================
-- SOURCE: migrations/64_vol_monthly_estimated_volume.sql (2026-07-09)  [ALTER TABLE only]
-- Typed list-cell volume on Volume estimation lines (display only;
-- oc_est_vol_monthly keeps the real per-month data).
-- ============================================================
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_est_vol_line ADD (monthly_estimated_volume NUMBER(18,4))';
  DBMS_OUTPUT.PUT_LINE('Added oc_est_vol_line.monthly_estimated_volume.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_vol_line.monthly_estimated_volume already exists — skipped.');
  ELSE RAISE; END IF;
END;
/
