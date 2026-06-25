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
