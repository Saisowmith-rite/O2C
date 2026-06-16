--==============================================================
-- models/estimation/01_master_tables.sql
-- O2C Platform — Estimation: Master / Reference Tables
--
-- Creates:
--   OC_CORP_ROLE_MASTER  — corporate role catalogue (internal, not client-specific)
--   OC_CORP_RATE_MASTER  — corporate cost / revenue rate by role + country
--   OC_EST_COST_TYPE     — LOV for Other Cost / Revenue types (+ seed data)
--
-- Idempotent. Depends on: core/01_master_tables.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] OC_CORP_ROLE_MASTER
PROMPT ============================================================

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

-- Seed: Other Cost - Labor
BEGIN
  INSERT INTO oc_est_cost_type (category, type_name, status, created_by, created_on)
  SELECT 'Other Cost - Labor', 'Shift Allowance', 'Active', 'SEED', SYSTIMESTAMP
  FROM DUAL
  WHERE NOT EXISTS (
    SELECT 1 FROM oc_est_cost_type
    WHERE category = 'Other Cost - Labor' AND type_name = 'Shift Allowance'
  );
  COMMIT;
END;
/

-- Seed: Other Cost Non-Labor
DECLARE
  TYPE t_names IS TABLE OF VARCHAR2(100);
  l_names t_names := t_names(
    'Software - Trade', 'Third Party Tools', 'Hardware Purchases',
    'Communication', 'Services - Passthrough', 'Cost of Capital', 'Others - Opex'
  );
BEGIN
  FOR i IN 1 .. l_names.COUNT LOOP
    INSERT INTO oc_est_cost_type (category, type_name, status, created_by, created_on)
    SELECT 'Other Cost Non-Labor', l_names(i), 'Active', 'SEED', SYSTIMESTAMP
    FROM DUAL
    WHERE NOT EXISTS (
      SELECT 1 FROM oc_est_cost_type
      WHERE category = 'Other Cost Non-Labor' AND type_name = l_names(i)
    );
  END LOOP;
  COMMIT;
END;
/

-- Seed: Other Revenue
DECLARE
  TYPE t_names IS TABLE OF VARCHAR2(100);
  l_names t_names := t_names(
    'Software - Trade', 'Third Party Tools', 'Hardware Purchases',
    'Communication', 'Services - Passthrough', 'Cost of Capital', 'Others - Opex',
    'Shift Allowance', 'Transition Revenue'
  );
BEGIN
  FOR i IN 1 .. l_names.COUNT LOOP
    INSERT INTO oc_est_cost_type (category, type_name, status, created_by, created_on)
    SELECT 'Other Revenue', l_names(i), 'Active', 'SEED', SYSTIMESTAMP
    FROM DUAL
    WHERE NOT EXISTS (
      SELECT 1 FROM oc_est_cost_type
      WHERE category = 'Other Revenue' AND type_name = l_names(i)
    );
  END LOOP;
  COMMIT;
END;
/

PROMPT >> models/estimation/01_master_tables.sql complete.
PROMPT >> Tables: OC_CORP_ROLE_MASTER, OC_CORP_RATE_MASTER, OC_EST_COST_TYPE
