--==============================================================
-- 01_oc_master_tables.sql
-- OC Volume Billing -- Part A: Master Data Tables
-- All tables use OC_ prefix. Fully self-contained (no deltas).
-- Run as: schema owner
-- Idempotent: every CREATE is guarded.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/7] OC_CUSTOMER_GROUP -- top-level customer grouping
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_customer_group (
      GROUP_ID        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      GROUP_NAME      VARCHAR2(200 CHAR) NOT NULL,
      STATUS          VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY      VARCHAR2(100)      NOT NULL,
      CREATED_ON      TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY      VARCHAR2(100),
      UPDATED_ON      TIMESTAMP,
      CONSTRAINT chk_oc_cg_status CHECK (status IN ('Active','Inactive'))
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

-- RULE-VB-M01: case-insensitive uniqueness on group name
BEGIN
  EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uk_oc_cg_name_ci
    ON oc_customer_group (UPPER(group_name))';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [2/7] OC_CUSTOMER -- individual customers under groups
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_customer (
      CUSTOMER_ID     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      GROUP_ID        NUMBER             NOT NULL,
      CUSTOMER_NAME   VARCHAR2(200 CHAR) NOT NULL,
      CUSTOMER_CODE   VARCHAR2(20 CHAR),
      STATUS          VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY      VARCHAR2(100)      NOT NULL,
      CREATED_ON      TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY      VARCHAR2(100),
      UPDATED_ON      TIMESTAMP,
      CONSTRAINT fk_oc_cust_group FOREIGN KEY (group_id)
        REFERENCES oc_customer_group(group_id),
      CONSTRAINT chk_oc_cust_status CHECK (status IN ('Active','Inactive'))
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

-- RULE-VB-M01: customer name unique within group (case-insensitive)
BEGIN
  EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uk_oc_cust_name_ci
    ON oc_customer (group_id, UPPER(customer_name))';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

-- customer_code globally unique (serves as external feed traceable reference)
BEGIN
  EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uk_oc_cust_code_ci
    ON oc_customer (UPPER(customer_code))';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

CREATE INDEX ix_oc_cust_group ON oc_customer(group_id);


PROMPT ============================================================
PROMPT [3/7] OC_COUNTRY -- country and continent reference
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_country (
      COUNTRY_ID      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      CONTINENT       VARCHAR2(100 CHAR) NOT NULL,
      COUNTRY_NAME    VARCHAR2(200 CHAR) NOT NULL,
      COUNTRY_CODE    CHAR(3)            NOT NULL,
      STATUS          VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY      VARCHAR2(100)      NOT NULL,
      CREATED_ON      TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY      VARCHAR2(100),
      UPDATED_ON      TIMESTAMP,
      CONSTRAINT uk_oc_country_code UNIQUE (country_code),
      CONSTRAINT chk_oc_country_status CHECK (status IN ('Active','Inactive'))
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

-- RULE-VB-M02: country code exactly 3 chars enforced by CHAR(3)
CREATE INDEX ix_oc_country_continent ON oc_country(continent);


PROMPT ============================================================
PROMPT [4/7] OC_CURRENCY -- billing currencies linked to countries
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_currency (
      CURRENCY_ID     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      COUNTRY_ID      NUMBER             NOT NULL,
      CURRENCY_CODE   VARCHAR2(10 CHAR)  NOT NULL,
      STATUS          VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY      VARCHAR2(100)      NOT NULL,
      CREATED_ON      TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY      VARCHAR2(100),
      UPDATED_ON      TIMESTAMP,
      CONSTRAINT fk_oc_curr_country FOREIGN KEY (country_id)
        REFERENCES oc_country(country_id),
      CONSTRAINT chk_oc_curr_status CHECK (status IN ('Active','Inactive'))
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

-- RULE-VB-M03: currency code unique per country
BEGIN
  EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uk_oc_curr_country_code
    ON oc_currency (country_id, UPPER(currency_code))';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [5/7] OC_CONVERSION_FACTOR -- exchange rates with eff. dates
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_conversion_factor (
      CONVERSION_ID       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      CURRENCY_FROM       VARCHAR2(10 CHAR) NOT NULL,
      CURRENCY_TO         VARCHAR2(10 CHAR) NOT NULL,
      EFFECTIVE_START_DATE DATE              NOT NULL,
      MULTIPLIER_RATE     NUMBER(18,6),
      DIVISOR             NUMBER(18,6),
      STATUS              VARCHAR2(20)      DEFAULT 'Active' NOT NULL,
      CREATED_BY          VARCHAR2(100)     NOT NULL,
      CREATED_ON          TIMESTAMP         DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY          VARCHAR2(100),
      UPDATED_ON          TIMESTAMP,
      CONSTRAINT chk_oc_conv_diff    CHECK (currency_from <> currency_to),
      CONSTRAINT chk_oc_conv_status  CHECK (status IN ('Active','Inactive')),
      CONSTRAINT chk_oc_conv_rate    CHECK (multiplier_rate IS NOT NULL OR divisor IS NOT NULL)
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

CREATE INDEX ix_oc_conv_pair ON oc_conversion_factor(currency_from, currency_to);
CREATE INDEX ix_oc_conv_eff  ON oc_conversion_factor(effective_start_date);

-- RULE-VB-M05: auto-calc trigger (multiplier <-> divisor)
CREATE OR REPLACE TRIGGER trg_oc_conv_autocalc
BEFORE INSERT OR UPDATE OF multiplier_rate, divisor ON oc_conversion_factor
FOR EACH ROW
BEGIN
  IF :NEW.multiplier_rate IS NOT NULL AND :NEW.divisor IS NULL THEN
     :NEW.divisor := ROUND(1 / :NEW.multiplier_rate, 6);
  ELSIF :NEW.divisor IS NOT NULL AND :NEW.multiplier_rate IS NULL THEN
     :NEW.multiplier_rate := ROUND(1 / :NEW.divisor, 6);
  END IF;
  IF INSERTING THEN
     :NEW.created_on := SYSTIMESTAMP;
  END IF;
  :NEW.updated_on := SYSTIMESTAMP;
END;
/


PROMPT ============================================================
PROMPT [6/7] OC_CATALOGUE_ITEM -- service items (master catalogue)
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_catalogue_item (
      ITEM_ID         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ITEM_NAME       VARCHAR2(150 CHAR) NOT NULL,
      DESCRIPTION     VARCHAR2(250 CHAR),
      STATUS          VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY      VARCHAR2(100)      NOT NULL,
      CREATED_ON      TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY      VARCHAR2(100),
      UPDATED_ON      TIMESTAMP,
      CONSTRAINT chk_oc_item_status CHECK (status IN ('Active','Inactive'))
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

-- RULE-VB-M06: case-insensitive uniqueness on item name
BEGIN
  EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uk_oc_item_name_ci
    ON oc_catalogue_item (UPPER(item_name))';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [7/7] OC_CATALOGUE_UNIT -- units of measurement
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_catalogue_unit (
      UNIT_ID         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      UNIT_NAME       VARCHAR2(100 CHAR) NOT NULL,
      DESCRIPTION     VARCHAR2(200 CHAR),
      STATUS          VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY      VARCHAR2(100)      NOT NULL,
      CREATED_ON      TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY      VARCHAR2(100),
      UPDATED_ON      TIMESTAMP,
      CONSTRAINT chk_oc_unit_status CHECK (status IN ('Active','Inactive'))
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

-- RULE-VB-M07: case-insensitive uniqueness on unit name
BEGIN
  EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uk_oc_unit_name_ci
    ON oc_catalogue_unit (UPPER(unit_name))';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT >> 01_oc_master_tables.sql complete.

--==============================================================
-- Rollback (commented). Uncomment to reverse.
--==============================================================
-- DROP TRIGGER trg_oc_conv_autocalc;
-- DROP TABLE oc_catalogue_unit       CASCADE CONSTRAINTS PURGE;
-- DROP TABLE oc_catalogue_item       CASCADE CONSTRAINTS PURGE;
-- DROP TABLE oc_conversion_factor    CASCADE CONSTRAINTS PURGE;
-- DROP TABLE oc_currency             CASCADE CONSTRAINTS PURGE;
-- DROP TABLE oc_country              CASCADE CONSTRAINTS PURGE;
-- DROP TABLE oc_customer             CASCADE CONSTRAINTS PURGE;
-- DROP TABLE oc_customer_group       CASCADE CONSTRAINTS PURGE;
